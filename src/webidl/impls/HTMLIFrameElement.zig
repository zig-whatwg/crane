//! Implementation for HTMLIFrameElement interface
//!
//! Implements the HTMLIFrameElement per HTML Standard §4.8.5.
//! Spec: https://html.spec.whatwg.org/multipage/iframe-embed-object.html#the-iframe-element
//!
//! ## Key Features
//!
//! - contentWindow: Returns the WindowProxy for the nested browsing context
//! - contentDocument: Returns the nested document (same-origin only)
//! - src/srcdoc: URL or inline HTML content
//! - name: Browsing context name for targeting
//! - sandbox: DOMTokenList controlling iframe restrictions
//!
//! ## Architecture
//!
//! HTMLIFrameElement uses IFrameIntegration to manage the nested browsing context.
//! The integration handles lifecycle (insertion/removal) and navigation.

const std = @import("std");
const log = std.log.scoped(.html_iframe);
const runtime = @import("runtime");
const engine = @import("engine");
const interfaces = @import("interfaces");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const webidl = @import("webidl");
const HTMLIFrameElement = interfaces.HTMLIFrameElement;
const DOMTokenList = interfaces.DOMTokenList;

// Import html_core for IFrameIntegration (interface-free module)
const html_core = @import("html_core");
const IFrameIntegration = html_core.IFrameIntegration;
const Origin = html_core.Origin;
const SandboxingFlagSet = html_core.SandboxingFlagSet;

// DOM imports for post-connection steps callback
const dom_module = @import("dom");
const OriginRecord = dom_module.origin_record.OriginRecord;
const sandboxing = dom_module.sandboxing;
const instance_bridge = dom_module.instance_bridge;
const NodeBase = dom_module.NodeBase;

// HTML module for scripted parsing with DOM integration
const html_module = @import("html");
const clock = @import("clock");
const scripted_parser = html_module.scripted_parser;
const document_internals = dom_module.document_internals;
const history_documents = @import("history_documents");
const basic_parser = @import("basic_parser");
const url_origin = @import("url").origin;

pub const State = HTMLIFrameElement.State;

pub const ImplError = error{
    NotImplemented,
    OutOfMemory,
    InvalidState,
};

/// Internal state for HTMLIFrameElement
/// Tracks the nested browsing context and related state
pub const InternalState = struct {
    /// The iframe integration managing the browsing context lifecycle
    integration: *IFrameIntegration,
    /// Whether `integration` is still this state's to release: the
    /// element's `deinit` releases it and clears this; an iframe no deinit
    /// reaches - swept at its Browser's end, held past every realm's end
    /// (dom.teardown_sweeps) - has it released by `deinit` below, which the
    /// sweep runs. The arena that once freed its block wholesale is a
    /// per-block heap now (GH #317: 15 integrations of 992 B stayed in
    /// iframe_policy_container_oom_test's sweep of a new iframe).
    owns_integration: bool = true,

    /// Allocator for this instance
    allocator: std.mem.Allocator,

    /// Cached attribute values for reflection. `src` and `srcdoc` are not
    /// cached: they reflect their content attributes, which "process the
    /// iframe attributes" reads.
    name_attr: ?[]const u8 = null,
    allow_attr: ?[]const u8 = null,
    width_attr: ?[]const u8 = null,
    height_attr: ?[]const u8 = null,
    referrer_policy_attr: ?[]const u8 = null,
    loading_attr: ?[]const u8 = null,
    csp_attr: ?[]const u8 = null,
    align_attr: ?[]const u8 = null,
    scrolling_attr: ?[]const u8 = null,
    frame_border_attr: ?[]const u8 = null,
    long_desc_attr: ?[]const u8 = null,
    margin_height_attr: ?[]const u8 = null,
    margin_width_attr: ?[]const u8 = null,
    private_token_attr: ?[]const u8 = null,

    /// Boolean attributes
    allow_fullscreen: bool = false,
    credentialless: bool = false,

    /// HTML 2.5.7 "lazy load resumption steps": the rest of "process the
    /// iframe attributes" from its step "navigate to the srcdoc resource"
    /// (1.3) or "navigate" (2.7), with what those steps navigate with as it
    /// was when the steps were set. The steps are set while
    /// `lazy_resume_url` is non-null: the URL ("about:srcdoc" for srcdoc),
    /// and `lazy_resume_srcdoc` the srcdoc markup. Owned.
    lazy_resume_url: ?[]const u8 = null,
    lazy_resume_srcdoc: ?[]const u8 = null,
    lazy_resume_initial_insertion: bool = false,
    /// Step 2.4's referrerPolicy, read when the steps were set (null: the
    /// srcdoc steps, which read the attribute when they navigate).
    lazy_resume_referrer_policy: ?fetch_mod.internal.ReferrerPolicy = null,
    /// HTML 4.8.5 "current navigation was lazy loaded": an iframe whose
    /// boolean is true does not potentially delay the load event.
    current_navigation_was_lazy_loaded: bool = false,
    /// HTML 4.8.5 "pending resource-timing start time": set by "navigate an
    /// iframe or frame" step 3.1 (relative to the node document's relevant
    /// global's time origin), cleared by "create navigation params by
    /// fetching" step 26 for a response that passed the timing allow check,
    /// and taken by the iframe load event steps' step 4. Null: unset.
    pending_resource_timing_start: ?f64 = null,
    /// "Pending resource-timing URL" (step 3.2), serialized. Owned; null
    /// while unset.
    pending_resource_timing_url: ?[]const u8 = null,

    /// A new state, its integration from `arena` - its element's Browser's
    /// (runtime.arenaOf). The state's own block is the registry's
    /// (`States.create`, in initOwn).
    pub fn init(allocator: std.mem.Allocator, arena: *runtime.ArenaAllocator) !InternalState {
        const integration = try arena.create(IFrameIntegration);
        integration.* = IFrameIntegration.init(allocator);
        integration.block_arena = arena;

        log.debug("[InternalState.init] Created integration={*}", .{integration});

        return .{
            .integration = integration,
            .allocator = allocator,
        };
    }

    /// What the state owns, without its element (dom.orphan_states): the
    /// cached attribute strings, and the integration when the element's own
    /// `deinit` did not release it (`owns_integration`) - an orphaned
    /// iframe's content navigable was destroyed by its removing steps, and
    /// its integration still holds a block of the Browser's heap.
    /// Releasing it runs its abandon hook (`abandonNavigationsOf` ->
    /// `endNavigationsOf`), which ends every navigation of it still
    /// recorded before the integration goes. That composes with a
    /// javascript: URL task's drop (`Ticket.dropJavascriptTask`, GH #325) in
    /// either order: both end a navigation through `endNavigation`, which
    /// takes the record out of the Browser's navigations by its ID, so the
    /// first path ends it and the second finds nothing. At a Browser's end
    /// the loop's drops run first (Browser.deinit ends the loop before its
    /// scope's final sweep reaches this).
    pub fn deinit(self: *InternalState) void {
        if (self.owns_integration) {
            self.owns_integration = false;
            dom_module.navigables.releaseContentNavigable(self.integration);
        }
        // Free cached strings
        inline for (@typeInfo(InternalState).@"struct".field_names, @typeInfo(InternalState).@"struct".field_types) |field_name, field_type| {
            if (field_type == ?[]const u8) {
                if (@field(self, field_name)) |str| {
                    self.allocator.free(str);
                }
                @field(self, field_name) = null;
            }
        }
    }
};

/// The iframe's state: a block of the Browser's arena, registered, so an
/// iframe no deinit reaches - one removed while script held no wrapper of
/// it - still frees its cached strings at its Browser's end
/// (dom.orphan_states, lane orphanleak).
const States = dom_module.orphan_states.Swept(.html_iframe_element, InternalState);

/// `instance`'s iframe state, or null when it is no HTMLIFrameElement. A
/// checked cast: the DOM's steps reach this with any element whose name is
/// "iframe" - createElementNS(other, "iframe") is a plain Element - and an
/// unchecked read of its state as an iframe's was a wild pointer.
pub fn getInternal(instance: *runtime.Instance) ?*InternalState {
    const state = instance.stateAs(State) orelse return null;
    return state.own._internal;
}

/// The hooks this type owns (src/dom), installed once, at process start,
/// by crane.Process through the generated interface (docs/instances.md).
pub fn installHooks() void {
    // The iframe's removing and post-connection steps (HTML 4.8.5).
    dom_module.mutation.registerRemovingStepsCallback(&iframeRemovingStepsCallback) catch |err| {
        log.warn("iframe removing steps not registered: {}", .{err});
    };
    dom_module.mutation.registerPostConnectionStepsCallback(&iframePostConnectionSteps) catch |err| {
        log.warn("iframe post-connection steps not registered: {}", .{err});
    };
    // The WindowProxy's frames[index] finds a child browsing context before
    // its container made the navigable's Window: the container makes it.
    dom_module.child_navigables.install(.{ .window = &windowOfChildNavigable });
    dom_module.auxiliary_navigables.install(.{ .create = &createAuxiliaryNavigable, .definitely_close = &definitelyCloseTraversable, .destroy = &destroyPopupAtBrowserEnd, .window_ended = &popupWindowEnded });
    // The host page's top-level traversable: a popup nothing opened.
    dom_module.top_level_traversables.install(.{
        .create = &createHostTraversable,
        .destroy = &destroyHostTraversable,
        .attach_realm = &attachHostRealm,
        .navigate = &navigateHostTraversable,
        .is_navigating = &hostTraversableIsNavigating,
    });
    dom_module.content_navigables.install(.{
        .delays_load_event = &iframesDelayLoadEvent,
        .run_load_event_steps = &contentNavigableLoadEventSteps,
        .stop_loading = &stopLoadingDocument,
        .is_navigating = &documentIsNavigating,
        .load_delay_may_have_ended = &childLoadDelayMayHaveEnded,
        .load_stopped = &contentDocumentLoadStopped,
    });
    dom_module.attribute_change_steps.install("iframe", &iframeAttributeChangeSteps);
    dom_module.navigables.install(.{
        .navigate_by_target = &navigateByTarget,
        .choose_navigable = &chooseNavigableHook,
        .snapshot_source = &snapshotSourceHook,
        .free_source_snapshot = &freeSourceSnapshotHook,
        .navigate_navigable = &navigateNavigable,
        .follow_hyperlink = &followHyperlink,
        .download_hyperlink = &downloadHyperlink,
        .traverse_navigable = &traverseNavigable,
        .commit_navigation = &commitQueuedNavigation,
        .find_by_name = &frameWindowByName,
        .integration_of = &struct {
            fn of(browsing_context: *anyopaque) ?*IFrameIntegration {
                return integrationOfBrowsingContext(@ptrCast(@alignCast(browsing_context)));
            }
        }.of,
        .create_browsing_context_and_document = &createBrowsingContextAndDocument,
        .process_frame_attributes = &processFrameAttributes,
        .navigation_url = &navigationUrlOf,
        .resume_held_navigations = &resumeHeldNavigations,
    });
    // The states no deinit reached, at their Browser's end.
    States.installSweep();
}

/// HTMLIFrameElement's own construction steps: the generated chain runs HTMLElement's first.
pub fn initOwn(instance: *runtime.Instance, allocator: std.mem.Allocator, comptime StateType: type, args: anytype) !void {
    _ = StateType;
    _ = args;
    // Initialize internal state. Each step below that fails gives back what
    // the steps before it made, as `deinit` does: the generated chain's
    // errdefer unwinds the ancestors' parts and the slot only, so the
    // integration - an arena block InternalState.init takes - and the
    // registry's entry stayed in the Browser's heap (GH #317: 15 of them in
    // iframe_policy_container_oom_test's sweep of a new iframe).
    const state = instance.getState(State);
    state.own._internal = made: {
        const internal = try InternalState.init(allocator, runtime.arenaOf(instance));
        // Until the registry holds the state, which then owns the
        // integration (`InternalState.deinit`).
        errdefer dom_module.navigables.releaseContentNavigable(internal.integration);
        break :made try States.create(instance, internal);
    };
    errdefer {
        state.own._internal = null;
        States.destroy(instance);
    }
    log.debug("[HTMLIFrameElement.init] instance={*} -> internal={*} -> integration={*}", .{ instance, state.own._internal.?, state.own._internal.?.integration });

    // Set Node's local name for iframe identification during DOM operations
    try dom_module.node_creation.setNodeLocalName(instance, runtime.DOMString.initInterned("iframe"));
}

/// Deinitialize instance. An iframe keeps a deinit of its own rather than a
/// deinitOwn: a finished teardown is refused here, before any ancestor's part
/// runs again; otherwise its own part, then HTMLElement's chain.
pub fn deinit(instance: *runtime.Instance) void {
    // Guard against double-deinit. Every caller checks that the teardown has
    // not begun: the tree's (deinitNodeByType) marks it begun BEFORE it
    // dispatches here, and the others - the wrapper's finalizer, the realm
    // end's orphaned-iframe phase - skip an iframe whose teardown started. So
    // only a finished one is refused here, and one not yet marked is marked
    // before anything of the iframe is freed.
    log.debug("[HTMLIFrameElement.deinit] Called for instance {*}", .{instance});
    if (runtime.instance_lifecycle.isCleanedUp(instance)) {
        log.debug("[HTMLIFrameElement.deinit] Already cleaned up, skipping", .{});
        return;
    }
    _ = runtime.instance_lifecycle.markCleanupStarted(instance);

    const state = instance.getState(State);
    if (state.own._internal) |internal| {
        log.debug("[HTMLIFrameElement.deinit] instance={*} -> integration={*}", .{ instance, internal.integration });
        // Release the integration, then return ITS block too - `init` takes
        // an arena allocation for it, and releasing only what it points to
        // left the struct held for the life of the process. A navigation
        // step running script with it in hand puts that off until it is
        // done (see `IFrameIntegration.busy`).
        dom_module.navigables.releaseContentNavigable(internal.integration);
        internal.owns_integration = false;
        // What the state owns, then its block, and no pointer left to it: a
        // second deinit must find nothing to free.
        state.own._internal = null;
        States.destroy(instance);
    } else {
        log.debug("[HTMLIFrameElement.deinit] instance={*} -> No internal state", .{instance});
    }
    interfaces.HTMLElement.deinitChain(instance);
}

/// Constructor implementation
pub fn call_constructor(instance: *runtime.Instance) !void {
    _ = instance;
}

// ============================================================================
// Content Accessors (§4.8.5)
// ============================================================================

/// IFrameIntegration's `retired_realm_destroy`: a realm retired when its
/// iframe was inserted again, or when a navigation gave the navigable a new
/// Window, ends with the integration. A retired realm whose WindowProxy went
/// on is severed from its Window by the engine (destroyWindowRealm), so a
/// function of it that script still holds finds no Window rather than a
/// freed one; the host keeps no handle of its own (`global` is unused).
fn destroyRetiredRealm(data: *anyopaque, global: ?*anyopaque, allocator: std.mem.Allocator) void {
    _ = global;
    _ = allocator;
    const realm: runtime.Context = @ptrCast(@alignCast(data));
    engine.destroyWindowRealm(realm, .global_detached);
}

/// Cleanup callback for iframe context, run when the integration goes with
/// its element - or with its record, for a popup.
///
/// A popup's record goes at its Browser's end, or its own: its realm, if it
/// still has one, ends (engine.destroyWindowRealm, which ends its frames'
/// realms first).
///
/// A frame's element goes when the collector frees it, which says nothing of
/// its realm: the element's document may be one a navigation destroyed, and
/// script may still hold the frame's WindowProxy, whose Window HTML keeps for
/// as long as it is held. So the element's teardown never ends a frame's
/// realm - it ended it here, at a point the collector chose (lane flk4: a
/// frame two levels inside a removed or navigated-away document threw
/// "Illegal invocation" once its element was freed;
/// crane/flk4-navigated-frame-window-survives-gc.html). Its navigable was
/// destroyed with that document: the realm detaches if nothing has detached
/// it yet (engine.detachWindowRealm - its parent's detach, at that document's
/// navigation or removal, normally has) and ends once the collector takes it,
/// or with its page; a realm its page's end ended already is left alone. A
/// removed iframe's, or a direct child navigable's of a navigated-away
/// document, is not here any more: the removal or the navigation took it
/// (dom.navigables.queueRemovedFrameRealmEnd).
fn iframeContextCleanup(integration: *IFrameIntegration) void {
    if (integration.context_cleanup_data) |data| {
        // Cleared first: nothing re-entered below may reach a realm that is
        // ending. Ending one twice finds nothing the second time.
        integration.context_cleanup_data = null;
        const realm: runtime.Context = @ptrCast(@alignCast(data));
        if (integration.iframe_element != null)
            engine.detachWindowRealm(realm)
        else
            engine.destroyWindowRealm(realm, .global_detached);
    }
}

/// Document creation callback for iframe navigation: the document a commit
/// makes with no parse (IFrameIntegration's commitHtmlDocument and
/// commitXmlDocument with no realm to parse in).
/// Parameters: (runtime_context, browsing_context) -> document_instance
fn createDocumentForIframe(runtime_ctx_ptr: ?*anyopaque, browsing_ctx_ptr: *html_core.BrowsingContext) ?*anyopaque {
    const runtime_ctx: runtime.Context = @ptrCast(@alignCast(runtime_ctx_ptr orelse {
        return null;
    }));
    const allocator = runtime_ctx.allocator;

    // Create a Document instance using the WebIDL interface, of the origin
    // the navigable was given for it (takeNextOrigin), and with the
    // sandboxing flags it was given ("create a new browsing context and
    // document" step 15: the creation sandboxing flags).
    // A missing supplied origin keeps the previous own-origin behavior.
    // The policy helper captures inheritance until that origin resolves.
    const origin = takeNextOrigin(browsing_ctx_ptr) orelse (OriginRecord.createOwn(allocator) catch return null);
    defer origin.release();
    var permissions = permissionsForNextDocument(allocator, browsing_ctx_ptr, origin) catch return null;
    var permissions_taken = false;
    defer if (!permissions_taken) permissions.deinit();
    const document_instance = interfaces.Document.initWith(allocator, runtime_ctx, .{
        .origin = origin,
        .permissions_policy = permissions,
        .sandboxing_flags = takeNextSandboxingFlags(browsing_ctx_ptr),
    }) catch {
        return null;
    };
    permissions_taken = true;
    browsing_ctx_ptr.ancestor_origins_policy = takeIframeReferrerPolicy(browsing_ctx_ptr);
    giveAboutBaseUrl(document_instance, browsing_ctx_ptr);
    givePolicyContainer(document_instance, browsing_ctx_ptr);
    giveReferrer(document_instance, browsing_ctx_ptr);
    giveInitialVisibilityState(document_instance, browsing_ctx_ptr);
    // HTML "create a new browsing context and document" step 15: the initial
    // about:blank document's type is "html" and its content type
    // "text/html". Set before the elements below are created, which it makes
    // HTML elements.
    document_internals.setDocumentType(document_instance, .html) catch {};
    document_internals.setContentType(document_instance, "text/html") catch {};

    // HTML 7.3.2.1 step 15 supplies the document's registry before step 22
    // creates descendants, whose registry associations persist after creation.
    _ = dom_module.custom_elements.ensureGlobalRegistry(document_instance) catch {
        dom_module.node_creation.destroyUninserted(document_instance);
        return null;
    };

    // Per HTML spec, about:blank documents must have a basic HTML structure:
    // <html><head></head><body></body></html>
    // This is required because browsers always create these elements for any HTML document.
    // A step that fails (out of memory) commits nothing: every element made
    // so far and the document go (`abandonInitialDocument`), and no document
    // is returned. It returned the bare document, which no browsing context
    // took and every caller drops: it stayed in its Browser's heap (GH #313).

    // Create html element (HTMLHtmlElement)
    const html_element = interfaces.Document.call_createElement(
        document_instance,
        runtime.DOMString.initInterned("html"),
        .notPassed(),
    ) catch return abandonInitialDocument(document_instance, .{ null, null, null });

    // Create head element (HTMLHeadElement)
    const head_element = interfaces.Document.call_createElement(
        document_instance,
        runtime.DOMString.initInterned("head"),
        .notPassed(),
    ) catch return abandonInitialDocument(document_instance, .{ html_element, null, null });

    // Create body element (HTMLBodyElement)
    const body_element = interfaces.Document.call_createElement(
        document_instance,
        runtime.DOMString.initInterned("body"),
        .notPassed(),
    ) catch return abandonInitialDocument(document_instance, .{ html_element, head_element, null });

    const made: [3]?*runtime.Instance = .{ html_element, head_element, body_element };

    // Append head to html
    _ = interfaces.Node.call_appendChild(html_element, head_element) catch
        return abandonInitialDocument(document_instance, made);

    // Append body to html
    _ = interfaces.Node.call_appendChild(html_element, body_element) catch
        return abandonInitialDocument(document_instance, made);

    // Append html to document
    _ = interfaces.Node.call_appendChild(document_instance, html_element) catch
        return abandonInitialDocument(document_instance, made);

    // Set the document element (html) on the Document
    document_internals.setDocumentElement(document_instance, html_element);

    // The Document's wrapper, made now in its own realm (see wrapInOwnRealm).
    if (runtime_ctx.engine_ctx == null) return null;
    wrapInOwnRealm(document_instance);

    // Get the active window for this browsing context to associate with the document
    if (browsing_ctx_ptr.getActiveWindow()) |window_ptr| {
        // Set the document on the browsing context
        browsing_ctx_ptr.setActiveDocument(document_instance, window_ptr);

        // Also set the document on the Window
        const window_instance: *runtime.Instance = @ptrCast(@alignCast(window_ptr));
        dom_module.window_globals.setDocument(window_instance, document_instance);
        // Set the defaultView on the document (bidirectional Document <-> Window link)
        dom_module.document_browsing_context.setWindow(document_instance, window_instance);
        // An initial about:blank document (navigation 0), or the empty
        // document of a commit with no realm to parse in: committed, then
        // the host's document-start scripts.
        reportCommitted(browsing_ctx_ptr, document_instance, "text/html");
        runDocumentStart(browsing_ctx_ptr, document_instance);
    }

    return document_instance;
}

/// `createDocumentForIframe`'s failure after its document was made: the
/// elements `made` (null where not made yet) that no tree took, then the
/// document with what its tree holds, are freed, and no document is given.
/// HTML "create a new browsing context and document" cannot fail: its step
/// 19 populates the document with html/head/body and step 20 makes it the
/// active document. Crane's steps can fail (out of memory), and a document
/// short of them is not the initial about:blank the spec makes, so nothing
/// of it is committed: the step that makes the spec's invariant hold is the
/// commit, and everything before it is undone (lesson
/// architecture-a-new-realm-commits-with-its-document-not-when-it-is-made).
/// Blink has no such failure to undo: its LocalWindowProxy::CreateContext
/// CHECKs the context it makes (local_window_proxy.cc @876ff39ffe).
fn abandonInitialDocument(document: *runtime.Instance, made: [3]?*runtime.Instance) ?*anyopaque {
    // The roots, read before anything is freed: an element inside another
    // (head in html) goes with it, and one the document took goes with the
    // document. Each before the document, whose free waits for the nodes it
    // is the node document of (dom.refcount DocumentCounts.referencing_nodes).
    var roots: [3]?*runtime.Instance = .{ null, null, null };
    for (made, &roots) |element, *root| {
        const node = element orelse continue;
        if ((interfaces.Node.get_parentNode(node) catch null) == null) root.* = node;
    }
    for (roots) |root| if (root) |node| dom_module.node_creation.destroyUninserted(node);
    dom_module.node_creation.destroyUninserted(document);
    return null;
}

/// Parse HTML content into a Document for iframe navigation.
/// This uses DomTreeAdapter to properly populate the document with parsed content
/// that JavaScript can access via DOM APIs like getElementById(), querySelector(), etc.
/// Parameters: (runtime_context, browsing_context, html_content, byte_stream)
/// -> document_instance. With `byte_stream`, `html_content` is the
/// response's bytes, which the parser decodes (HTML "determining the
/// character encoding").
fn parseHtmlForIframe(
    runtime_ctx_ptr: ?*anyopaque,
    browsing_ctx_ptr: *html_core.BrowsingContext,
    html_content: []const u8,
    byte_stream: ?html_core.window.iframe_integration.ByteStream,
    setup: html_core.window.iframe_integration.DocumentSetup,
) ?*anyopaque {
    const time_start = clock.monotonicNanos();
    log.debug("[parseHtmlForIframe] time={d}ns START content_len={d}", .{ time_start, html_content.len });

    const runtime_ctx: runtime.Context = @ptrCast(@alignCast(runtime_ctx_ptr orelse {
        return null;
    }));
    const allocator = runtime_ctx.allocator;

    // Get window BEFORE parsing for nested iframe support
    const window_instance: ?*runtime.Instance = if (browsing_ctx_ptr.getActiveWindow()) |window_ptr|
        @ptrCast(@alignCast(window_ptr))
    else
        null;

    // HTML "create and initialize a Document object" step 9: a new Document
    // whose type is "html" and content type "text/html" ("load an HTML
    // document"); step 10: the window's associated Document becomes it. Both
    // happen before the parser exists, so the page's own scripts - run BY the
    // parser - see the document they are in. Associating it only once
    // parsing finished left those scripts on the frame's initial about:blank
    // document: their getElementsByTagName, createElement and body were that
    // document's.
    const document_instance = createNavigationDocument(allocator, runtime_ctx, browsing_ctx_ptr, window_instance, .html, setup.content_type) orelse return null;
    // "Load a text document" steps 2-3 / "load a media document" step 2: the
    // mode is "no-quirks", and the parser cannot change it - set before the
    // parse, as is a text document's encoding (iframe_integration
    // DocumentSetup: the parse may end in the load event).
    if (setup.no_quirks) document_internals.setMode(document_instance, .no_quirks) catch {};
    if (setup.encoding) |encoding| document_internals.setEncoding(document_instance, encoding) catch {};

    // The parser's scripting flag: "scripting is enabled" for the new
    // document - not when its active sandboxing flag set, which the
    // navigation gave it, has the sandboxed scripts browsing context flag.
    const scripting_enabled = dom_module.document_scripts.scriptingEnabled(document_instance);

    // The encoding sniffing algorithm's step 6: the container document's
    // encoding, when it is same origin with the new document.
    var parent_encoding_buf: [32]u8 = undefined;
    const parent_encoding: ?[]const u8 = if (byte_stream) |stream|
        (if (stream.parent_same_origin) containerDocumentEncoding(browsing_ctx_ptr, &parent_encoding_buf) else null)
    else
        null;

    // The scripted parser builds the tree incrementally through the
    // DomTreeAdapter, so scripts can reach nodes already parsed.
    log.debug("[parseHtmlForIframe] time={d}ns calling parseHTMLWithScripting", .{clock.monotonicNanos()});
    var parser_canceled = false;
    _ = scripted_parser.parseHTMLWithScripting(
        allocator,
        runtime_ctx,
        html_content,
        .{
            .scripting_enabled = scripting_enabled,
            .parser_canceled = &parser_canceled,
            .window = window_instance,
            .document = document_instance,
            .byte_stream = if (byte_stream) |stream| .{
                .content_type = stream.content_type,
                .parent_encoding = parent_encoding,
            } else null,
            // The rest of the body, read as it arrives: the parser's now.
            .body_stream = if (byte_stream) |stream| (if (stream.body) |handoff| handoff.take() else null) else null,
            .parser_cannot_change_mode = setup.no_quirks,
        },
    ) catch |err| {
        // The document stays - with whatever was parsed - as the frame's
        // document: a parse that fails part-way is still the page loaded.
        log.warn("[parseHtmlForIframe] parsing stopped: {}", .{err});
    };
    log.debug("[parseHtmlForIframe] time={d}ns parseHTMLWithScripting DONE", .{clock.monotonicNanos()});
    if (parser_canceled) return document_instance;

    // Initiation may have paused on a stylesheet. Its Document-owned parser
    // runs "the end" only after actual EOF, including srcdoc and popups.

    return document_instance;
}

/// HTML "create and initialize a Document object" for a navigation of
/// `browsing_ctx_ptr`, given `kind` ("html" or "xml") and `content_type`:
/// step 9's new Document with its type and content type, about base URL,
/// policy container and referrer; step 10, the window's associated Document
/// becomes it; step 17, its refresh. Both happen before the parser exists,
/// so the page's own scripts - run BY the parser - see the document they are
/// in. Associating it only once parsing finished left those scripts on the
/// frame's initial about:blank document: their getElementsByTagName,
/// createElement and body were that document's. Its wrapper is made in its
/// relevant realm before a parse can suspend or run lifecycle callbacks.
fn createNavigationDocument(
    allocator: std.mem.Allocator,
    runtime_ctx: runtime.Context,
    browsing_ctx_ptr: *html_core.BrowsingContext,
    window_instance: ?*runtime.Instance,
    kind: document_internals.DocType,
    content_type: []const u8,
) ?*runtime.Instance {
    // An XML document is an XMLDocument, as browsers make one (Blink's
    // DocumentInit::CreateDocument for an XML MIME type), where step 9
    // says Document of type "xml".
    // Step 4's origin: navigationParams's, which the navigable was given
    // for it (takeNextOrigin) - shared with its container document for
    // srcdoc, its initiator's for a javascript: URL's String.
    // A missing supplied origin keeps the previous own-origin behavior.
    // The policy helper captures inheritance until that origin resolves.
    const origin = takeNextOrigin(browsing_ctx_ptr) orelse (OriginRecord.createOwn(allocator) catch return null);
    defer origin.release();
    var permissions = permissionsForNextDocument(allocator, browsing_ctx_ptr, origin) catch return null;
    var permissions_taken = false;
    defer if (!permissions_taken) permissions.deinit();
    // Step 9's active sandboxing flag set: navigationParams's final
    // sandboxing flag set, which the commit gave the navigable for it.
    const sandboxing_flags = takeNextSandboxingFlags(browsing_ctx_ptr);
    const last_modified = takeNextLastModified(browsing_ctx_ptr);
    // HTML create and initialize a Document, step 9: navigation starts loading.
    const document_instance = (if (kind == .xml)
        interfaces.XMLDocument.initWith(allocator, runtime_ctx, .{ .origin = origin, .permissions_policy = permissions, .sandboxing_flags = sandboxing_flags, .ready_state = ._loading_, .last_modified = last_modified })
    else
        interfaces.Document.initWith(allocator, runtime_ctx, .{ .origin = origin, .permissions_policy = permissions, .sandboxing_flags = sandboxing_flags, .ready_state = ._loading_, .last_modified = last_modified })) catch return null;
    document_internals.setDocumentType(document_instance, kind) catch {};
    document_internals.setContentType(document_instance, content_type) catch {};
    permissions_taken = true;
    // The document of a navigable's synchronously committed first
    // navigation to about:blank "is initial about:blank" as its predecessor
    // was ([ruling blank1-1] M6; IFrameIntegration.
    // next_document_initial_about_blank), from before its parser runs.
    if (integrationOfBrowsingContext(browsing_ctx_ptr)) |integration| if (integration.next_document_initial_about_blank) {
        integration.next_document_initial_about_blank = false;
        dom_module.document_lifecycle.setIsInitialAboutBlank(document_instance);
    };
    browsing_ctx_ptr.ancestor_origins_policy = takeIframeReferrerPolicy(browsing_ctx_ptr);
    giveAboutBaseUrl(document_instance, browsing_ctx_ptr);
    givePolicyContainer(document_instance, browsing_ctx_ptr);
    giveReferrer(document_instance, browsing_ctx_ptr);
    giveInitialVisibilityState(document_instance, browsing_ctx_ptr);
    // Step 21: "Potentially free deferred fetch quota for document" (Fetch
    // 4.12.1): a same-origin nested document shares its parent's quota, and
    // its origin is known only now, after redirects.
    dom_module.deferred_fetches.potentiallyFreeQuota(browsing_ctx_ptr, document_instance);

    if (window_instance) |window_inst| {
        browsing_ctx_ptr.setActiveDocument(document_instance, window_inst);
        dom_module.window_globals.setDocument(window_inst, document_instance);
        dom_module.document_browsing_context.setWindow(document_instance, window_inst);
        // The new document is its Window's and its navigable's active one,
        // before its parser runs: the navigation observer's `committed`,
        // then the host's document-start scripts.
        reportCommitted(browsing_ctx_ptr, document_instance, content_type);
        runDocumentStart(browsing_ctx_ptr, document_instance);
    } else {
        log.debug("[createNavigationDocument] BC={*} WARNING: No active window, document {*} will NOT be linked!", .{ browsing_ctx_ptr, document_instance });
    }
    if (window_instance != null) if (integrationOfBrowsingContext(browsing_ctx_ptr)) |integration| {
        // "Attempt to populate the history entry's document": the entry's
        // document is the document loading made, before any of its parser's
        // tasks run - its inline scripts see their entry's document as
        // theirs (NavigationHistoryEntry.sameDocument). attachDocument
        // repeats it once the commit returns, for the documents made with no
        // parser.
        if (integration.next_document_state) |state| {
            integration.next_document_state = null;
            if (browsing_ctx_ptr.jointHistory() catch null) |history| history.setDocumentOfState(state, document_instance);
        }
        // "Restore persisted state" step 2: a back/forward traversal's form
        // control states are the new document's before its parser runs
        // (restorePersistedState).
        if (integration.next_persisted_state) |bytes| {
            integration.next_persisted_state = null;
            html_module.forms.form_state.setStateForNewControls(document_instance, bytes);
        }
        // The host page's traversable: the host's names for the page's
        // document follow it now, before its parser runs.
        if (integration.host_realms) |host| if (host.document_created) |notify| notify(host.context, document_instance);
    };
    // Step 17, once the document is its window's - its URL, which the
    // header's URL is parsed against, is the navigation's from then on.
    giveRefresh(document_instance, browsing_ctx_ptr);
    giveRobotsTag(document_instance, browsing_ctx_ptr);
    // The navigable already owns this document.
    wrapInOwnRealm(document_instance);
    return document_instance;
}

/// HTML §7.5.3 "load an XML document" for iframe navigation: "create and
/// initialize a Document object" given "xml" and the response's computed
/// type, and an XML parser for it. Its encoding is the one the response's
/// bytes and Content-Type determine; malformed bytes are fatal (XML §4.3.3). XML
/// scripting support is enabled unless the navigable's sandbox blocks
/// scripts. Errors are "reported inline by mutating the Document": the tree
/// up to the first error stays and Chrome's and Safari's message block goes
/// in (xml_document_parser.insertErrorMessageBlock says why that shape). Its
/// "the end" runs once the commit returns (finishParserlessNavigation).
fn parseXmlForIframe(
    runtime_ctx_ptr: ?*anyopaque,
    browsing_ctx_ptr: *html_core.BrowsingContext,
    bytes: []const u8,
    response: html_core.window.iframe_integration.XmlResponse,
) ?*anyopaque {
    const runtime_ctx: runtime.Context = @ptrCast(@alignCast(runtime_ctx_ptr orelse return null));
    const allocator = runtime_ctx.allocator;
    const window_instance: ?*runtime.Instance = if (browsing_ctx_ptr.getActiveWindow()) |window_ptr|
        @ptrCast(@alignCast(window_ptr))
    else
        null;
    const document = createNavigationDocument(allocator, runtime_ctx, browsing_ctx_ptr, window_instance, .xml, response.type) orelse return null;
    const xml_parser = html_module.xml_document_parser;
    const sniffing = html_core.parser.encoding_sniffing;
    const transport = if (response.content_type) |content_type| sniffing.transportEncoding(allocator, content_type) else null;
    const decoded = (html_module.xml_document_encoding.decodeDocumentBytes(allocator, bytes, transport) catch return document) orelse {
        // Unsupported encoding or malformed bytes: XML document loading
        // reports a fatal encoding error, unlike XHR replacement decoding.
        var failure: xml_parser.Failure = .{ .line = 1, .column = 1 };
        const message = "Encoding error";
        @memcpy(failure.message_buffer[0..message.len], message);
        failure.message_len = message.len;
        xml_parser.insertErrorMessageBlock(document, failure) catch {};
        return document;
    };
    defer allocator.free(decoded.text);
    document_internals.setEncoding(document, sniffing.canonicalName(decoded.encoding)) catch {};
    const failure = xml_parser.parseInto(document, decoded.text, .{
        .scripting = dom_module.document_scripts.scriptingEnabled(document),
    }) catch |err| {
        log.warn("[parseXmlForIframe] parsing stopped: {}", .{err});
        return document;
    };
    if (failure) |found| xml_parser.insertErrorMessageBlock(document, found) catch {};
    return document;
}

/// The name of the encoding of the frame's container document - the
/// document of the element whose content navigable `browsing_context` is -
/// copied into `buf`; null without a container.
fn containerDocumentEncoding(browsing_context: *html_core.BrowsingContext, buf: []u8) ?[]const u8 {
    const container: *runtime.Instance = @ptrCast(@alignCast(browsing_context.container orelse return null));
    const document = (interfaces.Node.get_ownerDocument(container) catch return null) orelse return null;
    var name = interfaces.Document.get_characterSet(document) catch return null;
    defer name.deinit(document.ctx.allocator);
    const slice = name.asSlice();
    if (slice.len > buf.len) return null;
    @memcpy(buf[0..slice.len], slice);
    return buf[0..slice.len];
}

/// Make `document`'s wrapper now, in its relevant realm - the frame's. The
/// binding still wraps an object in the CURRENT realm, and the first wrapper a
/// node gets is the one every realm is handed from then on
/// (template_registry's bound wrapper), so a parent that read
/// `iframe.contentDocument` first would make the frame's document a wrapper
/// with the parent's prototypes. The protocol wraps in the relevant realm
/// (R28); the value is not kept - the wrapper cache holds the wrapper, and the
/// document is its window's, which keeps it alive.
fn wrapInOwnRealm(document: *runtime.Instance) void {
    const held = engine.retainValue(document.ctx, .{ .instance = document }) catch |err| {
        log.debug("the frame's document was not wrapped in its realm: {}", .{err});
        return;
    };
    held.release();
}

/// HTML "report an exception" for the global of the realm the engine names,
/// or else the frame's (`host`).
fn reportException(host: ?*anyopaque, info: *const engine.ErrorInfo) void {
    const fallback: runtime.Context = @ptrCast(@alignCast(host orelse return));
    const realm = info.realm orelse fallback;
    const global = windowOfRealm(realm) orelse return;
    const extracted: runtime.ErrorInfo = .{
        .message = info.message,
        .filename = info.filename,
        .lineno = info.lineno,
        .colno = info.colno,
        .error_value = if (info.error_value == .undefined) null else info.error_value,
    };
    _ = html_module.report_exception.reportErrorInfo(global, &extracted, .{});
}

/// `realm`'s global object, when it is a Window: the realm record's.
fn windowOfRealm(realm: runtime.Context) ?*runtime.Instance {
    const record = realm.getRealm() orelse return null;
    const global: *runtime.Instance = @ptrCast(@alignCast(record.global_object orelse return null));
    if (global.stateAs(interfaces.Window.State) == null) return null;
    return global;
}

/// Run `steps` with `args` in `realm` (engine.runInRealm): the navigation
/// task already running, switching into the navigable's realm. False when
/// the realm is gone and the steps did not run.
fn inRealm(realm: runtime.Context, comptime steps: anytype, args: anytype) bool {
    const Call = struct {
        args: @TypeOf(args),
        fn run(data: ?*anyopaque) void {
            const call: *@This() = @ptrCast(@alignCast(data.?));
            @call(.auto, steps, call.args);
        }
    };
    var call: Call = .{ .args = args };
    engine.runInRealm(realm, Call.run, &call) catch return false;
    return true;
}

/// HTML "shared attribute processing steps for iframe and frame elements",
/// steps 2-3: the `src` value encoding-parsed relative to the element's node
/// document; the empty string, or a value that does not parse, is
/// about:blank. Owned by the element's context allocator.
///
/// The raw attribute value used to go straight to the fetch, which cannot
/// fetch a relative URL, and the navigation failed silently - so an iframe
/// with `src="resources/x.html"` simply never loaded. That is most of WPT:
/// the 52 moving-between-documents files all waited on such a frame.
///
/// error.OutOfMemory when the URL cannot be made: the caller starts no
/// navigation. Every step here used to `catch unreachable` an allocation
/// failure, so an iframe src navigation (an attribute set, srcdoc removed)
/// out of memory was a panic (lane leaks4's iframe sweep); and the parse and
/// the serialization read out of memory as "does not parse", which
/// navigated to about:blank instead.
///
/// Step 2.1 encoding-parses: the query is percent-encoded with the node
/// document's character encoding, not UTF-8 (dom.encoding_parse), so a
/// windows-1252 page's `src="x.html?\u{DF}"` navigates to `x.html?%DF`, as
/// Chrome, Firefox and Safari do (iframe-src-encoding.html: 1/1 each at
/// wpt.fyi 2358bd4835). It parsed with the URL API, always UTF-8.
fn resolveSrc(instance: *runtime.Instance, src: []const u8) error{OutOfMemory}![]const u8 {
    const allocator = instance.ctx.allocator;
    const blank = "about:blank";
    if (src.len == 0) return allocator.dupe(u8, blank);
    return (try dom_module.encoding_parse.encodingParseAndSerialize(instance, src)) orelse allocator.dupe(u8, blank);
}

/// Location URL update callback for iframes
/// Called by IFrameIntegration.updateLocationUrl to set the iframe's Location URL.
/// Parameters: (the realm, url, same_document) -> void
fn updateIframeLocation(realm_ptr: ?*anyopaque, url: []const u8, same_document: bool) void {
    const realm: runtime.Context = @ptrCast(@alignCast(realm_ptr orelse return));

    // The realm's Window.
    const window = windowOfRealm(realm) orelse return;

    // The Window's Location, when it has made one.
    const location = dom_module.window_globals.location(window) orelse return;

    // Record it as the realm's document URL too - only top-level pages and
    // workers ever did, so `document.URL` inside an iframe was "".
    // Document.get_URL and, through it, Location read this. A document's
    // commit records its creation URL with it; a fragment navigation (the
    // same document) leaves that.
    if (same_document) realm.updateDocumentUrl(url) catch {} else realm.setDocumentUrl(url) catch {};

    // Update Location's URL
    dom_module.window_globals.setLocationUrl(location, url) catch {};
}

// ============================================================================
// Navigating a content or auxiliary navigable (HTML §7.4.2 "navigate")
// ============================================================================
//
// Crane's navigable is an IFrameIntegration: an iframe's content navigable,
// or a window.open() popup, which has no container. "Navigate" runs its
// synchronous steps in the caller and everything the spec does "in parallel"
// as tasks on the navigable's event loop:
//
//   navigate()         steps 1-22: history handling, a fragment navigation
//                      (committed on the spot), the ongoing navigation, and
//                      a javascript: URL, which runs in a task of its own
//   runBeforeUnload    step 24.1: beforeunload at the active document - run
//                      by navigate() itself, as browsers do (see there)
//   (the fetch)        step 24.9: about:, data: and file: answered at once,
//                      http(s) through the event loop's AsyncFetch
//   runCommit          "finalize a cross-document navigation" and the history
//                      step it applies: unload the active document and its
//                      descendants, then make the new document active and
//                      load it
//
// Every step finds its navigation by ID. One that finds another navigation
// ongoing - a later navigate() replaced it - or no record at all - its
// navigable went away - stops there. That is the spec's "ongoing navigation",
// and it is how a second navigation in the same task aborts the first.
//
// The design is Blink's (not its code): FrameLoader::StartNavigation commits
// a same-document navigation synchronously and hands everything else to the
// browser process to fetch; FrameLoader::CommitNavigation then detaches the
// old document - Document::DispatchUnloadEvents, pagehide, visibilitychange
// and unload in that order - before the new DocumentLoader commits.
//
// Deviation, stated: the new document keeps the navigable's Window. HTML
// "create and initialize a Document object" reuses the Window only for the
// initial about:blank document; otherwise it is a new realm. Until contexts
// can be recreated around the same global proxy, a navigated frame keeps its
// realm, and handlers on its window persist into the next document.

const navigate_steps = html_core.navigation.navigate_steps;
/// The Browser's navigation observer (src/html/navigation/observer.zig).
const observer = html_core.navigation.observer;
const navigation_fetch = html_core.navigation.fetch_integration;
const WindowFate = dom_module.window_documents.WindowFate;
const document_lifecycle = dom_module.document_lifecycle;
const fetch_mod = @import("fetch");

/// "Navigate"'s optional arguments that the callers here pass.
pub const NavigateOptions = struct {
    /// "sourceDocument": the document whose script (or element) navigates.
    source_document: ?*runtime.Instance = null,
    /// Instead of `source_document`: the sourceDocument's state as it was
    /// snapshotted earlier, for a navigation planned while it was fully
    /// active that runs once it is no longer (a form's planned navigation,
    /// dom.navigables.navigateNavigable). BORROWED for the call.
    source_snapshot: ?*const SourceSnapshot = null,
    /// The source document's transient activation, snapshotted by a caller
    /// before a step of its own consumed it (NavigateRequest's); null
    /// snapshots it at navigate step 2 (`SourceSnapshot`).
    has_transient_activation: ?bool = null,
    /// With no source document: the document the request's referrer is, as
    /// "client" resolves it, with its referrer policy - a declarative
    /// refresh's reload (traverseNavigable's `refresh`).
    referrer_document: ?*runtime.Instance = null,
    history_behavior: navigate_steps.HistoryBehavior = .auto,
    /// "documentResource" as a string: an iframe srcdoc document's markup.
    srcdoc: ?[]const u8 = null,
    /// Document state's snapshotted `about base URL` restored on a history
    /// traversal (HTML "document state" / whatwg/html#9506). BORROWED.
    about_base_url: ?[]const u8 = null,
    /// HTML navigate's `response`, as the host page's embedder supplies it:
    /// the markup of the document made at the navigation's URL, never
    /// fetched (dom.top_level_traversables.NavigateOptions) - and, for a
    /// traversal to an entry such a navigation made, the markup its document
    /// state kept, from which the document is re-created.
    markup: ?[]const u8 = null,
    initial_insertion: bool = false,
    /// A history traversal's navigation: the session history entry, by id,
    /// that the new document populates - no entry is added.
    traversal_entry: u64 = 0,
    /// With it, the entry the navigable was on before the traversal (the
    /// entry itself for a reload): the new document's activation names it.
    traversal_from: u64 = 0,
    /// With it, the traversal item that waits for this population: the
    /// navigation reports its end there (dom.navigables.traverseNavigable).
    traversal_waiter: ?dom_module.navigables.TraversalWaiter = null,
    /// "sourceElement": the hyperlink or form submitter that navigates.
    source_element: ?*runtime.Instance = null,
    user_involvement: dom_module.navigation_api.UserInvolvement = .none,
    /// "navigationAPIState": navigate()'s state. BORROWED.
    navigation_api_state: ?html_core.navigation.joint_history.SerializedState = null,
    /// "documentResource" as a POST resource: a form submitted as an entity
    /// body. BORROWED.
    post_resource: ?dom_module.navigables.PostResource = null,
    /// With it, "formDataEntryList" as a FormData holding it. BORROWED.
    form_data: ?*runtime.Instance = null,
    /// "referrerPolicy": a hyperlink's referrerpolicy attribute (or
    /// no-referrer for noreferrer), an iframe's for "navigate an iframe or
    /// frame". The empty string defers to the initiator's policy container.
    referrer_policy: fetch_mod.internal.ReferrerPolicy = .empty,
    /// "cspNavigationType": "form-submission" for a form's planned
    /// navigation, else "other" (CSP 4.2.4's type).
    csp_navigation_type: @import("csp").navigation_check.NavigationType = .other,
    /// A host's own navigation (user involvement "browser UI", no
    /// sourceDocument) may name its request's referrer: a URL, serialized
    /// (CDP Page.navigate `referrer`, which Chrome's NavigationController
    /// gives the request with `referrerPolicy`). BORROWED. Ignored when a
    /// sourceDocument or `referrer_document` decides the referrer.
    referrer_url: ?[]const u8 = null,
    /// Where the navigation ID of the cross-document navigation this call
    /// started is written (navigate step 7; the navigation observer's
    /// `navigation_id`, CDP's loaderId), when it started one; left as it
    /// was when none started (a same-document navigation, a navigation
    /// refused or ignored). BORROWED for the call.
    started_navigation_id: ?*u64 = null,
    /// A host's own navigation of a traversable may name the page
    /// transition the browser records for its history step (user agent
    /// data, never read by HTML: joint_history.NavigationEntryRecord) - CDP
    /// Target.createTarget's auto_toplevel, Page.navigate's transitionType.
    /// Null: typed for a "browser UI" navigation, as the address bar's.
    page_transition: ?html_core.navigation.joint_history.NavigationEntryRecord.Transition = null,
    /// A host's own navigation (user involvement "browser UI") may add
    /// headers to its request alone (dom.top_level_traversables
    /// .NavigateOptions.request_headers; GitHub #465). BORROWED for the call:
    /// the record keeps its own copy.
    request_headers: []const RequestHeader = &.{},
};

/// One header a host adds to its navigation's request: fetch's name/value
/// pair.
const RequestHeader = fetch_mod.algorithms.http_fetch.ExtraHeader;

/// `headers`, names and values copied: OWNED by `allocator`
/// (`freeRequestHeaders`).
fn copyRequestHeaders(allocator: std.mem.Allocator, headers: []const RequestHeader) std.mem.Allocator.Error![]RequestHeader {
    const copy = try allocator.alloc(RequestHeader, headers.len);
    var made: usize = 0;
    errdefer {
        freeRequestHeaderStrings(allocator, copy[0..made]);
        allocator.free(copy);
    }
    for (headers, copy) |header, *to| {
        const name = try allocator.dupe(u8, header.name);
        errdefer allocator.free(name);
        to.* = .{ .name = name, .value = try allocator.dupe(u8, header.value) };
        made += 1;
    }
    return copy;
}

fn freeRequestHeaderStrings(allocator: std.mem.Allocator, headers: []const RequestHeader) void {
    for (headers) |header| {
        allocator.free(header.name);
        allocator.free(header.value);
    }
}

fn freeRequestHeaders(allocator: std.mem.Allocator, headers: []RequestHeader) void {
    freeRequestHeaderStrings(allocator, headers);
    allocator.free(headers);
}

/// Where a traversal's population reports its end: the traversable's
/// Browser's list (it outlives every browsing context on it, and so every
/// navigation of theirs), the traversable and the waiting item's token, and
/// the navigable populated.
const TraversalWait = struct {
    navigables: *html_core.window.Navigables,
    traversable_id: u64,
    token: u64,
    navigable: u64,

    fn of(integration: *IFrameIntegration, waiter: ?dom_module.navigables.TraversalWaiter) ?TraversalWait {
        const w = waiter orelse return null;
        const bc = integration.browsing_context orelse return null;
        const navigables = bc.navigables orelse return null;
        return .{ .navigables = navigables, .traversable_id = w.traversable_id, .token = w.token, .navigable = bc.id };
    }
};

/// dom.navigables: the URL navigation `record` (a `Navigation`, as
/// Navigables.navigations keeps it) navigates to.
fn navigationUrlOf(record: *anyopaque) []const u8 {
    const navigation: *const Navigation = @ptrCast(@alignCast(record));
    return navigation.url;
}

/// One navigation, from "navigate" step 19 until its document commits or it
/// is abandoned.
const Navigation = struct {
    id: u64,
    integration: *IFrameIntegration,
    /// The Browser's navigations this record is on (`Navigables.navigations`,
    /// its integration's list), from `navigate` until it ends.
    navigables: *Navigables,
    allocator: std.mem.Allocator,
    url: []u8,
    srcdoc: ?[]u8 = null,
    /// NavigateOptions.markup, owned.
    markup: ?[]u8 = null,
    history_handling: navigate_steps.HistoryHandling,
    initial_insertion: bool,
    traversal_entry: u64 = 0,
    traversal_from: u64 = 0,
    /// A traversal item of the traversable's session history traversal
    /// queue waits for this population ("apply the history step" 12.8): the
    /// record reports its end there when it is destroyed - on every way a
    /// navigation ends (committed, failed, aborted, superseded, its
    /// navigable gone).
    traversal_wait: ?TraversalWait = null,
    /// What the commit decides before the active document unloads, for the
    /// pageswap event and the new document's activation: the entry a push
    /// or replace will make, and the new document's origin (serialized,
    /// owned).
    prepared: ?html_core.navigation.joint_history.Prepared = null,
    target_origin: ?[]u8 = null,
    /// Lane nav2 F1: runCommit handed the commit to the traversable's queue
    /// ("finalize a cross-document navigation"): the record waits, in
    /// `navigations`, for its .push_replace apply's step-12 job
    /// (`commitQueuedNavigation`). A later navigation does not end it - the
    /// navigation is mature, and commits (see `setOngoingNavigation`) - and
    /// its navigable's end does (`abandonNavigationsOf`).
    committing: bool = false,
    /// It replaced a navigation that was delaying its container's load, and
    /// so delays that load only from its commit (navigate step 16's stated
    /// deviation): commitAfterFinalize sets the navigable delaying again.
    delays_from_commit: bool = false,
    /// It is its navigable's first navigation
    /// (IFrameIntegration.first_navigation_pending, read when it started):
    /// to about:blank, it may commit synchronously (`commitsSynchronously`).
    first_navigation: bool = false,
    /// The document its commit makes stays the initial about:blank - the
    /// synchronous commit's ([ruling blank1-1] M6; commitAfterFinalize hands
    /// it to the document factory).
    commit_as_initial_about_blank: bool = false,
    /// What runCommit decided before handing over, for the commit: the
    /// navigation params' policy container (owned until the document takes
    /// it) and the browsing context group switch (21.12.2).
    params_container: ?fetch_mod.internal.PolicyContainer = null,
    group_switch: ?html_core.window.browsing_context.CrossOriginIsolationMode = null,
    /// The navigation's opener policy enforcement result's "would need a
    /// browsing context group switch due to report-only" (openerPolicySwitch),
    /// for "obtain a browsing context to use for a navigation response" step
    /// 9.1 when `group_switch` is null.
    would_need_virtual_group_switch: bool = false,
    /// "Create navigation params by fetching" step 14's coopEnforcementResult
    /// for a top-level traversable's navigation, as step 21.12.2 replaces it
    /// at each response of the fetch - every redirect hop's
    /// (`enforceRedirectHop`), then the last one's (`openerPolicySwitch`).
    /// Null until a response is enforced. OWNED.
    coop_result: ?CoopResult = null,
    /// Step 21.12.3 made a redirect hop's response a network error ("If
    /// finalSandboxFlags is not empty and responseCOOP's value is not
    /// "unsafe-none", then set response to an appropriate network error and
    /// break"): the navigation commits that error, with the browsing context
    /// group switch `coop_result` holds.
    coop_sandbox_error_at_hop: bool = false,
    /// The commit listed the entry before the active document unloaded
    /// ("finalize a cross-document navigation" steps 5-9, from the queue):
    /// `recordInHistory` makes that entry's document active, with the
    /// activation's old entry as it was before the listing (owned).
    listed: ?html_core.navigation.joint_history.ListedCrossDocument = null,
    listed_previous: ?html_core.navigation.joint_history.EntrySnapshot = null,
    /// The history's allocator, which owns `listed_previous`.
    listed_previous_allocator: ?std.mem.Allocator = null,
    /// The request's referrer, resolved (Fetch "determine request's
    /// referrer" for the source document): its URL, or null for no
    /// referrer. Owned.
    referrer: ?[]u8 = null,
    /// A host's own request headers for this navigation alone
    /// (NavigateOptions.request_headers): set on its request and kept
    /// through its redirects. Owned (`copyRequestHeaders`), freed with the
    /// record on every way the navigation ends.
    request_headers: ?[]RequestHeader = null,
    /// The user navigated from the browser's UI (userInvolvement "browser
    /// UI"), which no self-referential URL bound applies to.
    browser_initiated: bool = false,
    /// The page transition a host named for the navigation
    /// (NavigateOptions.page_transition).
    page_transition: ?html_core.navigation.joint_history.NavigationEntryRecord.Transition = null,
    /// When `navigate` was entered (the unsafe shared current time, ms): the
    /// time origin of the document the navigation makes.
    navigation_start: f64 = 0,
    /// A POST resource's request body and content-type, fetched with POST.
    /// Owned; the fetch borrows the body until it ends.
    post_body: ?[]u8 = null,
    post_content_type: ?[]u8 = null,
    /// A form's multipart body with file-backed Files
    /// (dom.navigables.PostResource.lazy), a counted reference of our own:
    /// read a chunk per task as the fetch starts (`readPostBody`), its bytes
    /// then `post_body`.
    post_lazy: ?*@import("file").BlobData = null,
    /// That read, while it runs. OWNED: `destroy` cancels it.
    post_read: ?*PostBodyRead = null,
    /// A javascript: URL's String result and the URL its document takes,
    /// between evaluating it and committing it. Owned.
    javascript_result: ?[]u8 = null,
    javascript_url: ?[]u8 = null,
    /// "Evaluate a javascript: URL" step 12's policy container: the target
    /// navigable's active document's, cloned before that document unloads,
    /// for the String's document. Owned until the commit hands it over.
    javascript_policy_container: ?fetch_mod.internal.PolicyContainer = null,
    /// Navigate step 5's initiatorBaseURLSnapshot - the source document's
    /// document base URL - which an about:blank or about:srcdoc document the
    /// navigation makes takes as its about base URL. Owned.
    initiator_base_url: ?[]u8 = null,
    /// "Create navigation params by fetching" step 3's referrer policy: the
    /// navigation's referrerPolicy.
    referrer_policy: fetch_mod.internal.ReferrerPolicy = .empty,
    /// Navigate step 4's source snapshot params' source policy container: a
    /// clone of the source document's, taken as the navigation starts - the
    /// request's policy container, and the initiator's a local URL's
    /// document inherits. Owned; null with no source document.
    initiator_policy_container: ?fetch_mod.internal.PolicyContainer = null,
    /// Navigate step 4's source snapshot params' has transient activation:
    /// whether the source document's window had transient activation as the
    /// navigation started - "create navigation params by fetching" step 9
    /// sets the request's user-activation from it (Fetch Metadata's
    /// Sec-Fetch-User). False with no source document.
    has_transient_activation: bool = false,
    /// A traversal's (or reload's) navigation with no source document: the
    /// navigable's active document's policy container, cloned as the
    /// traversal starts - "apply the history step" step 12.4: with no source
    /// snapshot params, the navigable "navigated itself". Only the new
    /// document's inheritance reads it (a local URL's, step 3 of
    /// "determining navigation params policy container"); the traversal's
    /// request keeps none. Owned.
    traversal_policy_container: ?fetch_mod.internal.PolicyContainer = null,
    /// What the commit puts in the document state's history policy container
    /// for a document whose URL requires storing it (about:, data:): a clone
    /// of the navigation params' policy container. Owned until recorded.
    history_policy_container: ?fetch_mod.internal.PolicyContainer = null,
    /// CSPEE §2.4: target snapshot's required CSP, owned before enqueue.
    required_csp: ?[]u8 = null,
    /// Mixed Content 4.3 for the source snapshot's fetch client. Captured
    /// by value; a later document must not change this navigation's policy.
    prohibits_mixed_security_contexts: bool = false,
    /// Whether the request is cross-site for cookies whatever its URL
    /// (InternalRequest.client_has_cross_site_ancestor), by value: for a
    /// child navigable, HTML's "has cross-site ancestor" of an environment of
    /// the initiator's origin nested in the navigable's container
    /// (`crossSiteForCookies`) - the source document's origin, or for a
    /// reload or traversal no document started the active document's ("apply
    /// the history step" step 12.4). False for a top-level traversable, whose
    /// navigation keeps its own rules.
    client_has_cross_site_ancestor: bool = false,
    /// Where the navigation request's CSP violations go: the source
    /// document's global, the request's client's (CSP 2.4.2) - guarded, as
    /// the source document can go while the fetch is in flight. Null with
    /// no source document.
    csp_reporter: ?dom_module.csp_violations.GuardedReporter = null,
    /// "cspNavigationType", which "navigate to a javascript: URL" step 5 asks
    /// CSP 4.2.4 with.
    csp_navigation_type: @import("csp").navigation_check.NavigationType = .other,
    /// Where a container-initiated navigation's request reports its timing:
    /// the container document's global, which gets the frame's 'resource'
    /// entry (HTML "create navigation params by fetching" step 3) - guarded,
    /// as that document can go while the fetch is in flight.
    timing_reporter: ?dom_module.performance_timeline.GuardedTimingReporter = null,
    /// A javascript: URL navigation's initiatorOrigin (navigate step 4's
    /// initiator origin snapshot): the source document's origin record
    /// itself, one reference - "navigate to a javascript: URL" step 4
    /// compares it, as it is when the task runs, with the target's active
    /// document's, and step 8 makes it the String's document's origin. It
    /// outlives the source document. Null with no source document.
    initiator_origin: ?*OriginRecord = null,
    /// Navigate step 4's initiatorOriginSnapshot for a navigation that is
    /// fetched: the source document's origin, serialized - the request's
    /// origin ("create navigation params by fetching" step 3, startFetch).
    /// Kept apart from `initiator_origin`, which its own readers (a
    /// javascript: URL's checks, about:blank's document origin) take only for
    /// the navigations they handle. Null with no source document. OWNED.
    request_origin: ?[]u8 = null,
    /// The source document is a file: document, which may load local
    /// resources: scheme fetch "file" reads a file: URL only for such a
    /// request or one with no initiator (fetch/algorithms/file_fetch.zig;
    /// Blink's SecurityOrigin::CanDisplay asks the requesting origin's
    /// CanLoadLocalResources). False with no source document.
    local_file_access: bool = false,
    /// The fetch in flight, until it answers.
    fetch: ?*fetch_mod.algorithms.AsyncFetch = null,
    /// What the fetch answered, until the commit takes it.
    response: ?navigation_fetch.NavigationFetchResult = null,
    /// The navigation observer heard it start (`started`), and its new
    /// document commit (`committed`): a record ended between the two told it
    /// `aborted` (html_core.navigation.observer).
    started_reported: bool = false,
    committed_reported: bool = false,
    /// Why it ended, when a step that ends it says (else `destroy` reads it
    /// from the navigable's state).
    abort_reason: ?observer.AbortReason = null,
    /// The navigation observer holds it before its fetch (N3), until
    /// observer.release resumes it (`resumeHeldNavigations`).
    held: bool = false,
    /// "Create navigation params by fetching"'s reserved client
    /// (dom.service_worker_clients' handle), until the new document's realm
    /// takes it; one no document took is discarded.
    reserved_client: ?*anyopaque = null,
    /// That reserved client's creation URL (owned): the hop it was reserved
    /// for, whose origin a redirect's next hop is compared with (step 21.1).
    reserved_url: ?[]u8 = null,
    /// Navigate step 8's target snapshot params' sandboxing flags: "determine
    /// the creation sandboxing flags" for the navigable's active browsing
    /// context given its container, as the navigation starts - the iframe's
    /// sandbox attribute as it is then, united with its container document's
    /// active sandboxing flag set; a popup's popup sandboxing flag set.
    target_sandboxing_flags: SandboxingFlagSet = .empty,
    /// Navigate step 8's target snapshot params' `iframe` element referrer
    /// policy: "determining the iframe element referrer policy" given the
    /// navigable's container, as the navigation starts - an iframe's
    /// referrerpolicy attribute then, empty for any other container. A later
    /// change to the attribute, or a redirect, does not reach it.
    target_iframe_referrer_policy: fetch_mod.internal.ReferrerPolicy = .empty,
    /// navigationParams's final sandboxing flag set, decided as the response
    /// commits: the target snapshot's flags united with the policy
    /// container's CSP-derived sandboxing flags. The new document's active
    /// sandboxing flag set, and with the sandboxed origin browsing context
    /// flag, its origin is a new opaque one.
    final_sandboxing_flags: SandboxingFlagSet = .empty,

    fn destroy(self: *Navigation) void {
        // A navigation the observer saw start, ending with no document
        // committed: aborted - and, with no other navigation of the navigable
        // in flight, done loading.
        if (self.started_reported and !self.committed_reported) self.reportAborted();
        // The traversal waiting for this population hears that it ended,
        // after the record is gone (lane nav2 C1).
        const wait = self.traversal_wait;
        defer if (wait) |w| html_core.navigation.traversal_queue.TraversalQueue.populationEnded(w.navigables, w.traversable_id, w.token, w.navigable);
        // A traversal's population that ends without unloading its navigable's
        // document - it failed, was aborted, or made no document - ends the
        // navigable's "traversal" ("apply the history step" 14.10.1 for an
        // update-only change: new navigations may start). Its commit ended it
        // already ("deactivate a document for a cross-document navigation"
        // step 5.2). The integration outlives its records (its deinit
        // abandons them first).
        const integration = self.integration;
        if (integration.ongoing_navigation == .traversal and integration.traversal_navigation == self.id) {
            integration.ongoing_navigation = .none;
            integration.traversal_navigation = 0;
        }
        // Terminating a fetch runs neither `done` nor `gone`: its client's
        // ticket goes here (terminateFetch).
        if (self.fetch) |f| terminateFetch(f);
        // A report no decision took (the navigation ended first) goes.
        if (self.timing_reporter) |*reporter| reporter.deinit();
        dom_module.service_worker_clients.release(self.reserved_client);
        if (self.reserved_url) |u| self.allocator.free(u);
        if (self.response) |*r| r.deinit();
        if (self.srcdoc) |s| self.allocator.free(s);
        if (self.markup) |m| self.allocator.free(m);
        if (self.javascript_result) |r| self.allocator.free(r);
        if (self.javascript_url) |u| self.allocator.free(u);
        if (self.initiator_base_url) |u| self.allocator.free(u);
        if (self.post_read) |read| read.cancel();
        if (self.post_lazy) |data| data.deinit();
        if (self.post_body) |b| self.allocator.free(b);
        if (self.post_content_type) |t| self.allocator.free(t);
        if (self.target_origin) |o| self.allocator.free(o);
        if (self.initiator_origin) |record| record.release();
        if (self.request_origin) |o| self.allocator.free(o);
        if (self.referrer) |r| self.allocator.free(r);
        if (self.request_headers) |headers| freeRequestHeaders(self.allocator, headers);
        if (self.initiator_policy_container) |*container| container.deinit();
        if (self.javascript_policy_container) |*container| container.deinit();
        if (self.traversal_policy_container) |*container| container.deinit();
        if (self.history_policy_container) |*container| container.deinit();
        if (self.params_container) |*container| container.deinit();
        if (self.coop_result) |*result| result.deinit(self.allocator);
        if (self.listed_previous) |*previous| previous.deinit(self.listed_previous_allocator.?);
        if (self.required_csp) |required| self.allocator.free(required);
        self.allocator.free(self.url);
        self.allocator.destroy(self);
    }

    /// html_core.navigation.observer: this navigation ended uncommitted.
    fn reportAborted(self: *Navigation) void {
        const integration = self.integration;
        const bc = integration.browsing_context orelse return;
        const reason: observer.AbortReason = self.abort_reason orelse
            if (integration.state == .discarded) .navigable_gone else switch (integration.ongoing_navigation) {
                .id => |other| if (other != self.id) .superseded else .stopped,
                .traversal => .superseded,
                .none => .stopped,
            };
        observer.notify(self.navigables, .{ .navigable_id = bc.id, .navigation_id = self.id, .event = .{ .aborted = .{ .reason = reason } } });
        // Nothing else of the navigable loading: it stopped loading.
        if (reason != .superseded and reason != .navigable_gone and integration.ongoing_navigation == .none) {
            observer.notify(self.navigables, .{ .navigable_id = bc.id, .event = .stopped_loading });
        }
    }
};

/// HTML's "opener policy enforcement result" as a navigation keeps it
/// between the responses of its fetch (`Navigation.coop_result`): the two
/// switch flags, and what the document or response it describes gives the
/// violation reports a later response's enforcement queues - its URL (the
/// reports' coopURL), its origin (serialized, "null" when opaque), its
/// opener policy with its endpoint names, the endpoint list those names
/// resolve in, and "current context is navigation source". OWNED by the
/// record's allocator.
const CoopResult = struct {
    needs_switch: bool = false,
    would_need_switch_due_to_report_only: bool = false,
    url: []u8,
    origin: []u8,
    policy: fetch_mod.internal.OpenerPolicy = .{},
    endpoints: ?*fetch_mod.internal.policy_container.Endpoints = null,
    current_context_is_navigation_source: bool = false,

    fn deinit(self: *CoopResult, allocator: std.mem.Allocator) void {
        allocator.free(self.url);
        allocator.free(self.origin);
        self.policy.deinit(allocator);
        if (self.endpoints) |endpoints| endpoints.deinit();
    }

    /// "Obtain a browsing context to use for a navigation response" steps 4
    /// and 12: the new group's cross-origin isolation mode when the result
    /// needs a browsing context group switch ("concrete" for
    /// "same-origin-plus-COEP", Crane's choice; BrowsingContext), null when
    /// it needs none. The result's opener policy is the last enforced
    /// response's.
    fn groupSwitch(self: *const CoopResult) ?html_core.window.browsing_context.CrossOriginIsolationMode {
        if (!self.needs_switch) return null;
        return if (self.policy.value == .same_origin_plus_coep) .concrete else .none;
    }
};

/// Every navigable this engine made - iframes', popups' and the host page's
/// - while it lives is on its Browser's list (`Navigables.integrations`):
/// joined when its context is attached, left as its integration is
/// destroyed or deinit'd. It was one list per thread.
const Navigables = html_core.window.Navigables;

/// The live navigables of the Browser `object` (any of its platform objects)
/// belongs to.
fn navigablesOfObject(object: *const runtime.Instance) ?*Navigables {
    return dom_module.browser_state.existingNavigablesIn(runtime.BrowserScope.ofInstance(object));
}

/// "Create and initialize a Document object": the about base URL
/// `document`'s navigable was given for it - an about:blank or about:srcdoc
/// document's - set before any of its script runs.
fn giveAboutBaseUrl(document: *runtime.Instance, browsing_context: *html_core.BrowsingContext) void {
    const integration = integrationOfBrowsingContext(browsing_context) orelse return;
    const url = integration.next_about_base_url orelse return;
    dom_module.document_lifecycle.setAboutBaseUrl(document, url);
}

/// "Create and initialize a Document object" step 9's active sandboxing
/// flag set: the one `browsing_context`'s navigable was given for the
/// document about to be made (IFrameIntegration.next_sandboxing_flags) - or
/// the empty set.
fn takeNextSandboxingFlags(browsing_context: *html_core.BrowsingContext) SandboxingFlagSet {
    const integration = integrationOfBrowsingContext(browsing_context) orelse return .empty;
    return integration.takeNextSandboxingFlags();
}

/// HTML "determine the iframe element referrer policy" given `integration`'s
/// container: an iframe element's referrerpolicy attribute state, else the
/// empty string (whatwg/html#11560).
fn iframeElementReferrerPolicy(integration: *IFrameIntegration) fetch_mod.internal.ReferrerPolicy {
    const raw = integration.iframe_element orelse return .empty;
    const element: *runtime.Instance = @ptrCast(@alignCast(raw));
    var local_name = interfaces.Element.get_localName(element) catch return .empty;
    defer local_name.deinit(element.ctx.allocator);
    if (!std.mem.eql(u8, local_name.asSlice(), "iframe")) return .empty;
    const attr = interfaces.Element.call_getAttribute(element, runtime.DOMString.initInterned("referrerpolicy")) catch null;
    return fetch_mod.internal.policy_container.referrerPolicyFromAttribute(if (attr) |a| a.asSlice() else null);
}

/// The `iframe` element referrer policy of the document `browsing_context`'s
/// navigable is making: navigationParams's, when a navigation set one, else
/// - the initial about:blank document - its embedder's attribute now
/// ("create a new browsing context and document" step 16).
fn takeIframeReferrerPolicy(browsing_context: *html_core.BrowsingContext) fetch_mod.internal.ReferrerPolicy {
    const integration = integrationOfBrowsingContext(browsing_context) orelse return .empty;
    return integration.takeNextIframeReferrerPolicy() orelse iframeElementReferrerPolicy(integration);
}

/// "Create and initialize a Document object": the origin record
/// `browsing_context`'s navigable was given for the document about to be
/// made (IFrameIntegration.next_origin), with its reference - or null, for
/// a document of its own origin.
fn takeNextOrigin(browsing_context: *html_core.BrowsingContext) ?*OriginRecord {
    const integration = integrationOfBrowsingContext(browsing_context) orelse return null;
    return integration.takeNextOrigin();
}

/// HTML create-and-initialize step 9 and Permissions Policy §§9.4–9.7.
/// BORROWS the origin, consumes only the pending response header pair;
/// the caller transfers the resulting policies on Document construction.
fn permissionsForNextDocument(allocator: std.mem.Allocator, browsing_context: *html_core.BrowsingContext, origin: *OriginRecord) !html_core.permissions_policy.Policies {
    const integration = integrationOfBrowsingContext(browsing_context) orelse
        return dom_module.policy_containers.permissionsForNavigable(allocator, null, origin, .{});
    var headers = integration.takeNextPermissionsPolicy();
    defer if (headers) |*owned| owned.deinit();
    const container: ?*runtime.Instance = if (integration.iframe_element) |raw| @ptrCast(@alignCast(raw)) else null;
    return dom_module.policy_containers.permissionsForNavigable(allocator, container, origin, if (headers) |owned| owned.values else .{});
}

/// The source timestamp for the document this navigation is creating.
fn takeNextLastModified(browsing_context: *html_core.BrowsingContext) ?@import("platform").WallTime {
    const integration = integrationOfBrowsingContext(browsing_context) orelse return null;
    const value = integration.next_last_modified;
    integration.next_last_modified = null;
    return value;
}

/// The live navigable whose browsing context is `browsing_context`.
fn integrationOfBrowsingContext(browsing_context: *html_core.BrowsingContext) ?*IFrameIntegration {
    const list = browsing_context.navigables orelse return null;
    for (list.integrations.items) |integration| {
        if (integration.browsing_context == browsing_context) return integration;
    }
    return null;
}

/// `integration` joins its browsing context's Browser's live navigables.
fn joinLiveNavigables(integration: *IFrameIntegration) void {
    const bc = integration.browsing_context orelse return;
    const list = bc.navigables orelse return;
    list.joinIntegration(integration) catch {};
}

/// IFrameIntegration's `deinit_callback`.
fn leaveLiveNavigables(integration: *IFrameIntegration) void {
    // Its traversable goes: so do the pages its back/forward cache keeps.
    // (Normally gone already: its page's end evicted them while its realm
    // and loop lived - Browser.navigate, Browser.deinit.)
    evictCachedPagesOf(integration);
    Navigables.leaveIntegration(integration);
}

/// The navigable whose active document is `document`, if this engine made
/// it: HTML "node navigable" of a document.
fn navigableOfDocument(document: *runtime.Instance) ?*IFrameIntegration {
    const list = navigablesOfObject(document) orelse return null;
    for (list.integrations.items) |integration| {
        if (activeDocumentOf(integration) == document) return integration;
    }
    return null;
}

/// Source of navigation IDs: never reused, never zero. An id is looked up
/// only in its navigable's Browser's navigations.
// process-wide: an id counter whose only property is uniqueness in the process (an id is looked up only in its Browser's navigations); every Browser's window thread draws from it with an atomic fetch-add, and it carries no state of any instance.
var next_navigation_id: std.atomic.Value(u64) = .init(1);

/// Every navigation in flight is its Browser's, by ID (`Navigables.navigations`;
/// a navigable's integration names the list, `IFrameIntegration.navigables`,
/// and a record the one it is on). Whoever keeps only an ID keeps it in a
/// `Ticket`, with the list: a navigation ended while its task waited is
/// simply not found. It was one map per thread (lane gstate4).
fn navigationById(list: ?*const Navigables, id: u64) ?*Navigation {
    const navigations = list orelse return null;
    return @ptrCast(@alignCast(navigations.navigation(id) orelse return null));
}

/// Navigate step 16's stated deviation: whether a navigation with `options`
/// replaces the navigable's ongoing navigation while that one delays its
/// container's load, or would from its commit (itself a replacing one) - in
/// flight, not yet committing (a committing one is mature: it commits, and
/// keeps its delay). Never a traversal's population or an element's first
/// navigation. WebKit: once a frame's first load is gone, every later
/// navigation marks it incomplete only at its commit (FrameLoader::didOpenURL).
fn replacesDelayingNavigation(integration: *IFrameIntegration, options: NavigateOptions) bool {
    if (options.traversal_entry != 0 or options.initial_insertion) return false;
    const replaced = switch (integration.ongoing_navigation) {
        .id => |id| id,
        else => return false,
    };
    const record = navigationById(integration.navigables, replaced) orelse return false;
    if (record.committing) return false;
    return integration.delaying_load or record.delays_from_commit;
}

/// End navigation `id`: aborted, superseded, or its navigable gone.
fn endNavigation(list: ?*Navigables, id: u64) void {
    const navigations = list orelse return;
    const record: *Navigation = @ptrCast(@alignCast(navigations.takeNavigation(id) orelse return));
    record.destroy();
}

/// End navigation `id` for `reason`, which its observer hears if it ends
/// uncommitted - unless a step before named one (a canceled beforeunload).
/// The step that replaces a navigation knows why; the record's end can no
/// longer tell (GitHub #531: "set the ongoing navigation" ends the replaced
/// record before its step 3 sets the new value, so a record ending there
/// found itself still ongoing and was reported stopped, superseded or not).
fn endNavigationFor(list: ?*Navigables, id: u64, reason: observer.AbortReason) void {
    const navigations = list orelse return;
    const record: *Navigation = @ptrCast(@alignCast(navigations.takeNavigation(id) orelse return));
    if (record.abort_reason == null) record.abort_reason = reason;
    record.destroy();
}

/// A navigation's handle for a holder that keeps only its ID - an event-loop
/// task, the navigation fetch's client, a streamed body's holder: the
/// Browser's navigations and the ID, looked up there each time, so a
/// navigation that ended is simply not found (Chromium's WeakPtr shape: a
/// task holds a handle, not the object). One ticket per holder, freed
/// exactly once, by that holder's end: a task's run (`redeem`) or drop
/// (`dropTask`); the fetch client's `gone` or `finished`, or the record's
/// terminating the fetch, or a streamed body adopting it (`terminateFetch`,
/// `releaseFetchClient`); a streamed body's release (`StreamedHold`).
const Ticket = struct {
    allocator: std.mem.Allocator,
    navigables: *Navigables,
    id: u64,

    fn create(navigables: *Navigables, id: u64) ?*Ticket {
        const self = navigables.allocator.create(Ticket) catch return null;
        self.* = .{ .allocator = navigables.allocator, .navigables = navigables, .id = id };
        return self;
    }

    fn destroy(self: *Ticket) void {
        self.allocator.destroy(self);
    }

    fn of(context: *anyopaque) *Ticket {
        return @ptrCast(@alignCast(context));
    }

    /// What a ticket names.
    const Named = struct { navigables: *Navigables, id: u64 };

    /// A task's ticket, freed as the task runs: what it named.
    fn redeem(context: ?*anyopaque) ?Named {
        const self = of(context orelse return null);
        const named: Named = .{ .navigables = self.navigables, .id = self.id };
        self.destroy();
        return named;
    }

    /// A task's `drop`: its loop ended with the task still queued, or the
    /// Window a global task was queued given is gone (lane queuetask1). It
    /// frees only the ticket: the record it named ends with its other
    /// holders - the navigation that replaces it as ongoing, or its
    /// integration's abandon - never outliving its integration.
    fn dropTask(context: ?*anyopaque) void {
        _ = redeem(context);
    }

    /// The `drop` of a javascript: URL's task (navigate step 21.2: that task
    /// runs "navigate to a javascript: URL", the navigation's last step):
    /// a task that will never run ends the navigation it names. HTML
    /// "destroy a document" step 5 removes the document's tasks without
    /// running them (the Browser loop's discardDocumentTasks, as the page's
    /// Window ends - before its navigable does), so the navigation is over:
    /// the host page kept its record past a later navigation
    /// (setOngoingNavigation's `queued_javascript`), and nothing else ended
    /// it (GH #325; see `endNavigationsOf`). Blink's pending javascript:
    /// URLs go the same way with their Document
    /// (Document::CancelPendingJavaScriptUrls). Frees memory only, as a drop
    /// must: a javascript: URL's record never reported its start to the
    /// observer, and has no fetch and no traversal waiting on it. A record
    /// still recorded here has its integration - a navigable that went ended
    /// it first (`endNavigationsOf`) - and the Browser's navigations outlive
    /// its loop (Browser.deinit ends the loop before its scope).
    fn dropJavascriptTask(context: ?*anyopaque) void {
        const named = redeem(context) orelse return;
        endNavigation(named.navigables, named.id);
    }
};

/// Terminate the navigation fetch `f`: it calls its client nothing more, so
/// the client's ticket goes now.
fn terminateFetch(f: *fetch_mod.algorithms.AsyncFetch) void {
    const ticket = clientTicketOf(f);
    f.terminate();
    if (ticket) |t| t.destroy();
}

/// `f` is about to take another client (a streamed body adopts it): the
/// navigation's client's ticket goes.
fn releaseFetchClient(f: *fetch_mod.algorithms.AsyncFetch) void {
    if (clientTicketOf(f)) |t| t.destroy();
}

/// The ticket of `f`'s client while that client is a navigation's.
fn clientTicketOf(f: *const fetch_mod.algorithms.AsyncFetch) ?*Ticket {
    if (f.client.done != &fetchDone) return null;
    return Ticket.of(f.client.context);
}

/// HTML "set the ongoing navigation" (§7.4.2.5). The navigation it replaces
/// ends here - the spec lets it notice at its next step; ending it now also
/// cancels its fetch.
fn setOngoingNavigation(integration: *IFrameIntegration, value: navigate_steps.OngoingNavigation) void {
    // The navigation in flight ends because `value` replaces it: a
    // navigation or a traversal supersedes it, null stops it ("stop
    // loading"; a canceled beforeunload names its own reason first).
    replaceOngoingNavigation(integration, value, if (value == .none) .stopped else .superseded);
}

/// HTML "set the ongoing navigation" for `navigable` to `value`, the
/// navigation in flight ending for `reason` (html_core.navigation.observer's
/// AbortReason: why the replacing step runs).
fn replaceOngoingNavigation(integration: *IFrameIntegration, value: navigate_steps.OngoingNavigation, reason: observer.AbortReason) void {
    // Step 1: "If navigable's ongoing navigation is equal to newValue, then return."
    if (integration.ongoing_navigation.eql(value)) return;
    // Step 2: "Inform the navigation API about aborting navigation given
    // navigable."
    if (integration.browsing_context) |bc| {
        if (bc.getActiveWindow()) |window| dom_module.navigation_api.informAboutAbortingNavigation(@ptrCast(@alignCast(window)));
    }
    switch (integration.ongoing_navigation) {
        .id => |old| {
            // The host page's queued javascript: URL is not cancelled by the
            // navigation that replaces it as ongoing (runJavascriptNavigation
            // says why): its record stays for its task.
            const queued_javascript = integration.host_realms != null and
                (if (navigationById(integration.navigables, old)) |record| navigate_steps.isJavascript(record.url) else false);
            // A navigation whose finalize is queued (lane nav2 F1) is mature:
            // it commits all the same, as the spec's queued "finalize a
            // cross-document navigation" never asks whether its navigation is
            // still the ongoing one, and as browsers do - Chromium's
            // FrameTreeNode::TakeNavigationRequest resets only the
            // FrameTreeNode's own request, one not yet ready to commit; a
            // request ready to commit belongs to its RenderFrameHost
            // (TransferNavigationRequestOwnership) and commits, and Gecko
            // swaps the document in at the response, leaving no such gap.
            // The navigation that replaced it goes on and commits after it,
            // as Chrome's does (commitAfterFinalize's step 5.2 deviation).
            const committing = if (navigationById(integration.navigables, old)) |record| record.committing else false;
            // (The kept javascript: URL ends with its task - run, or dropped
            // unrun (Ticket.dropJavascriptTask) - or with its navigable
            // (endNavigationsOf).)
            if (!queued_javascript and !committing) endNavigationFor(integration.navigables, old, reason);
        },
        // A traversal's population (its navigable going, or "stop" - which
        // only a navigation ID's reaches).
        .traversal => if (integration.traversal_navigation != 0) endNavigationFor(integration.navigables, integration.traversal_navigation, reason),
        .none => {},
    }
    integration.traversal_navigation = 0;
    // Step 3.
    integration.ongoing_navigation = value;
}

/// IFrameIntegration's abandon hook: the navigable is going, and so is
/// every navigation of it (`endNavigationsOf`) - each one its observer
/// hears of ends navigable_gone.
fn abandonNavigationsOf(integration: *IFrameIntegration) void {
    endAllNavigationsOf(integration, .navigable_gone);
}

/// Every navigation of `integration` ends for `reason`: the one in flight,
/// through "set the ongoing navigation" to null, then the kinds recorded
/// past it (`endNavigationsOf`). Its navigable going (`abandonNavigationsOf`),
/// or its active document, for a traversal restored from the back/forward
/// cache, which supersedes them (`restoreFromBfcache`).
fn endAllNavigationsOf(integration: *IFrameIntegration, reason: observer.AbortReason) void {
    replaceOngoingNavigation(integration, .none, reason);
    endNavigationsOf(integration, reason);
}

/// Every navigation of `integration` still recorded ends with its navigable:
/// a record never outlives its integration - each holds it, and its tasks
/// find their record by ID. Besides the navigation in flight, which "set the
/// ongoing navigation" to null ended, two kinds stay recorded past it:
/// - one whose finalize is queued (lane nav2 F1): its apply's job then finds
///   nothing, and ends its wait;
/// - a javascript: URL the host page kept for its task when a later
///   navigation replaced it (setOngoingNavigation's `queued_javascript`),
///   or kept as its ongoing navigation as this abandon set that to null.
///   Its task's drop ends it when the page's document goes
///   (Ticket.dropJavascriptTask); a task queued document-less, for a
///   navigable with no active window yet, is dropped only when its loop
///   ends, after the navigable - so ending it here is what keeps that drop
///   from reading a freed integration.
/// GH #325: before both, the WPT runner's close of its page after each file
/// left a file's unrun javascript: URL recorded - the record, its URL,
/// referrer, request origin and policy container copies, and the source
/// document's origin record it held - alive at its Browser's end. HTML
/// "destroy a document" step 5 removes the document's tasks, the
/// javascript: URL's with them; Blink's pending javascript: URLs are its
/// Document's and go with it (Document::Shutdown, and Document::Abort as a
/// new navigation starts -> CancelParsing -> CancelPendingJavaScriptUrls,
/// third_party/blink/renderer/core/dom/document.cc and core/loader/
/// frame_loader.cc CancelProvisionalLoaderForNewNavigation, chromium/src
/// 6bd70e7b2f); Gecko's nsJSChannel waits in its docshell's load group
/// (nsJSChannel::AsyncOpen -> loadGroup->AddRequest,
/// dom/jsurl/nsJSProtocolHandler.cpp), cancelled with the docshell's loads.
/// (Read, not copied: LGPL and MPL.)
fn endNavigationsOf(integration: *IFrameIntegration, reason: observer.AbortReason) void {
    const list = integration.navigables orelse return;
    var ids: [8]u64 = undefined;
    while (true) {
        var count: usize = 0;
        var it = list.navigationIterator();
        while (it.next()) |kv| {
            const record: *const Navigation = @ptrCast(@alignCast(kv.value_ptr.*));
            if (record.integration != integration) continue;
            ids[count] = kv.key_ptr.*;
            count += 1;
            if (count == ids.len) break;
        }
        if (count == 0) return;
        for (ids[0..count]) |id| endNavigationFor(list, id, reason);
    }
}

/// IFrameIntegration's end_ongoing_navigation_callback: the navigation in
/// flight - an ID's, or a traversal's population - ends, and the navigation
/// API is not informed ("apply the history step" 8.3 replaces it directly;
/// a traversal's population replacing another's, as a coalesced delta
/// traversal does, the same). A navigation ID's is superseded: a traversal
/// replaces it (step 8.3.4), or a traversal's or reload's population
/// (navigate step 19).
fn endOngoingNavigationOf(integration: *IFrameIntegration) void {
    switch (integration.ongoing_navigation) {
        // A queued commit is mature (see setOngoingNavigation).
        .id => |old| if (if (navigationById(integration.navigables, old)) |record| !record.committing else true) endNavigationFor(integration.navigables, old, .superseded),
        .traversal => if (integration.traversal_navigation != 0) endNavigation(integration.navigables, integration.traversal_navigation),
        .none => {},
    }
    integration.traversal_navigation = 0;
}

/// The navigable's active document, as its browsing context records it -
/// not `window.document`, which is script's getter and refuses a
/// cross-origin reader.
/// Whether `record`'s navigation reserves a client for Handle Fetch. Not
/// when the frame's sandboxing flags have the sandboxed origin browsing
/// context flag (an iframe sandbox without allow-same-origin): the new
/// document's origin is opaque, so the storage key obtained for its reserved
/// environment matches no registration - Service Workers 2.5.1: sandboxed
/// iframes without allow-same-origin "result in having the active service
/// worker value of null as their origin is an opaque origin". The service
/// worker handled such a frame's navigation and controlled it
/// (service-workers/service-worker/sandboxed-iframe-fetch-event.https.html,
/// 4 subtests; Chrome 157, Firefox 160 and Safari 27.2 pass).
fn reservesClient(record: *const Navigation) bool {
    return !record.target_sandboxing_flags.origin;
}

fn activeDocumentOf(integration: *IFrameIntegration) ?*runtime.Instance {
    const browsing_context = integration.browsing_context orelse return null;
    const document = browsing_context.getActiveDocument() orelse return null;
    return @ptrCast(@alignCast(document));
}

/// `document`'s URL, serialized and owned by `allocator`; "about:blank"
/// when there is no document to ask.
fn documentUrlOf(document: ?*runtime.Instance, allocator: std.mem.Allocator) ![]u8 {
    const doc = document orelse return allocator.dupe(u8, "about:blank");
    const url = interfaces.Document.get_URL(doc) catch return allocator.dupe(u8, "about:blank");
    defer doc.ctx.allocator.free(url);
    if (url.len == 0) return allocator.dupe(u8, "about:blank");
    return allocator.dupe(u8, url);
}

/// The origin of a serialized http(s) URL - "scheme://host[:port]" - or null
/// for any other scheme, whose origin is opaque or inherited.
fn tupleOriginOf(url: []const u8) ?[]const u8 {
    const scheme = navigate_steps.schemeOf(url);
    if (!std.mem.eql(u8, scheme, "http") and !std.mem.eql(u8, scheme, "https")) return null;
    const after = scheme.len + 3; // "://"
    if (url.len < after) return null;
    const end = std.mem.indexOfAnyPos(u8, url, after, "/?#") orelse url.len;
    return url[0..end];
}

/// Whether `source` - navigate's initiator - is same origin with `active`,
/// for step 13.1. Deviation, stated: compared by URL, so a document whose
/// origin is inherited (about:blank, srcdoc) or changed by document.domain
/// counts as same origin.
fn initiatorSameOrigin(source: ?*const SourceSnapshot, active_url: []const u8) bool {
    const snapshot = source orelse return true;
    const a = tupleOriginOf(snapshot.url orelse return true) orelse return true;
    const b = tupleOriginOf(active_url) orelse return true;
    return std.mem.eql(u8, a, b);
}

/// Navigate step 22's condition: whether `active`'s origin is "same
/// origin-domain" (HTML 7.1.1.2) with `source`'s - navigate's
/// sourceDocument's, as its snapshot holds it; true with no source (the
/// user agent's own navigation).
///
/// "1. If A and B are the same opaque origin, then return true. 2. If A and
/// B are both tuple origins, then: 1. If A and B's schemes are identical,
/// and their domains are identical and non-null, then return true. 2.
/// Otherwise, if A and B are same origin and their domains are identical and
/// null, then return true. 3. Return false."
///
/// The documents' origin records decide identity - two documents sharing one
/// origin (an about:blank child and its creator, a sandboxed frame's
/// documents) are the same origin, opaque or not - and their domains.
fn initiatorSameOriginDomain(source: ?*const SourceSnapshot, active: *runtime.Instance, allocator: std.mem.Allocator) bool {
    const snapshot = source orelse return true;
    const a = snapshot.origin orelse return false;
    const b = documentOriginOf(active, allocator) orelse return false;
    defer allocator.free(b);
    return dom_module.origin_record.sameOriginDomain(
        .{ .serialized = a, .record = snapshot.origin_record },
        .{ .serialized = b, .record = dom_module.document_origin.record(active) },
    );
}

/// `document`'s origin, serialized ("null" for an opaque one) and owned by
/// `allocator`, as its Window reports it - which an about:blank or srcdoc
/// document inherits; null when it has no Window to ask.
fn documentOriginOf(document: *runtime.Instance, allocator: std.mem.Allocator) ?[]u8 {
    const window = (interfaces.Document.get_defaultView(document) catch null) orelse return null;
    return originOfWindow(window, allocator) catch null;
}

/// Whether a navigation of `target` started by a document whose origin is
/// `initiator_origin` (serialized; null when it could not be read) is
/// cross-site for cookies whatever its URL (Fetch "determine the same-site
/// mode", InternalRequest.client_has_cross_site_ancestor): for a child
/// navigable, HTML's "has cross-site ancestor" of an environment of the
/// initiator's origin nested in the navigable's container document
/// (dom.blob_partition.nestedHasCrossSiteAncestor) - true when the container
/// has a cross-site ancestor, or the initiator is not same site with the
/// container. With the URL list checked against the initiator (cookies.zig),
/// that is Chromium's site for cookies of a subframe navigation: its walk
/// starts at the navigated frame's PARENT
/// (content/browser/renderer_host/render_frame_host_impl.cc
/// ComputeIsolationInfoInternal), and the request is same-site only when the
/// URL chain is same-site with it and with the initiator
/// (net/cookies/cookie_util.cc ComputeSameSiteContext). Golden rule 2 - the
/// browsers differ from the text, no newer spec ([ruling ss473-4]): Fetch
/// step 4 reads the initiator's own client, so the two differ only for a
/// frame another frame navigates, and Chrome 157 answers by the navigated
/// frame's parents (lane ss473's probe, tmp/probes/ss473: a sibling same-site
/// frame's navigation of a same-site frame under a cross-site frame sent no
/// Strict cookie; a same-site frame under a cross-site frame navigating a
/// same-site child of the top sent it). Firefox and Safari block third-party
/// cookies there, so only Chrome answers. A top-level traversable's
/// navigation keeps its own rules: false. A container with no window or no
/// key answers false, as a client that keeps none does.
fn crossSiteForCookies(allocator: std.mem.Allocator, target: *html_core.BrowsingContext, initiator_origin: ?[]const u8) error{OutOfMemory}!bool {
    const parent = target.parent orelse return false;
    const container: *runtime.Instance = @ptrCast(@alignCast(parent.getActiveWindow() orelse return false));
    const key = (try dom_module.global_settings.storageKeyForNonStoragePurposesOf(container)) orelse return false;
    return dom_module.blob_partition.nestedHasCrossSiteAncestor(allocator, key, initiator_origin orelse return true);
}

/// HTML "navigate"'s reads of its sourceDocument, taken at one moment: step
/// 2's "snapshotting source snapshot params" (its has transient activation,
/// its sandboxing flags as step 6.2 checks them, its fetch client, its
/// source policy container) and steps 6.3-6.4's initiator origin and base
/// URL snapshots, with what "create navigation params by fetching" takes
/// from the same document (the request's referrer and origin). Every
/// navigation with a sourceDocument reads it through one of these
/// (`takeSourceSnapshot`, at navigate's start). A form's planned navigation
/// takes one at submission too (`snapshotSourceHook`): its task may run once
/// the form document is no longer fully active, or no longer there, and
/// then navigates with what the document was - Chromium keeps the
/// initiator's navigation state alive past its frame for the same reason
/// (FormSubmission::Create's IssueKeepAliveHandle; content/browser/
/// renderer_host/navigation_state_keep_alive.h: "a navigation can outlive
/// its initiating frame"). Native values only: no engine handle, no pointer
/// into the document.
pub const SourceSnapshot = struct {
    allocator: std.mem.Allocator,
    /// Step 6.2: sourceDocument's node navigable is not allowed by
    /// sandboxing to navigate the target (html.user_activation.
    /// sandboxBlocksNavigation).
    sandbox_blocked: bool = false,
    /// Not a spec step: the framebusting rule for a top-level target
    /// (html.user_activation.topNavigationBlocked).
    top_navigation_blocked: bool = false,
    /// sourceDocument's URL, serialized: step 13.1's same-origin test
    /// (`initiatorSameOrigin`) and the request's local file access.
    url: ?[]u8 = null,
    /// Fetch "determine request's referrer" for a request whose client is
    /// sourceDocument's (`requestReferrerOf`): null for no referrer.
    referrer: ?[]u8 = null,
    /// Step 2's source policy container: a clone of sourceDocument's.
    policy_container: ?fetch_mod.internal.PolicyContainer = null,
    /// The opener policy a top-level local document the navigation makes
    /// inherits (`topLevelOpenerPolicyFor`), for a top-level target and a
    /// local URL only.
    opener_policy: ?fetch_mod.internal.OpenerPolicy = null,
    /// Step 2's fetch client: sourceDocument's relevant global, as the
    /// global a violation of the request reports to (CSP 2.4.2).
    csp_reporter: ?dom_module.csp_violations.GuardedReporter = null,
    /// Step 2's has transient activation.
    has_transient_activation: bool = false,
    /// Mixed Content 4.3's "prohibits mixed security contexts" of the fetch
    /// client; null when its settings have no answer.
    prohibits_mixed_security_contexts: ?bool = null,
    /// What the navigation's request carries for its cookies' same-site
    /// mode: `crossSiteForCookies` of the target and sourceDocument's origin.
    has_cross_site_ancestor: bool = false,
    /// Step 6.4's initiatorBaseURLSnapshot, taken for an about:blank or
    /// about:srcdoc navigation only.
    base_url: ?[]u8 = null,
    /// sourceDocument's origin as its Window reports it, serialized ("null"
    /// for an opaque one), and its origin record (step 6.3's
    /// initiatorOriginSnapshot, and the identity "same origin-domain"
    /// compares), a reference of our own. Null without a Window to ask.
    origin: ?[]u8 = null,
    origin_record: ?*OriginRecord = null,
    /// Every value was read. A snapshot that is not complete (out of memory,
    /// or `no_policy_container`) starts no navigation: navigate fails
    /// closed where it records the source policy container.
    complete: bool = false,
    /// sourceDocument's policy container could not be found: not knowing
    /// its policies is not having none.
    no_policy_container: bool = false,

    pub fn deinit(self: *SourceSnapshot) void {
        if (self.url) |url| self.allocator.free(url);
        if (self.referrer) |referrer| self.allocator.free(referrer);
        if (self.policy_container) |*container| container.deinit();
        if (self.base_url) |base| self.allocator.free(base);
        if (self.origin) |origin| self.allocator.free(origin);
        if (self.origin_record) |record| record.release();
        self.* = undefined;
    }
};

/// What `takeSourceSnapshot` reads beyond the document, the target and the
/// URL: navigate's options that change it.
const SnapshotOptions = struct {
    /// NavigateOptions.has_transient_activation: the caller's own snapshot.
    has_transient_activation: ?bool = null,
    /// The navigation's resource is srcdoc markup.
    srcdoc: bool = false,
    /// A traversal restores its document state's about base URL: none read.
    about_base_url: bool = false,
};

/// Take `source`'s snapshot for navigating `target` to `url` (serialized).
/// What could not be read is left out and the snapshot is not `complete`:
/// the navigation then does not start, at the step that records the source
/// policy container (the place it failed before the snapshot was taken at
/// navigate's start, after the steps that end a traversal's wait).
fn takeSourceSnapshot(source: *runtime.Instance, target: *html_core.BrowsingContext, url: []const u8, options: SnapshotOptions, allocator: std.mem.Allocator) SourceSnapshot {
    var snapshot: SourceSnapshot = .{ .allocator = allocator };
    fillSourceSnapshot(&snapshot, source, target, url, options) catch |err| switch (err) {
        error.NoPolicyContainer => snapshot.no_policy_container = true,
        error.OutOfMemory => {},
    };
    return snapshot;
}

fn fillSourceSnapshot(snapshot: *SourceSnapshot, source: *runtime.Instance, target: *html_core.BrowsingContext, url: []const u8, options: SnapshotOptions) error{ OutOfMemory, NoPolicyContainer }!void {
    const allocator = snapshot.allocator;
    snapshot.top_navigation_blocked = html_module.user_activation.topNavigationBlocked(source, target, url);
    snapshot.sandbox_blocked = html_module.user_activation.sandboxBlocksNavigation(source, target);
    snapshot.url = try documentUrlOf(source, allocator);
    snapshot.referrer = requestReferrerOf(source, allocator);
    // Step 2's source policy container.
    const container = dom_module.policy_containers.of(source) orelse return error.NoPolicyContainer;
    snapshot.policy_container = try container.clone(allocator);
    // Asked only for a top-level traversable's navigation to a local URL -
    // no other navigation reads it, and none pays for it.
    if (target.parent == null and isLocalScheme(navigate_steps.schemeOf(url))) snapshot.opener_policy = topLevelOpenerPolicyFor(source);
    snapshot.csp_reporter = dom_module.csp_violations.GuardedReporter.forRealm(source.ctx);
    if (options.has_transient_activation) |activated| {
        snapshot.has_transient_activation = activated;
    } else if (interfaces.Document.get_defaultView(source) catch null) |source_window| {
        snapshot.has_transient_activation = html_module.user_activation.hasTransientActivation(source_window);
    }
    if (windowOfRealm(source.ctx)) |global| {
        if (dom_module.global_settings.of(global)) |settings| {
            if (settings.prohibits_mixed_security_contexts) |prohibits| snapshot.prohibits_mixed_security_contexts = try prohibits(global);
        }
    }
    if (!options.about_base_url and (options.srcdoc or navigate_steps.matchesAboutBlank(url) or navigate_steps.matchesAboutSrcdoc(url))) {
        snapshot.base_url = documentBaseUrl(source, allocator);
    }
    snapshot.origin = documentOriginOf(source, allocator);
    snapshot.has_cross_site_ancestor = try crossSiteForCookies(allocator, target, snapshot.origin);
    // The record: its serialization resolved where step 6.3's
    // initiatorOriginSnapshot is given to a document - a javascript: URL's
    // and about:blank's ("determining the origin" step 2) - and as it is
    // elsewhere, where only its identity is compared.
    const record = if (navigate_steps.isJavascript(url) or (!options.srcdoc and navigate_steps.matchesAboutBlank(url)))
        dom_module.document_origin.shareable(source) catch null
    else
        dom_module.document_origin.record(source);
    if (record) |held| snapshot.origin_record = held.retain();
    snapshot.complete = true;
}

/// HTML "navigate" `integration`'s navigable to `url` (serialized, absolute).
/// Spec: https://html.spec.whatwg.org/multipage/browsing-the-web.html#navigate
///
/// Its sourceDocument is read once, at its start, as step 2's source
/// snapshot params (`SourceSnapshot`) - or, for a navigation planned while
/// its source was fully active, from the snapshot taken then
/// (`NavigateOptions.source_snapshot`). Not modelled, stated: WebDriver
/// BiDi.
pub fn navigate(integration: *IFrameIntegration, url: []const u8, options: NavigateOptions) void {
    // The navigation's start: the moment navigate is entered, which the new
    // document's time origin becomes (performance_timeline's
    // createNavigationTimingEntry states the browsers it follows) - read
    // before any step runs, as Chrome's NavigationRequest takes its
    // navigation_start when it is made.
    const navigation_start = fetch_mod.algorithms.http_fetch.getCurrentTimeMs();
    // A navigable that is going, or never came: nothing to navigate.
    if (integration.state == .discarded) return;
    const browsing_context = integration.browsing_context orelse return;
    if (browsing_context.is_closed) return;
    const allocator = integration.allocator;
    const active = activeDocumentOf(integration);

    // Step 2: "Let sourceSnapshotParams be the result of snapshotting source
    // snapshot params given sourceDocument" - and every other read of
    // sourceDocument (steps 6.2-6.4, the request's referrer and origin), all
    // at once, before any step can run script (step 20's "set the ongoing
    // navigation" informs the navigation API, whose listeners may). A
    // planned navigation brings the snapshot it took while its source was
    // fully active.
    var own_source: ?SourceSnapshot = null;
    if (options.source_snapshot == null) if (options.source_document) |source_document| {
        own_source = takeSourceSnapshot(source_document, browsing_context, url, .{
            .has_transient_activation = options.has_transient_activation,
            .srcdoc = options.srcdoc != null,
            .about_base_url = options.about_base_url != null,
        }, allocator);
    };
    defer if (own_source) |*snapshot| snapshot.deinit();
    const source: ?*const SourceSnapshot = if (options.source_snapshot) |given| given else if (own_source) |*snapshot| snapshot else null;

    // Not a spec step: a cross-origin frame without user activation may not
    // navigate its top-level traversable away, as in Firefox and Safari
    // (html.user_activation.topNavigationBlocked states the deviation and
    // its exceptions). Only a navigation a document started: never a
    // traversal or reload, an element's own navigation of its frame, or the
    // browser's.
    if (options.traversal_entry == 0 and !options.initial_insertion and options.user_involvement != .browser_ui and
        source != null and source.?.top_navigation_blocked) return;

    // Step 6.2: "If sourceDocument's node navigable is not allowed by
    // sandboxing to navigate navigable given sourceSnapshotParams", return
    // (a SecurityError where exceptions are enabled: navigateFromLocation).
    // A traversal's navigation was checked by "apply the history step".
    if (options.traversal_entry == 0 and options.user_involvement != .browser_ui and
        source != null and source.?.sandbox_blocked) return;

    // Step 7: "Let navigationId be the result of generating a random UUID" -
    // here a number - before the steps that may refuse the navigation
    // (step 12 reports it refused, by this id).
    const id = next_navigation_id.fetchAdd(1, .monotonic);

    // Step 9: "If navigable's active document's unload counter is greater
    // than 0, then ... return."
    if (active) |doc| {
        if (document_lifecycle.isUnloading(doc)) return;
    }

    // Steps 10-11: "Let container be navigable's container. If container is
    // an iframe element and will lazy load element steps given container
    // returns true, then stop intersection-observing a lazy loading element
    // container and set container's lazy load resumption steps to null."
    // Only a navigation: a traversal's or a reload's population comes here
    // too (`traversal_entry`), but HTML's "apply the history step" never
    // calls navigate - a location.reload() of the frame's initial
    // about:blank leaves its lazy load alone
    // (iframe-loading-lazy-reload-location-reload.html,
    // -navigation-reload.html).
    if (options.traversal_entry == 0) if (integration.iframe_element) |container_ptr| {
        const container: *runtime.Instance = @ptrCast(@alignCast(container_ptr));
        if (container.stateAs(State) != null and willLazyLoad(container)) cancelLazyLoad(container);
    };

    // Step 12: "If navigable's allowed to perform a navigation or history
    // update returns blocked, then ... return." Not for the navigations the
    // engine starts itself - an element's insertion, a traversal, the
    // browser's UI - which Blink's limiter does not count either.
    // The step invokes WebDriver BiDi navigation failed (status
    // "canceled") with navigationId before any navigation started (step
    // 18): the observer hears it aborted, blocked, with no `started`
    // ([ruling capi1-13], GitHub #532).
    if (!options.initial_insertion and options.traversal_entry == 0 and options.user_involvement != .browser_ui) {
        if (!browsing_context.allowedToNavigateOrUpdateHistory()) return reportBlockedBeforeStart(integration, id);
    }

    // The navigable's session history has its current entry before anything
    // changes ("initialize the navigable").
    _ = browsing_context.ensureHistoryEntries(&history_documents.infoOf) catch {};

    // Steps 12-13: history handling - a navigation with a POST resource to
    // the active document's own URL stays a push, as the browsers do
    // (navigate_steps.resolveHistoryHandlingWithResource).
    const active_url = documentUrlOf(active, allocator) catch return;
    defer allocator.free(active_url);
    const history_handling = navigate_steps.resolveHistoryHandlingWithResource(options.history_behavior, url, .{
        .url = active_url,
        .is_initial_about_blank = if (active) |doc| document_lifecycle.isInitialAboutBlank(doc) else false,
    }, initiatorSameOrigin(source, active_url), options.post_resource != null);

    // Step 14: a fragment navigation commits now, in the same document. (A
    // traversal's navigation repopulates a document, and is never one.)
    // A navigation with a response the embedder supplied (`markup`, navigate's
    // `response`) is never one: step 14 asks for a null documentResource and
    // a null response.
    if (options.traversal_entry == 0 and navigate_steps.isFragmentNavigation(url, active_url, options.srcdoc != null or options.post_resource != null or options.markup != null)) {
        navigateToFragment(integration, url, active_url, history_handling, options);
        return;
    }

    // Step 16: "If navigable's parent is non-null, then set navigable's is
    // delaying load events to true." A popup has no parent.
    //
    // Stated deviation (golden rule 2, mechanism by mechanism; integrator
    // ruling 2026-11-06): a navigation that REPLACES one still delaying the
    // container's load - its ongoing navigation, in flight and not yet
    // committing - does not delay it from here. The replaced navigation's
    // delay ends (below, after step 19) and the container's load may fire,
    // asynchronously; the new navigation delays it again only from its
    // commit (`Navigation.delays_from_commit`, commitAfterFinalize) until its
    // iframe load event steps. html/browsers/browsing-the-web/overlapping-
    // navigations-and-traversals/nav-cancelation-2.sub.html on wpt.fyi: Chrome
    // 157 blocks the grandparent's load on the grandchild's second navigation,
    // as step 16 does, and FAILS; Firefox 159 does not block but fires the
    // load synchronously at the cancel, and FAILS earlier; Safari 27.2 does
    // not block and fires it asynchronously, and PASSES. All three differ;
    // the majorities - not blocked (Firefox, Safari), asynchronous (Chrome,
    // Safari) - together are Safari's: WebKit marks a frame incomplete for
    // its first load at creation (SubframeLoader::loadSubframe calls
    // FrameLoader::started()) and for a later navigation only when it
    // commits (FrameLoader::didOpenURL -> started()); a provisional load
    // leaves its frame complete (LocalFrame::preventsParentFromBeingComplete),
    // so the parent completes once the cancelled load stops.
    const delays_from_commit = integration.iframe_element != null and replacesDelayingNavigation(integration, options);
    if (integration.iframe_element != null and !delays_from_commit) {
        if (document_lifecycle.load_delay_traced) traceFrameDelay(integration, "delays from navigate (step 16)", url);
        integration.delaying_load = true;
    }

    // Step 18: "If navigable's ongoing navigation is "traversal", then ...
    // return" - a navigable that is traversing ("apply the history step"
    // step 8.4, until its target document unloads the old one) ignores
    // navigations. Not the traversal's own population.
    if (options.traversal_entry == 0 and integration.ongoing_navigation == .traversal) return;

    // Not a spec step ([ruling blank1-1], GH #212): whether this is the
    // navigable's first navigation - none started in it before, and its
    // creator did not settle its initial about:blank
    // (IFrameIntegration.first_navigation_pending). A javascript: URL's is
    // not one: Chrome runs it without BeginNavigation, whose
    // had_started_any_navigation_ it leaves unset, and WebKit counts only
    // commits; a fragment navigation (step 14, above) is not either, in all
    // three. Read once: a later navigation of the navigable is never its
    // first.
    const first_navigation = integration.first_navigation_pending and !navigate_steps.isJavascript(url);
    if (!navigate_steps.isJavascript(url)) integration.first_navigation_pending = false;

    // Step 19: set the ongoing navigation - which ends any earlier one - to
    // step 7's navigation ID.
    if (options.traversal_entry != 0) {
        // A traversal's (or reload's) navigation: "apply the history step"
        // sets the navigable's ongoing navigation itself - not through "set
        // the ongoing navigation", so the navigation API is not informed
        // about aborting navigation. The traverse or reload navigate event
        // that led here, and its API method tracker, stay ongoing: a
        // cross-document traversal's promises never settle
        // (navigation-methods/return-value/reload.html, reload-no-args.html).
        const traversing = integration.ongoing_navigation == .traversal;
        endOngoingNavigationOf(integration);
        // A traversal's population is the navigation in flight while its
        // navigable is "traversal" (step 8.4); a reload's, and one whose apply
        // did not mark it, a navigation ID's.
        if (traversing and options.traversal_entry != options.traversal_from) {
            integration.traversal_navigation = id;
        } else integration.ongoing_navigation = .{ .id = id };
    } else setOngoingNavigation(integration, .{ .id = id });
    // The replaced navigation has ended (step 19): its delay of the
    // container's load ends with it (the deviation at step 16). The recheck
    // queues the container's load; it runs no script here.
    if (delays_from_commit) endLoadDelay(integration);

    // The Browser's navigations the record joins: its navigable's.
    const list = integration.navigables orelse return;
    const record = allocator.create(Navigation) catch return;
    record.* = .{
        .id = id,
        .integration = integration,
        .navigables = list,
        .allocator = allocator,
        .url = allocator.dupe(u8, url) catch {
            allocator.destroy(record);
            return;
        },
        .history_handling = history_handling,
        .delays_from_commit = delays_from_commit,
        .initial_insertion = options.initial_insertion,
        .traversal_entry = options.traversal_entry,
        .traversal_from = options.traversal_from,
        .traversal_wait = TraversalWait.of(integration, options.traversal_waiter),
        .browser_initiated = options.user_involvement == .browser_ui,
        .page_transition = if (options.user_involvement == .browser_ui) options.page_transition else null,
        .navigation_start = navigation_start,
        .csp_navigation_type = options.csp_navigation_type,
        .first_navigation = first_navigation,
        // Step 8: "Let targetSnapshotParams be the result of snapshotting
        // target snapshot params given navigable": its sandboxing flags.
        .target_sandboxing_flags = creationSandboxingFlagsOf(integration),
        // Its iframe element referrer policy (whatwg/html#11560).
        .target_iframe_referrer_policy = iframeElementReferrerPolicy(integration),
    };
    record.required_csp = determineRequiredCSP(integration, url) catch {
        record.destroy();
        return;
    };
    if (options.srcdoc) |html| {
        record.srcdoc = allocator.dupe(u8, html) catch {
            record.destroy();
            return;
        };
    }
    if (options.markup) |html| {
        record.markup = allocator.dupe(u8, html) catch {
            record.destroy();
            return;
        };
    }
    if (options.post_resource) |post| {
        record.post_body = allocator.dupe(u8, post.body) catch {
            record.destroy();
            return;
        };
        if (post.lazy) |data| record.post_lazy = data.retain();
        record.post_content_type = allocator.dupe(u8, post.content_type) catch {
            record.destroy();
            return;
        };
    }
    // "Create navigation params by fetching" step 3's request: its referrer
    // is the document state's request referrer, "client" - the source
    // document, as Fetch resolves it.
    if (source) |snapshot| if (snapshot.referrer) |referrer| {
        record.referrer = allocator.dupe(u8, referrer) catch null;
    };
    record.referrer_policy = options.referrer_policy;
    // A declarative refresh's reload: the refreshing document is the
    // referrer, with its policy container's referrer policy - Blink's
    // NavigationScheduler navigates with a FrameLoadRequest whose origin
    // document is the refreshing one (load type reload for the same URL),
    // Gecko's nsDocShell::ForceRefreshURI gives the load the document's
    // ReferrerInfo; attr-meta-http-equiv-refresh/parsing.html "referrer is
    // previous page": Chrome 157, Firefox 160 and Safari 27.2.
    if (source == null) if (options.referrer_document) |referrer_document| {
        record.referrer = requestReferrerOf(referrer_document, allocator);
        if (record.referrer_policy == .empty) {
            if (dom_module.policy_containers.of(referrer_document)) |container| record.referrer_policy = container.referrer_policy;
        }
    };
    // A host's navigation that names its referrer (N5: CDP Page.navigate
    // `referrer`/`referrerPolicy`): main fetch's "determine request's
    // referrer" strips and applies the policy to it, as for any URL
    // referrer.
    if (source == null and options.referrer_document == null) if (options.referrer_url) |referrer| {
        record.referrer = allocator.dupe(u8, referrer) catch null;
    };
    // A host's own request headers, for this navigation's request alone
    // ([rulings md1-9 G5, md1-12]): the record's copy, freed with it.
    if (options.user_involvement == .browser_ui and options.request_headers.len > 0) {
        record.request_headers = copyRequestHeaders(allocator, options.request_headers) catch null;
    }
    // Step 2's source snapshot params, as the record keeps them: its source
    // policy container a clone of sourceDocument's policy container.
    if (source) |snapshot| {
        // Fails closed: a navigation whose source policies could not be
        // snapshotted does not start - out of memory, or a source document
        // whose container cannot be found (no internal state: not knowing
        // its policies is not having none). Null here gave a local (about:,
        // blob:, data:) document a new, empty container - no CSP - at
        // "determine navigation params policy container" step 4, and let a
        // javascript: URL skip its CSP check.
        if (!snapshot.complete) {
            if (snapshot.no_policy_container) log.warn("[navigation] the source document of {s} has no policy container: the navigation does not start", .{url});
            record.destroy();
            return;
        }
        // The snapshot navigate took itself gives its clone up; a planned
        // navigation's is cloned again, as it may be navigated with once.
        if (own_source) |*own| {
            record.initiator_policy_container = own.policy_container;
            own.policy_container = null;
        } else {
            record.initiator_policy_container = snapshot.policy_container.?.clone(allocator) catch {
                record.destroy();
                return;
            };
        }
        // The opener policy a top-level local document this navigation
        // makes inherits (navigationParamsPolicyContainer), snapshotted with
        // the source's container: the clone leaves it new. The snapshot has
        // it for a top-level traversable's navigation to a local URL only.
        if (snapshot.opener_policy) |policy| {
            // Values only (no endpoints): fails only out of memory, which
            // stops the navigation as a missing snapshot does.
            record.initiator_policy_container.?.setOpenerPolicy(policy) catch {
                record.destroy();
                return;
            };
        }
        // The source snapshot params' fetch client is sourceDocument's
        // relevant settings object: the request's client, whose global a
        // violation of the request is (CSP 2.4.2).
        record.csp_reporter = snapshot.csp_reporter;
        // ... and its has transient activation: "true if sourceDocument's
        // relevant global object has transient activation" - or what the
        // caller saw before a step of its own consumed it: window.open()'s
        // choosing a navigable consumes the activation (step 8.1) before it
        // navigates, yet Chrome and Firefox send Sec-Fetch-User: ?1 for a
        // popup opened from a click (fetch/metadata/window-open.https.sub.html
        // "user-activated: sec-fetch-user"; golden rule 2, the majority).
        record.has_transient_activation = snapshot.has_transient_activation;
        // Step 2's fetch client: Mixed Content 4.3, snapshotted while the
        // source document's settings still described this navigation.
        if (snapshot.prohibits_mixed_security_contexts) |prohibits| record.prohibits_mixed_security_contexts = prohibits;
        // ... and its "has cross-site ancestor", the same way.
        record.client_has_cross_site_ancestor = snapshot.has_cross_site_ancestor;
    }
    // Step 2 with a null sourceDocument - the browser's own navigation, its
    // address bar or CDP/MCP Page.navigate (step 5.1 asserts userInvolvement
    // "browser UI") - is "snapshot source snapshot params" step 1: "has
    // transient activation: true", so "create navigation params by fetching"
    // step 9 sends Sec-Fetch-User: ?1, as Chrome does for a browser-initiated
    // navigation and Firefox's dom/security/SecFetch.cpp AddSecFetchUser does
    // for a load with no triggering document (Safari ships no Sec-Fetch-User;
    // golden rule 2: spec + Chrome + Firefox, main 4:01 PM ET 11-28). A
    // traversal or reload with no source document is not this step: "apply
    // the history step" step 12.4 snapshots the navigable's active document
    // instead (below), and fetch/metadata/generated/window-history*.html
    // expect no Sec-Fetch-User for history.back() and forward().
    if (source == null and options.traversal_entry == 0 and options.user_involvement == .browser_ui) {
        record.has_transient_activation = true;
    }
    // "Apply the history step" step 12.4 for a traversal or reload no
    // document started: "set it to the result of snapshotting source
    // snapshot params given navigable's active document".
    if (options.traversal_entry != 0 and source == null) {
        if (active) |doc| {
            // Fails closed, as the source snapshot above does - a container
            // that cannot be found included.
            const container = dom_module.policy_containers.of(doc) orelse {
                log.warn("[navigation] the active document of {s} has no policy container: the traversal does not start", .{url});
                record.destroy();
                return;
            };
            record.traversal_policy_container = container.clone(allocator) catch {
                record.destroy();
                return;
            };
            // That snapshot's document is the initiator for the request's
            // cookies (`crossSiteForCookies`): a frame's location.reload()
            // under a cross-site ancestor sends no Strict cookie
            // (iframe-reload.https.html "Reloaded cross-site fetches are
            // cross-site"). Out of memory answers cross-site: the answer
            // that shares less.
            const active_origin = documentOriginOf(doc, allocator);
            defer if (active_origin) |o| allocator.free(o);
            record.client_has_cross_site_ancestor = crossSiteForCookies(allocator, browsing_context, active_origin) catch true;
            // TODO(secfetchuser1, reported to main 11-28): that snapshot's
            // has transient activation is the active document's Window's;
            // the record keeps false. They agree whenever the active
            // document has no activation (window-history*.html); what the
            // browsers send for a traversal from an activated document is
            // not measured yet.
        }
    }
    // Step 6.4: "Set initiatorBaseURLSnapshot to sourceDocument's document base
    // URL" - kept only where it can be used, for a document at about:blank
    // or about:srcdoc (navigate step 22.3's document state). When traversing
    // back/forward to a history entry whose document state recorded its about
    // base URL, restore that snapshot instead of re-reading sourceDocument.
    if (options.about_base_url) |base| {
        record.initiator_base_url = allocator.dupe(u8, base) catch null;
    } else if (options.srcdoc != null or navigate_steps.matchesAboutBlank(url) or navigate_steps.matchesAboutSrcdoc(url)) {
        if (source) |snapshot| if (snapshot.base_url) |base| {
            record.initiator_base_url = allocator.dupe(u8, base) catch null;
        };
    }
    // Step 6.3's initiatorOriginSnapshot, for a javascript: URL, whose
    // navigation compares it (step 4 of "navigate to a javascript: URL") and
    // gives it to its document (step 8), and for about:blank, whose document
    // takes it ("determining the origin" step 2): the source document's
    // origin, held.
    if (navigate_steps.isJavascript(url) or (options.srcdoc == null and navigate_steps.matchesAboutBlank(url))) {
        if (source) |snapshot| {
            if (snapshot.origin_record) |origin| record.initiator_origin = origin.retain();
        } else if (options.traversal_entry != 0) {
            // A traversal repopulates the entry: "attempt to populate the
            // history entry's document" takes the initiator origin its
            // document state recorded, which for about:blank is the
            // document's origin (the entry's). Not the document the
            // navigable shows now: a popup its opener sent to about:blank
            // and that then went to another origin came back to an
            // about:blank of that other origin
            // (content-security-policy/inheritance/history.sub.html).
            if (browsing_context.jointHistory() catch null) |history| {
                if (history.entryById(options.traversal_entry)) |entry| {
                    record.initiator_origin = OriginRecord.create(allocator, entry.origin) catch null;
                }
            }
        } else if (options.user_involvement == .browser_ui and !navigate_steps.isJavascript(url)) {
            // Navigate step 3: "Let initiatorOriginSnapshot be a new opaque
            // origin" - which step 5 keeps for a navigation with no
            // sourceDocument, the browser's own: an about:blank document the
            // embedder loads is of a new opaque origin, not the origin of the
            // document the traversable shows. (Step 5.2's javascript: URL
            // takes the active document's, as `javascriptDocumentOrigin`
            // does with no initiator.)
            record.initiator_origin = OriginRecord.create(allocator, "null") catch null;
        }
    }
    // The same snapshot, serialized, for the navigation's request (its
    // origin, startFetch).
    if (source) |snapshot| {
        if (snapshot.origin) |origin| record.request_origin = allocator.dupe(u8, origin) catch null;
        if (snapshot.url) |source_url| record.local_file_access = std.mem.eql(u8, navigate_steps.schemeOf(source_url), "file");
    }
    // "Create navigation params by fetching" step 3 for a traversal no
    // document started ("apply the history step" populating the entry
    // again): the request's origin is the entry's document state's initiator
    // origin, and its referrer the document state's request referrer - those
    // of the navigation that first populated it, not the document the
    // navigable shows now. Chrome and Firefox pass history-traversal/
    // document-state.https.html's "document repopulation case" (Safari fails;
    // wpt.fyi 94f58d592d).
    // Deviation, stated: not for a reload (the traversal to the entry the
    // navigable is on). The spec's step applies to it too, but the same file's
    // "used on location.reload()" fails in Chrome 157, Firefox 159 and Safari
    // 27.2, and a reload sent with a cross-site initiator loses its
    // SameSite=Strict cookies: cookies/samesite/form-get-blank-reload.https.html
    // and window-open-reload.https.html "Reloaded cross-site ... are strictly
    // same-site" pass in all three (RFC 6265bis treats a reload as same-site)
    // - golden rule 2, all three browsers.
    if (options.traversal_entry != 0 and options.traversal_entry != options.traversal_from and source == null) {
        if (browsing_context.jointHistory() catch null) |history| {
            if (history.entryById(options.traversal_entry)) |entry| {
                if (record.request_origin == null) if (entry.initiator_origin) |o| {
                    record.request_origin = allocator.dupe(u8, o) catch null;
                };
                if (record.referrer == null) if (entry.request_referrer) |r| {
                    record.referrer = allocator.dupe(u8, r) catch null;
                };
            }
        }
    }
    list.putNavigation(id, record) catch {
        record.destroy();
        return;
    };
    if (options.started_navigation_id) |out| out.* = id;

    // Step 20: a javascript: URL runs in a task, not the caller.
    if (navigate_steps.isJavascript(url)) {
        queueNavigationGlobalTask(integration, id, &runJavascriptNavigation, &Ticket.dropJavascriptTask);
        return;
    }
    // Not a spec step (golden rule 2, all three browsers): a cross-document
    // navigation that has become the navigable's ongoing navigation cancels
    // the planned form navigation aimed at this navigable whose task has not
    // run - as Blink's FrameLoader::WillStartNavigation ->
    // CancelProvisionalLoaderForNewNavigation -> Frame::CancelFormSubmission
    // (dom.form_submission.cancelPlannedNavigationsTo states the evidence).
    // A javascript: URL (above) cancels none, as Blink's javascript: URL path
    // never reaches WillStartNavigation.
    dom_module.form_submission.cancelPlannedNavigationsTo(browsing_context);
    // The host page's traversable: a document that is not itself a file:
    // document navigating the page to a file: URL goes nowhere - all three
    // browsers refuse to load local resources for web content, and the
    // navigation API sees the navigation aborted
    // (navigation-methods/return-value/navigate-file-url.html); Fetch
    // leaves file: URLs to the user agent. As Location's top-level path did
    // before the page's traversable took its navigations (stated: a frame's
    // or popup's navigation is not refused here). Refused before step 21's
    // navigate event, as navigate's own early returns are: the API method
    // tracker navigate() handed over is still pending, and "a navigation
    // API method tracker-derived result" step 1 gives an early AbortError
    // for both promises. After the event the tracker is cleaned up ("commit
    // a navigate event" step 9) and its promises would never settle.
    // The browser's own navigation (an address bar, the embedder's load)
    // may open a file: URL, as in every browser.
    if (integration.host_realms != null and options.traversal_entry == 0 and
        options.user_involvement != .browser_ui and
        std.mem.eql(u8, navigate_steps.schemeOf(url), "file"))
    {
        if (active != null) {
            if (!std.mem.eql(u8, navigate_steps.schemeOf(active_url), "file")) {
                if (isOngoing(integration, id)) integration.ongoing_navigation = .none;
                endNavigation(list, id);
                endLoadDelay(integration);
                // Refused before it started: the observer hears it blocked
                // ([ruling capi1-13], GitHub #532), before the navigation API
                // runs script.
                reportBlockedBeforeStart(integration, id);
                if (integration.browsing_context.?.getActiveWindow()) |window| dom_module.navigation_api.informAboutAbortingNavigation(@ptrCast(@alignCast(window)));
                return;
            }
        }
    }
    // Step 21: the navigate event - for a navigation from a document same
    // origin(-domain) with the active one, to a fetch scheme, when the
    // active document is not the initial about:blank. (A traversal's
    // navigation fired its event in the traversal.) Canceled, or
    // intercepted - which made it same-document - and it ends here.
    // A srcdoc navigation is one too: its URL is about:srcdoc, and "about"
    // is a fetch scheme (navigate-event/navigate-to-srcdoc).
    if (options.traversal_entry == 0 and active != null and
        options.user_involvement != .browser_ui and
        initiatorSameOriginDomain(source, active.?, allocator) and
        !document_lifecycle.isInitialAboutBlank(active.?) and
        navigate_steps.isFetchScheme(url))
    {
        if (integration.browsing_context.?.getActiveWindow()) |window| {
            const continue_navigation = dom_module.navigation_api.firePushReplaceReload(@ptrCast(@alignCast(window)), .{
                .navigation_type = if (history_handling == .push) .push else .replace,
                .destination_url = url,
                .is_same_document = false,
                .user_involvement = options.user_involvement,
                .source_element = options.source_element,
                .navigation_api_state = options.navigation_api_state orelse .undefined,
                // Step 20: "Let entryListForFiring be formDataEntryList if
                // documentResource is a POST resource; otherwise, null."
                .form_data = if (options.post_resource != null) options.form_data else null,
            });
            if (!continue_navigation) {
                // "If continue is false, then return." The navigation ends
                // here without informing the navigation API again: its
                // navigate event was canceled, or intercepted - and an
                // intercepted one is still settling, which informing about
                // aborting navigation would abort.
                if (isOngoing(integration, id)) integration.ongoing_navigation = .none;
                endNavigation(list, id);
                endLoadDelay(integration);
                return;
            }
            // The event's handlers ran script: a later navigation replaces
            // this one, and a navigable taken away ends it.
            if (navigationById(list, id) == null or !isOngoing(integration, id)) return;
        }
    }
    // The navigation starts loading - past its navigate event, before
    // beforeunload and its fetch: the observer hears it (CDP
    // frameStartedLoading, frameRequestedNavigation for a document's).
    if (navigationById(list, id)) |started| {
        started.started_reported = true;
        observer.notify(list, .{ .navigable_id = browsing_context.id, .navigation_id = id, .event = .{ .started = .{
            .url = url,
            .initiator = if (options.user_involvement == .browser_ui) .browser_ui else .document,
        } } });
    }
    // Step 23: "If sourceDocument is navigable's container document, then
    // reserve deferred fetch quota for navigable's container given url's
    // origin" (Fetch 4.12.1; dom.deferred_fetches). Golden rule 2, stated:
    // a container whose sandboxing flags set the sandboxed origin browsing
    // context flag (an iframe sandbox without allow-same-origin) reserves
    // for an opaque origin - the one its document will have - not url's:
    // Chrome 157, the only browser shipping fetchLater, gives such a frame
    // its own minimal quota (fetch/fetch-later/quota/cross-origin-iframe/
    // sandboxed-iframe.https.window.js 1/1, wpt.fyi stable 24ddf405a0), where
    // url's origin would reserve normal quota that the opaque document's
    // "deferred-fetch" policy cannot use. A source known only by a
    // snapshot is a document no longer fully active, and so no live
    // navigable's container document.
    if (options.source_document) |source_document| if (integration.iframe_element) |raw| {
        const container: *runtime.Instance = @ptrCast(@alignCast(raw));
        if ((interfaces.Node.get_ownerDocument(container) catch null) == source_document) {
            const opaque_document = creationSandboxingFlagsOf(integration).origin;
            if (if (opaque_document) allocator.dupe(u8, "null") else fetch_mod.internal.origins.serializedOriginOf(allocator, url)) |origin| {
                defer allocator.free(origin);
                dom_module.deferred_fetches.reserveQuota(browsing_context, container, origin);
            } else |_| {}
        }
    };
    // Step 24: "In parallel": beforeunload, then the fetch. Deviation,
    // stated: "checking if unloading is canceled" runs now, inside the call
    // that navigates, not from a task - as Blink (FrameLoader::StartNavigation
    // asks the frame's ShouldClose) and Gecko (nsDocShell::InternalLoad's
    // PermitUnload) do, and as WPT expects of a same-agent navigation
    // (unloading-documents/beforeunload-synchronous.html, prompt/001.html,
    // navigation-api/navigation-methods/return-value/*-beforeunload.html:
    // the beforeunload handler has run when location.href= or navigate()
    // returns). A traversal's navigation (and a reload's) has had its
    // beforeunload already: "apply the history step" checks it for every
    // navigable the traversal takes to another document, before their
    // navigate events (History's runTraversal and reload).
    if (options.traversal_entry != 0) return startFetchUnlessHeld(navigationById(list, id) orelse return);
    runBeforeUnload(list, id);
}

/// Start `record`'s fetch, unless the Browser's navigation observer holds
/// its navigable's navigation (N3, a target created paused: Chrome's
/// TargetHandler throttle defers the request at WillStartRequest): then it
/// parks, after beforeunload, until observer.release resumes it
/// (`resumeHeldNavigations`). A traversal's or reload's population is never
/// held - the apply running it waits for it.
fn startFetchUnlessHeld(record: *Navigation) void {
    // Its request starts - past beforeunload, before the hold below: the
    // observer hears it (Chrome's DidStartNavigation, which comes before
    // the DevTools throttle's WillStartRequest; CDP holds a page's commands
    // from here, devtools/held_commands.zig). Only a navigation that
    // reported its start: it reports its commit or its end too.
    if (record.started_reported) if (record.integration.browsing_context) |bc| {
        observer.notify(record.navigables, .{ .navigable_id = bc.id, .navigation_id = record.id, .event = .request_started });
    };
    if (record.traversal_entry == 0) if (record.integration.browsing_context) |bc| {
        if (observer.holds(record.navigables, bc.id)) {
            record.held = true;
            return;
        }
    };
    startFetch(record);
}

/// dom.navigables' resume hook (observer.release): navigable
/// `navigable_id`'s held navigations go on, each from a task of its event
/// loop.
fn resumeHeldNavigations(list: *Navigables, navigable_id: u64) void {
    var ids: [8]u64 = undefined;
    while (true) {
        var count: usize = 0;
        var it = list.navigationIterator();
        while (it.next()) |kv| {
            const record: *Navigation = @ptrCast(@alignCast(kv.value_ptr.*));
            if (!record.held) continue;
            const bc = record.integration.browsing_context orelse continue;
            if (bc.id != navigable_id) continue;
            ids[count] = kv.key_ptr.*;
            count += 1;
            if (count == ids.len) break;
        }
        if (count == 0) return;
        for (ids[0..count]) |id| {
            const record = navigationById(list, id) orelse continue;
            record.held = false;
            queueNavigationTask(record.integration, id, &resumeHeldNavigation);
        }
    }
}

/// A held navigation's task: its fetch starts now, if it is still its
/// navigable's ongoing navigation.
fn resumeHeldNavigation(context: ?*anyopaque) void {
    const task = Ticket.redeem(context) orelse return;
    const record = navigationById(task.navigables, task.id) orelse return;
    if (!isOngoing(record.integration, record.id)) return endNavigation(task.navigables, task.id);
    startFetch(record);
}

/// Fetch "determine request's referrer" step 2 for a request whose
/// referrer is "client" and whose client is `source`'s: "If document's
/// origin is opaque, return no referrer. While document is an iframe srcdoc
/// document, let document be document's browsing context's container
/// document. Let referrerSource be document's URL." Owned by `allocator`;
/// null for no referrer (main fetch strips and applies the policy).
fn requestReferrerOf(source: *runtime.Instance, allocator: std.mem.Allocator) ?[]u8 {
    const window = (interfaces.Document.get_defaultView(source) catch null) orelse return null;
    const origin = originOfWindow(window, allocator) catch return null;
    defer allocator.free(origin);
    if (std.mem.eql(u8, origin, "null")) return null;
    var document = source;
    var depth: usize = 0;
    while (depth < 64) : (depth += 1) {
        const url = documentUrlOf(document, allocator) catch return null;
        if (!navigate_steps.matchesAboutSrcdoc(url)) return url;
        allocator.free(url);
        const view = (interfaces.Document.get_defaultView(document) catch null) orelse return null;
        const container = dom_module.navigable_container.of(view) orelse return null;
        document = (interfaces.Node.get_ownerDocument(container) catch null) orelse return null;
    }
    return null;
}

/// `node`'s node document - DOM's "node document" of an element or other
/// non-document node, read through Node's interface (ownerDocument); null
/// for a Document node or when it cannot be read.
fn nodeDocumentOf(node: *runtime.Instance) ?*runtime.Instance {
    return interfaces.Node.get_ownerDocument(node) catch null;
}

/// The referrer main fetch leaves on the request of an about:blank
/// navigation - "create and initialize a Document object" step 14 takes the
/// new document's referrer from it. Fetch main fetch step 8: the request's
/// referrer policy, or its policy container's when it has none (here the
/// initiator's, as "create navigation params by fetching" step 3 gives the
/// request), then "determine request's referrer" toward about:blank, whose
/// origin is opaque: a cross-origin target, so strict-origin-when-cross-
/// origin sends the source's origin alone
/// (html/browsers/browsing-the-web/navigating-across-documents/source/
/// navigate-child-src-about-blank.html: Chrome 157 and Safari 27.2 pass,
/// with document.referrer the parent's origin and "/"). Owned by the
/// record's allocator; null for no referrer.
fn aboutBlankReferrer(record: *Navigation) ?[]u8 {
    const source = record.referrer orelse return null;
    var policy = record.referrer_policy;
    if (policy == .empty) {
        if (record.initiator_policy_container) |*container| policy = container.referrer_policy;
    }
    if (policy == .empty) policy = .strict_origin_when_cross_origin;
    const determined = (fetch_mod.algorithms.main_fetch.determineRequestReferrer(record.allocator, policy, source, record.url) catch return null) orelse return null;
    defer record.allocator.free(determined);
    return record.allocator.dupe(u8, determined) catch null;
}

/// Queue `callback` for navigation `id` on the navigable's event loop, its
/// context a `Ticket`, which the callback redeems (`Ticket.redeem`) and the
/// loop frees if it drops the step. The steps queued here stand for the
/// navigate algorithm's in-parallel and fetch steps (navigate step 24 and
/// on: the fetch, "finalize a cross-document navigation"), which wait for
/// no task of the event loop: Task.in_parallel, run at the loop's
/// next task boundary, ahead of the page's queued tasks, as every browser
/// runs them outside the page's thread - Chromium's NavigationRequest in
/// the browser process, Gecko's DocumentLoadListener in the parent (GH
/// #220, [ruling busynav1-1]). Behind the page's tasks, a page whose tasks
/// each ran long held a navigation away from it for three and a half
/// queues. The commit's global task stays a task (`queueCommitBesideQueue`,
/// apply_history_step's JobTask).
///
/// Stated deviation, golden rule 2 ([ruling busynav1-3]; no newer spec):
/// `runCommit` is "attempt to populate the history entry's document" step
/// 5, which HTML makes a global task on the navigation and traversal task
/// source - so the spec's commit waits behind the page's tasks twice: the
/// new document made there, the old one unloaded and the new one activated
/// in "apply the history step" step 12's task. The three engines do both in
/// ONE task of the page's thread, the old document unloaded and the new one
/// made together:
/// - Chromium: FrameLoader::CommitNavigation runs DetachDocument (the old
///   document's unload events) and then CommitDocumentLoader (the new
///   DocumentLoader) in one call (third_party/blink/renderer/core/loader/
///   frame_loader.cc, Chromium 29629dfc99);
/// - Gecko: nsDocShell::CreateDocumentViewer makes the new viewer, then
///   fires pageswap and FirePageHideNotification (the old document's
///   pagehide and unload), then Embed (docshell/base/nsDocShell.cpp,
///   firefox c2d0c09e15);
/// - WebKit: DocumentLoader::commitLoad runs commitIfReady ->
///   FrameLoader::commitProvisionalLoad (pageswap, closeOldDataSources,
///   transitionToCommitted), then commitData's DocumentWriter::begin makes
///   the new Document - "Both unloading the old page and parsing the new
///   page may execute JavaScript" (Source/WebCore/loader/DocumentLoader.cpp,
///   FrameLoader.cpp, WebKit 1d1e812fbb).
/// So a top-level push or replace's populate step runs between tasks, and
/// the one wait behind the page's tasks is the commit's unload and
/// activation; where `runCommit` commits itself it is that wait
/// (`queueCommit`). Nothing of it is
/// visible to the old page before that: its tasks run against the old
/// document until its pagehide (tests/devtools/
/// busynav1_busy_page_navigation_test.zig, busy page 7). (The engines'
/// citations: their code read for the algorithm, none copied.)
///
/// Never run in the caller: a navigable no
/// event loop runs (no realm, or a realm no Browser drives) cannot go on,
/// and its navigation ends here, as a planned form navigation with no loop
/// does (lane life1: it used to run inline for a context built for tests,
/// a path no browser has - every navigable's active window has an event
/// loop).
fn queueNavigationTask(integration: *IFrameIntegration, id: u64, callback: *const fn (?*anyopaque) void) void {
    queueNavigationStep(integration, id, callback, true, &Ticket.dropTask);
}

/// Queue `record`'s `runCommit`: between tasks (`queueNavigationTask`) where
/// the commit's unload and activation wait for a task of their own - a
/// top-level traversable's push or replace, which "apply the history step"
/// commits in its step-12 task (apply_history_step's JobTask) - and as a
/// task where `runCommit` commits itself: a child navigable's commit beside
/// the traversal queue and a traversal's or reload's population. That task
/// is then the one wait behind the page's tasks [ruling busynav1-3] keeps,
/// as the browsers' commit is: Chromium sends only an outermost main
/// frame's CommitNavigation urgent (RenderFrameHostImpl::
/// MakeUrgentMessageScopeIfNeeded returns none for any other frame), so a
/// subframe's commits in order behind the frame's queued tasks, the
/// rendering update posted before it included
/// (tests/html/timeline1_frame_at_its_moment_test.zig).
fn queueCommit(record: *Navigation) void {
    queueNavigationStep(record.integration, record.id, &runCommit, commitHasItsOwnTask(record), &Ticket.dropTask);
}

fn commitHasItsOwnTask(record: *const Navigation) bool {
    const bc = record.integration.browsing_context orelse return false;
    if (bc.parent != null or record.traversal_entry != 0) return false;
    return !html_core.navigation.apply_history_step.commitsBesideQueue(bc);
}

/// `queueNavigationTask`, its step in parallel or - `runCommit` that commits
/// itself (`queueCommit`), a global task whose navigable has no active
/// window yet (`queueNavigationGlobalTask`) - a task on the navigation and
/// traversal task source. `drop` runs if the task never does.
fn queueNavigationStep(integration: *IFrameIntegration, id: u64, callback: *const fn (?*anyopaque) void, in_parallel: bool, drop: runtime.global_tasks.Drop) void {
    const list = integration.navigables orelse return;
    const loop = loop: {
        const runtime_ctx: runtime.Context = @ptrCast(@alignCast(integration.runtime_context orelse break :loop null));
        break :loop runtime_ctx.getOptionalEventLoop();
    } orelse {
        if (isOngoing(integration, id)) integration.ongoing_navigation = .none;
        endNavigation(list, id);
        return endLoadDelay(integration);
    };
    const ticket = Ticket.create(list, id) orelse return;
    loop.queueTask(.{ .callback = callback, .context = ticket, .drop = drop, .source = .navigation_and_traversal, .in_parallel = in_parallel });
}

/// Navigate steps 21.2 (a javascript: URL; "step 20" at its caller, an
/// older numbering) and 24.3 (abort the active document, a browser-
/// initiated navigation's): "queue a global task on the navigation and
/// traversal task source given navigable's active window" - named by that
/// Window (runtime.global_tasks), so a removed frame's is dropped and a
/// cached page's waits (lane queuetask1). The navigate algorithm's other
/// steps run in parallel, document-less (`queueNavigationTask`). A navigable
/// with no active window yet queues them as a document-less task, as before.
/// `drop` runs if the task never does (Ticket.dropJavascriptTask for a
/// javascript: URL's).
fn queueNavigationGlobalTask(integration: *IFrameIntegration, id: u64, callback: *const fn (?*anyopaque) void, drop: runtime.global_tasks.Drop) void {
    const browsing_context = integration.browsing_context orelse return queueNavigationStep(integration, id, callback, false, drop);
    const window: *runtime.Instance = @ptrCast(@alignCast(browsing_context.getActiveWindow() orelse return queueNavigationStep(integration, id, callback, false, drop)));
    if (window.ctx.getOptionalEventLoop() == null) return queueNavigationStep(integration, id, callback, false, drop);
    const list = integration.navigables orelse return;
    const ticket = Ticket.create(list, id) orelse return;
    runtime.global_tasks.queueGlobalTask(window, .navigation_and_traversal, callback, ticket, drop) catch drop(ticket);
}

/// Whether navigation `id` is still `integration`'s ongoing navigation.
fn isOngoing(integration: *IFrameIntegration, id: u64) bool {
    return switch (integration.ongoing_navigation) {
        .id => |ongoing| ongoing == id,
        // "Apply the history step" step 8.4: the traversal's population.
        .traversal => integration.traversal_navigation != 0 and integration.traversal_navigation == id,
        .none => false,
    };
}

/// The runtime context of `integration`'s content navigable, if it has one.
fn navigableContext(integration: *IFrameIntegration) ?runtime.Context {
    return @ptrCast(@alignCast(integration.runtime_context orelse return null));
}

/// The realm whose agent and Browser a navigation of `integration`'s
/// navigable belongs to: the navigable's own - a frame's realm shares its
/// parent's Browser scope and agent, and a popup's its creator's.
fn navigationRealmOf(integration: *IFrameIntegration) ?runtime.Context {
    return navigableContext(integration);
}

/// The fetches a navigation of `integration`'s navigable runs on: its
/// container's realm's agent's - the window agent, whose loop pumps them.
fn agentFetchesOf(integration: *IFrameIntegration) ?*dom_module.agent_fetches.AgentFetches {
    return dom_module.agent_fetches.of(navigationRealmOf(integration) orelse return null);
}

/// The network context a navigation of `integration`'s navigable goes out
/// on: its Browser's.
fn networkOf(integration: *IFrameIntegration) ?*fetch_mod.network.NetworkContext {
    return dom_module.browser_state.networkOf(navigationRealmOf(integration) orelse return null);
}

/// The user agent's blob URL store a navigation of `integration`'s navigable
/// obtains a blob: URL's blob from: its Browser's - its own realm's (a
/// frame's realm shares its parent's Browser scope, a popup's its creator's).
fn blobURLStoreOf(integration: *IFrameIntegration) ?*anyopaque {
    const realm = navigableContext(integration) orelse return null;
    return @ptrCast(dom_module.browser_state.blobURLStoreOf(realm) orelse return null);
}

/// Step 24.1: "checking if unloading is canceled" for the active document's
/// inclusive descendant navigables - beforeunload at each, parents first.
/// Step 24.2: canceled, or navigated again meanwhile, and this navigation
/// ends. Step 24.3 aborts the active document before the replacement fetch.
fn runBeforeUnload(list: *Navigables, id: u64) void {
    const record = navigationById(list, id) orelse return;
    const integration = record.integration;
    if (!isOngoing(integration, id)) return endNavigation(list, id);

    if (activeDocumentOf(integration)) |document| {
        var canceled = false;
        // Whether a beforeunload handler ran: then the navigation's start -
        // the new document's time origin - moves to the moment beforeunload
        // ended, so the handlers' time is not counted before fetchStart.
        // Chrome: NavigationRequest::UpdateNavigationStartTime when the
        // beforeunload it dispatched (only to a frame with beforeunload
        // handlers) completes; WebKit marks DocumentLoadTiming's start in
        // startLoadingMainResource, after FrameLoader's shouldClose; Firefox
        // does not (wpt.fyi hr-time/navigation-start-post-before-unload.html,
        // "timeOrigin should be set after beforeunload": Chrome and Safari
        // pass, Firefox fails with fetchStart 3000).
        var handlers_ran = false;
        // "Checking if unloading is canceled" step 2: one unloadPromptShown
        // for every document of the check, which each one's steps to fire
        // beforeunload are given and set (step 7.1-7.2): at most one prompt
        // to unload per navigation, as definitelyCloseTraversable does.
        var prompt_shown = false;
        var documents = dom_module.navigables.inclusiveDescendantDocuments(document, integration.allocator);
        defer documents.deinit(integration.allocator);
        for (documents.items) |entry| {
            if (runtime.SlabAllocator.generationOf(entry.document) != entry.generation) continue;
            if (!handlers_ran) {
                if (interfaces.Document.get_defaultView(entry.document) catch null) |window| {
                    handlers_ran = dom_module.event_listener_types.hasListenersOfType(window, "beforeunload");
                }
            }
            const result = document_lifecycle.fireBeforeUnloadGiven(entry.document, prompt_shown);
            if (result.prompt_shown) prompt_shown = true;
            if (result.canceled) canceled = true;
        }
        // The handlers ran script: a later navigation replaces this one -
        // and ends its record - and a navigable taken away ends it too.
        const again = navigationById(list, id) orelse return;
        if (canceled) {
            again.abort_reason = .canceled_by_beforeunload;
            // Setting the ongoing navigation to none ends this navigation's
            // record - `again` is freed - so its navigable is read first
            // (GitHub #530: the read after the free aborted the process).
            const navigable = again.integration;
            setOngoingNavigation(navigable, .none);
            endLoadDelay(navigable);
            return;
        }
        if (handlers_ran) again.navigation_start = fetch_mod.algorithms.http_fetch.getCurrentTimeMs();
        // Step 24.3: "Queue a global task ... to abort a document and its
        // descendants given navigable's active document." Deviation, stated,
        // for a navigation a document started: done now, not from a task -
        // Crane parses a document in one run, so a task would always find its
        // parser finished; done now, it stops the load of a document whose
        // own script started this navigation while it was being parsed, as
        // browsers do (replace-before-load/*). The browser's own navigation
        // (user involvement "browser UI": the address bar, the embedder's
        // load) queues it, as the step says: a page the browser navigates
        // away from goes on loading until then, as in Chrome, whose
        // browser-initiated NavigationRequest leaves the old document
        // loading until the new one commits.
        if (again.browser_initiated) {
            queueNavigationGlobalTask(again.integration, id, &abortActiveDocumentTask, &Ticket.dropTask);
        } else for (documents.items) |entry| {
            if (runtime.SlabAllocator.generationOf(entry.document) != entry.generation) continue;
            // The explicit provisional path preserves live XHR loaders;
            // a stop/open called by an owner callback remains observable.
            document_lifecycle.abortForNavigation(entry.document);
            // A navigation the page started ends the load of each document it
            // aborted before its load event (document_lifecycle.endLoad states
            // the browsers); the browser's own navigation, above, does not.
            if (runtime.SlabAllocator.generationOf(entry.document) == entry.generation) document_lifecycle.endLoad(entry.document);
        }
    }
    startFetchUnlessHeld(navigationById(list, id) orelse return);
}

/// Navigate step 24.3's queued task for the browser's own navigation: "abort
/// a document and its descendants given navigable's active document" - the
/// document the navigation leaves, whose load went on until now. Nothing
/// when the navigation has ended meanwhile (the one that replaced it aborts
/// for itself).
fn abortActiveDocumentTask(context: ?*anyopaque) void {
    const task = Ticket.redeem(context) orelse return;
    const record = navigationById(task.navigables, task.id) orelse return;
    const integration = record.integration;
    const document = activeDocumentOf(integration) orelse return;
    var documents = dom_module.navigables.inclusiveDescendantDocuments(document, integration.allocator);
    defer documents.deinit(integration.allocator);
    for (documents.items) |entry| {
        if (runtime.SlabAllocator.generationOf(entry.document) != entry.generation) continue;
        document_lifecycle.abortForNavigation(entry.document);
    }
}

/// The document resource of a cross-document navigation to about:srcdoc
/// that has none - set by location or a link, not by the srcdoc attribute -
/// OWNED by the record's allocator, or null to leave it to the fetch, whose
/// answer for about:srcdoc is a network error.
///
/// HTML fetches such a navigation, and gets a network error. Golden rule 2:
/// Chrome and Safari load the frame's srcdoc content for an initiator of
/// the parent's origin (grandparent_location_aboutsrcdoc.sub.window.js's
/// "same-origin grandparent sets location to about:srcdoc": Chrome 157
/// passes; Safari 27.2 loads it, cross-origin initiators too; Firefox 160
/// times out), the majority; for an initiator of another origin Chrome
/// refuses (an error page, as the spec) and Safari loads - no majority,
/// so the spec's network error. Together that is Chromium's
/// NavigationRequest::CheckAboutSrcDoc (content/browser/renderer_host/
/// navigation_request.cc, at 671d6af90da4; reproduced, not copied), whose
/// allowed cases are: a navigation no document initiated; an about:srcdoc
/// document's reload by an initiator of its own origin; an initiator of the
/// parent's origin. The content is the container's srcdoc attribute value
/// then, "" with none (its srcdoc_value).
fn aboutSrcdocResource(record: *Navigation) !?[]u8 {
    const element_ptr = record.integration.iframe_element orelse return null;
    const element: *runtime.Instance = @ptrCast(@alignCast(element_ptr));
    const allowed = allowed: {
        // The initiator: navigate step 4's initiator origin snapshot - its
        // serialization (`request_origin`, which every fetched navigation
        // has) with its record when the navigation kept one.
        const serialized: []const u8 = record.request_origin orelse
            (if (record.initiator_origin) |o| o.serialized else null) orelse break :allowed true;
        const initiator_origin: dom_module.origin_record.Origin = .{ .serialized = serialized, .record = record.initiator_origin };
        // An about:srcdoc document reloaded by its own origin.
        if (activeDocumentOf(record.integration)) |current| {
            const current_url = documentUrlOf(current, record.allocator) catch break :allowed false;
            defer record.allocator.free(current_url);
            if (navigate_steps.matchesAboutSrcdoc(current_url)) {
                if (documentOrigin(current)) |origin| {
                    defer origin.deinit();
                    if (dom_module.origin_record.sameOrigin(initiator_origin, origin.view())) break :allowed true;
                }
            }
        }
        // The parent's origin.
        const parent = nodeDocumentOf(element) orelse break :allowed false;
        const origin = documentOrigin(parent) orelse break :allowed false;
        defer origin.deinit();
        break :allowed dom_module.origin_record.sameOrigin(initiator_origin, origin.view());
    };
    if (!allowed) return null;
    const value = (interfaces.Element.call_getAttribute(element, runtime.DOMString.initInterned("srcdoc")) catch null) orelse
        return try record.allocator.dupe(u8, "");
    var owned = value;
    defer owned.deinit(element.ctx.allocator);
    return try record.allocator.dupe(u8, owned.asSlice());
}

/// A document's origin as a security check reads it: its window's
/// serialization and record. OWNED serialization (`deinit`).
const DocumentOrigin = struct {
    window: *runtime.Instance,
    serialized: []const u8,
    record: ?*const OriginRecord,

    fn view(self: DocumentOrigin) dom_module.origin_record.Origin {
        return .{ .serialized = self.serialized, .record = self.record };
    }

    fn deinit(self: DocumentOrigin) void {
        self.window.ctx.allocator.free(self.serialized);
    }
};

fn documentOrigin(document: *runtime.Instance) ?DocumentOrigin {
    const window = (interfaces.Document.get_defaultView(document) catch null) orelse return null;
    const settings = dom_module.global_settings.of(window) orelse return null;
    const serialized = settings.origin(window) catch return null;
    return .{ .window = window, .serialized = serialized, .record = dom_module.global_settings.originRecordOf(window) };
}

/// "Create navigation params by fetching" from its reserved client on: the
/// fetch of `request` (OWNED here) to the network, its body set.
fn startNetworkFetch(record: *Navigation, request: *fetch_mod.internal.InternalRequest) void {
    const allocator = record.allocator;
    const url = record.url;
    // "Create navigation params by fetching": the request's reserved
    // client, a new environment - which Handle Fetch may make controlled
    // (Service Workers 2.5.1) and the new document's realm adopts. None
    // for a frame whose sandboxing flags have the sandboxed origin
    // browsing context flag (`reservesClient`).
    if (reservesClient(record)) if (navigationRealmOf(record.integration)) |creator| {
        record.reserved_client = dom_module.service_worker_clients.reserve(creator, .window, url);
        if (record.reserved_client != null) record.reserved_url = allocator.dupe(u8, url) catch null;
    };
    request.reserved_client = record.reserved_client;
    request.service_worker = dom_module.service_worker_clients.routeOfReserved(record.reserved_client);
    // The client's ticket is the fetch's from here: its `gone` or
    // `finished` frees it, or whoever terminates the fetch or gives it
    // another client (terminateFetch, releaseFetchClient).
    const ticket = Ticket.create(record.navigables, record.id) orelse {
        request.deinit();
        record.response = navigation_fetch.networkErrorResult(allocator, url) catch return endNavigation(record.navigables, record.id);
        return queueCommit(record);
    };
    const client: fetch_mod.algorithms.AsyncFetch.Client = .{
        .context = ticket,
        .done = &fetchDone,
        .alive = &fetchAlive,
        .gone = &fetchGone,
        .finished = &fetchFinished,
    };
    // The request's final referrer comes back with the result, for the
    // new document's referrer (fetchDone frees it with the result).
    // The navigation follows its redirects itself (`followManualRedirect`).
    // The response comes at its headers, its body still arriving (HTML
    // 7.5.1: the document is parsed as the bytes come - fetchDone).
    record.fetch = fetch_mod.algorithms.AsyncFetch.startStreaming(allocator, request, .{ .report_referrer = true, .follows_manual_redirects = true }, agentFetchesOf(record.integration), client) catch {
        // The fetch owned the request, and freed it; never started, it
        // owns no ticket.
        ticket.destroy();
        record.response = navigation_fetch.networkErrorResult(allocator, url) catch return endNavigation(record.navigables, record.id);
        return queueCommit(record);
    };
    // Never paused for a reader behind: a response committed whole is
    // read only once all of it has arrived (as `start` collected it),
    // and a document's parser takes every chunk as it comes.
    if (record.fetch) |f| f.pause_body = false;
}

/// The navigation's fetch fails before it is sent: a network error, which
/// commits Crane's error document. `request` (OWNED) goes.
fn failBeforeSend(record: *Navigation, request: *fetch_mod.internal.InternalRequest) void {
    request.deinit();
    record.response = navigation_fetch.networkErrorResult(record.allocator, record.url) catch return endNavigation(record.navigables, record.id);
    queueCommit(record);
}

/// "Create navigation params by fetching" step 3's request body when it is a
/// form's multipart body with file-backed Files (ruling blobsrc2-7): read a
/// chunk per task (dom.blob_bytes.ChunkedRead, in the navigation's realm),
/// then the fetch starts with its bytes - a file changed since its
/// selection as it now is (dom.blob_bytes.readModeFor(.upload), the user's
/// ruling blobsrc2-9); a file that is gone is the fetch's network error,
/// and the navigation commits Crane's error document. The body is read whole before anything is sent, where Fetch
/// would read it as the request's body stream sends it: so a missing file
/// fails the navigation before the request goes out, as Chrome's does -
/// URLLoader::OpenFilesForUpload opens a request's files before it starts
/// it and fails the request with the file's error (services/network/
/// url_loader.cc, chromium 1fa7bf144c; ERR_FILE_NOT_FOUND's error page in
/// lane blobsrc2's probe, chat.local 2026-11-29 2:33 PM UTC, Chrome 157).
fn readPostBody(record: *Navigation, request: *fetch_mod.internal.InternalRequest, data: *@import("file").BlobData) void {
    const realm = navigationRealmOf(record.integration) orelse return failBeforeSend(record, request);
    const read = record.allocator.create(PostBodyRead) catch return failBeforeSend(record, request);
    read.* = .{ .record = record, .request = request };
    const chunked = (dom_module.blob_bytes.ChunkedRead.start(realm, data, dom_module.blob_bytes.read_all_chunk, dom_module.blob_bytes.readModeFor(.upload), read.client()) catch null) orelse {
        record.allocator.destroy(read);
        return failBeforeSend(record, request);
    };
    read.chunked = chunked;
    record.post_read = read;
    chunked.next();
}

/// A navigation's POST body being read: the request it will send, and the
/// bytes so far. Its record owns it (`Navigation.post_read`) and cancels it
/// when the navigation ends first (a second navigation, its navigable gone):
/// the read's steps then never run.
const PostBodyRead = struct {
    record: *Navigation,
    request: *fetch_mod.internal.InternalRequest,
    chunked: ?*dom_module.blob_bytes.ChunkedRead = null,
    bytes: std.ArrayListUnmanaged(u8) = .empty,

    fn client(self: *PostBodyRead) dom_module.blob_bytes.ChunkedRead.Client {
        return .{ .context = self, .chunk = onChunk, .end = onEnd, .failed = onFailed, .dropped = onDropped };
    }

    /// The navigation ended while its body was read.
    fn cancel(self: *PostBodyRead) void {
        self.record.post_read = null;
        if (self.chunked) |chunked| chunked.cancel();
        self.request.deinit();
        self.free();
    }

    fn free(self: *PostBodyRead) void {
        const allocator = self.record.allocator;
        self.bytes.deinit(allocator);
        allocator.destroy(self);
    }

    fn onChunk(context: *anyopaque, chunk: []const u8) void {
        const self: *PostBodyRead = @ptrCast(@alignCast(context));
        self.bytes.appendSlice(self.record.allocator, chunk) catch return onFailed(context, error.OutOfMemory);
        self.chunked.?.next();
    }

    /// Every byte read: they are the request's body, and the fetch starts.
    fn onEnd(context: *anyopaque) void {
        const self: *PostBodyRead = @ptrCast(@alignCast(context));
        const record = self.record;
        const request = self.request;
        record.post_read = null;
        if (self.chunked) |chunked| chunked.cancel();
        const bytes = self.bytes.toOwnedSlice(record.allocator) catch {
            self.free();
            return failBeforeSend(record, request);
        };
        self.free();
        if (record.post_body) |old| record.allocator.free(old);
        record.post_body = bytes;
        request.body = .{ .bytes = bytes };
        startNetworkFetch(record, request);
    }

    /// A file could not be read: the fetch's network error.
    fn onFailed(context: *anyopaque, _: @import("file").FileReadError) void {
        const self: *PostBodyRead = @ptrCast(@alignCast(context));
        const record = self.record;
        const request = self.request;
        record.post_read = null;
        if (self.chunked) |chunked| chunked.cancel();
        self.free();
        failBeforeSend(record, request);
    }

    /// The realm's tasks no longer run: the navigation ends.
    fn onDropped(context: *anyopaque) void {
        const self: *PostBodyRead = @ptrCast(@alignCast(context));
        const record = self.record;
        record.post_read = null;
        if (self.chunked) |chunked| chunked.cancel();
        self.request.deinit();
        self.free();
        endNavigation(record.navigables, record.id);
    }
};

/// Step 23.9: "attempt to populate the history entry's document" - its fetch.
/// about:blank, srcdoc, data: and file: are answered without the network and
/// committed by a task; http(s) goes to the network through the event loop.
fn startFetch(record: *Navigation) void {
    const allocator = record.allocator;
    const url = record.url;

    // HTML create navigation params by fetching, step 21.3: check the
    // initiator's navigation policy before the first fetch, including forms
    // targeting another frame or a popup. javascript: has its separate path.
    if (navigationBlockedByCSP(record, url, 0)) {
        record.response = navigation_fetch.networkErrorResult(allocator, url) catch return endNavigation(record.navigables, record.id);
        return queueCommit(record);
    }

    // A cross-document navigation to about:srcdoc with no srcdoc resource
    // (location = "about:srcdoc"): its container's srcdoc content, when
    // `aboutSrcdocResource` allows it; else the fetch below - a network error.
    if (record.srcdoc == null and navigate_steps.matchesAboutSrcdoc(url)) {
        record.srcdoc = aboutSrcdocResource(record) catch null;
    }

    if (record.srcdoc) |html| {
        // At about:srcdoc - or, for a traversal to a fragment entry of one,
        // at that entry's URL (about:srcdoc#yo).
        record.response = htmlResponse(allocator, url, html) catch navigation_fetch.networkErrorResult(allocator, url) catch return endNavigation(record.navigables, record.id);
        return queueCommit(record);
    }
    if (record.markup) |html| {
        // The embedder's markup for the entry's URL, which it never served:
        // the document is re-created from it.
        record.response = htmlResponse(allocator, url, html) catch navigation_fetch.networkErrorResult(allocator, url) catch return endNavigation(record.navigables, record.id);
        return queueCommit(record);
    }
    if (navigate_steps.matchesAboutBlank(url)) {
        record.response = htmlResponse(allocator, url, "") catch navigation_fetch.networkErrorResult(allocator, url) catch return endNavigation(record.navigables, record.id);
        if (record.response) |*response| {
            if (!response.is_network_error) response.referrer = aboutBlankReferrer(record);
        }
        // Stated deviation ([ruling blank1-1], GH #212): a navigable's first
        // navigation to about:blank commits now, in the call (or task) that
        // navigates - beforeunload has run in navigate - not from the task
        // "attempt to populate the history entry's document" step 5 queues.
        // HTML has no such step (whatwg/html#6315 is unmerged); all three
        // browsers commit it synchronously: Chrome's renderer
        // (content/renderer/render_frame_impl.cc RenderFrameImpl::
        // BeginNavigation -> SynchronouslyCommitAboutBlankForBug778318,
        // crbug.com/40184245), Firefox (docshell/base/nsDocShell.cpp DoURILoad
        // -> ShouldDoInitialAboutBlankSyncLoad -> CompleteInitialAboutBlankLoad,
        // bug 543435, Firefox 148) and WebKit (Source/WebCore/loader/
        // PolicyChecker.cpp checkNavigationPolicy's isInitialEmptyDocumentLoad,
        // decided synchronously, then DocumentLoader.cpp maybeLoadEmpty). Golden
        // rule 2, mechanism by mechanism: `commitsSynchronously` has the
        // conditions.
        if (commitsSynchronously(record)) return commitPopulatedResponse(record.navigables, record.id, .synchronous);
        return queueCommit(record);
    }

    // Deviation, stated: a frame's navigation to a URL that two of its
    // ancestors already show, fragments excluded, is canceled here, as the
    // request would start - the frame keeps the document it has. HTML bounds
    // nesting only for an iframe's src attribute ("shared attribute
    // processing steps" step 3); a navigation script starts in a frame to its
    // own page's URL nests without end in the spec, and no load event above
    // it ever fires. This is Chromium's bound
    // (NavigationRequest::IsSelfReferentialURL, checked in WillStartRequest):
    // one level of self-reference is allowed, about: URLs and navigations
    // from the browser's UI are exempt. Gecko bounds the same pages by frame
    // depth instead (nsFrameLoader::CheckForRecursiveLoad, 10).
    // Chromium also exempts POST, which frame navigations here never are,
    // and checks each redirect's target too (WillRedirectRequest); the fetch
    // here follows redirects itself, so only the URL navigated to is checked.
    if (!record.browser_initiated and isSelfReferential(record.integration, url)) {
        return cancelSelfReferential(record);
    }

    const scheme = navigate_steps.schemeOf(url);
    if (std.mem.eql(u8, scheme, "http") or std.mem.eql(u8, scheme, "https")) {
        // "Create navigation params by fetching" step 10.2: the request's
        // destination is the navigable's container's local name.
        const container_kind: ?dom_module.navigables.ContainerKind = if (record.integration.iframe_element) |element_ptr|
            dom_module.navigables.containerKind(@ptrCast(@alignCast(element_ptr))) orelse .iframe
        else
            null;
        // Fetch "determine the network partition key" given the request's
        // reserved client: a child navigable's has its parent environment's
        // top-level origin ("create navigation params by fetching"), so the
        // container document's top-level site. A top-level navigation's
        // stays null (its key would follow each hop's URL): it bypasses the
        // partitioned stores, the HTTP cache among them.
        // A top-level traversable's (a popup's) reserved client is the
        // environment being created, whose top-level creation URL is the
        // URL navigated to and whose top-level origin is null: Fetch 2.7
        // step 2 takes that URL's origin, so the key is its site - redone at
        // each redirect to another origin, where step 21.2 makes a new
        // reserved client (`followManualRedirect`). Out of memory leaves it
        // null: the request then shares nothing.
        var partition_allocator: std.mem.Allocator = allocator;
        const partition_key: ?[]u8 = key: {
            const container_document = containerDocumentOf(record.integration) orelse
                break :key topLevelPartitionKey(allocator, url);
            const container_window = windowOfRealm(container_document.ctx) orelse break :key null;
            partition_allocator = container_window.ctx.allocator;
            break :key dom_module.global_settings.topLevelSiteOf(container_window) catch null;
        };
        defer if (partition_key) |key| partition_allocator.free(key);
        const request = navigation_fetch.navigationRequest(allocator, url, .{
            .destination = if (container_kind) |kind| switch (kind) {
                .iframe => .iframe,
                .frame => .frame,
                .object => .object,
                .embed => .embed,
            } else .document,
            .network_partition_key = partition_key,
            .mode = .navigate,
            .navigation_id = record.id,
            // Step 9: "If sourceSnapshotParams's has transient activation is
            // true, then set request's user-activation to true" (Fetch
            // Metadata sends Sec-Fetch-User: ?1 for it; Chrome and Firefox:
            // fetch/metadata/window-open.https.sub.html, generated/element-*).
            .user_activation = record.has_transient_activation,
            // The tab's user agent override, which the request copies.
            .user_agent_override = if (record.integration.browsing_context) |bc| html_module.user_agent_override.ofNavigable(bc) else .{},
            .request_headers = record.request_headers orelse &.{},
            // Step 3: redirect mode "manual" - the navigation follows each
            // redirect itself (step 21, `followManualRedirect`), so every
            // hop's request goes through main fetch and Handle Fetch.
            .redirect = .manual,
            // "Create navigation params by fetching" step 3: a POST
            // resource's request is a POST.
            .method = if (record.post_body != null) "POST" else "GET",
            // The navigable's cookie jar: a frame's top's, a popup's own
            // (its opener's).
            .cookie_jar = if (record.integration.browsing_context) |bc| bc.cookieJar() else null,
            // The Browser's network: its connections and TLS options.
            .network = networkOf(record.integration),
            // The request's referrer, referrer policy and policy container
            // (the source snapshot params'): main fetch step 8 gives a
            // request whose own policy is empty its container's.
            .referrer = record.referrer,
            .referrer_policy = record.referrer_policy,
            .policy_container = if (record.initiator_policy_container) |*container| container else null,
        }) catch {
            record.response = navigation_fetch.networkErrorResult(allocator, url) catch return endNavigation(record.navigables, record.id);
            return queueCommit(record);
        };
        // CSPEE §2.4 item 7: set the request header from the target snapshot.
        if (record.required_csp) |required| request.header_list.set("Sec-Required-CSP", required) catch {
            request.deinit();
            record.response = navigation_fetch.networkErrorResult(allocator, url) catch return endNavigation(record.navigables, record.id);
            return queueCommit(record);
        };
        // Main fetch steps 4 and 7 report the request's CSP violations to its
        // client's global (CSP 2.4.2). The record outlives the fetch: its
        // destroy terminates it.
        if (record.csp_reporter) |*reporter| request.csp_violation_reporter = reporter.reporter();
        request.prohibits_mixed_security_contexts = record.prohibits_mixed_security_contexts;
        request.client_has_cross_site_ancestor = record.client_has_cross_site_ancestor;
        // UIR 4.1 step 2.1: GET and POST form navigations both qualify.
        request.form_submission = record.csp_navigation_type == .form_submission;
        // "Create navigation params by fetching" step 3: the request's origin
        // is the document state's initiator origin - not "client", which on
        // this request reads every URL as same-origin: with it set, a POST
        // navigation sends Origin, a hop after a cross-origin redirect
        // serializes it as "null" (its redirect-taint), and a service
        // worker's copy of the hop keeps both (navigation-headers.https.html).
        // A navigation with no initiator (the user agent's own) keeps
        // "client".
        if (record.request_origin) |origin| request.setOrigin(origin) catch {
            request.deinit();
            record.response = navigation_fetch.networkErrorResult(allocator, url) catch return endNavigation(record.navigables, record.id);
            return queueCommit(record);
        };
        // "Create navigation params by fetching" steps 7-8: a traversal to the
        // entry the navigable is on is a reload - its document state's reload
        // pending - and the request's reload-navigation flag is set; any other
        // traversal goes to an entry whose document state was populated
        // before (ever populated: no entry is traversed to that never was),
        // and its history-navigation flag is set. (Chrome ships both flags as
        // Request.isReloadNavigation/isHistoryNavigation; Firefox and Safari
        // do not ship the attributes.)
        if (record.traversal_entry != 0) {
            if (record.traversal_entry == record.traversal_from) {
                request.reload_navigation = true;
                // A reload revalidates what it fetches: cache mode
                // "no-cache". No spec sets it; Chrome and Firefox do
                // (fetch-event.https.html "Service Worker responds to fetch
                // event with the correct cache types", wpt.fyi df642c4142:
                // Chrome 155 and Firefox 158 pass, Safari 27 fails) - golden
                // rule 2, the majority.
                request.cache_mode = .no_cache;
            } else {
                request.history_navigation = true;
            }
        }
        // "Create navigation params by fetching" step 3: "If
        // sourceSnapshotParams's fetch client is navigable's container
        // document's relevant settings object, then set request's initiator
        // type to navigable's container's local name" - only a navigation
        // the container started is reported to resource timing, to the
        // container document's global (its fetch client's).
        if (record.csp_reporter) |*source| if (source.liveGlobal()) |source_global| {
            if (record.integration.iframe_element) |element_ptr| {
                const container: *runtime.Instance = @ptrCast(@alignCast(element_ptr));
                if (container.ctx == source_global.ctx) {
                    record.timing_reporter = dom_module.performance_timeline.GuardedTimingReporter.forNavigation(source_global);
                    // Step 10.3: "set request's initiator type to navigable's
                    // container's local name".
                    request.initiator_type = switch (container_kind orelse .iframe) {
                        .iframe => .iframe,
                        .frame => .frame,
                        .object => .object,
                        .embed => .embed,
                    };
                    // The record's own reporter, at its fixed address.
                    if (record.timing_reporter) |*reporter| request.timing_reporter = reporter.reporter();
                }
            }
        };
        // Step 3's POST resource: "set request's body to documentResource's
        // request body" and "Content-Type" to its request content-type. The
        // body is the record's, borrowed for as long as the fetch runs.
        if (record.post_body) |body| {
            request.body = .{ .bytes = body };
            if (record.post_content_type) |content_type| {
                request.header_list.set("Content-Type", content_type) catch {
                    request.deinit();
                    record.response = navigation_fetch.networkErrorResult(allocator, url) catch return endNavigation(record.navigables, record.id);
                    return queueCommit(record);
                };
            }
        }
        // A form's multipart body with file-backed Files: read first, a
        // chunk per task, then the fetch starts with its bytes.
        if (record.post_lazy) |data| return readPostBody(record, request, data);
        startNetworkFetch(record, request);
        return;
    }

    // Everything else this engine can load without the network. Its request's
    // destination is the container's local name, or "document" for a
    // top-level traversable (a popup) - which scheme fetch "blob" reads: a
    // top-level navigation obtains its blob with no partition check.
    const destination: navigation_fetch.NavigationFetchOptions.Destination = if (record.integration.iframe_element) |element_ptr|
        switch (dom_module.navigables.containerKind(@ptrCast(@alignCast(element_ptr))) orelse .iframe) {
            .iframe => .iframe,
            .frame => .frame,
            .object => .object,
            .embed => .embed,
        }
    else
        .document;
    if (std.mem.eql(u8, scheme, "blob")) {
        // A blob: URL is fetched by Fetch (scheme fetch "blob") with the
        // request "create navigation params by fetching" step 3 makes: its
        // policy container the source snapshot params' - main fetch step 7
        // checks it (frame-src: 'self' does not match blob:) - and its
        // violations reported to the source document's global. Fetched now,
        // while the blob URL's entry is the one the navigation was given.
        // A frame's blob is obtained for its reserved environment, by its
        // storage key (`reservedBlobStorageKey`); a top-level navigation's
        // is not checked.
        //
        // Stated, the one fetch still made in the caller (lane life1): HTML
        // resolves the URL's blob URL entry when the URL is parsed and reads
        // it "in parallel". Reading it here, at the navigation's start, gives
        // the same bytes - a blob is immutable, and a URL revoked after the
        // navigation began still loads. Reading it from the navigation's task
        // needs the entry captured here (File API "resolve a blob URL"),
        // which scheme fetch then authorizes strictly by storage key; the
        // store's navigation lookup keeps its older comparison for a reserved
        // navigation client's key ("- -" identity, BlobURLStore.
        // legacyKeysEqual), which moves with streamnav's captured entries
        // (row 115 Q18).
        const blob_storage_key = if (destination == .document) null else reservedBlobStorageKey(allocator, record.integration, url) catch {
            record.response = navigation_fetch.networkErrorResult(allocator, url) catch return endNavigation(record.navigables, record.id);
            return queueCommit(record);
        };
        defer if (blob_storage_key) |key| allocator.free(key);
        const request = navigation_fetch.navigationRequest(allocator, url, .{
            .destination = destination,
            .mode = .navigate,
            .navigation_id = record.id,
            .redirect = .follow,
            // The blob URL store the entry is in: the Browser's.
            .blob_url_store = blobURLStoreOf(record.integration),
            .blob_storage_key = blob_storage_key,
            .user_agent_override = if (record.integration.browsing_context) |bc| html_module.user_agent_override.ofNavigable(bc) else .{},
            .request_headers = record.request_headers orelse &.{},
            .referrer = record.referrer,
            .referrer_policy = record.referrer_policy,
            .policy_container = if (record.initiator_policy_container) |*container| container else null,
        }) catch {
            record.response = navigation_fetch.networkErrorResult(allocator, url) catch return endNavigation(record.navigables, record.id);
            return queueCommit(record);
        };
        if (record.csp_reporter) |*reporter| request.csp_violation_reporter = reporter.reporter();
        record.response = navigation_fetch.fetchRequestNow(allocator, url, request) catch navigation_fetch.networkErrorResult(allocator, url) catch return endNavigation(record.navigables, record.id);
        return queueCommit(record);
    }
    // Navigate step 24.10: "attempt to populate the history entry's
    // document" runs in parallel - its fetch is not the caller's. data:,
    // file: and every other scheme this engine answers without the network
    // are fetched by the navigation's own task (`fetchWithoutNetwork`),
    // which then goes on as the queued "afterDocumentPopulated" steps do
    // (`runCommit`): the commit keeps the place in the queue it had when the
    // fetch was made here, and the caller never waits for a file read.
    // Chrome (a URLLoader in the network service, or the browser process's
    // file and data URL loaders), Firefox and Safari (their channels) load
    // each of these schemes asynchronously.
    queueNavigationTask(record.integration, record.id, &fetchWithoutNetwork);
}

/// Navigate step 24.10's fetch for a navigation `startFetch` gave no
/// network fetch (data:, file:, and the schemes Fetch answers with a
/// network error), from the navigation's own task: the response, then
/// runCommit's steps in the same task. Nothing when the navigation ended
/// before its task ran (a later navigation replaced it, its navigable went).
fn fetchWithoutNetwork(context: ?*anyopaque) void {
    const ticket = Ticket.of(context orelse return);
    if (navigationById(ticket.navigables, ticket.id)) |record| {
        if (record.response == null and isOngoing(record.integration, record.id)) fetchResourceWithoutNetwork(record);
    }
    // Redeems the ticket.
    runCommit(context);
}

/// `fetchWithoutNetwork`'s fetch: `record.response`, a network error when
/// the request cannot be made. Runs no script.
fn fetchResourceWithoutNetwork(record: *Navigation) void {
    const allocator = record.allocator;
    const url = record.url;
    const destination: navigation_fetch.NavigationFetchOptions.Destination = if (record.integration.iframe_element) |element_ptr|
        switch (dom_module.navigables.containerKind(@ptrCast(@alignCast(element_ptr))) orelse .iframe) {
            .iframe => .iframe,
            .frame => .frame,
            .object => .object,
            .embed => .embed,
        }
    else
        .document;
    // "Create navigation params by fetching" steps 3-21 for a scheme Fetch
    // answers without the network: the request step 3 makes, fetched by main
    // fetch - whose steps 4 and 7 report and enforce the initiator's CSP
    // (frame-src for a frame), and whose scheme fetch answers data: (the
    // data: URL processor; a URL it rejects is a network error) and file:
    // (file_fetch.zig: the file, with its extension's MIME type and its
    // Last-Modified). On the Browser's network context, so its observer hears
    // the request as it hears an http(s) one: DevTools' Network events for a
    // data: or file: document (Chrome 157: requestWillBeSent type Document,
    // requestId == loaderId, responseReceived with protocol "data"/"file",
    // loadingFinished; a data: URL the processor rejects, loadingFailed
    // net::ERR_INVALID_URL; a missing file, net::ERR_FILE_NOT_FOUND).
    // Only data: and file: go on the network context: any other scheme that
    // reaches here (about:config, one with no handler) is a network error,
    // which Chrome reports to no Network domain.
    // With no response (out of memory even for a network error), runCommit
    // ends the navigation.
    const scheme = navigate_steps.schemeOf(url);
    const observed = std.mem.eql(u8, scheme, "data") or std.mem.eql(u8, scheme, "file");
    const request = navigation_fetch.navigationRequest(allocator, url, .{
        .destination = destination,
        .mode = .navigate,
        .navigation_id = record.id,
        .redirect = .follow,
        .network = if (observed) networkOf(record.integration) else null,
        .user_agent_override = if (record.integration.browsing_context) |bc| html_module.user_agent_override.ofNavigable(bc) else .{},
        .request_headers = record.request_headers orelse &.{},
        .referrer = record.referrer,
        .referrer_policy = record.referrer_policy,
        .policy_container = if (record.initiator_policy_container) |*container| container else null,
    }) catch {
        record.response = navigation_fetch.networkErrorResult(allocator, url) catch null;
        return;
    };
    if (record.csp_reporter) |*reporter| request.csp_violation_reporter = reporter.reporter();
    // Step 3: the request's origin is the initiator's (as `startFetch`'s
    // http(s) request); a navigation with no initiator keeps "client".
    if (record.request_origin) |origin| request.setOrigin(origin) catch {
        request.deinit();
        record.response = navigation_fetch.networkErrorResult(allocator, url) catch null;
        return;
    };
    // Who may read a file: URL (scheme fetch "file"): a file: document's
    // navigation, or the browser's own. A web page's navigation of the host
    // page to one was refused before it started (`navigate`); a frame's or a
    // popup's is a network error here, as Blink's SecurityOrigin::CanDisplay
    // refuses a local URL to a page that cannot load local resources.
    request.local_file_access = record.local_file_access;
    record.response = navigation_fetch.fetchRequestNow(allocator, url, request) catch navigation_fetch.networkErrorResult(allocator, url) catch null;
}

/// Whether two or more of `integration`'s ancestor navigables show a
/// document whose URL equals `url` with fragments excluded. about: URLs
/// never do. A popup has no ancestors.
fn isSelfReferential(integration: *IFrameIntegration, url: []const u8) bool {
    if (std.mem.eql(u8, navigate_steps.schemeOf(url), "about")) return false;
    const container: *runtime.Instance = @ptrCast(@alignCast(integration.iframe_element orelse return false));
    const allocator = integration.allocator;
    var document = nodeDocumentOf(container);
    var found = false;
    var depth: usize = 0;
    while (document) |doc| : (depth += 1) {
        if (depth > 64) return false;
        const doc_url = documentUrlOf(doc, allocator) catch return false;
        defer allocator.free(doc_url);
        if (navigate_steps.equalsExcludingFragments(doc_url, url)) {
            if (found) return true;
            found = true;
        }
        const window = (interfaces.Document.get_defaultView(doc) catch null) orelse return false;
        const parent_container = dom_module.navigable_container.of(window) orelse return false;
        document = nodeDocumentOf(parent_container);
    }
    return false;
}

/// A self-referential navigation canceled before its request: no document,
/// as for a 204 - the navigation ends, and with it the delay it put on the
/// container document's load event.
fn cancelSelfReferential(record: *Navigation) void {
    const integration = record.integration;
    log.debug("[navigation] canceled a self-referential frame navigation to {s}", .{record.url});
    if (isOngoing(integration, record.id)) integration.ongoing_navigation = .none;
    // A policy refused it before its request: blocked ([ruling capi1-13],
    // GitHub #532), after its `started`.
    endNavigationFor(record.navigables, record.id, .blocked);
    endLoadDelay(integration);
}

/// html_core.navigation.observer: navigation `id` of `integration` was
/// refused before it started - by navigate step 12's "allowed to perform a
/// navigation or history update", or as a web page's navigation to a file:
/// URL - so the observer, which never heard it started, hears it aborted,
/// blocked, and nothing more: its navigable never started loading, so no
/// `stopped_loading` follows. HTML's own precedent: step 12 invokes
/// WebDriver BiDi navigation failed for a navigation BiDi never heard
/// started (step 18) ([ruling capi1-13], GitHub #532).
fn reportBlockedBeforeStart(integration: *IFrameIntegration, id: u64) void {
    const bc = integration.browsing_context orelse return;
    observer.notify(integration.navigables, .{ .navigable_id = bc.id, .navigation_id = id, .event = .{ .aborted = .{ .reason = .blocked } } });
}

/// A response made of `html`, as a fetch would have answered it.
fn htmlResponse(allocator: std.mem.Allocator, url: []const u8, html: []const u8) !navigation_fetch.NavigationFetchResult {
    var result = navigation_fetch.NavigationFetchResult.init(allocator);
    errdefer result.deinit();
    result.final_url = try allocator.dupe(u8, url);
    result.content_type = try allocator.dupe(u8, "text/html;charset=utf-8");
    result.body = try allocator.dupe(u8, html);
    result.status = 200;
    result.ok = true;
    result.is_network_error = false;
    return result;
}

/// Whether the navigation that started a fetch is still there to hear it:
/// its record, and the realm of its navigable. A page torn down with the
/// fetch in flight retires its contexts, and Fetch's "terminate a fetch
/// group" ends the fetch at the next sweep.
fn fetchAlive(context: *anyopaque) bool {
    const ticket = Ticket.of(context);
    const record = navigationById(ticket.navigables, ticket.id) orelse return false;
    const ctx = navigableContext(record.integration) orelse return false;
    return ctx.engine_ctx != null;
}

/// The fetch was terminated because its navigation's realm went: the
/// navigation ends with it.
fn fetchGone(context: *anyopaque) void {
    // The fetch's last word: its ticket goes.
    const ticket = Ticket.of(context);
    const list = ticket.navigables;
    const id = ticket.id;
    ticket.destroy();
    const record = navigationById(list, id) orelse return;
    record.fetch = null;
    endNavigation(list, id);
}

/// After `fetchDone`, the fetch is entirely over (AsyncFetch.Client
/// `finished`, its last word): its ticket goes. The navigation heard all it
/// needed at `done`.
fn fetchFinished(context: *anyopaque) void {
    Ticket.of(context).destroy();
}

/// The navigation fetch answered (from the event loop's network step), at
/// the response's headers: keep the response and queue the task that commits
/// it. An HTML document's response is committed with its body still arriving
/// - the document's parser reads the rest as it comes (HTML 7.5.1 "load an
/// HTML document"); every other response is committed whole, once its body
/// has arrived (`bodyArrived`), as before.
fn fetchDone(context: *anyopaque, outcome: fetch_mod.algorithms.FetchError!fetch_mod.algorithms.FetchResult) void {
    // The ticket stays the fetch's: its `gone` or `finished` comes later.
    const ticket = Ticket.of(context);
    const id = ticket.id;
    var result = outcome catch null;
    defer if (result) |*r| r.deinit();
    const record = navigationById(ticket.navigables, id) orelse return;
    // "Create navigation params by fetching" step 21: a redirect the
    // navigation follows by hand goes on to its next hop. Its response goes
    // first: its body may still be arriving through its pipe, and letting the
    // pipe go once the next hop's transfer has started would stop that
    // transfer instead (AsyncFetch.stopProducing cancels the fetch's current
    // one).
    if (record.fetch) |f| if (result != null and f.hasNextManualRedirect()) {
        // Steps 21.9-21.12 for the redirect response, read before it goes.
        const sandbox_error = enforceRedirectHop(record, f, &result.?);
        result.?.deinit();
        result = null;
        if (sandbox_error) {
            // 21.12.3: "set response to an appropriate network error and
            // break". AsyncFetch's pump permits termination from done; f is
            // not read after it (followManualRedirect's CSP block does the
            // same).
            record.fetch = null;
            terminateFetch(f);
            record.coop_sandbox_error_at_hop = true;
            record.response = navigation_fetch.networkErrorResult(record.allocator, record.url) catch return endNavigation(record.navigables, record.id);
            return queueCommit(record);
        }
        return followManualRedirect(record, f);
    };
    // "Create and initialize a Document object" step 3: creationURL is the
    // request's current URL - the last hop's - not the response's URL: a
    // service worker's response fetched from another URL still makes the
    // document of the URL navigated to (navigation-redirect.https.html,
    // "SW-fetched response from different URL"). Every other response's URL
    // is that URL already.
    const current_url: ?[]u8 = if (record.fetch) |f| record.allocator.dupe(u8, f.requestCurrentUrl()) catch null else null;
    defer if (current_url) |u| record.allocator.free(u);
    const handle = record.fetch;
    record.fetch = null;
    // A body that has all arrived already - with the headers, or failed - is
    // settled as AsyncFetch.start's settleCollected would have: its bytes,
    // or a network error in place of the response. Out of memory, a network
    // error.
    if (result) |*r| if (!navigation_fetch.bodyArriving(r.response)) {
        navigation_fetch.settleBody(r) catch {
            r.deinit();
            result = null;
        };
    };
    if (result) |*r| if (navigation_fetch.bodyArriving(r.response)) {
        if (!streamsIntoDocument(record.integration, r.response)) {
            // Committed whole: the result waits for its body.
            var waiting = navigation_fetch.NavigationFetchResult.init(record.allocator);
            waiting.arriving = navigation_fetch.ArrivingResponse.create(record.allocator, r.*, current_url, .{ .context = record, .notify = &bodyProgress }) catch null;
            if (waiting.arriving != null) {
                result = null;
                record.response = waiting;
                return;
            }
            waiting.deinit();
            // Out of memory: committed as it is, with the bytes that came.
        } else if (handle) |f| {
            respond(record, r, current_url, f);
            return;
        }
    };
    if (result) |*r| respond(record, r, current_url, null) else respond(record, null, current_url, null);
}

/// The navigation's response from `result` (null: none), whose fetch's
/// request ended at `current_url`: kept in the record, and the task that
/// commits it queued. `streaming`, the fetch, when the response's body is
/// still arriving and the document is parsed as it does: the body, and the
/// rest of the fetch's life, go with the response to the document's parser.
fn respond(record: *Navigation, result: ?*fetch_mod.algorithms.FetchResult, current_url: ?[]const u8, streaming: ?*fetch_mod.algorithms.AsyncFetch) void {
    const id = record.id;
    record.response = if (result) |r|
        navigation_fetch.resultFromResponse(record.allocator, record.url, r.response) catch null
    else
        null;
    if (record.response) |*response| if (current_url) |url| if (!response.is_network_error and !std.mem.eql(u8, response.final_url, url)) {
        if (record.allocator.dupe(u8, url)) |owned| {
            if (response.final_url.len > 0) record.allocator.free(response.final_url);
            response.final_url = owned;
        } else |_| {}
    };
    // The request's referrer as main fetch left it, for the new document.
    if (record.response) |*response| {
        if (result) |r| {
            if (r.referrer) |referrer| response.referrer = record.allocator.dupe(u8, referrer) catch null;
        }
    }
    // The fetch's timing info goes with the response, for the new document's
    // navigation timing entry (its redirect count: the URLs past the first).
    if (record.response) |*response| {
        if (result) |r| {
            response.timing = .{
                .timing_info = r.timing_info,
                // A cross-origin redirect makes the count 0 (HTML "create
                // navigation params by fetching").
                .redirect_count = if (response.has_cross_origin_redirects) 0 else @intCast(@min(r.response.url_list.items.len -| 1, std.math.maxInt(u16))),
                .response_status = r.response.status,
                .content_encoding = r.response.body_info.content_encoding,
                // Navigation Timing's transferSize reads it: a response the
                // HTTP cache served (a <link rel=prefetch>'s) is "local".
                .cache_state = switch (r.response.cache_state) {
                    .empty => "",
                    .local => "local",
                    .validated => "validated",
                },
            };
            r.timing_info = fetch_mod.internal.FetchTimingInfo.init(r.timing_info.allocator);
        }
    }
    // Whether the container document's resource timing entry is this
    // fetch's report (`decideNavigationTiming`) - decided before the body
    // and its fetch move on, as the reporter is copied with them.
    decideNavigationTiming(record, result);
    // The body still arriving moves to the response, and the fetch with it:
    // from here the body's holder - the navigation, then the document's
    // parser - decides how long the fetch goes on. Out of memory, the
    // document is the bytes that came.
    if (streaming) |f| if (record.response) |*response| if (result) |r| {
        if (streamBody(record, response, r, f)) |_| {} else |_| {}
    };
    if (record.response == null) {
        record.response = navigation_fetch.networkErrorResult(record.allocator, record.url) catch return endNavigation(record.navigables, id);
    }
    queueCommit(record);
}

/// Move `result`'s arriving body, and its fetch `f`, into `response`.
fn streamBody(record: *Navigation, response: *navigation_fetch.NavigationFetchResult, result: *fetch_mod.algorithms.FetchResult, f: *fetch_mod.algorithms.AsyncFetch) !void {
    const body = result.response.body orelse return;
    const pipe = body.pipe orelse return;
    // The body's holder until the parser takes it: a ticket the body keeps
    // (`StreamedHold`, its `kept`) and lets go when it is released.
    const hold = try StreamedHold.create(record.allocator, record.navigables, record.id);
    const streamed = navigation_fetch.StreamedBody.create(record.allocator, pipe, .{ .context = &hold.ticket, .alive = &fetchAlive }) catch |err| {
        hold.release();
        return err;
    };
    const handoff = navigation_fetch.BodyHandoff.create(record.allocator, streamed) catch |err| {
        // The pipe stays the response's: freeing it stops the transfer.
        record.allocator.destroy(streamed);
        hold.release();
        return err;
    };
    // The fetch now outlives this record, whose reporters its request
    // borrowed. A timing reporter is still needed at the body's end (Fetch's
    // report timing steps): a copy the body keeps takes its place. The CSP
    // checks that report through the record's are all behind it - they run
    // before the response is handed over.
    const request = f.job.request;
    request.csp_violation_reporter = null;
    if (record.timing_reporter) |reporter| {
        const kept = KeptTimingReporter.create(record.allocator, reporter) catch |err| {
            handoff.destroyEmpty();
            record.allocator.destroy(streamed);
            hold.release();
            return err;
        };
        request.timing_reporter = kept.reporter.reporter();
        hold.timing = kept;
    }
    // Released with the body - once no fetch can reach it any more: the
    // timing reporter, and the holder's ticket.
    streamed.kept = .{ .context = hold, .release = &StreamedHold.releaseKept };
    // The response's body no longer reads it: its deinit leaves it.
    body.pipe = null;
    // The fetch takes the body as its client: the navigation's client, and
    // its ticket, go.
    releaseFetchClient(f);
    streamed.adopt(f);
    response.body_stream = handoff;
}

/// What a navigation's streamed body keeps until it is released
/// (`StreamedBody.kept`, released once no fetch can reach the body): the
/// ticket its holder's `alive` reads (`fetchAlive`) - the navigation's, until
/// the document's parser takes the body (`handTo`) - and the timing
/// reporter the fetch reports the body's end with, if the navigation had
/// one.
const StreamedHold = struct {
    allocator: std.mem.Allocator,
    ticket: Ticket,
    timing: ?*KeptTimingReporter = null,

    fn create(allocator: std.mem.Allocator, navigables: *Navigables, id: u64) !*StreamedHold {
        const self = try allocator.create(StreamedHold);
        self.* = .{ .allocator = allocator, .ticket = .{ .allocator = allocator, .navigables = navigables, .id = id } };
        return self;
    }

    fn release(self: *StreamedHold) void {
        if (self.timing) |kept| KeptTimingReporter.release(kept);
        self.allocator.destroy(self);
    }

    fn releaseKept(context: *anyopaque) void {
        const self: *StreamedHold = @ptrCast(@alignCast(context));
        self.release();
    }
};

/// A navigation's timing reporter, kept by its streamed body for as long as
/// the fetch may report the body's end (`StreamedHold`).
const KeptTimingReporter = struct {
    allocator: std.mem.Allocator,
    reporter: dom_module.performance_timeline.GuardedTimingReporter,

    fn create(allocator: std.mem.Allocator, reporter: dom_module.performance_timeline.GuardedTimingReporter) !*KeptTimingReporter {
        const self = try allocator.create(KeptTimingReporter);
        // Decided before the body moved (`respond`): the record's reporter
        // holds no report, and the copy owns none.
        var copy = reporter;
        copy.held = null;
        self.* = .{ .allocator = allocator, .reporter = copy };
        return self;
    }

    fn release(context: *anyopaque) void {
        const self: *KeptTimingReporter = @ptrCast(@alignCast(context));
        self.allocator.destroy(self);
    }
};

/// Whether the document `response` makes is an HTML document that is parsed
/// as its body arrives (HTML 7.5.1 "load an HTML document"): a response that
/// makes a document - not a network error, no 204/205, nothing handed to
/// external software or downloaded - whose computed type is HTML. Everything
/// else is committed whole, as before.
fn streamsIntoDocument(integration: *IFrameIntegration, response: *fetch_mod.internal.InternalResponse) bool {
    if (response.response_type == .@"error") return false;
    if (!navigation_fetch.shouldNavigationProceed(response.status)) return false;
    // A download, or a disposition it could be: committed whole, as before.
    const disposition = response.header_list.get(integration.allocator, "Content-Disposition") catch return false;
    if (disposition) |value| {
        integration.allocator.free(value);
        return false;
    }
    const content_type = navigation_fetch.extractedContentType(integration.allocator, &response.header_list) catch return false;
    defer if (content_type) |value| integration.allocator.free(value);
    const document_type = html_module.navigation.document_type;
    const computed = document_type.essence(integration.allocator, content_type orelse "text/html") catch return false;
    defer integration.allocator.free(computed);
    return document_type.classify(computed) == .html;
}

/// A response committed whole hears its body's progress (from the network's
/// turn of the loop, inside the body's producer: nothing is released here).
/// Once the body has arrived, the task that goes on with it is queued.
fn bodyProgress(context: *anyopaque) void {
    // The record itself: its arriving response is its own (record.response),
    // whose take and destroy clear this consumer before the record goes.
    const record: *Navigation = @ptrCast(@alignCast(context));
    const id = record.id;
    const response = if (record.response) |*r| r else return;
    const arriving = response.arriving orelse return;
    if (arriving.queued or !arriving.arrived()) return;
    arriving.queued = true;
    queueNavigationTask(record.integration, id, &bodyArrived);
}

/// The body of a response committed whole has arrived: the navigation goes on
/// as it did when the fetch handed over its response with all of its body
/// (`AsyncFetch.start`).
fn bodyArrived(context: ?*anyopaque) void {
    const task = Ticket.redeem(context) orelse return;
    const id = task.id;
    const record = navigationById(task.navigables, id) orelse return;
    const waiting = if (record.response) |*r| r else return;
    const arriving = waiting.arriving orelse return;
    waiting.arriving = null;
    var taken = arriving.take();
    defer taken.result.deinit();
    defer if (taken.current_url) |u| record.allocator.free(u);
    waiting.deinit();
    record.response = null;
    // As AsyncFetch.start's settleCollected: the bytes, or a network error
    // for a body that failed. Out of memory, the bytes that came.
    navigation_fetch.settleBody(&taken.result) catch {};
    respond(record, &taken.result, taken.current_url, null);
}

/// CSP 4.2.4 over the navigation initiator's policy snapshot. The original
/// request URL is reported; the current hop is matched. No policy: no work.
fn navigationBlockedByCSP(record: *Navigation, current_url: []const u8, redirect_count: u32) bool {
    const container = if (record.initiator_policy_container) |*c| c else return false;
    if (container.csp_list.isEmpty()) return false;
    const reporter = if (record.csp_reporter) |*r| r.reporter() else null;
    var request = @import("csp").navigation_check.NavigationRequest.ofSerialized(current_url);
    request.original_url = record.url;
    request.redirect_count = redirect_count;
    return @import("csp").navigation_check.preNavigationChecks(&container.csp_list, request, record.csp_navigation_type, reporter) == .blocked;
}

/// HTML "create navigation params by fetching" steps 21.14-21.21 for a
/// redirect response the fetch handed over (redirect mode "manual"), then -
/// for the next turn of the loop - steps 21.1-21.2 and 21.6: a hop to
/// another origin than the reserved client's creation URL's discards that
/// client and reserves a new one for the new URL, and the fetch processes
/// the next manual redirect, through main fetch (its CSP, mixed content and
/// integrity checks, as a redirect fetch follows itself) and Handle Fetch.
/// A location that is failure, or not HTTP(S), ends the fetch with a network
/// error there (step 23: "redirects to fetch scheme URLs that aren't HTTP(S)
/// are treated like network errors"; a non-fetch scheme's navigation params
/// are not made - stated, as before).
/// "Create navigation params by fetching" steps 21.9-21.12 for a redirect
/// response `r` of a top-level traversable's navigation - the response
/// handed over before the next hop starts; HTML runs them for every
/// response of the loop, not only the last: its navigation params' policy
/// container (21.9), finalSandboxFlags (21.10), its origin (21.11 -
/// "response's URL will be the URL that led to the redirect"), and its
/// opener policy enforced against the navigation's current result
/// (21.12.1-2, `enforceResponseOpenerPolicy`, with its reports). True when
/// step 21.12.3 makes the response a network error, counted on the target
/// snapshot's sandboxing flags as for the last response
/// (`sandboxedOpenerPolicyBlocks` says why). A child navigable has no step
/// 21.12. Out of memory decides nothing: the redirect is followed.
///
/// The browsers enforce each redirect the same way: Chromium's
/// NavigationRequest::OnRequestRedirected calls
/// CrossOriginOpenerPolicyStatus::EnforceCOOP for the redirect response, as
/// OnResponseStarted does for the last, and its SanitizeResponse refuses a
/// sandboxed hop; WebKit's DocumentLoader::willSendRequest runs
/// doCrossOriginOpenerHandlingOfResponse for each redirect response.
/// popup-redirect-same-origin-allow-popups.https.html and both
/// *-reporting/reporting-redirect-with-same-origin-allow-popups files:
/// C157 2/2, F159 0/2, S27.2 2/2 each (wpt.fyi 94f58d592d). Step 21.12.3 at
/// a hop is the step Crane already takes for the last response, Chrome's
/// behaviour (coop-sandbox-redirects-cuts-opener.https.html C157 2/2,
/// F159 0/2, S27.2 0/2, as coop-sandbox-cuts-opener.https.html is for the
/// last response: runCommit says why).
fn enforceRedirectHop(record: *Navigation, f: *fetch_mod.algorithms.AsyncFetch, r: *const fetch_mod.algorithms.FetchResult) bool {
    const integration = record.integration;
    const browsing_context = integration.browsing_context orelse return false;
    if (browsing_context.parent != null) return false;
    const allocator = record.allocator;
    var hop = navigation_fetch.resultFromResponse(allocator, record.url, r.response) catch return false;
    defer hop.deinit();
    const hop_url = if (hop.final_url.len > 0) hop.final_url else record.url;
    // 21.9. responsePolicyContainer, with the hop's opener policy (21.12.1)
    // and Reporting-Endpoints.
    var container = navigationParamsPolicyContainer(integration, record, &hop) catch return false;
    defer container.deinit();
    // 21.10. finalSandboxFlags.
    const flags = record.target_sandboxing_flags.unionWith(sandboxing.cspDerivedSandboxingFlags(&container.csp_list));
    // 21.11. responseOrigin: "determining the origin" given the response's
    // URL, finalSandboxFlags and the initiator origin.
    const origin: []u8 = if (flags.origin)
        allocator.dupe(u8, "null") catch return false
    else
        navigationParamsOrigin(integration, flags, hop_url, if (record.srcdoc == null) record.initiator_origin else null, allocator) catch return false;
    defer allocator.free(origin);
    // 21.12.2, with "request's referrer" as main fetch left it for this hop.
    const referrer: ?[]const u8 = switch (f.job.request.referrer) {
        .url => |url| url,
        .no_referrer, .client => null,
    };
    _ = enforceResponseOpenerPolicy(integration, record, &container, hop_url, origin, referrer);
    // 21.12.3.
    return sandboxedOpenerPolicyBlocks(integration, record, &hop);
}

fn followManualRedirect(record: *Navigation, f: *fetch_mod.algorithms.AsyncFetch) void {
    // 21.14. locationURL.
    if (f.nextManualRedirectUrl()) |location| {
        // The next iteration's 21.3 precedes processNextManualRedirect.
        // CSP source matching distinguishes zero from nonzero redirects;
        // no additional navigation-owned counter is needed for this check.
        if (navigationBlockedByCSP(record, location, 1)) {
            // AsyncFetch's pump expressly permits termination from done;
            // fetchDone owns the delivered response separately. Do not read
            // f or location (borrowed from it) after terminate.
            record.fetch = null;
            terminateFetch(f);
            record.response = navigation_fetch.networkErrorResult(record.allocator, record.url) catch return endNavigation(record.navigables, record.id);
            return queueCommit(record);
        }
        const scheme = navigate_steps.schemeOf(location);
        const http = std.mem.eql(u8, scheme, "http") or std.mem.eql(u8, scheme, "https");
        // A top-level traversable's next hop is fetched for the reserved
        // client its URL gets (21.2): its network partition key is that
        // URL's site (Fetch 2.7 step 2, as at the first request). A child
        // navigable's stays its container's top-level site.
        if (http and record.integration.iframe_element == null) {
            const request = f.job.request;
            if (request.network_partition_key) |old| request.allocator.free(old);
            request.network_partition_key = topLevelPartitionKey(request.allocator, location);
        }
        // 21.1. Another origin than the reserved client's creation URL's.
        if (http) if (record.reserved_url) |reserved_url| {
            const same = fetch_mod.internal.origins.sameOrigin(record.allocator, reserved_url, location) catch false;
            if (!same) {
                // 21.1.1-21.1.2. The environment discarding steps.
                dom_module.service_worker_clients.release(record.reserved_client);
                record.reserved_client = null;
                record.allocator.free(reserved_url);
                record.reserved_url = null;
                // 21.2. A new reserved client, for the new URL.
                if (reservesClient(record)) if (navigationRealmOf(record.integration)) |creator| {
                    record.reserved_client = dom_module.service_worker_clients.reserve(creator, .window, location);
                    if (record.reserved_client != null) record.reserved_url = record.allocator.dupe(u8, location) catch null;
                };
            }
        };
    }
    // 21.6. Process the next manual redirect.
    f.processNextManualRedirect(record.reserved_client, dom_module.service_worker_clients.routeOfReserved(record.reserved_client));
}

/// The step that ends a navigation with a response: HTML "attempt to
/// populate the history entry's document" step 5, then "finalize a
/// cross-document navigation" and the history step it applies. Unload the
/// active document and its descendants, then create the new document, make
/// it active, and load it. Between tasks for a top-level push or replace,
/// whose unload and activation wait for a task of their own
/// (`queueNavigationTask` states the deviation: [ruling busynav1-3]); a
/// task where it commits itself (`queueCommit`).
fn runCommit(context: ?*anyopaque) void {
    const task = Ticket.redeem(context) orelse return;
    commitPopulatedResponse(task.navigables, task.id, .queued);
}

/// How `commitPopulatedResponse` was reached: from the task "attempt to
/// populate the history entry's document" step 5 queues (`runCommit`), or
/// at once, by a navigable's first navigation to about:blank
/// (`commitsSynchronously`, [ruling blank1-1]).
const CommitMode = enum { queued, synchronous };

/// The steps of navigation `id`'s populated response, from "attempt to
/// populate the history entry's document" step 5.1 to the commit.
fn commitPopulatedResponse(navigables: *Navigables, id: u64, mode: CommitMode) void {
    // This is the task "attempt to populate the history entry's document"
    // step 5 queues, and its step 5.1 comes next: "If navigable's ongoing
    // navigation no longer equals navigationId, then run completionSteps and
    // abort these steps." What changes the ongoing navigation under a
    // navigation is a traversal - "apply the history step" step 8.4, on the
    // session history traversal queue, which the spec runs in parallel: a
    // traversal appended before this task ran has set it by now. Crane runs
    // that queue from service tasks on this loop, one item a task, and this
    // task can be queued ahead of them (a response that needs no network -
    // about:blank, srcdoc, blob: - has it queued inside navigate) or between
    // two of them (lane nr1's trace: history.back() behind one fragment
    // navigation's finalize steps; the response was read by the network
    // step that followed the script's task, 0.4 ms after the navigation
    // started, so its task was queued behind the finalize's service task
    // and ahead of the traversal's; it marked the navigation committing
    // before the traversal's steps began, and the navigation committed).
    // So the queue catches up first; then the check reads what the spec's
    // reads.
    //
    // Golden rule 2: Chrome and Safari stop the navigation in each of these
    // cases, Firefox in none - html/browsers/browsing-the-web/
    // overlapping-navigations-and-traversals/cross-document-nav-same-
    // document-traversal.html, wpt.fyi fa649586f3: Chrome 157 1/1, Firefox
    // 160 0/1, Safari 27.2 1/1; tests/wpt/crane/nr1-same-document-back-
    // stops-cross-document-nav.html (the response made to arrive before the
    // next task, back() behind two fragment navigations, a blob: URL), run
    // in the three browsers on 2026-11-16: Chrome 4/4, Firefox 0/4, Safari
    // 4/4. In Chromium the browser process takes the renderer's two messages
    // in the order they were sent - the navigation's start, then
    // history.back() - and the history navigation's request replaces the
    // frame's request that is not yet ready to commit
    // (content/browser/renderer_host/navigation_controller_impl.cc
    // GoToOffsetFromRenderer -> GoToIndex -> NavigateToExistingPendingEntry,
    // navigator.cc Navigator::Navigate, frame_tree_node.cc
    // FrameTreeNode::TakeNavigationRequest, which resets the request the
    // node held), whatever the network has answered meanwhile.
    //
    // Not "navigate to a javascript: URL", whose step 2 reads the ongoing
    // navigation from a queued task the same way: there the browsers split,
    // and two of three run the script after a history.back() that followed
    // it (the same run, a fifth case: Chrome and Firefox ran it, Safari did
    // not), as Crane does.
    //
    // The caught-up steps may run script (a traversal's beforeunload and
    // navigate events) and end this navigation, its navigable or its
    // traversable: nothing is held across them, and the record is looked up
    // after.
    //
    // A synchronous commit has nothing to catch up: it is taken only while
    // its traversable's queue has nothing in it (`commitsSynchronously`).
    if (mode == .queued) if (navigationById(navigables, id)) |waiting| {
        if (waiting.integration.browsing_context) |bc| html_core.navigation.apply_history_step.catchUp(bc);
    };
    const record: *Navigation = @ptrCast(@alignCast(navigables.takeNavigation(id) orelse return));
    // Handed to the traversal queue below, it is the queue's job's to end.
    var handed_over = false;
    defer if (!handed_over) record.destroy();
    const integration = record.integration;
    if (!isOngoing(integration, record.id)) return;
    const response = if (record.response) |*r| r else return;

    // HTML "navigate" step 23's process the navigation response: "if should
    // navigation response to navigation request of type in target be blocked
    // by Content Security Policy? returns "Blocked"", the response is a
    // network error - the frame shows an error document, of an opaque
    // origin, and its load event still fires.
    if (frameAncestorsBlock(integration, record, response) or requiredCSPBlocks(integration, record, response)) {
        response.deinit();
        record.response = navigation_fetch.networkErrorResult(integration.allocator, record.url) catch null;
        if (record.response == null) {
            integration.ongoing_navigation = .none;
            return endLoadDelay(integration);
        }
    }
    // Cross-origin isolation: a child navigable's response its parent's
    // embedder policy refuses ("create navigation params by fetching" step
    // 21.13 and "attempt to populate the history entry's document" step 4),
    // and a sandboxed response with an opener policy (step 21.12.3), are
    // network errors too.
    // HTML's order: step 21.12.2 enforces the response's opener policy
    // before step 21.12.3 makes a sandboxed one a network error, so the
    // network error's document still takes the switch the response asked
    // for - a sandboxed popup's opener is cut (Chrome follows it:
    // coop-sandbox-cuts-opener.https.html C157 2/2, F159 0/2, S27.2 0/2 at
    // wpt.fyi 1eecaa0c30). Decided, with its reports, before the response
    // is replaced.
    const sandbox_blocks = sandboxedOpenerPolicyBlocks(integration, record, response);
    const sandbox_error_switch = if (sandbox_blocks) openerPolicySwitchBeforeSandboxError(integration, record, response) else null;
    if (embedderPolicyBlocks(integration, record, response) or sandbox_blocks) {
        response.deinit();
        record.response = navigation_fetch.networkErrorResult(integration.allocator, record.url) catch null;
        if (record.response == null) {
            integration.ongoing_navigation = .none;
            return endLoadDelay(integration);
        }
    }
    // HTML "attempt to populate the history entry's document" step 5.4
    // (after CSP and COEP, before Content-Disposition: attachment and 204/205):
    // "check a navigation response's adherence to `X-Frame-Options`".
    if (xFrameOptionsBlocks(integration, record, response)) {
        response.deinit();
        record.response = navigation_fetch.networkErrorResult(integration.allocator, record.url) catch null;
        if (record.response == null) {
            integration.ongoing_navigation = .none;
            return endLoadDelay(integration);
        }
    }

    // A 204, a 205 or a download commits no document: the navigable keeps
    // the one it has, and no load event is owed. Decided before anything is
    // unloaded.
    if (!integration.responseMakesDocument(response)) {
        reportReadyToCommit(record, response, if (response.status == 204 or response.status == 205) .no_document else .download);
        // For a traversal, HTML "apply the history step" step 12.8's
        // afterDocumentPopulated step 1: no document, so the change is
        // update-only - the navigable's active session history entry (and
        // the navigation API's current entry) stays the one it displays,
        // though the traversal moved the traversable's step
        // (navigation-methods/return-value/back-204-205-download.html: 3/3
        // in Chrome 155, Firefox 158 and Safari 27).
        if (record.traversal_entry != 0 and record.traversal_entry != record.traversal_from) keepDisplayedEntry(integration, record.traversal_from);
        integration.ongoing_navigation = .none;
        endLoadDelay(integration);
        return;
    }

    // "Create navigation params by fetching" steps 21.9-21.11 (and "create
    // navigation params from a srcdoc resource" steps 4-6): navigationParams's
    // policy container, and its final sandboxing flag set - "the union of
    // targetSnapshotParams's sandboxing flags and policyContainer's CSP
    // list's CSP-derived sandboxing flags". Decided before anything unloads:
    // with the sandboxed origin browsing context flag the new document's
    // origin is a new opaque one ("determining the origin" step 1), which
    // the pageswap event names and the new document's Window is chosen by.
    // A network error's document is "inline content that doesn't have a
    // DOM", whose final sandboxing flag set is empty.
    //
    // Both fail closed: a document whose policy container could not be made
    // is not made, and the navigable keeps its active document, as for a
    // response that makes none (above). The container used to be null on
    // out of memory, and the new document kept the empty one it was created
    // with - no CSP, no CSP-derived sandboxing flags.
    var params_container: ?fetch_mod.internal.PolicyContainer = navigationParamsPolicyContainer(integration, record, response) catch |err| {
        log.warn("[navigation] no policy container for {s}: {s}", .{ record.url, @errorName(err) });
        integration.ongoing_navigation = .none;
        endLoadDelay(integration);
        return;
    };
    var params_container_taken = false;
    defer if (!params_container_taken) {
        if (params_container) |*container| container.deinit();
    };
    // "Populate a session history entry" step 7.2.3: a document whose URL
    // requires storing the policy container in history has its document
    // state keep a clone (commitInRealm records it) - made here, before
    // anything unloads, so that a clone that cannot be made stops the
    // navigation as above. A missing one let a later traversal to the entry
    // compute its container afresh: a new, empty one for about: and blob:.
    if (params_container) |*container| {
        const response_url = if (response.final_url.len > 0) response.final_url else record.url;
        if (navigate_steps.requiresStoringPolicyContainerInHistory(response_url)) {
            record.history_policy_container = container.clone(integration.allocator) catch |err| {
                log.warn("[navigation] no history policy container for {s}: {s}", .{ record.url, @errorName(err) });
                integration.ongoing_navigation = .none;
                endLoadDelay(integration);
                return;
            };
        }
    }
    // The inline PDF viewer document's navigationParams have "an empty set"
    // too (HTML 7.5.7 step 4).
    record.final_sandboxing_flags = if (response.is_network_error or integration.responseIsPdfViewer(response)) .empty else record.target_sandboxing_flags.unionWith(
        if (params_container) |*container| sandboxing.cspDerivedSandboxingFlags(&container.csp_list) else .empty,
    );
    // Step 21.12.2 for a top-level traversable's last response: whether its
    // opener policy needs a browsing context group switch, against the
    // result the redirect hops before it left (or the active document's),
    // read before that document unloads. A redirect hop's step 21.12.3
    // network error commits with the switch that hop's enforcement left.
    const group_switch = if (record.coop_sandbox_error_at_hop) hopSandboxErrorSwitch(record) else if (sandbox_blocks) sandbox_error_switch else if (params_container) |*container| openerPolicySwitch(integration, record, response, container) else null;
    record.params_container = params_container;
    params_container_taken = true;
    record.group_switch = group_switch;

    // Ready to commit: the response is decided and nothing has unloaded yet
    // (Chrome's NavigationRequest::ReadyToCommitNavigation, which answers
    // Page.navigate before the commit's frameNavigated).
    reportReadyToCommit(record, response, if (response.is_network_error) .network_error else .document);

    // The synchronous commit ([ruling blank1-1]) is taken only when the new
    // document keeps the navigable's initial Window - same origin, no
    // browsing context group switch - so no realm is replaced under a script
    // that is running: the opener's that navigated, or the popup's own. The
    // rest commit as any navigation does, from the queue below (decision D3:
    // an opaque or other-origin popup is cross-origin to every script, which
    // cannot tell when it committed). Chrome commits such a document with the
    // initial document's origin (SynchronouslyCommitAboutBlankForBug778318's
    // origin_to_commit); Firefox makes a new initial document for it
    // (CompleteInitialAboutBlankLoad, principal mismatch or sandboxed).
    const synchronous = mode == .synchronous and group_switch == null and
        keepsInitialWindow(integration, if (record.final_sandboxing_flags.origin) Origin.createOpaque() else integration.responseOrigin(record.url, response));
    // The document it commits stays the initial about:blank ([ruling
    // blank1-1] M6): IFrameIntegration.next_document_initial_about_blank.
    record.commit_as_initial_about_blank = synchronous;

    // Navigate step 23.9's completionSteps (lane nav2 F1): "Append session
    // history traversal steps to navigable's traversable navigable to
    // finalize a cross-document navigation". The rest of the commit is that
    // apply's step-12 job (`commitQueuedNavigation`); until it runs the
    // record stays the navigable's ongoing navigation, in `navigations`.
    // Not a traversal's or a reload's population: that is the change job of
    // the apply running now ("apply the history step" 12.8), which waits for
    // it - it commits here, as it always did. Not the synchronous commit
    // either: the browsers' commit it in their renderer or docshell, outside
    // any session history queue (Chrome's browser process learns of it
    // after, DidCommitNavigation) - it replaces the initial entry below
    // (recordInHistory), the queue being empty (`commitsSynchronously`).
    // A child navigable's navigation while its traversable's queue holds
    // nothing but other frames' finalizes does not wait there: its
    // finalize's change job (apply the history step step 12, a task) is
    // queued now, as each browser commits a frame's navigation apart from
    // the other frames' (apply_history_step.commitsBesideQueue states the
    // deviation: golden rule 2, [ruling frame1-1], GH #218,
    // whatwg/html#13409). A traversal, a reload, an update or synchronous
    // navigation steps queued or running keep it on the queue.
    const beside_queue = if (integration.browsing_context) |bc| html_core.navigation.apply_history_step.commitsBesideQueue(bc) else false;
    if (!synchronous and record.traversal_entry == 0) if (integration.browsing_context) |bc| {
        if (record.navigables.putNavigation(record.id, record)) |_| {
            record.committing = true;
            const handed = if (beside_queue)
                queueCommitBesideQueue(integration, record.id)
            else
                html_core.navigation.apply_history_step.finalizeCrossDocument(bc, integration.allocator, record.id);
            if (handed) {
                handed_over = true;
                return;
            }
            record.committing = false;
            _ = record.navigables.takeNavigation(record.id);
        } else |_| {}
    };
    // A population, a synchronous commit, or no queue or task to hand it to
    // (no memory): the commit goes on now - a navigation's lists its entry
    // after the unload (recordInHistory), as before F1.
    commitAfterFinalize(integration, record, null);
}

/// A child navigable's commit beside its traversable's session history
/// traversal queue (apply_history_step.commitsBesideQueue, [ruling
/// frame1-1]): "apply the push/replace history step"'s change job - step 12,
/// a task on the navigation and traversal task source - queued now, with no
/// wait behind the other frames' finalizes, as the queue's own job is
/// (History's queueApplyTask: document-less, on the navigable's loop). Until
/// it runs, navigation `id` stays in `navigations`, committing: mature, as a
/// queued finalize's is - a newer navigation of the frame does not end it
/// (setOngoingNavigation), its navigable's end does
/// (endNavigationsOf). False when no task was queued: the caller
/// commits now.
fn queueCommitBesideQueue(integration: *IFrameIntegration, id: u64) bool {
    const list = integration.navigables orelse return false;
    const runtime_ctx: runtime.Context = @ptrCast(@alignCast(integration.runtime_context orelse return false));
    const loop = runtime_ctx.getOptionalEventLoop() orelse return false;
    const ticket = Ticket.create(list, id) orelse return false;
    loop.queueTask(.{ .callback = &runCommitBesideQueue, .context = ticket, .drop = &Ticket.dropTask, .source = .navigation_and_traversal });
    return true;
}

/// The change job `queueCommitBesideQueue` queued: the commit goes on, as
/// the queue's job runs it (`commitQueuedNavigation`), with no apply
/// waiting on it - the entry is listed after the unload (recordInHistory).
fn runCommitBesideQueue(context: ?*anyopaque) void {
    const task = Ticket.redeem(context) orelse return;
    const record = navigationById(task.navigables, task.id) orelse return;
    if (!record.committing) return;
    _ = task.navigables.takeNavigation(task.id);
    record.committing = false;
    defer record.destroy();
    commitAfterFinalize(record.integration, record, null);
}

/// Whether `record` - its response, about:blank's, just made - commits at
/// once ([ruling blank1-1], GH #212; the stated deviation at startFetch).
/// The browsers' conditions, mechanism by mechanism (golden rule 2):
/// - the navigable's first navigation (`Navigation.first_navigation`):
///   Chrome !had_started_any_navigation_ on its initial empty document,
///   Firefox !mHasStartedLoadingOtherThanInitialBlankURI on an uncommitted
///   initial document, WebKit !committedFirstRealDocumentLoad - an iframe's
///   insertion and window.open's about:blank count in all three, an earlier
///   navigation still in flight in Chrome and Firefox;
/// - a URL that matches about:blank, query and fragment allowed: Firefox's
///   NS_IsAboutBlankAllowQueryAndFragment, within Chrome's
///   WillLoadUrlAsEmpty and WebKit's shouldInheritSecurityOriginFromOwner
///   (about:srcdoc: Chrome and Firefox no; about:foo: Firefox and WebKit no);
/// - any method: Firefox's and WebKit's checks have none; Chrome's alone
///   requires GET (crbug.com/1210653) - decision D1;
/// - a document's navigation, not the browser's (user involvement "browser
///   UI"): Chrome's sync commit is its renderer's, and a browser-initiated
///   navigation never takes it; nothing in a page can observe the
///   difference, only a host - CDP, where Chrome is the reference (D2);
/// - not a traversal's or a reload's population (they wait in their apply);
/// - its navigable's active document still the initial about:blank, and its
///   traversable's session history traversal queue empty: nothing is
///   ordered before this commit there.
fn commitsSynchronously(record: *const Navigation) bool {
    if (!record.first_navigation or record.traversal_entry != 0 or record.browser_initiated) return false;
    const response = if (record.response) |*r| r else return false;
    if (response.is_network_error) return false;
    const integration = record.integration;
    if (!isOngoing(integration, record.id)) return false;
    const document = activeDocumentOf(integration) orelse return false;
    if (!document_lifecycle.isInitialAboutBlank(document)) return false;
    const browsing_context = integration.browsing_context orelse return false;
    if (browsing_context.getTop().traversal_queue) |queue| {
        if (queue.running != null or queue.items.items.len > 0) return false;
    }
    return true;
}

/// html_core.navigation.observer: `record`'s response is decided - it will
/// commit a document (an error document for a network error), or none.
fn reportReadyToCommit(record: *const Navigation, response: *const navigation_fetch.NavigationFetchResult, outcome: observer.ReadyOutcome) void {
    const bc = record.integration.browsing_context orelse return;
    observer.notify(record.navigables, .{
        .navigable_id = bc.id,
        .navigation_id = record.id,
        .event = .{
            .ready_to_commit = .{
                .url = if (response.final_url.len > 0) response.final_url else record.url,
                .outcome = outcome,
                .status = response.status,
                .mime_type = response.content_type orelse "",
                // Chrome's net error names, which clients match: the network
                // error's own reason (net/base/net_error_list.h; one Crane
                // does not tell apart is net::ERR_FAILED - lane mcp4 F1: an
                // offline rule's is net::ERR_INTERNET_DISCONNECTED, as Chrome
                // 157 answers); an aborted fetch is net::ERR_ABORTED.
                .error_text = switch (outcome) {
                    .network_error => response.net_error.text(),
                    .download => "net::ERR_ABORTED",
                    else => "",
                },
                // The external software's hand-off: a download's whole body
                // (committed whole, so arrived), for a host that is that
                // software ([ruling md1-11]).
                .body = if (outcome == .download) response.body orelse "" else "",
            },
        },
    });
}

/// The .push_replace apply's step-12 job for `browsing_context_ptr`'s
/// navigation `navigation_id` (dom.navigables.commitNavigation, lane nav2
/// F1): the commit runCommit handed to the queue. False when the navigation
/// is gone - its navigable went (`endNavigationsOf`): the job ends
/// its wait. Otherwise the record reports the wait's end - at its new
/// document's activation (recordInHistory), or when it is destroyed.
fn commitQueuedNavigation(browsing_context_ptr: *anyopaque, navigation_id: u64, waiter: ?dom_module.navigables.TraversalWaiter) bool {
    const committed: *html_core.BrowsingContext = @ptrCast(@alignCast(browsing_context_ptr));
    const list = committed.navigables orelse return false;
    const record = navigationById(list, navigation_id) orelse return false;
    if (!record.committing) return false;
    const integration = record.integration;
    const bc = integration.browsing_context orelse return false;
    if (@as(*anyopaque, @ptrCast(bc)) != browsing_context_ptr) return false;
    _ = list.takeNavigation(navigation_id);
    record.committing = false;
    // Its apply ended before its job ran (the job could not be queued, or
    // was dropped): the navigation ends here, uncommitted, and stops
    // delaying its container's load event.
    const w = waiter orelse {
        if (integration.ongoing_navigation.eql(.{ .id = navigation_id })) integration.ongoing_navigation = .none;
        record.destroy();
        endLoadDelay(integration);
        return false;
    };
    record.traversal_wait = TraversalWait.of(integration, w);
    defer record.destroy();
    commitAfterFinalize(integration, record, w);
    return true;
}

/// The commit after "finalize a cross-document navigation" was appended
/// (`waiter`: the .push_replace apply running it) or, with no queue, at once
/// (`waiter` null): the entry listed, the displayed document unloaded, the
/// new one made and active.
fn commitAfterFinalize(integration: *IFrameIntegration, record: *Navigation, waiter: ?dom_module.navigables.TraversalWaiter) void {
    const response = if (record.response) |*r| r else return endLoadDelay(integration);

    // Script runs below and may take the iframe away; the integration stays
    // until this is done with it - and is freed, if it has to be, only after
    // the realm scopes below have been left.
    integration.busy += 1;
    defer finishBusy(integration);

    // A navigation that replaced one delaying its container's load delays
    // it from its commit, until its iframe load event steps (navigate step
    // 16's stated deviation; WebKit's FrameLoader::didOpenURL marks the
    // frame incomplete here).
    if (record.delays_from_commit and integration.iframe_element != null) {
        if (document_lifecycle.load_delay_traced) traceFrameDelay(integration, "delays from its commit", "");
        integration.delaying_load = true;
    }

    // Step 5.1: the pageswap event the unload fires at the displayed
    // document, naming targetEntry - its id and keys reserved here, the
    // entry listed below with them.
    var swap = pageSwapOf(integration, record, response);
    defer if (swap) |*step| step.deinit();

    // "Finalize a cross-document navigation" steps 5-9 and its "apply the
    // push/replace history step" step 8, from the traversal queue (lane nav2
    // F1): the entry is in the session history BEFORE the displayed document
    // unloads, as the spec has it. Every document keeps the view it had
    // (JointHistory.holdAllViews) until the new document is made active
    // (recordInHistory: the navigable's view then, and - stated there - the
    // others' too, step 18 early), so the leaving document's pageswap,
    // pagehide and unload handlers, and its parent's and siblings' scripts
    // meanwhile, read the history as it was.
    if (waiter) |w| listBeforeUnload(integration, record, response, w);

    // "Deactivate a document for a cross-document navigation" step 5.2: the
    // ongoing navigation is null - new navigations may start. Deviation, by
    // golden rule 2 (lane fw2, 2026-11-22): a navigation that started while
    // this commit waited on the queue, and so replaced it as the ongoing
    // navigation, is NOT ended here - it goes on and commits after this
    // one. The spec's step 5.2 (with apply the history step 8.4's
    // push/replace "traversal" write, apply_history_step.zig) would abort
    // it. The browsers do not:
    // - Chrome: a navigation ready to commit belongs to its RenderFrameHost
    //   (NavigationRequest::ReadyToCommitNavigation ->
    //   FrameTreeNode::TransferNavigationRequestOwnership);
    //   FrameTreeNode::TakeNavigationRequest for the newer one resets only
    //   the frame tree node's own request; RenderFrameHostManager::
    //   GetFrameHostForNavigation queues it behind a pending commit
    //   (kBlockedByPendingCommit, crbug 838348) and the commit does not
    //   cancel it (CommitPendingIfNecessary) - the newer one commits after.
    //   Noam Rosenthal, whatwg/html#12832: "it only works in blink because we
    //   don't actually cancel the navigation when deactivating the page".
    // - Firefox: the newer one cancels the older at its start
    //   (nsDocShell::InternalLoad -> Stop(STOP_NETWORK)); it is the one that
    //   commits. Andreas Farre, whatwg/html#12861: Gecko passes "mainly
    //   because we don't implement step 19 of #navigate".
    // - Safari: a race (FrameLoader::continueLoadAfterNavigationPolicy ->
    //   stopAllLoaders stops the older; transitionToCommitted -> closeURL ->
    //   stopCheck drops the newer).
    // So the newer navigation commits in Chrome and Firefox - the majority -
    // and Chrome's mechanism (the older commits, the newer goes on) is the
    // majority's of the two mechanisms where one exists (the newer one's
    // start does not cancel a navigation ready to commit: Chrome, Safari).
    // whatwg/html#12942 (open, 2026-11-04) deletes step 5.2 and the
    // push/replace write; revisit when it merges or closes. WPT's nearest,
    // overlapping-navigations-and-traversals/same-document-nav-cross-
    // document-nav.html, passes in all three. Probed: tmp/plans/lane-fw2-
    // handoff.md.
    switch (integration.ongoing_navigation) {
        .id => |other| if (other == record.id) {
            integration.ongoing_navigation = .none;
        },
        else => integration.ongoing_navigation = .none,
    }

    // Step 5.3: "Unload a document and its descendants", in its realm. HTML
    // "unload a document" steps 11 and 13 time its unload event for the new
    // document (the unload timing info): the unsafe shared current time
    // around it, made relative to the new document's time origin when its
    // navigation timing entry is created.
    //
    // The new entry was listed above, before this unload, as HTML's
    // "finalize a cross-document navigation" has it (lane nav2 F1) - with the
    // queue to run it on. Without one (no memory) the commit lists it after
    // the unload (recordInHistory), as Crane did before F1.
    var unload_timing: document_lifecycle.UnloadTimingInfo = .{ .now = &fetch_mod.algorithms.http_fetch.getCurrentTimeMs };
    // A navigable an earlier commit left with no realm - its replacement
    // realm could not be made after the old document unloaded (replaceRealm;
    // then the old Window's teardown cleared its document, lane nav2 item
    // 0) - makes its child navigable's realm and initial about:blank
    // document again, as `get_contentWindow` does, so that this navigation
    // commits: without it the frame never navigated again through src (the
    // unload below needs the navigable's realm), only once script read its
    // contentWindow. HTML has no such state - a navigable always has an
    // active document - and Gecko's frame whose inner window could not be
    // made (SetupNewViewer) loads again on its next navigation.
    if (navigableContext(integration) == null) {
        const container: *runtime.Instance = @ptrCast(@alignCast(integration.iframe_element orelse return endLoadDelay(integration)));
        if (!dom_module.navigables.createChildNavigable(container, integration)) return endLoadDelay(integration);
        if (integration.state == .discarded or integration.browsing_context == null) return;
    }
    // "Create and initialize a Document object" step 6, decided before the
    // unload: the new document keeps the active Window when the active
    // document is the initial about:blank and same origin-domain with the
    // new document's origin (`keepsInitialWindow`, as realmForNewDocument
    // decides below) - unless a browsing context group switch gives the
    // navigable a new browsing context (step 1), whose initial about:blank
    // is opaque. Such a Window is shared by both documents ("both ... will
    // share the same Window object"), so the about:blank's unload runs only
    // its document cleanup steps; the global's teardown - Reporting §4's
    // registered observer list lives on the global, and Blink ends a
    // ReportingObserver or a BroadcastChannel only at ContextDestroyed,
    // which its reused LocalDOMWindow (DocumentLoader ShouldReuseDOMWindow)
    // never gets - waits for that global's end. Passed down as an argument
    // to the unload (dom.navigables.destroyWindowDocuments), never kept as
    // state.
    const new_origin = if (record.final_sandboxing_flags.origin) Origin.createOpaque() else integration.responseOrigin(record.url, response);
    const window_fate: WindowFate = if (record.group_switch == null and keepsInitialWindow(integration, new_origin)) .kept_for_next_document else .discarded;
    // Whether the document this commit unloads is the navigable's initial
    // about:blank, asked before it unloads (for the unload times below).
    const old_was_initial_about_blank = if (activeDocumentOf(integration)) |doc| document_lifecycle.isInitialAboutBlank(doc) else false;
    // The back/forward cache may keep the displayed page (unload step 5).
    var kept: ?KeptDocument = null;
    if (!unloadActiveDocument(integration, if (swap) |*step| step else null, &kept, window_fate, &unload_timing)) return endLoadDelay(integration);
    if (integration.state == .discarded or integration.browsing_context == null) {
        if (kept) |page| destroyKeptDocument(integration, page);
        return;
    }

    // "Create and initialize a Document object" steps 5-7: the realm the new
    // document goes in - the active one, or a new Window's around the same
    // WindowProxy - decided with no realm entered (`new_origin` above).
    const old_origin: ?Origin = if (integration.window_proxy) |proxy| proxy.document_origin else null;
    // Navigation Timing: the unload times are the new document's only when
    // the previous document was same origin with it - HTML "unload a
    // document" step 22: "If newDocument is given, newDocument's was created
    // via cross-origin redirects is false, and newDocument's origin is the
    // same as oldDocument's origin, then set newDocument's previous document
    // unload timing to unloadTimingInfo."
    //
    // And not when the previous document is the initial about:blank, which
    // Navigation Timing 2 counts as no previous document ("If there is no
    // previous document ... this attribute MUST return zero"), though HTML's
    // step 22 would pass its times on: Chrome 157, Firefox 160 and Safari
    // 27.2 report 0 for a frame's first navigation from its initial
    // about:blank (navigation-timing/test-no-previous-document.html and
    // unload-event-same-origin-check.html's "No previous document" cases,
    // which all three pass), so golden rule 2 follows them.
    if (response.timing) |*timing| unload_times: {
        if (old_was_initial_about_blank or response.has_cross_origin_redirects) break :unload_times;
        if (old_origin) |old| {
            if (new_origin.isSameOrigin(old)) {
                // HTML "unload" steps 11 and 13: around the old document's
                // own unload event - not its pagehide, and not its frames'
                // unloads, which Crane runs inside its unload (the
                // browsers' order; unloadDocumentTree). Firefox 160 passes
                // navigation-timing/nested-unload-timing.html this way (a
                // 400 ms frame unload is not in the 100 ms parent's
                // unloadEvent span; wpt.fyi 4877168468033536); Chrome 157
                // and Safari 27.2 report 0 there.
                timing.unload_event_start = unload_timing.unload_event_start;
                timing.unload_event_end = unload_timing.unload_event_end;
            }
        }
    }
    // "Obtain a browsing context to use for a navigation response" steps
    // 10-14 (create and initialize a Document object step 1): the switch,
    // before the new document's agent is obtained in the new group. A popup's
    // next realm gets a new WindowProxy (replaceRealm); the host page's
    // keeps its own (Context.enforceOpenerPolicy says why).
    if (record.group_switch) |mode| {
        if (integration.browsing_context) |bc| bc.switchGroup(mode, record.final_sandboxing_flags);
        integration.next_new_window_proxy = integration.host_realms == null;
    } else if (record.would_need_virtual_group_switch) {
        // Step 9.1: "If coopEnforcementResult's would need a browsing
        // context group switch due to report-only is true, set
        // browsingContext's virtual browsing context group ID to a new unique
        // identifier."
        if (integration.browsing_context) |bc| bc.startVirtualGroup();
        if (integration.browsing_context) |bc| dom_module.coop_reporting.startMonitoring(bc);
    }
    defer integration.next_new_window_proxy = false;
    // "Create and initialize a Document object" step 7: the keying of the
    // new document's agent cluster, decided before its realm is chosen and
    // any of its script runs.
    obtainAgentCluster(integration, record, response, new_origin);
    // The new document's URL, the creation URL of a realm made for it.
    integration.next_document_url = if (response.final_url.len > 0) response.final_url else record.url;
    defer integration.next_document_url = null;
    if (kept) |page| {
        // The kept page keeps its realm: the new document's is a new one.
        if (!keepAndReplaceRealm(integration, page, new_origin)) {
            log.warn("[navigation] no realm for {s}", .{record.url});
            return endLoadDelay(integration);
        }
    } else integration.realmForDocument(new_origin) catch |err| {
        log.warn("[navigation] no realm for {s}: {s}", .{ record.url, @errorName(err) });
        return endLoadDelay(integration);
    };
    // A new realm commits with its document ("create and initialize a
    // Document object" step 10) or is undone, on every way out below.
    defer settleRealmReplacement(integration);
    // Service Workers 2.5.1: the new document's window client - the
    // navigation's reserved client, or its creator's controller for a
    // document no fetch went through HTTP for - before any of its script
    // runs.
    clientForNewDocument(integration, record, response);
    // "Finalize a cross-document navigation" step 4: a top-level
    // traversable - not an auxiliary browsing context whose opener browsing
    // context is non-null - navigated to a document of another origin loses
    // its target name (window.name).
    if (integration.iframe_element == null) {
        if (integration.browsing_context) |bc| {
            const has_opener = bc.opener != null and !bc.disowned;
            const same_origin = if (old_origin) |old| new_origin.isSameOrigin(old) else false;
            if (bc.parent == null and !has_opener and !same_origin) bc.setTargetName("") catch {};
        }
    }
    // The document state's about base URL, for an about:blank or
    // about:srcdoc document: the initiator's base URL snapshot.
    integration.setNextAboutBaseUrl(record.initiator_base_url);
    defer integration.setNextAboutBaseUrl(null);
    // "Create and initialize a Document object" step 9: the document's policy
    // container, waiting for whatever makes the document (decided by
    // runCommit, with the clone its history entry keeps).
    integration.setNextPolicyContainer(record.params_container);
    record.params_container = null;
    defer integration.setNextPolicyContainer(null);
    // The response declarations are snapshotted before the Document exists;
    // parsing waits for its own origin and construction-time container.
    const policy_headers = html_core.permissions_policy.OwnedHeaders.fromValues(integration.allocator, .{
        .enforce = if (response.headers) |headers| headers.get("permissions-policy") else null,
        .report_only = if (response.headers) |headers| headers.get("permissions-policy-report-only") else null,
    }) catch return endLoadDelay(integration);
    integration.setNextPermissionsPolicy(policy_headers);
    defer integration.setNextPermissionsPolicy(null);
    // Step 9's active sandboxing flag set, for whatever makes the document.
    integration.setNextSandboxingFlags(record.final_sandboxing_flags);
    defer integration.setNextSandboxingFlags(.empty);
    integration.setNextIframeReferrerPolicy(record.target_iframe_referrer_policy);
    defer integration.setNextIframeReferrerPolicy(null);
    // Step 14: its referrer, the request's as main fetch left it.
    integration.setNextReferrer(response.referrer);
    defer integration.setNextReferrer(null);
    // A synchronously committed first navigation's document stays the
    // initial about:blank ([ruling blank1-1] M6): marked when it is made,
    // before its parser - and its load, which fires at the parse's end -
    // runs (createNavigationDocument).
    integration.next_document_initial_about_blank = record.commit_as_initial_about_blank;
    defer integration.next_document_initial_about_blank = false;
    // Step 17: the response's Refresh header.
    integration.setNextRefresh(if (response.headers) |h| h.get("refresh") else null);
    defer integration.setNextRefresh(null);
    // And its X-Robots-Tag, a crawl signal the document keeps (#465).
    integration.setNextRobotsTag(if (response.headers) |h| h.get("x-robots-tag") else null);
    defer integration.setNextRobotsTag(null);
    integration.next_last_modified = response.last_modified;
    defer integration.next_last_modified = null;
    commitNavigation(integration, record, response);
}

/// The window client of the document `record`'s navigation makes in the
/// navigable's realm (dom.service_worker_clients), which takes the
/// navigation's reserved client.
fn clientForNewDocument(integration: *IFrameIntegration, record: *Navigation, response: *const navigation_fetch.NavigationFetchResult) void {
    const realm = navigableContext(integration) orelse return;
    const final_url = if (response.final_url.len > 0) response.final_url else record.url;
    // The navigation params' origin, as commitInRealm records it and the
    // document is made with: opaque - no client - when the final sandboxing
    // flag set, the new document's active sandboxing flag set from its
    // construction, has the sandboxed origin browsing context flag.
    const computed: ?[]u8 = if (record.target_origin == null) navigationParamsOrigin(integration, record.final_sandboxing_flags, final_url, if (record.srcdoc == null) record.initiator_origin else null, integration.allocator) catch return else null;
    defer if (computed) |o| integration.allocator.free(o);
    const origin: []const u8 = if (record.final_sandboxing_flags.origin) "null" else record.target_origin orelse computed.?;
    const reserved = record.reserved_client;
    record.reserved_client = null;
    dom_module.service_worker_clients.created(realm, .{
        .kind = .window,
        .creation_url = final_url,
        .origin = origin,
        .secure_context = realm.secure_context,
        .reserved = reserved,
        .creator = navigationRealmOf(integration),
    });
}

/// HTML "create and initialize a Document object" step 7 for the document
/// `record`'s navigation makes from `response`, of origin `new_origin`, in a
/// frame's or a popup's navigable:
///
/// "1. Let oacHeader be the result of getting a structured field value given
/// `Origin-Agent-Cluster` and "item" from navigationParams's response's
/// header list. 2. Let requestsOAC be true if oacHeader is not null and
/// oacHeader[0] is the boolean true; otherwise false. 3. If
/// navigationParams's reserved environment is a non-secure context, then set
/// requestsOAC to false. 4. Let agent be the result of obtaining a
/// similar-origin window agent given navigationParams's origin,
/// browsingContext's group, and requestsOAC."
///
/// What is recorded is the keying of the document's origin in the group's
/// historical agent cluster key map (dom.agent_cluster_keys), which the new
/// window's originAgentCluster and its agent cluster read back. Step 6's
/// document, which keeps the initial about:blank document's Window (the same
/// condition realmForNewDocument decides by), gets the agent that Window was
/// made with: "create a new browsing context and document" step 9 obtained it
/// for the same origin with requestsOAC false.
///
/// An opaque origin is always origin-keyed and recorded nowhere: a network
/// error's document, a data: document, and a navigable sandboxed into an
/// opaque origin ("determining the origin" step 1). An about: document's or
/// a javascript: URL's result's origin is its creator's, decided when that
/// was made.
fn obtainAgentCluster(integration: *IFrameIntegration, record: *Navigation, response: *const navigation_fetch.NavigationFetchResult, new_origin: Origin) void {
    if (new_origin.is_opaque or response.is_network_error) return;
    const browsing_context = integration.browsing_context orelse return;
    if (record.final_sandboxing_flags.origin) return;
    const allocator = integration.allocator;
    const response_url = if (response.final_url.len > 0) response.final_url else record.url;
    const keys = dom_module.agent_cluster_keys;
    const origin = fetch_mod.internal.origins.serializedOriginOf(allocator, response_url) catch return;
    defer allocator.free(origin);
    const reuses_window = blk: {
        // A popup opened with noopener was "created given null" opener: its
        // initial about:blank document's origin was a new opaque one
        // ("create a new browsing context and document" step 7), same origin
        // with no document - not the opener's, which Crane gives it.
        if (browsing_context.parent == null and browsing_context.disowned) break :blk false;
        const old_document = activeDocumentOf(integration) orelse break :blk false;
        const old_origin = if (integration.window_proxy) |proxy| proxy.document_origin else Origin.createOpaque();
        break :blk document_lifecycle.isInitialAboutBlank(old_document) and old_origin.isSameOrigin(new_origin);
    };
    const requests_oac = !reuses_window and keys.requestsOAC(
        allocator,
        if (response.headers) |headers| headers.get("origin-agent-cluster") else null,
        reservedEnvironmentIsSecure(browsing_context, response_url, allocator),
    );
    // The Browser the navigable's documents belong to: its active document's
    // (the initial about:blank one at least), else its container document's.
    const scope: ?*runtime.BrowserScope = if (activeDocumentOf(integration) orelse containerDocumentOf(integration)) |document|
        runtime.BrowserScope.ofInstance(document)
    else
        null;
    // Step 3 keys by origin in a cross-origin isolated group.
    _ = keys.obtain(scope, browsing_context.virtual_group_id, origin, requests_oac, browsing_context.groupIsCrossOriginIsolated());
}

/// HTML 8.1.3.5 for a navigation's reserved environment in
/// `browsing_context`'s navigable, fetching `url`: a secure context when its
/// top-level creation URL is potentially trustworthy. A top-level
/// navigable's (a popup's) is `url`; a child navigable's is its parent
/// environment's - the top-level document's creation URL, which its URL
/// stands for.
fn reservedEnvironmentIsSecure(browsing_context: *html_core.BrowsingContext, url: []const u8, allocator: std.mem.Allocator) bool {
    const keys = dom_module.agent_cluster_keys;
    if (browsing_context.parent == null) return keys.isSecureTopLevelCreationUrl(allocator, url);
    const top = browsing_context.getTop();
    const top_document: *runtime.Instance = @ptrCast(@alignCast(top.getActiveDocument() orelse return false));
    const top_url = documentUrlOf(top_document, allocator) catch return false;
    defer allocator.free(top_url);
    return keys.isSecureTopLevelCreationUrl(allocator, top_url);
}

/// HTML "determine navigation params policy container" for the document
/// `record`'s navigation makes from `response`, owned by the caller. Out of
/// memory is an error the caller stops the navigation on - never a new,
/// empty container in its place.
///
/// Step 1's history policy container is the traversed entry's document
/// state's (about: and data: documents keep one); step 3's initiator is the
/// source document's, or - for a traversal no document started - the
/// navigable's active document's.
fn navigationParamsPolicyContainer(integration: *IFrameIntegration, record: *Navigation, response: *const navigation_fetch.NavigationFetchResult) !fetch_mod.internal.PolicyContainer {
    const allocator = integration.allocator;
    const PolicyContainer = fetch_mod.internal.PolicyContainer;
    // The inline PDF viewer document's policy container is "a new policy
    // container" (HTML 7.5.7 step 4): the PDF response's headers make none.
    if (integration.responseIsPdfViewer(response)) return PolicyContainer.init(allocator);
    const response_url = if (response.final_url.len > 0) response.final_url else record.url;
    // 1. "If historyPolicyContainer is not null": assert that responseURL
    // requires storing the policy container in history, and return a clone
    // of it.
    if (record.traversal_entry != 0 and navigate_steps.requiresStoringPolicyContainerInHistory(response_url)) {
        if (integration.browsing_context) |bc| {
            const history = try bc.jointHistory();
            if (history.historyPolicyContainer(record.traversal_entry)) |container| {
                var restored = try container.clone(allocator);
                errdefer restored.deinit();
                // CSPEE leaves local history unspecified; HTML cloning
                // intentionally leaves required_csp null. Chrome 154's
                // RenderFrameHostImpl::TakeNewDocumentPropertiesFromNavigation
                // (render_frame_host_impl.cc:17120) records the current
                // requirement separately; ComputeFinalPolicies keeps the
                // old enforced policies (navigation_policy_container_builder.cc:295-302).
                if (!response.is_network_error) if (record.required_csp) |required| {
                    restored.required_csp = try allocator.dupe(u8, required);
                };
                return restored;
            }
        }
    }
    const scheme = navigate_steps.schemeOf(response_url);
    const is_local = std.mem.eql(u8, scheme, "about") or std.mem.eql(u8, scheme, "blob") or std.mem.eql(u8, scheme, "data");
    var result = blk: {
        // 2. A srcdoc document inherits its container document's policies.
        // A container document whose container cannot be found stops the
        // navigation (runCommit): the srcdoc document is not made with a
        // new, empty one in its place.
        if (record.srcdoc != null or navigate_steps.matchesAboutSrcdoc(response_url)) {
            if (containerDocumentOf(integration)) |parent| {
                const container = dom_module.policy_containers.of(parent) orelse return error.NoPolicyContainer;
                break :blk try container.clone(allocator);
            }
        }
        // 3. A local response inherits its initiator's policy container.
        if (is_local) {
            if (record.initiator_policy_container) |*container| {
                var inherited = try container.clone(allocator);
                // A top-level local document (about:blank, blob:, data:)
                // inherits its initiator's top-level document's opener
                // policy, when the initiator is same origin with it - the
                // snapshot the navigation took. HTML gives it a new one
                // ("create navigation params by fetching" step 21.12.1 reads
                // only the response's headers); Chrome 156, Firefox 159 and
                // Safari 27 all inherit (blob-popup.https.html 1/1 each;
                // navigate-top-to-aboutblank.https.html 3/3, 1/3, 3/3, whose
                // text states the rule; wpt.fyi 07ce6e987a), as Chromium
                // keeps COOP in the policy container a local document
                // inherits (PolicyContainerPolicies).
                if (integration.browsing_context) |bc| if (bc.parent == null) {
                    try inherited.setOpenerPolicy(.{ .value = container.openerPolicy().value, .report_only_value = container.openerPolicy().report_only_value });
                };
                break :blk inherited;
            }
            if (record.traversal_policy_container) |*container| break :blk try container.clone(allocator);
        }
        // 4-5. Otherwise use the response's container, or a new one.
        if (!std.mem.eql(u8, scheme, "http") and !std.mem.eql(u8, scheme, "https") and !std.mem.eql(u8, scheme, "data")) break :blk PolicyContainer.init(allocator);
        const headers = response.headers;
        const secure = if (integration.browsing_context) |bc| reservedEnvironmentIsSecure(bc, response_url, allocator) else false;
        const cross_origin = crossOriginHeadersOf(response);
        var fetched = try PolicyContainer.fromResponseHeaders(allocator, .{
            .url = response_url,
            .csp = if (headers) |h| h.get("content-security-policy") else null,
            .csp_report_only = if (headers) |h| h.get("content-security-policy-report-only") else null,
            .referrer_policy = if (headers) |h| h.get("referrer-policy") else null,
            .reporting_endpoints = if (headers) |h| h.get("reporting-endpoints") else null,
            .integrity_policy = if (headers) |h| h.get("integrity-policy") else null,
            .integrity_policy_report_only = if (headers) |h| h.get("integrity-policy-report-only") else null,
            // "Create a policy container from a fetch response" step 4: the
            // navigation's reserved environment.
            .coep = cross_origin.coep,
            .coep_report_only = cross_origin.coep_report_only,
            .environment_secure = secure,
        });
        errdefer fetched.deinit();
        // "Create navigation params by fetching" step 21.12.1: a top-level
        // traversable's response opener policy, navigationParams's opener
        // policy, which becomes the new document's ("create and initialize
        // a Document object" step 9; it rides on the container).
        if (integration.browsing_context) |bc| if (bc.parent == null and !response.is_network_error) {
            try fetched.setOpenerPolicy(try fetch_mod.internal.cross_origin_policies.obtainOpenerPolicy(allocator, cross_origin, secure));
        };
        break :blk fetched;
    };
    errdefer result.deinit();
    // CSPEE §2.4 items 9-11: after inheritance, apply the target snapshot's
    // requirement. History's stored local policy returned above is unchanged.
    if (record.required_csp != null and !response.is_network_error) {
        const uses_parent_origin = @import("csp").embedded_enforcement.allowsBlanketEnforcement("null", response_url, null);
        const local_origin = if (uses_parent_origin) blk: {
            const parent = containerDocumentOf(integration) orelse break :blk null;
            break :blk documentOriginOf(parent, allocator);
        } else null;
        defer if (local_origin) |origin| allocator.free(origin);
        try result.applyRequiredCSP(record.required_csp, if (uses_parent_origin) local_origin orelse "null" else response_url, blanketCSPAcceptance(integration, record, response));
    }
    // Upgrade Insecure Requests 3.3: a nested browsing context whose
    // embedding document's insecure requests policy is Upgrade has Upgrade,
    // and so does every Document created in it.
    if (containerDocumentOf(integration)) |parent| {
        // An embedding document whose container cannot be found stops the
        // navigation, as above: its insecure requests policy is not known.
        const container = dom_module.policy_containers.of(parent) orelse return error.NoPolicyContainer;
        if (container.upgradesInsecureRequests()) result.inherited_upgrade_insecure_requests = true;
        // UIR 3.3: the new document owns a snapshot of the parent's
        // inherited and own navigation opt-ins, independent of later
        // policy changes in that parent. Its failure is released by the
        // errdefer above, once: this used to deinit `result` here as well,
        // a double deinit on out of memory.
        try result.inheritUpgradeInsecureNavigations(container);
    }
    // "Create navigation params by fetching" step 14: coopEnforcementResult
    // starts with the navigable's active document's opener policy, and only
    // a top-level traversable's responses enforce theirs (step 21.12) - so a
    // child navigable's new document has its active document's opener
    // policy as navigationParams's ("create and initialize a Document
    // object" step 9): the one its initial about:blank took from its
    // creator's top-level document ("create a new browsing context and
    // document" step 19.3). The rules for choosing a navigable step 8.4
    // read it: a nested document cross-origin with its top-level one under
    // "same-origin" opens popups with noopener.
    if (integration.browsing_context) |bc| if (bc.parent != null) {
        if (activeDocumentOf(integration)) |active| if (dom_module.policy_containers.of(active)) |active_container| {
            try result.setOpenerPolicy(.{ .value = active_container.openerPolicy().value, .report_only_value = active_container.openerPolicy().report_only_value });
        };
    };
    return result;
}

/// CSPEE §2.4.1: snapshot a valid iframe attribute, otherwise the embedding
/// document's requirement. No allocation on the absent-attribute/null path.
fn determineRequiredCSP(integration: *IFrameIntegration, url: []const u8) !?[]u8 {
    const element: *runtime.Instance = @ptrCast(@alignCast(integration.iframe_element orelse return null));
    const parent = (try interfaces.Node.get_ownerDocument(element)) orelse return null;
    const inherited = if (dom_module.policy_containers.of(parent)) |container| container.required_csp else null;
    if (dom_module.navigables.containerKind(element) == .iframe) {
        if (try interfaces.Element.call_getAttribute(element, runtime.DOMString.initInterned("csp"))) |attribute| {
            var value = attribute;
            defer value.deinit(element.ctx.allocator);
            var origin = if (inherited != null) try fetch_mod.internal.policy_container.selfOriginOf(integration.allocator, url) else null;
            defer if (origin) |*o| o.deinit();
            if (try @import("csp").embedded_enforcement.isValidAttribute(integration.allocator, value.asSlice(), inherited, if (origin) |*o| o else null)) {
                return try integration.allocator.dupe(u8, value.asSlice());
            }
        }
    }
    return if (inherited) |value| try integration.allocator.dupe(u8, value) else null;
}

fn blanketCSPAcceptance(integration: *IFrameIntegration, record: *const Navigation, response: *const navigation_fetch.NavigationFetchResult) bool {
    if (record.required_csp == null) return false;
    const url = if (response.final_url.len > 0) response.final_url else record.url;
    const header = if (response.headers) |headers| headers.get("allow-csp-from") else null;
    const ee = @import("csp").embedded_enforcement;
    if (ee.allowsBlanketEnforcement("null", url, header)) return true;
    const value = header orelse return false;
    // Deviation from CSPEE §4.2's literal serialization comparison:
    // Chrome 154 ParseAllowCSPFromHeader parses a URL and compares its
    // origin, accepting canonical-equivalent URLs with paths too.
    const allowed_origin = fetch_mod.internal.origins.serializedOriginOf(integration.allocator, std.mem.trim(u8, value, " \t")) catch return false;
    defer integration.allocator.free(allowed_origin);
    if (std.mem.eql(u8, allowed_origin, "null")) return false;
    const parent = containerDocumentOf(integration) orelse return false;
    // Chromium 154 NavigationRequest::CheckCSPEmbeddedEnforcement uses the
    // parent frame's committed origin, including self/history navigations.
    const origin = documentOriginOf(parent, integration.allocator) orelse return false;
    defer integration.allocator.free(origin);
    return ee.allowsBlanketEnforcement(origin, url, allowed_origin);
}

/// CSPEE §4.1: explicit acceptance or subsumption, otherwise an error document.
fn requiredCSPBlocks(integration: *IFrameIntegration, record: *const Navigation, response: *const navigation_fetch.NavigationFetchResult) bool {
    const required = record.required_csp orelse return false;
    if (response.is_network_error or blanketCSPAcceptance(integration, record, response)) return false;
    const allocator = integration.allocator;
    const csp = @import("csp");
    const url = if (response.final_url.len > 0) response.final_url else record.url;
    const headers = response.headers;
    var container = fetch_mod.internal.PolicyContainer.fromResponseHeaders(allocator, .{
        .url = url,
        .csp = if (headers) |h| h.get("content-security-policy") else null,
        .csp_report_only = if (headers) |h| h.get("content-security-policy-report-only") else null,
    }) catch return true;
    defer container.deinit();
    var policy = csp.parsing.parseSerializedCSP(allocator, required, .header, .enforce) catch return true;
    defer policy.deinit();
    return !(csp.embedded_enforcement.subsumes(allocator, &policy, &container.csp_list) catch false);
}

/// CSP 4.2.5 for a frame's navigation: whether the response's own
/// frame-ancestors (its CSP headers) rejects one of the target's container
/// documents' origins. The request's own list cannot reject its source in
/// step 3: frame-ancestors is the only navigation-response directive and
/// ignores that type.
/// The response's `Cross-Origin-Opener-Policy` and
/// `Cross-Origin-Embedder-Policy` headers and their -Report-Only twins, as
/// the navigation's fetch copied them (fetch_integration's list). BORROWED
/// from the response.
fn crossOriginHeadersOf(response: *const navigation_fetch.NavigationFetchResult) fetch_mod.internal.cross_origin_policies.Headers {
    const headers = response.headers orelse return .{};
    return .{
        .coop = headers.get("cross-origin-opener-policy"),
        .coop_report_only = headers.get("cross-origin-opener-policy-report-only"),
        .coep = headers.get("cross-origin-embedder-policy"),
        .coep_report_only = headers.get("cross-origin-embedder-policy-report-only"),
    };
}

/// Whether a child navigable's parent's embedder policy refuses `response`:
///
/// - "Create navigation params by fetching" step 21.13: "the result of
///   performing a cross-origin resource policy check with navigable's
///   container document's origin, navigable's container document's relevant
///   settings object, request's destination, response, and true is blocked";
/// - "attempt to populate the history entry's document" step 4: a fetched
///   response (its reserved environment non-null - not a srcdoc or
///   about: document) whose navigationParams's policy container's embedder
///   policy fails "check a navigation response's adherence to its embedder
///   policy": its parent's value is compatible with cross-origin isolation
///   and its own is not.
///
/// Both checks queue their violation reports on the container document's
/// relevant settings object (`queueEmbedderPolicyReport`). Out of memory
/// blocks: never a document its parent's policy did not allow.
fn embedderPolicyBlocks(integration: *IFrameIntegration, record: *Navigation, response: *const navigation_fetch.NavigationFetchResult) bool {
    if (response.is_network_error) return false;
    const browsing_context = integration.browsing_context orelse return false;
    // "If navigable is not a child navigable, then return true."
    if (browsing_context.parent == null) return false;
    const parent = containerDocumentOf(integration) orelse return false;
    const parent_container = dom_module.policy_containers.of(parent) orelse return false;
    const parent_policy = parent_container.embedderPolicy();
    const allocator = integration.allocator;
    const response_url = if (response.final_url.len > 0) response.final_url else record.url;
    // Neither of the parent's values restricts anything: with
    // forNavigation, the check allows every response under "unsafe-none"
    // (Fetch 3.7's internal check step 1), and step 4 asks only a
    // compatible value. Nothing is allocated.
    if (!parent_policy.value.compatibleWithCrossOriginIsolation() and !parent_policy.report_only_value.compatibleWithCrossOriginIsolation()) return false;
    // Step 21.13: only a response from the network has the header.
    // Browser deviation (Chrome and Firefox; Safari 6/9): a blob: or data:
    // response skips the CORP check - its embedder policy is inherited, and
    // step 4 below checks that. Chromium's NavigationRequest::EnforceCOEP
    // returns before CrossOriginResourcePolicy::IsNavigationBlocked for
    // them ("Some special URLs not loaded using the network are inheriting
    // the Cross-Origin-Embedder-Policy header from their parent", quoted
    // from chromium/chromium content/browser/renderer_host/
    // navigation_request.cc at a7b97d6a9a7f, BSD-3-Clause). Fetch's
    // scheme fetch gives a blob: response headers of its own, so without
    // this its blob: URL - a cross-origin creator's - fails require-corp's
    // same-origin check: html/cross-origin-embedder-policy/blob.https.html
    // C157 9/9, F159 9/9, S27.2 6/9 (wpt.fyi 1eecaa0c30).
    const scheme = navigate_steps.schemeOf(response_url);
    const is_local_response = std.mem.eql(u8, scheme, "blob") or std.mem.eql(u8, scheme, "data");
    // The reports' blockedURL is the response's URL list[0] (Fetch
    // "serialize a response URL for reporting" step 2): the URL this
    // navigation fetched first - its manual redirects (followManualRedirect)
    // append to that list - never where they ended.
    const reported_url = record.url;
    if (response.headers) |headers| if (!is_local_response) {
        const parent_origin = documentOriginOf(parent, allocator);
        defer if (parent_origin) |origin| allocator.free(origin);
        const check = fetch_mod.internal.cross_origin_policies.corpCheck(allocator, parent_origin orelse "null", parent_policy, .{
            .url = response_url,
            .corp = headers.get("cross-origin-resource-policy"),
            .request_includes_credentials = true,
        }, true) catch return true;
        // Fetch 3.7 steps 4 and 6: the reports, "corp" for the request's
        // destination - the container's local name.
        const destination = containerLocalName(integration);
        if (check.report_only_blocks) queueEmbedderPolicyReport(parent, reported_url, .{ .corp = destination }, parent_policy.report_only_reporting_endpoint, true);
        if (check.enforced_by_embedder_policy) queueEmbedderPolicyReport(parent, reported_url, .{ .corp = destination }, parent_policy.reporting_endpoint, false);
        if (check.result == .blocked) return true;
    };
    // Step 4: a response with a reserved environment. "Create navigation
    // params from a srcdoc resource" makes none. A non-initial about:blank
    // is a fetch scheme's URL, so "attempt to populate the history entry's
    // document" creates its navigation params by fetching, with a reserved
    // environment: its embedder policy - its initiator's, which its policy
    // container inherits (navigationParamsPolicyContainer step 3; whatwg/html
    // #6793, 2021: "it is inherited from the initiator when navigating") - is
    // checked as data:'s and blob:'s are. Under a require-corp parent, an
    // about:blank whose initiator has none is blocked, and reported.
    //
    // Golden rule 2, a newer spec: #6793 was merged with Chrome and Firefox
    // interested, and Chrome ships it. Its "Move COEP to Policy Container"
    // change enforces COEP on non-initial about:blank in
    // NavigationRequest::BeginNavigationImpl, and it landed with this test:
    // block-local-documents-inheriting-none.https.html, C157 1/1 at wpt.fyi
    // 94f58d592d. Firefox's implementation bug is open (bugzilla 1706026,
    // "Implement policy inheritance according to policy container", NEW),
    // and F159 0/1 has no report at all: it ships no COEP reports. WebKit's
    // (bugs.webkit.org 224745) is fixed, but S27.2 0/1 makes only 1 of the
    // file's 3 reports, and its one assertion does not say which case
    // failed.
    if (record.srcdoc != null or navigate_steps.matchesAboutSrcdoc(response_url)) return false;
    var container = navigationParamsPolicyContainer(integration, record, response) catch return true;
    defer container.deinit();
    const compatible = container.embedderPolicy().value.compatibleWithCrossOriginIsolation();
    // "Check a navigation response's adherence to its embedder policy" step
    // 3: the report-only value's violation is reported.
    if (parent_policy.report_only_value.compatibleWithCrossOriginIsolation() and !compatible) {
        queueEmbedderPolicyReport(parent, reported_url, .navigation, parent_policy.report_only_reporting_endpoint, true);
    }
    // Steps 4-6.
    if (!parent_policy.value.compatibleWithCrossOriginIsolation() or compatible) return false;
    queueEmbedderPolicyReport(parent, reported_url, .navigation, parent_policy.reporting_endpoint, false);
    return true;
}

/// The local name of the navigable's container ("iframe", "frame", ...): a
/// child navigable's navigation request's destination. "iframe" when it
/// cannot be read.
fn containerLocalName(integration: *IFrameIntegration) []const u8 {
    const element = containerElement(integration) orelse return "iframe";
    var local_name = interfaces.Element.get_localName(element) catch return "iframe";
    defer local_name.deinit(element.ctx.allocator);
    const name = local_name.asSlice();
    if (std.mem.eql(u8, name, "frame")) return "frame";
    if (std.mem.eql(u8, name, "object")) return "object";
    if (std.mem.eql(u8, name, "embed")) return "embed";
    return "iframe";
}

/// A "coep" report's body type: a CORP violation, with the request's
/// destination, or an inheritance violation of a navigation.
const EmbedderPolicyReportKind = union(enum) { corp: []const u8, navigation };

/// HTML "queue a cross-origin embedder policy inheritance violation" with
/// type "navigation", and Fetch "queue a cross-origin embedder policy CORP
/// violation report", for a child navigable's response at `response_url`,
/// on `container_document`'s relevant settings object - Reporting's
/// "generate and queue a report" for its global, of the "coep" type (visible
/// to ReportingObservers), for `endpoint`. A report that cannot be made is
/// dropped: reporting never changes what was blocked.
fn queueEmbedderPolicyReport(container_document: *runtime.Instance, response_url: []const u8, kind: EmbedderPolicyReportKind, endpoint: []const u8, report_only: bool) void {
    queueEmbedderPolicyReportFallible(container_document, response_url, kind, endpoint, report_only) catch |err| {
        log.debug("[navigation] no coep report for {s}: {s}", .{ response_url, @errorName(err) });
    };
}

fn queueEmbedderPolicyReportFallible(container_document: *runtime.Instance, response_url: []const u8, kind: EmbedderPolicyReportKind, endpoint: []const u8, report_only: bool) !void {
    const global = (try interfaces.Document.get_defaultView(container_document)) orelse return;
    const allocator = global.ctx.allocator;
    // HTML "queue a cross-origin embedder policy inheritance violation" step
    // 1 (and Fetch's CORP report step 2): Fetch's "serializing a response URL
    // for reporting" - not CSP §5.4's strip rule, which is CSP's own - so no
    // credentials, no fragment, and a data:, blob: or about: URL whole.
    // `response_url` is the response's URL list[0] (embedderPolicyBlocks).
    const blocked_url = try dom_module.coep_reporting.serializeResponseUrlForReporting(allocator, &.{response_url});
    defer allocator.free(blocked_url);
    const disposition = if (report_only) "reporting" else "enforce";
    const body = switch (kind) {
        .corp => |destination| try std.json.Stringify.valueAlloc(allocator, .{
            .type = "corp",
            .blockedURL = blocked_url,
            .destination = destination,
            .disposition = disposition,
        }, .{}),
        .navigation => try std.json.Stringify.valueAlloc(allocator, .{
            .type = "navigation",
            .blockedURL = blocked_url,
            .disposition = disposition,
        }, .{}),
    };
    defer allocator.free(body);
    const document_url = try documentUrlOf(container_document, allocator);
    defer allocator.free(document_url);
    try dom_module.reporting.generate(global, "coep", endpoint, document_url, body);
}

/// "Create navigation params by fetching" step 21.12.3, for a top-level
/// traversable: "If finalSandboxFlags is not empty and responseCOOP's value
/// is not "unsafe-none", then set response to an appropriate network
/// error." Counted, as the browsers do: the target snapshot's sandboxing
/// flags only (the comment below says why). A response without the header
/// allocates nothing here. Out of memory blocks.
fn sandboxedOpenerPolicyBlocks(integration: *IFrameIntegration, record: *Navigation, response: *const navigation_fetch.NavigationFetchResult) bool {
    if (response.is_network_error) return false;
    const browsing_context = integration.browsing_context orelse return false;
    if (browsing_context.parent != null) return false;
    if (record.target_sandboxing_flags.isEmpty()) return false;
    const cross_origin = crossOriginHeadersOf(response);
    if (cross_origin.coop == null) return false;
    const allocator = integration.allocator;
    const response_url = if (response.final_url.len > 0) response.final_url else record.url;
    var coop = fetch_mod.internal.cross_origin_policies.obtainOpenerPolicy(allocator, cross_origin, reservedEnvironmentIsSecure(browsing_context, response_url, allocator)) catch return true;
    defer coop.deinit(allocator);
    if (coop.value == .unsafe_none) return false;
    // Browser deviation (Chrome and Safari; Firefox 159 fails the file):
    // HTML's finalSandboxFlags also holds the response's CSP-derived flags
    // (step 21.10), but the browsers refuse only a navigable sandboxed from
    // outside - its target snapshot's flags - and give a CSP-sandboxed COOP
    // response its opaque origin, so it switches groups: Chromium's
    // CrossOriginOpenerPolicyStatus::SanitizeResponse checks
    // pending_frame_policy().sandbox_flags, WebKit's
    // doCrossOriginOpenerHandlingOfResponse the frame's
    // effectiveSandboxFlags(). coop-navigate-same-origin-csp-sandbox.html:
    // C157 1/1, F159 0/1, S27.2 1/1 (wpt.fyi 1eecaa0c30).
    return !record.target_sandboxing_flags.isEmpty();
}

/// "Create navigation params by fetching" step 21.12.2 - "enforce the
/// response's opener policy" (html.navigation.opener_policy) - for a
/// top-level traversable's navigation to its last response `response`,
/// whose navigation params' policy container is `container` (its opener
/// policy the response's), against the navigation's current enforcement
/// result: step 14's, from the active document, or the one the redirect
/// hops before it left (`enforceRedirectHop`). Returns "obtain a browsing
/// context to use for a navigation response" steps 4 and 12's switch
/// (`CoopResult.groupSwitch`), null when none is needed. A child navigable
/// never switches. Read before the active document unloads.
fn openerPolicySwitch(integration: *IFrameIntegration, record: *Navigation, response: *const navigation_fetch.NavigationFetchResult, container: *const fetch_mod.internal.PolicyContainer) ?html_core.window.browsing_context.CrossOriginIsolationMode {
    if (response.is_network_error) return null;
    const browsing_context = integration.browsing_context orelse return null;
    if (browsing_context.parent != null) return null;
    const active = activeDocumentOf(integration) orelse return null;
    const allocator = integration.allocator;
    // With no redirect enforced before it, two "unsafe-none" policies,
    // enforced and report-only, match whatever the origins: no switch, no
    // report, and nothing allocated.
    const response_coop = container.openerPolicy();
    if (record.coop_result == null) {
        const active_coop: fetch_mod.internal.OpenerPolicy = if (dom_module.policy_containers.of(active)) |c| c.openerPolicy().* else .{};
        if (allUnsafeNone(active_coop) and allUnsafeNone(response_coop.*)) return null;
    }
    const response_url = if (response.final_url.len > 0) response.final_url else record.url;
    // navigationParams's origin ("determining the origin"): an about:blank
    // document's is its initiator's, not its URL's - the origin the commit
    // gives the document (commitInRealm).
    const response_origin: []u8 = if (record.final_sandboxing_flags.origin)
        allocator.dupe(u8, "null") catch return null
    else if (record.target_origin) |known|
        allocator.dupe(u8, known) catch return null
    else
        navigationParamsOrigin(integration, record.final_sandboxing_flags, response_url, if (record.srcdoc == null) record.initiator_origin else null, allocator) catch return null;
    defer allocator.free(response_origin);
    const result = enforceResponseOpenerPolicy(integration, record, container, response_url, response_origin, response.referrer) orelse return null;
    // "Obtain a browsing context to use for a navigation response" step 9.1
    // reads it when the navigation keeps its group (runCommit).
    record.would_need_virtual_group_switch = result.would_need_switch_due_to_report_only;
    return result.groupSwitch();
}

/// The switch a redirect hop's step 21.12.3 network error commits with:
/// the one that hop's enforcement left in the navigation's result, whose
/// report-only flag step 9.1 reads when it keeps the group.
fn hopSandboxErrorSwitch(record: *Navigation) ?html_core.window.browsing_context.CrossOriginIsolationMode {
    const result = if (record.coop_result) |*r| r else return null;
    record.would_need_virtual_group_switch = result.would_need_switch_due_to_report_only;
    return result.groupSwitch();
}

/// Step 21.12.2 for a response step 21.12.3 then refuses
/// (sandboxedOpenerPolicyBlocks): `openerPolicySwitch` over the response's
/// own navigation params - its policy container, and the final sandboxing
/// flag set it would have had (step 21.10) - before the network error
/// replaces it. Null when its container cannot be made.
fn openerPolicySwitchBeforeSandboxError(integration: *IFrameIntegration, record: *Navigation, response: *const navigation_fetch.NavigationFetchResult) ?html_core.window.browsing_context.CrossOriginIsolationMode {
    var container = navigationParamsPolicyContainer(integration, record, response) catch return null;
    defer container.deinit();
    const saved = record.final_sandboxing_flags;
    defer record.final_sandboxing_flags = saved;
    record.final_sandboxing_flags = record.target_sandboxing_flags.unionWith(sandboxing.cspDerivedSandboxingFlags(&container.csp_list));
    return openerPolicySwitch(integration, record, response, &container);
}

/// "Create navigation params by fetching" step 14: the navigation's first
/// opener policy enforcement result, from the navigable's active document
/// `active` - its URL, origin and opener policy, and "current context is
/// navigation source": its origin same origin with the initiator origin -
/// with the endpoint list its reports use. An initial about:blank document
/// whose opener policy its creator's top-level document gave it reports as
/// that document (PolicyContainer.openerPolicyReporter;
/// dom.coop_reporting.Side says why), and a popup's initial document
/// reports with its opener's URL while that document is still same origin
/// with it: HTML's text says the active document's URL, about:blank, but
/// Chromium's CrossOriginOpenerPolicyStatus "uses the URL of the opener for
/// reporting purposes when doing an initial navigation in a popup"
/// (current_url_, origin-checked), WebKit's
/// CrossOriginOpenerPolicyEnforcementResult::from takes openerURL, and the
/// tests expect it as previousResponseURL and as the report's url
/// (navigation-reporting/reporting-popup-same-origin: C157 5/5, S27.2 5/5).
/// Null out of memory.
fn initialCoopResult(integration: *IFrameIntegration, record: *Navigation, active: *runtime.Instance) ?CoopResult {
    const browsing_context = integration.browsing_context orelse return null;
    return activeDocumentCoopResult(record.allocator, browsing_context, active, record.request_origin) catch null;
}

fn activeDocumentCoopResult(allocator: std.mem.Allocator, browsing_context: *html_core.BrowsingContext, active: *runtime.Instance, initiator_origin: ?[]const u8) error{OutOfMemory}!CoopResult {
    const active_container = dom_module.policy_containers.of(active);
    const reporter = if (active_container) |c| c.openerPolicyReporter() else null;
    const origin = documentOriginOf(active, allocator) orelse try allocator.dupe(u8, "null");
    var result: CoopResult = .{ .url = &.{}, .origin = origin };
    errdefer result.deinit(allocator);
    result.url = blk: {
        if (document_lifecycle.isInitialAboutBlank(active)) {
            if (openerDocumentUrl(browsing_context, origin, allocator)) |url| break :blk url;
        }
        if (reporter) |r| break :blk try allocator.dupe(u8, r.url);
        break :blk try documentUrlOf(active, allocator);
    };
    const active_coop: fetch_mod.internal.OpenerPolicy = if (active_container) |c| c.openerPolicy().* else .{};
    result.policy = try active_coop.clone(allocator);
    const endpoints = if (reporter) |r| r.endpoints else if (active_container) |c| c.endpoints else null;
    if (endpoints) |list| result.endpoints = try list.clone(allocator);
    result.current_context_is_navigation_source = if (initiator_origin) |initiator| !std.mem.eql(u8, origin, "null") and std.mem.eql(u8, origin, initiator) else false;
    return result;
}

/// "Create navigation params by fetching" step 21.12.2 for one response of
/// a top-level traversable's navigation - a redirect hop's or the last:
/// "enforce the response's opener policy" given the navigable's active
/// browsing context, the response's URL `response_url`, its origin
/// `response_origin` (step 21.11), its opener policy (step 21.12.1, on its
/// navigation params' policy container `container`, with the
/// Reporting-Endpoints its names resolve in) and the navigation's current
/// result (`Navigation.coop_result`; step 14's when none), which the new
/// result replaces. Steps 4.2 and 5.2's violation reports go to the
/// response's endpoints and from the current result's
/// (dom.coop_reporting), carried by the active document's Window, kept by
/// its agent past its document's unload; `referrer` is the request's
/// referrer. Null - nothing decided - with no active document, or out of
/// memory before any result exists.
fn enforceResponseOpenerPolicy(
    integration: *IFrameIntegration,
    record: *Navigation,
    container: *const fetch_mod.internal.PolicyContainer,
    response_url: []const u8,
    response_origin: []const u8,
    referrer: ?[]const u8,
) ?*const CoopResult {
    const opener_policy = html_core.navigation.opener_policy;
    const browsing_context = integration.browsing_context orelse return null;
    const active = activeDocumentOf(integration) orelse return null;
    const allocator = record.allocator;
    if (record.coop_result == null) record.coop_result = initialCoopResult(integration, record, active) orelse return null;
    const current = &record.coop_result.?;
    const response_coop = container.openerPolicy();
    // Steps 1-6 (step 3, the browsing context's initial URL, is not kept).
    var reports: opener_policy.Reports = .{};
    const enforced = opener_policy.enforce(document_lifecycle.isInitialAboutBlank(active), browsing_context.groupHoldsOthers(), response_origin, response_coop.*, .{
        .needs_switch = current.needs_switch,
        .would_need_switch_due_to_report_only = current.would_need_switch_due_to_report_only,
        .origin = current.origin,
        .policy = current.policy,
        .current_context_is_navigation_source = current.current_context_is_navigation_source,
    }, &reports);
    // Steps 4.2 and 5.2.
    if (reports.enforce or reports.reporting) if (dom_module.reporting.globalOf(active.ctx)) |sender| {
        dom_module.coop_reporting.queueNavigationReports(sender, reports, .{
            .policy = response_coop.*,
            .url = response_url,
            .origin = response_origin,
            .endpoints = container.endpoints,
        }, .{
            .policy = current.policy,
            .url = current.url,
            .origin = current.origin,
            .endpoints = current.endpoints,
        }, referrer, current.current_context_is_navigation_source);
    };
    // Step 1's new result, describing the response, replaces the current
    // one. Out of memory, the decision is still kept: the current result
    // takes the new flags and keeps describing the previous response.
    current.needs_switch = enforced.needs_switch;
    current.would_need_switch_due_to_report_only = enforced.would_need_switch_due_to_report_only;
    var next = coopResultOf(allocator, container, response_url, response_origin) catch return current;
    next.needs_switch = enforced.needs_switch;
    next.would_need_switch_due_to_report_only = enforced.would_need_switch_due_to_report_only;
    next.current_context_is_navigation_source = enforced.current_context_is_navigation_source;
    current.deinit(allocator);
    current.* = next;
    return current;
}

/// A result describing the response at `url`, of origin `origin`, whose
/// navigation params' policy container is `container`: its opener policy
/// and endpoint list copied. The flags are the caller's to set.
fn coopResultOf(allocator: std.mem.Allocator, container: *const fetch_mod.internal.PolicyContainer, url: []const u8, origin: []const u8) error{OutOfMemory}!CoopResult {
    var result: CoopResult = .{ .url = try allocator.dupe(u8, url), .origin = &.{} };
    errdefer result.deinit(allocator);
    result.origin = try allocator.dupe(u8, origin);
    result.policy = try container.openerPolicy().clone(allocator);
    if (container.endpoints) |list| result.endpoints = try list.clone(allocator);
    return result;
}

/// The URL of `browsing_context`'s opener's active document, when its origin
/// is `origin` (serialized, not opaque); null otherwise. Owned.
fn openerDocumentUrl(browsing_context: *html_core.BrowsingContext, origin: []const u8, allocator: std.mem.Allocator) ?[]u8 {
    if (std.mem.eql(u8, origin, "null")) return null;
    const opener = browsing_context.opener orelse return null;
    const document: *runtime.Instance = @ptrCast(@alignCast(opener.getActiveDocument() orelse return null));
    const opener_origin = documentOriginOf(document, allocator) orelse return null;
    defer allocator.free(opener_origin);
    if (!std.mem.eql(u8, opener_origin, origin)) return null;
    return documentUrlOf(document, allocator) catch null;
}

/// An opener policy whose value and report-only value are "unsafe-none".
fn allUnsafeNone(policy: fetch_mod.internal.OpenerPolicy) bool {
    return policy.value == .unsafe_none and policy.report_only_value == .unsafe_none;
}

fn frameAncestorsBlock(integration: *IFrameIntegration, record: *Navigation, response: *const navigation_fetch.NavigationFetchResult) bool {
    if (integration.iframe_element == null or response.is_network_error) return false;
    const headers = response.headers orelse return false;
    const csp_value = headers.get("content-security-policy");
    const report_only = headers.get("content-security-policy-report-only");
    if (csp_value == null and report_only == null) return false;
    const allocator = integration.allocator;
    const response_url = if (response.final_url.len > 0) response.final_url else record.url;
    var container = fetch_mod.internal.PolicyContainer.fromResponseHeaders(allocator, .{
        .url = response_url,
        .csp = csp_value,
        .csp_report_only = report_only,
        .reporting_endpoints = headers.get("reporting-endpoints"),
        .integrity_policy = headers.get("integrity-policy"),
        .integrity_policy_report_only = headers.get("integrity-policy-report-only"),
    }) catch return false;
    defer container.deinit();
    const scheme = navigate_steps.schemeOf(response_url);
    const is_local = std.mem.eql(u8, scheme, "about") or std.mem.eql(u8, scheme, "blob") or std.mem.eql(u8, scheme, "data");

    // § 6.4.2.1 steps 5-6: the container documents' origins, innermost
    // first, as their ASCII serializations parse.
    const csp = @import("csp");
    const AncestorOrigin = csp.directives.frame_ancestors.AncestorOrigin;
    var ancestors: std.ArrayListUnmanaged(AncestorOrigin) = .empty;
    defer ancestors.deinit(allocator);
    var serialized: std.ArrayListUnmanaged([]u8) = .empty;
    defer {
        for (serialized.items) |bytes| allocator.free(bytes);
        serialized.deinit(allocator);
    }
    var document = containerDocumentOf(integration);
    while (document) |doc| {
        const origin = documentOriginOf(doc, allocator);
        if (origin) |owned| serialized.append(allocator, owned) catch {
            allocator.free(owned);
            return true;
        };
        ancestors.append(allocator, if (origin) |o| ancestorOriginOf(o) else null) catch return true;
        const window = (interfaces.Document.get_defaultView(doc) catch null) orelse break;
        const parent_container = dom_module.navigable_container.of(window) orelse break;
        document = interfaces.Node.get_ownerDocument(parent_container) catch null;
    }
    var report_context: NavigationResponseReporter = .{
        .sender = if (containerDocumentOf(integration)) |parent| windowOfRealm(parent.ctx) else null,
        .url = response_url,
        .response = response,
        .endpoints = container.endpoints,
    };
    return csp.directives.frame_ancestors.checkNavigationResponse(&container.csp_list, is_local, ancestors.items, response_url, .{ .context = &report_context, .report = NavigationResponseReporter.report });
}

/// HTML §7.7 "check a navigation response's adherence to `X-Frame-Options`"
/// for this navigable's response: true when the response does NOT adhere
/// (must be blocked as a network error). The algorithm is
/// html_core.navigation.security_policies.checkAdherence, the one
/// implementation (lane smalls3 item 2, ruling smalls3-4); this gathers its
/// inputs. Fails closed on allocation failure so an OOM never lets a frame
/// bypass `X-Frame-Options`.
fn xFrameOptionsBlocks(integration: *IFrameIntegration, record: *const Navigation, response: *const navigation_fetch.NavigationFetchResult) bool {
    // Step 1's "child navigable": a navigable with a container (iframe,
    // frame, embed or object) - a top-level one has none, and adheres.
    if (integration.iframe_element == null or response.is_network_error) return false;
    const headers = response.headers orelse return false;
    // No header: step 3 finds none and the algorithm returns true whatever
    // step 2 found, which has no side effects - so the CSP list is not
    // parsed for the common response.
    const raw_xfo = headers.get("x-frame-options") orelse return false;
    const allocator = integration.allocator;
    const response_url = if (response.final_url.len > 0) response.final_url else record.url;

    // Step 2's CSP list: the response's (`Content-Security-Policy-Report-Only`
    // makes report-only policies, which step 2.1 skips).
    var container: ?fetch_mod.internal.PolicyContainer = null;
    defer if (container) |*c| c.deinit();
    if (headers.get("content-security-policy")) |csp_value| {
        container = fetch_mod.internal.PolicyContainer.fromResponseHeaders(allocator, .{
            .url = response_url,
            .csp = csp_value,
        }) catch return true;
    }

    var origins: XFrameOptionsOrigins = .{ .integration = integration, .allocator = allocator, .response_url = response_url };
    defer origins.deinit();
    const adheres = html_core.navigation.security_policies.checkAdherence(
        allocator,
        true,
        if (container) |*c| &c.csp_list else null,
        raw_xfo,
        &origins,
    ) catch return true;
    return !adheres;
}

/// Step 9's origins for `xFrameOptionsBlocks`, gathered only if the
/// algorithm reaches step 9. Golden Rule 2: All three shipping browsers
/// compare each ancestor's origin against the response URL's tuple origin
/// (NOT a sandboxed target iframe's opaque origin, which the spec's
/// destinationOrigin - navigation params' origin - would be), while still
/// blocking when any ancestor has an opaque origin: Chromium
/// ancestor_throttle.cc, WebKit FrameLoader.cpp and Gecko
/// FramingChecker.cpp (security_policies.sameOriginAncestorsAdhere). A URL
/// that does not parse, or an origin that cannot be had, is null and fails
/// closed.
const XFrameOptionsOrigins = struct {
    integration: *IFrameIntegration,
    allocator: std.mem.Allocator,
    response_url: []const u8,
    destination: ?[]u8 = null,
    ancestors: std.ArrayListUnmanaged(?[]const u8) = .empty,

    pub fn get(self: *XFrameOptionsOrigins) error{OutOfMemory}!html_core.navigation.security_policies.Origins {
        self.destination = destination: {
            var url_record = basic_parser.parse(self.allocator, self.response_url, null) catch |err| {
                if (@as(anyerror, err) == error.OutOfMemory) return error.OutOfMemory;
                break :destination null;
            };
            defer url_record.deinit();
            const origin = url_origin.getOrigin(self.allocator, &url_record) catch |err| {
                if (@as(anyerror, err) == error.OutOfMemory) return error.OutOfMemory;
                break :destination null;
            };
            defer origin.deinit(self.allocator);
            break :destination origin.serialize(self.allocator) catch |err| {
                if (@as(anyerror, err) == error.OutOfMemory) return error.OutOfMemory;
                break :destination null;
            };
        };
        // Step 9.1-9.2: every container document up the chain.
        var document = containerDocumentOf(self.integration);
        while (document) |doc| {
            const origin = documentOriginOf(doc, self.allocator);
            self.ancestors.append(self.allocator, origin) catch {
                if (origin) |owned| self.allocator.free(owned);
                return error.OutOfMemory;
            };
            const window = (interfaces.Document.get_defaultView(doc) catch null) orelse break;
            const parent_container = dom_module.navigable_container.of(window) orelse break;
            document = interfaces.Node.get_ownerDocument(parent_container) catch null;
        }
        return .{ .destination = self.destination, .ancestors = self.ancestors.items };
    }

    fn deinit(self: *XFrameOptionsOrigins) void {
        if (self.destination) |owned| self.allocator.free(owned);
        for (self.ancestors.items) |maybe_origin| {
            if (maybe_origin) |owned| self.allocator.free(owned);
        }
        self.ancestors.deinit(self.allocator);
    }
};

/// Borrowed only during the synchronous CSP check; the public reporting
/// helper snapshots all native values before queuing delivery.
const NavigationResponseReporter = struct {
    sender: ?*runtime.Instance,
    url: []const u8,
    response: *const navigation_fetch.NavigationFetchResult,
    endpoints: ?*fetch_mod.internal.policy_container.Endpoints,

    fn report(context: *anyopaque, violation: *const @import("csp").violation_events.Violation) void {
        const self: *NavigationResponseReporter = @ptrCast(@alignCast(context));
        dom_module.csp_violations.reportNavigationResponse(self.sender orelse return, violation, .{
            .url = self.url,
            .referrer = self.response.referrer orelse "",
            .status = self.response.status,
            .endpoints = self.endpoints,
        }) catch {};
    }
};

/// A serialized tuple origin ("scheme://host[:port]") as frame-ancestors
/// matches it; null for "null", an opaque origin.
fn ancestorOriginOf(origin: []const u8) @import("csp").directives.frame_ancestors.AncestorOrigin {
    const sep = std.mem.indexOf(u8, origin, "://") orelse return null;
    const authority = origin[sep + 3 ..];
    const host_end = if (authority.len > 0 and authority[0] == '[')
        (std.mem.indexOfScalar(u8, authority, ']') orelse return null) + 1
    else
        std.mem.indexOfScalar(u8, authority, ':') orelse authority.len;
    const port: ?u16 = if (host_end < authority.len and authority[host_end] == ':')
        std.fmt.parseInt(u16, authority[host_end + 1 ..], 10) catch return null
    else
        null;
    return .{ .scheme = origin[0..sep], .host = authority[0..host_end], .port = port };
}

/// "Get an element's noopener" step 3 for an element of `document` and
/// `url`: the relevant settings object is the document's window's.
fn blobForcesNoopener(document: *runtime.Instance, url: []const u8) bool {
    const window = (interfaces.Document.get_defaultView(document) catch null) orelse return false;
    return dom_module.blob_partition.forcesNoopener(window, url);
}

/// The storage key, serialized, of the reserved environment a frame's
/// navigation to the blob URL `url` fetches for: the blob URL's origin,
/// under its container document's environment (dom.blob_partition). OWNED
/// (`allocator`); null when the container has no storage key (no window,
/// or a realm no Browser made) - the blob is then not obtained.
fn reservedBlobStorageKey(allocator: std.mem.Allocator, integration: *IFrameIntegration, url: []const u8) error{OutOfMemory}!?[]u8 {
    const origin = dom_module.blob_partition.blobURLOrigin(url) orelse return null;
    const document = containerDocumentOf(integration) orelse return null;
    const window = (interfaces.Document.get_defaultView(document) catch null) orelse return null;
    const container_key = (try dom_module.global_settings.storageKeyForNonStoragePurposesOf(window)) orelse return null;
    return try dom_module.blob_partition.nestedStorageKey(allocator, container_key, origin);
}

/// Fetch "determine the network partition key" for a top-level
/// traversable's navigation request to `url`: its reserved client's top-level
/// origin is null, so step 2 takes the top-level creation URL's - `url`'s -
/// origin, and step 4 obtains its site (HTML "obtain a site"). OWNED by
/// `allocator`; null for an opaque origin or no memory - the request then
/// bypasses the partitioned stores.
fn topLevelPartitionKey(allocator: std.mem.Allocator, url: []const u8) ?[]u8 {
    const origin = fetch_mod.internal.origins.serializedOriginOf(allocator, url) catch return null;
    defer allocator.free(origin);
    if (std.mem.eql(u8, origin, "null")) return null;
    return html_module.agent_clusters.siteOf(allocator, origin) catch null;
}

/// The document `integration`'s iframe element is in - its navigable's
/// embedding document - or null for a popup.
fn containerDocumentOf(integration: *IFrameIntegration) ?*runtime.Instance {
    const element: *runtime.Instance = @ptrCast(@alignCast(integration.iframe_element orelse return null));
    return interfaces.Node.get_ownerDocument(element) catch null;
}

/// HTML "determine the creation sandboxing flags" for `integration`'s
/// navigable's active browsing context, given its container ("embedder"):
/// with one, the container's iframe sandboxing flag set (empty for any other
/// element, which has no sandbox attribute) united with its node document's
/// active sandboxing flag set; with none - a popup - its popup sandboxing
/// flag set.
/// Spec: https://html.spec.whatwg.org/multipage/browsers.html#determining-the-creation-sandboxing-flags
fn creationSandboxingFlagsOf(integration: *IFrameIntegration) SandboxingFlagSet {
    if (integration.iframe_element != null) {
        const container_document = containerDocumentOf(integration);
        return sandboxing.creationSandboxingFlags(.{ .embedder = .{
            .iframe_flags = integration.iframe_sandboxing_flags,
            .container_document_flags = if (container_document) |document| dom_module.document_scripts.activeSandboxingFlags(document) else .empty,
        } });
    }
    const browsing_context = integration.browsing_context orelse return .empty;
    return sandboxing.creationSandboxingFlags(.{ .popup = browsing_context.popup_sandboxing_flags });
}

/// "Create and initialize a Document object" step 9: `document`, which
/// `browsing_context`'s navigable just made, takes the policy container its
/// commit chose, if one is waiting.
fn givePolicyContainer(document: *runtime.Instance, browsing_context: *html_core.BrowsingContext) void {
    const integration = integrationOfBrowsingContext(browsing_context) orelse return;
    if (integration.takeNextPolicyContainer()) |container| dom_module.policy_containers.set(document, container);
}

/// HTML "create and initialize a Document object" step 14: the new
/// document's referrer - the navigation request's referrer as main fetch
/// left it, waiting on the navigable (IFrameIntegration.next_referrer). The
/// empty string when there is none, or no request was fetched.
/// html_core.navigation.observer `committed`: `document` (just made, linked
/// to its Window and its navigable, its parser not yet run) is
/// `browsing_context`'s active document, the document of the navigation
/// whose commit runs now (IFrameIntegration.committing_navigation_id; 0 for
/// an initial about:blank document), at the URL that commit recorded.
fn reportCommitted(browsing_context: *html_core.BrowsingContext, document: *runtime.Instance, mime_type: []const u8) void {
    const list = browsing_context.navigables orelse return;
    if (list.observer == null) return;
    const integration = integrationOfBrowsingContext(browsing_context);
    const navigation_id: u64 = if (integration) |i| i.committing_navigation_id else 0;
    if (integration) |i| i.committed_navigation_id = navigation_id;
    const url: []const u8 = if (navigation_id != 0) (if (integration.?.loaded_url) |u| u else "about:blank") else "about:blank";
    // `kind`, Blink's CommitReason: the initial about:blank document's
    // (kInitialization) and a javascript: URL's result (kJavascriptUrl) say
    // so as they commit; everything else is regular.
    observer.notify(list, .{ .navigable_id = browsing_context.id, .navigation_id = navigation_id, .event = .{ .committed = .{
        .url = url,
        .document = .{ .document = document, .generation = runtime.SlabAllocator.generationOf(document) },
        .mime_type = mime_type,
        .error_page = if (integration) |i| i.committing_error_page else false,
        .kind = if (integration) |i| i.committing_kind else .regular,
    } } });
}

/// html_core.navigation.document_start: the host's document-start scripts
/// for `document`, the new active document of `browsing_context`, whose
/// Window realm is set up and whose parser has not run - Blink's
/// probe::DidCreateMainWorldContext point (document_start.zig). They may run
/// script: what they change, the commit goes on with.
fn runDocumentStart(browsing_context: *html_core.BrowsingContext, document: *runtime.Instance) void {
    const list = browsing_context.navigables orelse return;
    if (list.document_start == null) return;
    const integration = integrationOfBrowsingContext(browsing_context);
    const navigation_id: u64 = if (integration) |i| i.committing_navigation_id else 0;
    const url: []const u8 = if (navigation_id != 0) (if (integration.?.loaded_url) |u| u else "about:blank") else "about:blank";
    html_core.navigation.document_start.run(list, .{
        .navigable_id = browsing_context.id,
        .navigation_id = navigation_id,
        .realm = @ptrCast(document.ctx),
        .document = .{ .document = document, .generation = runtime.SlabAllocator.generationOf(document) },
        .url = url,
    });
}

/// html_core.navigation.observer `committed` for a document the back/forward
/// cache shows again (`restored`), at its own URL.
fn reportRestored(browsing_context: *html_core.BrowsingContext, document: *runtime.Instance) void {
    const list = browsing_context.navigables orelse return;
    if (list.observer == null) return;
    const allocator = document.ctx.allocator;
    const url = interfaces.Document.get_URL(document) catch return;
    defer allocator.free(url);
    var content_type = interfaces.Document.get_contentType(document) catch return;
    defer content_type.deinit(allocator);
    observer.notify(list, .{ .navigable_id = browsing_context.id, .event = .{ .committed = .{
        .url = url,
        .document = .{ .document = document, .generation = runtime.SlabAllocator.generationOf(document) },
        .mime_type = content_type.asSlice(),
        .restored = true,
    } } });
}

/// HTML 6.2 "set the initial visibility state" of `document` to its
/// navigable's traversable navigable's system visibility state - "initialize
/// the navigable" step 6 for an initial about:blank document, "activate
/// history entry" step 6 for a document a navigation made. Done as the
/// document is made, before its parser runs a script, as the document becomes
/// its navigable's active document in the same commit (the parse is inside
/// it). A document the back/forward cache restores keeps the reactivation
/// path's own visibility steps.
fn giveInitialVisibilityState(document: *runtime.Instance, browsing_context: *html_core.BrowsingContext) void {
    dom_module.visibility_state.setInitial(document, switch (browsing_context.traversableSystemVisibility()) {
        .visible => .visible,
        .hidden => .hidden,
    });
}

fn giveReferrer(document: *runtime.Instance, browsing_context: *html_core.BrowsingContext) void {
    const integration = integrationOfBrowsingContext(browsing_context) orelse return;
    const referrer = integration.next_referrer orelse return;
    document_internals.setReferrer(document, referrer) catch {};
}

/// HTML "create and initialize a Document object" step 17: "If
/// navigationParams's response has a `Refresh` header", the shared
/// declarative refresh steps with the document and the header's value
/// (isomorphic decoded, waiting on the navigable) - before the parser runs,
/// so a later meta refresh finds "will declaratively refresh" set.
fn giveRefresh(document: *runtime.Instance, browsing_context: *html_core.BrowsingContext) void {
    const integration = integrationOfBrowsingContext(browsing_context) orelse return;
    const value = integration.next_refresh orelse return;
    document_lifecycle.declarativeRefresh(document, value, null);
}

/// The response's `X-Robots-Tag`, which the document keeps for its host
/// (dom.document_rare_data.robots_tag): not the HTML standard's, a crawl
/// signal of GitHub #465's page record, taken where step 17 takes the
/// Refresh header.
fn giveRobotsTag(document: *runtime.Instance, browsing_context: *html_core.BrowsingContext) void {
    const integration = integrationOfBrowsingContext(browsing_context) orelse return;
    const value = integration.next_robots_tag orelse return;
    dom_module.document_rare_data.setRobotsTag(document, value) catch {};
}

/// `document`'s document base URL, serialized, owned by `allocator`; null
/// when it cannot be read.
fn documentBaseUrl(document: *runtime.Instance, allocator: std.mem.Allocator) ?[]u8 {
    const base = interfaces.Node.get_baseURI(document) catch return null;
    defer document.ctx.allocator.free(base);
    return allocator.dupe(u8, base) catch null;
}

/// Unload the navigable's active document and its descendants, inside its
/// realm - the unload handlers run from the event loop, not from script -
/// with the pageswap event `page_swap` names fired at it first. False when
/// the realm is gone, or the pageswap event's listeners took the navigable
/// or its document away.
///
/// `kept` is set when the unload kept the document for the back/forward
/// cache (dom.bfcache): it was not destroyed, and the caller hands it and
/// its realm to the cache - or destroys it.
fn unloadActiveDocument(integration: *IFrameIntegration, page_swap: ?*const PageSwapStep, kept: *?KeptDocument, window_fate: WindowFate, timing: ?*document_lifecycle.UnloadTimingInfo) bool {
    const ctx = navigableContext(integration) orelse return false;
    var unloaded = true;
    if (!inRealm(ctx, unloadActive, .{ integration, page_swap, &unloaded, kept, window_fate, timing })) return false;
    return unloaded;
}

fn unloadActive(integration: *IFrameIntegration, page_swap: ?*const PageSwapStep, unloaded: *bool, kept: *?KeptDocument, window_fate: WindowFate, timing: ?*document_lifecycle.UnloadTimingInfo) void {
    if (activeDocumentOf(integration)) |old| unloaded.* = unloadDocumentAndDescendantsKeeping(old, integration, page_swap, kept, window_fate, timing);
}

/// "Deactivate a document for a cross-document navigation" step 5.1's
/// firePageSwapBeforeUnload: "fire the pageswap event" given the displayed
/// document, targetEntry, the navigation type, and a null viewTransition.
const PageSwapStep = struct {
    allocator: std.mem.Allocator,
    /// targetEntry, owned.
    target: html_core.navigation.joint_history.EntrySnapshot,
    navigation_type: dom_module.navigation_api.Kind,
    has_activation: bool,

    fn deinit(self: *PageSwapStep) void {
        self.target.deinit(self.allocator);
    }
};

/// What `runCommit` fires pageswap with for `record`, deciding - before the
/// displayed document unloads - the new document's origin, and the entry a
/// push or replace will commit (kept on `record` for `recordInHistory`).
/// Null when the navigable has no history to name an entry in.
fn pageSwapOf(integration: *IFrameIntegration, record: *Navigation, response: *const navigation_fetch.NavigationFetchResult) ?PageSwapStep {
    const bc = integration.browsing_context orelse return null;
    const history = bc.ensureHistoryEntries(&history_documents.infoOf) catch return null;
    const allocator = history.allocator;
    const final_url = if (response.final_url.len > 0) response.final_url else record.url;
    const origin = navigationParamsOrigin(integration, record.final_sandboxing_flags, final_url, if (record.srcdoc == null) record.initiator_origin else null, integration.allocator) catch return null;
    if (record.target_origin) |old| integration.allocator.free(old);
    record.target_origin = origin;

    const kind: dom_module.navigation_api.Kind = if (record.traversal_entry != 0)
        (if (record.traversal_entry == record.traversal_from) .reload else .traverse)
    else if (record.history_handling == .push) .push else .replace;
    const target = if (record.traversal_entry != 0) blk: {
        const entry = history.entryById(record.traversal_entry) orelse return null;
        break :blk history.snapshot(entry) catch return null;
    } else blk: {
        const prepared = history.prepareDocument(bc.id, origin, jointHandling(record.history_handling));
        record.prepared = prepared;
        break :blk history.preparedSnapshot(bc.id, final_url, origin, prepared) catch return null;
    };

    // "Fire the pageswap event" step 4: "targetEntry's document's origin is
    // same origin with displayedDocument's origin; and targetEntry's
    // document's was created via cross-origin redirects is false, or its
    // latest entry is not null" - never, with no bfcache.
    const displayed_window: ?*runtime.Instance = if (bc.getActiveWindow()) |w| @ptrCast(@alignCast(w)) else null;
    const displayed_origin = originOfWindow(displayed_window, integration.allocator) catch null;
    defer if (displayed_origin) |o| integration.allocator.free(o);
    const same_origin = if (displayed_origin) |o| !std.mem.eql(u8, o, "null") and std.mem.eql(u8, o, origin) else false;
    return .{
        .allocator = allocator,
        .target = target,
        .navigation_type = kind,
        .has_activation = same_origin and !response.has_cross_origin_redirects,
    };
}

/// HTML "a Document's not restored reasons" for the document `record`
/// commits: its top-level traversable's traversed-to entry's document
/// state's, for a back/forward traversal (not a reload); null otherwise.
fn notRestoredReasonsOf(integration: *IFrameIntegration, record: *const Navigation) ?*const dom_module.performance_timeline.NotRestoredReasons {
    if (record.traversal_entry == 0 or record.traversal_entry == record.traversal_from) return null;
    const bc = integration.browsing_context orelse return null;
    if (bc.parent != null) return null;
    const history = bc.getTop().joint_history orelse return null;
    return history.notRestoredReasons(record.traversal_entry);
}

/// The pageswap step of "unload a document and its descendants" (6.1), at
/// `document` in its realm. False when its listeners took the navigable
/// away, or the document is no longer the one it shows: the unload stops
/// there, as the navigable's removal has unloaded it already.
fn firePageSwapAt(document: *runtime.Instance, generation: u64, integration: *IFrameIntegration, step: *const PageSwapStep) bool {
    const window = (interfaces.Document.get_defaultView(document) catch null) orelse return true;
    dom_module.navigation_api.firePageSwap(window, .{
        .navigation_type = step.navigation_type,
        .target = &step.target,
        .has_activation = step.has_activation,
    });
    if (integration.state == .discarded or integration.browsing_context == null) return false;
    if (runtime.SlabAllocator.generationOf(document) != generation) return false;
    return activeDocumentOf(integration) == document;
}

/// `runCommit`'s commit, inside the realm the document goes in.
fn commitNavigation(integration: *IFrameIntegration, record: *Navigation, response: *navigation_fetch.NavigationFetchResult) void {
    const ctx = navigableContext(integration) orelse return endLoadDelay(integration);
    if (!inRealm(ctx, commitInRealm, .{ integration, record, response })) endLoadDelay(integration);
}

/// navigationParams's navigation timing type for the document `record`
/// commits: a traversal to the entry it leaves is a reload (as the
/// navigation API's activation reads it), any other is back_forward; a push
/// or replace navigates.
fn navigationTimingTypeOf(record: *const Navigation) dom_module.performance_timeline.NavigationType {
    if (record.traversal_entry == 0) return .navigate;
    if (record.traversal_entry == record.traversal_from) return .reload;
    return .back_forward;
}

fn commitInRealm(integration: *IFrameIntegration, record: *Navigation, response: *navigation_fetch.NavigationFetchResult) void {
    // The entry is in the traversable's history before the new document's
    // parser runs, as "finalize a cross-document navigation" puts it there
    // before any of the document's script: history.length counts it, and a
    // location.reload() from an inline script reloads it, not the entry the
    // navigation left.
    const final_url = if (response.final_url.len > 0) response.final_url else record.url;
    // The origin decided before the displayed document unloaded, as the
    // pageswap event saw it.
    const computed: ?[]u8 = if (record.target_origin == null) navigationParamsOrigin(integration, record.final_sandboxing_flags, final_url, if (record.srcdoc == null) record.initiator_origin else null, integration.allocator) catch null else null;
    defer if (computed) |o| integration.allocator.free(o);
    const origin: []const u8 = record.target_origin orelse computed orelse "null";
    // "Activate history entry" step 1 (lane forms1 b2, C6): the leaving
    // document's form control states, saved before the entry changes.
    savePersistedState(integration, record);
    const document_state = recordInHistory(integration, record, final_url, origin);
    // Whether the back/forward cache may keep the document this response
    // makes, should a navigation leave it (`mayKeepInBfcache`).
    if (document_state) |state| {
        if (integration.browsing_context) |bc| {
            if (bc.jointHistory() catch null) |history| {
                history.setKeepableResponse(state, keepableResponse(record, response, final_url));
                // HTML "navigate" step 22's document state: its initiator
                // origin and request referrer, which a traversal that
                // populates it again sends (`navigate`, below step 19).
                history.setInitiator(state, record.request_origin, record.referrer);
            }
        }
    }
    if (record.history_policy_container) |*container| {
        if (document_state) |state| {
            if (integration.browsing_context) |bc| {
                if (bc.jointHistory() catch null) |history| history.setHistoryPolicyContainer(state, container) catch {};
            }
        }
    }
    // "Create and initialize a Document object": Navigation Timing's "create
    // the navigation timing entry" for the document about to be made in the
    // navigable's realm (realmForDocument made or chose it) - which also
    // makes the navigation's start time its time origin - before the
    // document's parser, and any of its script, runs. A response with no
    // fetch timing info - about:srcdoc, about:blank (whose fetch Crane does
    // not make), the embedder's markup, a network error's document - gets
    // the entry of a document with no fetch (whatwg/html 30f7046075: the
    // fallback timing info; ruling frames1-1 for about:blank).
    if (response.timing == null) {
        if (navigableContext(integration)) |realm| {
            dom_module.performance_timeline.createNoFetchNavigationTimingEntry(realm, final_url, record.navigation_start, navigationTimingTypeOf(record)) catch |err|
                log.debug("[navigation] no navigation timing entry for {s}: {s}", .{ record.url, @errorName(err) });
        }
    }
    if (response.timing) |*timing| {
        if (navigableContext(integration)) |realm| {
            // A response no network carried (blob:, data:, file:) reports
            // what dom.performance_timeline.no_network_entry_values says:
            // its response body info as Fetch left it, and no transfer size.
            const no_network = !timing.from_network;
            const sizes_from_fetch = no_network and dom_module.performance_timeline.no_network_entry_values.body_sizes_from_fetch;
            const report: fetch_mod.internal.TimingReport = .{
                .timing_info = &timing.timing_info,
                .url = final_url,
                .initiator_type = .other,
                .cache_state = timing.cache_state,
                .body_info = .{
                    .encoded_size = if (sizes_from_fetch) timing.encoded_body_size else if (response.body) |b| b.len else 0,
                    .decoded_size = if (sizes_from_fetch) timing.decoded_body_size else if (response.body) |b| b.len else 0,
                    .content_encoding = timing.content_encoding,
                },
                .response_status = timing.response_status,
                .timing_allow_passed = !no_network or dom_module.performance_timeline.no_network_entry_values.expose_transfer_size,
            };
            dom_module.performance_timeline.createNavigationTimingEntry(realm, .{
                .report = &report,
                // The navigation's start: the document's time origin.
                .navigation_start = record.navigation_start,
                .unload_event_start = timing.unload_event_start,
                .unload_event_end = timing.unload_event_end,
                // The response's service worker timing info (fetch copied
                // it into the timing info, HTTP fetch step 3.5.3).
                .service_worker_timing = timing.timing_info.service_worker_timing_info,
                .redirect_count = timing.redirect_count,
                // A body still arriving: its sizes come at its end (the
                // parser's navigationBodyEnded).
                .body_arriving = response.body_stream != null,
                // Step 11: the document's not restored reasons - a
                // top-level traversable's, after a back/forward traversal.
                // Null after a reload, though HTML keeps the document state
                // (and so its reasons) across one: Chromium, the one engine
                // that ships NotRestoredReasons, resets them, and
                // performance-navigation-timing-reload.tentative expects
                // null (Edge 157 passes it on wpt.fyi). Null after a
                // traversal whose fetch was redirected too: the reasons are
                // the original page's, not the redirect target's (Chromium
                // NavigationRequest::OnRedirectChecksComplete resets the
                // commit's not_restored_reasons at every redirect; HTML says
                // nothing of it): not-restored-reasons/
                // redirect-on-history.window.js, which Chrome 157 passes.
                .not_restored_reasons = if (timing.redirect_count > 0 or response.has_cross_origin_redirects) null else notRestoredReasonsOf(integration, record),
                .navigation_type = navigationTimingTypeOf(record),
            }) catch |err| log.debug("[navigation] no navigation timing entry for {s}: {s}", .{ record.url, @errorName(err) });
        }
    }
    // "Create and initialize a Document object" step 4's origin -
    // navigationParams's - for the document the commit makes.
    integration.setNextOrigin(navigationParamsOriginRecord(integration, record, response, final_url, origin));
    defer integration.setNextOrigin(null);
    integration.next_document_state = document_state;
    defer integration.next_document_state = null;
    integration.next_persisted_state = persistedStateOf(integration, record);
    defer integration.next_persisted_state = null;
    // The navigation observer's `committed`, told by the document factory
    // when the new document is made (`reportCommitted`): this navigation's.
    integration.committing_navigation_id = record.id;
    integration.committing_error_page = response.is_network_error;
    defer {
        if (integration.committed_navigation_id == record.id) record.committed_reported = true;
        integration.committing_navigation_id = 0;
        integration.committing_error_page = false;
    }
    integration.commitResponse(record.url, response) catch |err| {
        log.debug("[navigation] commit of {s} failed: {s}", .{ record.url, @errorName(err) });
        endLoadDelay(integration);
        return;
    };
    attachDocument(integration, document_state, response.is_network_error);
    recordUnkeepableResponse(integration, record, response, final_url);
    restorePersistedState(integration);
    // A push cleared the traversable's forward session history, other
    // navigables' entries with it: their navigation APIs dispose of them.
    if (record.traversal_entry == 0 and record.history_handling == .push) {
        if (integration.browsing_context) |bc| {
            dom_module.navigation_api.entriesRemoved(@ptrCast(bc.getTop()));
            // HTML "clear the forward session history" destroys each removed
            // entry's document: the cached ones among them go.
            pruneCachedPages(integration, bc.getTop());
        }
    }
    finishParserlessNavigation(integration);
}

/// HTML 7.4.6.5 "save persisted state" step 2, as "activate history entry"
/// step 1 runs it for the navigable's active session history entry: the
/// leaving document's form control states (html.forms.form_state - Blink's
/// FormController, which HistoryItem::SetDocumentState keeps; WebKit
/// HistoryController::saveDocumentState) go into the entry it shows - the
/// one a traversal leaves, the one listed before the unload made way for
/// (lane nav2 F1's listed_previous), or the navigable's current one. Its
/// unload has run; the document is still the navigable's active one. None
/// for the initial about:blank, whose entry a navigation replaces.
fn savePersistedState(integration: *IFrameIntegration, record: *const Navigation) void {
    const bc = integration.browsing_context orelse return;
    const document = activeDocumentOf(integration) orelse return;
    if (document_lifecycle.isInitialAboutBlank(document)) return;
    const history = bc.jointHistory() catch return;
    const entry_id: u64 = if (record.traversal_entry != 0)
        record.traversal_from
    else if (record.listed_previous) |previous|
        previous.id
    else if (history.currentEntry(bc.id)) |entry|
        entry.id
    else
        return;
    const bytes = html_module.forms.form_state.save(history.allocator, document) catch return;
    _ = history.setPersistedUserState(entry_id, bytes);
}

/// HTML 7.4.6.5 "restore persisted state" step 2, for the document a
/// back/forward traversal made: the entry's form control states are its new
/// controls' (Blink DocumentLoader::DidInstallNewDocument ->
/// SetStateForNewControls), restored once its parser finishes. Not after a
/// reload - golden rule 2, the browsers split and the majority restores
/// only on back/forward: Chrome (DocumentLoader::DidInstallNewDocument, only
/// IsBackForwardOrRestore) and Safari (HistoryController::restoreDocumentState
/// returns for FrameLoadType::Reload*) do not restore on reload, Firefox
/// (nsDocShell's layout history state on a soft reload) does.
///
/// The states go to the document when it is made, before its parser runs
/// (createNavigationDocument takes `next_persisted_state`), so that a load
/// completed at the end of the parse restores them; this gives them to a
/// document made with no parser, which did not take them.
fn restorePersistedState(integration: *IFrameIntegration) void {
    const bytes = integration.next_persisted_state orelse return;
    integration.next_persisted_state = null;
    const document = activeDocumentOf(integration) orelse return;
    html_module.forms.form_state.setStateForNewControls(document, bytes);
}

/// The persisted form control states `record`'s traversal restores
/// (restorePersistedState), borrowed from the joint history; null for any
/// other navigation.
fn persistedStateOf(integration: *IFrameIntegration, record: *const Navigation) ?[]const u8 {
    if (record.traversal_entry == 0 or record.traversal_entry == record.traversal_from) return null;
    const bc = integration.browsing_context orelse return null;
    const history = bc.jointHistory() catch return null;
    return history.persistedUserState(record.traversal_entry);
}

/// "Finalize a cross-document navigation" steps 5-10: the new document's
/// entry, pushed or replacing the navigable's current one in the
/// traversable's history - or, for a traversal, the entry it repopulates -
/// recorded as the document is about to be made. Its URL is `url` (the
/// response's) and its document state's origin `origin` (serialized): the
/// navigation params' origin, which exists before the document does. The
/// navigable's active window is still the one the navigation leaves, so its
/// origin is not the new document's. Returns the entry's document state,
/// which `attachDocument` gives the document once it exists; null when
/// nothing was recorded.
fn recordInHistory(integration: *IFrameIntegration, record: *Navigation, url: []const u8, origin: []const u8) ?u64 {
    const bc = integration.browsing_context orelse return null;
    const history = bc.jointHistory() catch return null;
    const joint_history = html_core.navigation.joint_history;
    // "Apply the history step" 12.1: previousEntry - the navigable's active
    // entry before this navigation changes it: the one a traversal leaves,
    // or the current one, which a push leaves and a replace changes in place.
    const previous_entry: ?*joint_history.Entry = if (record.traversal_entry != 0)
        history.entryById(record.traversal_from)
    else
        history.currentEntry(bc.id);
    // An entry whose document is the initial about:blank is never the
    // activation's old entry: step 7.4 requires "previousEntryForActivation's
    // document's is initial about:blank is false", and a navigation away from
    // it is a replace, which leaves it out of the entry list (step 7.3).
    // Asked of the navigable's active document - the previous entry's, for
    // a navigation (a traversal's from-entry may name a document gone since).
    const previous_is_initial = record.traversal_entry == 0 and
        (if (activeDocumentOf(integration)) |doc| document_lifecycle.isInitialAboutBlank(doc) else false);
    var previous: ?joint_history.EntrySnapshot = if (previous_entry) |entry|
        (if (previous_is_initial) null else history.snapshot(entry) catch null)
    else
        null;
    // recordActivation takes it; anything left here goes.
    defer if (previous) |*p| p.deinit(history.allocator);
    // Lane nav2 F1: the commit listed the entry before the unload
    // (listBeforeUnload) - its "apply the push/replace history step" makes
    // its document active now: "update document for history step
    // application" writes the navigable's view, the leaving document's
    // later same-document entries are no longer active (dropped: their
    // finalize steps find nothing), and the apply's step 14 stops waiting
    // for this navigable - its step 20 goes on from the queue.
    //
    // Stated deviation: the other documents' views are written here too -
    // step 18 early, at the activation, not in tasks after it. Crane parses
    // the new document synchronously inside this commit and queues its load
    // event from that parse, so step 18's tasks would run after the frame's
    // load event: its container's onload, and its own inline scripts, would
    // read the parent's history.length from before the push, which neither
    // the browsers (Chromium's Navigator::DidNavigate broadcasts the new
    // index and length to every renderer of the page with the commit,
    // PageBroadcast::SetHistoryIndexAndLength) nor the spec's own ordering -
    // where the parser runs long after step 18 - shows (docs/lessons/architecture-a-commit-that-parses-
    // synchronously-must-record-history-first.md). Only the unload sees the
    // views held.
    if (record.listed) |listed| {
        const entry = history.entryById(listed.entry) orelse return null;
        const state = entry.document_state;
        const taken = record.listed_previous;
        record.listed_previous = null;
        history.recordActivation(listed.entry, if (record.history_handling == .push) .push else .replace, taken) catch {};
        history.dropPending(bc.id);
        history.releaseAllViews();
        if (record.traversal_wait) |wait| {
            record.traversal_wait = null;
            html_core.navigation.traversal_queue.TraversalQueue.populationEnded(wait.navigables, wait.traversable_id, wait.token, wait.navigable);
        }
        return state;
    }
    if (record.traversal_entry != 0) {
        const entry = history.entryById(record.traversal_entry) orelse return null;
        const kind: joint_history.NavigationType = if (record.traversal_entry == record.traversal_from) .reload else .traverse;
        // The browser's record of the step (user agent data, never read by
        // HTML) is not changed by a reload's commit: the browser's own
        // reload marked it as it began (Browser.reloadTraversable,
        // JointHistory.recordReload), and a reload the page made keeps it,
        // as Chrome's does (Chrome 160: location.reload() and history.go(0)
        // leave a link entry a link).
        const state = entry.document_state;
        const taken = previous;
        previous = null;
        history.recordActivation(entry.id, kind, taken) catch {};
        // "Activate history entry": the leaving document's pending
        // same-document entries - made after this traversal's continuation
        // for the navigable - are no longer active; their finalize steps do
        // nothing (JointHistory.finalizeSameDocument, step 2's case).
        history.dropPending(bc.id);
        // "Update document for history step application" for the document
        // the traversal makes: the leaving document has unloaded, and none of
        // the new one's script has run - its view of the history is written
        // now (JointHistory.holdView).
        history.releaseView(bc.id);
        // "Apply the history step" step 14 waits for this navigable's change
        // job - its new document made active - and no longer: the document
        // parses and loads in tasks after, while the traversable's next
        // queued traversal may already run (a same-document back() after a
        // cross-document one lands before the new document's load event,
        // overlapping-navigations-and-traversals/cross-document-traversal-
        // same-document-traversal.html). Reported once; the record's end
        // reports nothing more.
        if (record.traversal_wait) |wait| {
            record.traversal_wait = null;
            html_core.navigation.traversal_queue.TraversalQueue.populationEnded(wait.navigables, wait.traversable_id, wait.token, wait.navigable);
        }
        return state;
    }
    const handling = jointHandling(record.history_handling);
    const committed = if (record.prepared) |prepared|
        history.commitPreparedDocument(bc.id, url, null, origin, handling, prepared)
    else
        history.commitDocument(bc.id, url, null, origin, handling);
    committed catch return null;
    // Navigate step 24.4: the document state's resource is documentResource
    // - a srcdoc document's markup, which a traversal back loads again - and
    // its about base URL is initiatorBaseURLSnapshot (step 22.3).
    if (record.srcdoc) |markup| history.setCurrentResource(bc.id, markup) catch {};
    if (record.markup) |markup| history.setCurrentResource(bc.id, markup) catch {};
    if (record.initiator_base_url) |base| history.setCurrentAboutBaseUrl(bc.id, base) catch {};
    const current = history.currentEntry(bc.id) orelse return null;
    if (bc.parent == null) history.recordNavigationEntry(current.id, navigationEntryTransition(record), record.url);
    // "Update document for history step application" step 7's inputs, for
    // navigation.activation, before any of the document's script runs.
    const taken = previous;
    previous = null;
    history.recordActivation(current.id, if (handling == .push) .push else .replace, taken) catch {};
    return current.document_state;
}

/// "Finalize a cross-document navigation" steps 5-9 and "apply the
/// push/replace history step" step 8 for `record`, on the traversal queue
/// (lane nav2 F1), right before the displayed document unloads: the entry
/// pageswap names is listed - with the response's URL and the navigation
/// params' origin pageSwapOf decided - and the apply `waiter` names begins
/// (apply_history_step.beginPushReplace). The activation's old entry is
/// taken first, as the listing finds it. Nothing for a traversal's
/// population (its own apply listed nothing new), or with no history or no
/// memory: then the commit lists the entry after the unload
/// (recordInHistory), as before F1.
fn listBeforeUnload(integration: *IFrameIntegration, record: *Navigation, response: *const navigation_fetch.NavigationFetchResult, waiter: dom_module.navigables.TraversalWaiter) void {
    if (record.traversal_entry != 0) return;
    const bc = integration.browsing_context orelse return;
    const history = bc.jointHistory() catch return;
    const origin = record.target_origin orelse return;
    const final_url = if (response.final_url.len > 0) response.final_url else record.url;
    // "Apply the history step" 12.1's previousEntry, as recordInHistory
    // takes it: none for the initial about:blank document.
    const previous_is_initial = if (activeDocumentOf(integration)) |doc| document_lifecycle.isInitialAboutBlank(doc) else false;
    var previous: ?html_core.navigation.joint_history.EntrySnapshot = if (previous_is_initial)
        null
    else if (history.currentEntry(bc.id)) |entry|
        history.snapshot(entry) catch null
    else
        null;
    // Every view held first: the listing rewrites the views, and the
    // documents must go on reading what they read until the spec writes it
    // (the apply's holds, from beginPushReplace, are these).
    history.holdAllViews();
    const listed = history.listCrossDocument(bc.id, final_url, null, origin, jointHandling(record.history_handling), record.prepared) catch {
        history.releaseAllViews();
        if (previous) |*p| p.deinit(history.allocator);
        return;
    };
    record.listed = listed;
    // The browser's record of a top-level commit's step (user agent data).
    if (bc.parent == null) history.recordNavigationEntry(listed.entry, navigationEntryTransition(record), record.url);
    record.listed_previous = previous;
    record.listed_previous_allocator = history.allocator;
    // Navigate step 24.4: the document state's resource is documentResource
    // and its about base URL is initiatorBaseURLSnapshot (step 22.3).
    if (record.srcdoc) |markup| history.setEntryResource(listed.entry, markup) catch {};
    if (record.markup) |markup| history.setEntryResource(listed.entry, markup) catch {};
    if (record.initiator_base_url) |base| history.setEntryAboutBaseUrl(listed.entry, base) catch {};
    html_core.navigation.apply_history_step.beginPushReplace(bc, waiter, listed);
}

/// The recorded entry's document state takes the document the commit made:
/// every entry of it, pushState's and fragment navigations' made by the
/// document's scripts as it parsed among them.
fn attachDocument(integration: *IFrameIntegration, document_state: ?u64, error_page: bool) void {
    // The host page's traversable: the host's names for the page's document
    // follow the commit.
    defer if (integration.host_realms) |host| if (host.committed) |notify| {
        if (integration.browsing_context) |bc| if (bc.getActiveDocument()) |document| notify(host.context, document, error_page);
    };
    const state = document_state orelse return;
    const bc = integration.browsing_context orelse return;
    const history = bc.jointHistory() catch return;
    history.setDocumentOfState(state, bc.getActiveDocument());
}

/// HTML "determining the origin" for the document a navigation to `url`
/// makes - the navigation params' origin - serialized and owned by
/// `allocator`, computed from what exists before the document does:
///
/// 1. "If sandboxFlags has its sandboxed origin browsing context flag set,
///    then return a new opaque origin": "null" when `flags`, the navigation's
///    final sandboxing flag set, has it.
/// 2-3. A URL that matches about:blank, or about:srcdoc, inherits: its
///    container document's origin (a popup's: the window it replaces). This
///    is the origin the new Window reports (IFrameIntegration's
///    parseOriginFromURL gives about: URLs the container origin), where the
///    spec gives about:blank the initiator's.
/// 4. Otherwise `url`'s origin, as the URL Standard serializes it.
fn navigationParamsOrigin(integration: *IFrameIntegration, flags: SandboxingFlagSet, url: []const u8, initiator: ?*const OriginRecord, allocator: std.mem.Allocator) ![]u8 {
    const bc = integration.browsing_context orelse return allocator.dupe(u8, "null");
    if (flags.origin) return allocator.dupe(u8, "null");
    // "Determining the origin" step 2: about:blank's origin is the
    // initiator's, as navigationParamsOriginRecord gives the document - for
    // a popup navigated to about:blank by its opener, the opener's, not the
    // origin of the document the popup shows. (The serialization the entry
    // and the pageswap event record, which a traversal back to the entry
    // takes again.)
    if (navigate_steps.matchesAboutBlank(url)) {
        if (initiator) |origin| {
            if (origin.serialized) |serialized| return allocator.dupe(u8, serialized);
        }
    }
    if (navigate_steps.matchesAboutBlank(url) or navigate_steps.matchesAboutSrcdoc(url)) {
        const container_window: ?*runtime.Instance = blk: {
            const element: *runtime.Instance = @ptrCast(@alignCast(integration.iframe_element orelse break :blk null));
            const container = nodeDocumentOf(element) orelse break :blk null;
            break :blk interfaces.Document.get_defaultView(container) catch null;
        };
        const active: ?*runtime.Instance = if (bc.getActiveWindow()) |w| @ptrCast(@alignCast(w)) else null;
        return originOfWindow(container_window orelse active, allocator);
    }
    var record = basic_parser.parse(allocator, url, null) catch return allocator.dupe(u8, "null");
    defer record.deinit();
    const origin = try url_origin.getOrigin(allocator, &record);
    defer origin.deinit(allocator);
    return origin.serialize(allocator);
}

/// navigationParams's origin as the record the committed document is made
/// with (one reference; null leaves it an origin of its own), following
/// `navigationParamsOrigin`, whose serialization is `serialized`:
///
/// - a network error's document, and any document whose final sandboxing
///   flag set has the sandboxed origin browsing context flag: a new opaque
///   origin;
/// - about:blank and about:srcdoc: the container document's origin record
///   itself (a popup's: its active document's), shared - so a domain set
///   in either document is both documents'
///   (windows/document-domain-nested-navigate.window.js);
/// - otherwise a new origin, `serialized`.
fn navigationParamsOriginRecord(
    integration: *IFrameIntegration,
    record: *const Navigation,
    response: *const navigation_fetch.NavigationFetchResult,
    url: []const u8,
    serialized: []const u8,
) ?*OriginRecord {
    const allocator = integration.allocator;
    if (response.is_network_error) return OriginRecord.create(allocator, "null") catch null;
    // The inline PDF viewer document: "Let origin be a new opaque origin"
    // (HTML 7.5.7 step 1).
    if (integration.responseIsPdfViewer(response)) return OriginRecord.create(allocator, "null") catch null;
    // "Determining the origin" step 1, given navigationParams's final
    // sandboxing flag set - the target's sandboxing flags united with the
    // policy container's CSP-derived ones (CSP 4.3 "sandbox"): "If
    // sandboxFlags has its sandboxed origin browsing context flag set, then
    // return a new opaque origin."
    if (record.final_sandboxing_flags.origin) return OriginRecord.create(allocator, "null") catch null;
    if (record.srcdoc == null and navigate_steps.matchesAboutBlank(url)) {
        // "Determining the origin" step 2: about:blank's origin is the
        // initiator's - the source document's, which for a popup the opener
        // navigates is the opener's, not the popup's active document's.
        if (record.initiator_origin) |initiator| return initiator.retain();
    }
    if (record.srcdoc != null or navigate_steps.matchesAboutBlank(url) or navigate_steps.matchesAboutSrcdoc(url)) {
        const container_document: ?*runtime.Instance = if (integration.iframe_element) |element|
            (interfaces.Node.get_ownerDocument(@ptrCast(@alignCast(element))) catch null)
        else
            null;
        const from = container_document orelse activeDocumentOf(integration) orelse return null;
        const shared = (dom_module.document_origin.shareable(from) catch null) orelse return null;
        return shared.retain();
    }
    return OriginRecord.create(allocator, serialized) catch null;
}

/// `window`'s origin, serialized ("null" without one). Owned.
fn originOfWindow(window: ?*runtime.Instance, allocator: std.mem.Allocator) ![]u8 {
    const w = window orelse return allocator.dupe(u8, "null");
    const origin = interfaces.Window.get_origin(w) catch return allocator.dupe(u8, "null");
    defer w.ctx.allocator.free(origin);
    return allocator.dupe(u8, origin);
}

/// How a top-level navigation came, as the browser records its history step
/// (joint_history.NavigationEntryRecord: user agent data, never read by
/// HTML) - Chrome's page transition: the one a host named (CDP
/// Target.createTarget's auto_toplevel, Page.navigate's transitionType), a
/// form submission's form_submit, the browser UI's typed (CDP Page.navigate,
/// the address bar), anything a document started a link (Chrome 157 and
/// 160, tests/devtools/mcp1_history_test.zig and
/// cdp450_navigation_history_test.zig).
fn navigationEntryTransition(record: *const Navigation) html_core.navigation.joint_history.NavigationEntryRecord.Transition {
    if (record.page_transition) |transition| return transition;
    if (record.csp_navigation_type == .form_submission) return .form_submit;
    if (record.browser_initiated) return .typed;
    return .link;
}

fn jointHandling(handling: navigate_steps.HistoryHandling) html_core.navigation.joint_history.HistoryHandling {
    return switch (handling) {
        .push => .push,
        .replace => .replace,
    };
}

/// dom.navigables: a history traversal navigates `browsing_context_ptr`'s
/// navigable to the entry it traverses to - from its document state's
/// resource, when that is a srcdoc document's markup. The top-level page
/// cannot be replaced, so only a frame or popup can.
fn traverseNavigable(browsing_context_ptr: *anyopaque, entry_id: u64, url: []const u8, resource: ?[]const u8, from_entry_id: u64, waiter: ?dom_module.navigables.TraversalWaiter, refresh: bool) bool {
    const traversed: *html_core.BrowsingContext = @ptrCast(@alignCast(browsing_context_ptr));
    // The Browser's list outlives the navigation: what traversalInFlight
    // checks the integration against once the navigation may have ended it.
    const list = traversed.navigables orelse return false;
    for (list.integrations.items) |integration| {
        const bc = integration.browsing_context orelse continue;
        if (@as(*anyopaque, @ptrCast(bc)) != browsing_context_ptr) continue;
        // The entry's document is kept in the back/forward cache: shown
        // again, with no fetch.
        if (restoreFromBfcache(integration, bc, entry_id, from_entry_id)) return false;
        // A srcdoc/about:blank entry's document restores the about base URL
        // recorded on its document state when it was first navigated to (HTML
        // "document state" / whatwg/html#9506), falling back to the container
        // document's current base URL only if none was recorded.
        // The host page's entry an embedder's load made keeps the
        // embedder's markup: re-created from it at the entry's URL.
        // A declarative refresh's reload: the refreshing document - still the
        // navigable's active one - is its request's referrer.
        const referrer_document: ?*runtime.Instance = if (refresh) activeDocumentOf(integration) else null;
        if (integration.host_realms != null) {
            navigate(integration, url, .{ .history_behavior = .replace, .traversal_entry = entry_id, .traversal_from = from_entry_id, .markup = resource, .traversal_waiter = waiter, .referrer_document = referrer_document });
            return traversalInFlight(list, integration, waiter);
        }
        const stored_about_base_url: ?[]const u8 = if (bc.jointHistory() catch null) |history|
            history.entryAboutBaseUrl(entry_id)
        else
            null;
        const source: ?*runtime.Instance = if (resource != null) blk: {
            const element: *runtime.Instance = @ptrCast(@alignCast(integration.iframe_element orelse break :blk null));
            break :blk nodeDocumentOf(element);
        } else null;
        navigate(integration, url, .{ .source_document = source, .history_behavior = .replace, .traversal_entry = entry_id, .traversal_from = from_entry_id, .srcdoc = resource, .about_base_url = stored_about_base_url, .traversal_waiter = waiter, .referrer_document = referrer_document });
        return traversalInFlight(list, integration, waiter);
    }
    return false;
}

/// Whether `integration`'s ongoing navigation is the population `waiter`
/// waits for, still in flight: it will report its end when its record goes.
/// `integration` is checked to be live first - the navigation may have
/// ended its navigable.
fn traversalInFlight(list: *const Navigables, integration: *IFrameIntegration, waiter: ?dom_module.navigables.TraversalWaiter) bool {
    const w = waiter orelse return false;
    if (!list.listsIntegration(integration)) return false;
    const id = switch (integration.ongoing_navigation) {
        .id => |id| id,
        .traversal => integration.traversal_navigation,
        .none => return false,
    };
    const record = navigationById(list, id) orelse return false;
    const wait = record.traversal_wait orelse return false;
    return wait.token == w.token and wait.traversable_id == w.traversable_id;
}

/// HTML §14.2: XML EOF uses the same "the end" as HTML. The XML parser is
/// not implemented yet, but its received document still needs completion.
/// Loading HTML may instead own a suspended parser; leave its EOF to it.
fn finishParserlessNavigation(integration: *IFrameIntegration) void {
    const content_type = integration.getLoadedContentType() orelse return;
    if (html_module.navigation.document_type.classify(content_type) != .xml) return;
    const document = activeDocumentOf(integration) orelse return endLoadDelay(integration);
    document_lifecycle.finishWithoutParser(document);
}

/// "Unload a document and its descendants": its child navigables' documents
/// first, then `document`. Their navigations in flight end with them, and
/// their windows' timers stop ("unloading document cleanup steps" 4.2).
fn unloadDocumentAndDescendants(document: *runtime.Instance, integration: *IFrameIntegration) void {
    _ = unloadDocumentAndDescendantsSwapping(document, integration, null);
}

/// `unloadDocumentAndDescendantsSwapping` for a navigation away from
/// `document`: the back/forward cache may keep it (unload step 5's
/// intendToKeepInBfcache: `mayKeepInBfcache`, then dom.bfcache.mayKeep).
/// `kept` is set when it did: the document is unloaded, not destroyed, and
/// its history entry still has it.
fn unloadDocumentAndDescendantsKeeping(document: *runtime.Instance, integration: *IFrameIntegration, page_swap: ?*const PageSwapStep, kept: *?KeptDocument, window_fate: WindowFate, timing: ?*document_lifecycle.UnloadTimingInfo) bool {
    return unloadDocumentTree(document, integration, page_swap, kept, window_fate, timing);
}

/// `unloadDocumentAndDescendants` with firePageSwapSteps: the pageswap event
/// `page_swap` names, fired at `document` after its descendants have
/// unloaded and before it does (step 6.1). False when that event's
/// listeners took the navigable or `document` away before it unloaded.
///
/// `document` is going: a navigation replaces it, or its traversable
/// closes. Unloaded, each document here is destroyed too ("unload" step 20:
/// none is salvageable without a bfcache), and then so are the navigables
/// of `document`'s iframes (`destroyChildNavigables`).
fn unloadDocumentAndDescendantsSwapping(document: *runtime.Instance, integration: *IFrameIntegration, page_swap: ?*const PageSwapStep) bool {
    return unloadDocumentTree(document, integration, page_swap, null, .discarded, null);
}

/// The unload of `unloadDocumentAndDescendantsSwapping`, keeping `document`
/// for the back/forward cache when `kept` is given and it may be kept.
/// `window_fate` is what becomes of the navigable's own window: kept for the
/// next document when that document reuses it (HTML "create and initialize
/// a Document object" step 6; commitAfterFinalize decides it before this
/// unload), discarded otherwise.
/// `timing`, when given, is HTML's unloadTimingInfo for `document`'s own
/// unload ("unload a document and its descendants" passes it to the unload
/// of `document` alone, not to its descendants').
fn unloadDocumentTree(document: *runtime.Instance, integration: *IFrameIntegration, page_swap: ?*const PageSwapStep, kept: ?*?KeptDocument, window_fate: WindowFate, timing: ?*document_lifecycle.UnloadTimingInfo) bool {
    const allocator = integration.allocator;
    var documents = dom_module.navigables.inclusiveDescendantDocuments(document, allocator);
    defer documents.deinit(allocator);
    // Unload step 5, before any of the tree's handlers run: the user agent
    // intends to keep `document` - the navigable's part, then its features'
    // and its own (dom.bfcache.mayKeep, which records the reasons of what
    // keeps it out, so pagehide reports persisted false) - and, since bfcache
    // phase C, each of its frames' documents the same way: a page is kept
    // with all of its frames or not at all.
    const offer = kept != null and mayKeepInBfcache(integration, document) and mayKeepTree(documents.items);
    const generation = runtime.SlabAllocator.generationOf(document);
    // "Unload" step 19 for a top-level traversable's document: "build not
    // restored reasons for a top-level traversable and its descendants",
    // read now, while every document of the tree is fully active, and
    // completed once the cleanup steps (step 18, run below by
    // destroyWindowDocuments) have recorded their reasons (dom.bfcache
    // .Builder), into the document state of the entry that showed it.
    var reasons = NotRestoredReasonsStep.begin(document, integration);
    defer reasons.deinit();
    // The order: a document first, then its child navigables' documents, in
    // tree order, each unloaded while its parent's unload counter is still
    // raised - so a child's pagehide or unload handler that calls
    // parent.document.open() finds the parent unloading, and the open is
    // ignored. Stated deviation from HTML "unload a document and its
    // descendants" (7.5.9), which since the 2022 navigation rewrite unloads
    // the child navigables' documents first (step 4) and the document after
    // them (step 6), each in its own task. Golden rule 2: the spec text
    // changed, but neither the lag case (WPT never updated to the new order;
    // no implementation bugs filed) nor the all-three-declined case (no
    // statement of intent) can be shown, and Chrome 157, Firefox 160 and
    // Safari 27.2 all unload the parent first with its children inside it
    // (wpt.fyi stable at 2358bd4835, unloading-documents/001.html: Firefox
    // passes "0123456789", Chrome and Safari give "01238" - the parent's
    // pagehide before the child's, no unload events for that popup -
    // 003.html and 005.html likewise; Blink's FrameLoader::DetachDocument
    // fires the document's unload events, then LocalFrame::DetachChildren).
    // The integrator's ruling, 2026-11-14 7:08 PM ET; whatwg/html issue draft
    // tmp/orchestration/data/nav4-unload-order-issue.md.
    //
    // And so a document is destroyed (unload step 20, not salvageable) only
    // after its descendants have unloaded - below, children first - not at
    // the end of its own unload: a child's unload handlers still find the
    // parent's realm and document, so a listener the parent's script added
    // to the child's window runs and reaches the frame through
    // iframe.contentWindow, as in all three browsers (Blink's
    // FrameLoader::DetachDocument: the document's unload events, then
    // LocalFrame::DetachChildren, then Document::Shutdown;
    // fetch/api/redirect/redirect-keepalive.any.js, whose keepalive fetch
    // such a listener sends from a window its opener closes: Chrome 157,
    // Firefox 160 and Safari 27.2 pass 12/12 on wpt.fyi stable at
    // 2358bd4835).
    // Tree order from the list (parents first, breadth first); out of memory
    // the list's own order, still every parent before its children.
    const order: ?[]usize = preorder(documents.items, allocator) catch null;
    defer if (order) |o| allocator.free(o);
    // The documents whose unload counter this walk raised after their own
    // unload, lowered once the whole tree is unloaded.
    var raised: std.ArrayListUnmanaged(dom_module.navigables.DocumentEntry) = .empty;
    defer {
        for (raised.items) |entry| {
            if (runtime.SlabAllocator.generationOf(entry.document) == entry.generation) dom_module.document_internals.decrementUnloadCounter(entry.document);
        }
        raised.deinit(allocator);
    }
    for (0..documents.items.len) |k| {
        const i = if (order) |o| o[k] else k;
        const entry = documents.items[i];
        if (runtime.SlabAllocator.generationOf(entry.document) != entry.generation) continue;
        if (entry.browsing_context) |child_bc| {
            if (integrationOfBrowsingContext(child_bc)) |child| {
                if (child != integration) abandonNavigationsOf(child);
            }
        }
        if (i == 0) if (page_swap) |step| {
            if (!firePageSwapAt(entry.document, entry.generation, integration, step)) return false;
        };
        // The intent is given right before the unload that consumes it -
        // after pageswap, whose listeners may end this unload early - for
        // every document of a page that may be kept.
        if (offer) dom_module.bfcache.intendToKeep(entry.document);
        // A document whose load event never ran - its navigable navigated
        // while it loaded - is destroyed with no pagehide and no unload, as
        // the browsers do it: Blink's Document::DispatchUnloadEvents returns
        // at once while load_event_progress_ is kLoadEventNotRun, and
        // WebKit's FrameLoader::dispatchUnloadEvents fires them only after
        // m_didCallImplicitClose. HTML's "unload a document" fires unload at
        // any document that is not salvageable; golden rule 2 - two of
        // three - follows Chrome and Safari, for every navigable alike (the
        // embedder's page did so alone before lane loadpath1 gave it this
        // path). Either way it is destroyed after its descendants (below).
        if (document_lifecycle.isCompletelyLoaded(entry.document)) document_lifecycle.unloadLeavingDestroyTimed(entry.document, if (i == 0) timing else null);
        if (runtime.SlabAllocator.generationOf(entry.document) != entry.generation) continue;
        // Its children unload while it is still unloading (above).
        dom_module.document_internals.incrementUnloadCounter(entry.document);
        raised.append(allocator, entry) catch dom_module.document_internals.decrementUnloadCounter(entry.document);
        // A document the back/forward cache keeps stays its entry's; any
        // other is not kept for traversal: an entry that held it will be
        // repopulated by a navigation.
        if (offer and dom_module.bfcache.isKept(entry.document)) continue;
        if (integration.browsing_context) |bc| {
            if (bc.getTop().joint_history) |history| history.forgetDocument(@ptrCast(entry.document));
        }
    }
    // Step 20 for each document the back/forward cache did not keep, now that
    // the whole tree has unloaded: destroyed, children first (the walk's
    // order backwards), as "destroy a document and its descendants" orders
    // it. A document a handler already destroyed - its frame removed while
    // it unloaded - is not destroyed again.
    var back = documents.items.len;
    while (back > 0) {
        back -= 1;
        const entry = documents.items[if (order) |o| o[back] else back];
        if (runtime.SlabAllocator.generationOf(entry.document) != entry.generation) continue;
        if (offer and dom_module.bfcache.isKept(entry.document)) continue;
        if (document_lifecycle.isDestroyed(entry.document)) continue;
        document_lifecycle.destroy(entry.document);
    }
    // Step 18 for each document: the unloading document cleanup steps - or,
    // for a kept one, only the store steps (dom.navigables). A window the
    // next document keeps runs the document steps alone: the global's own
    // teardown (a ReportingObserver's registration, a BroadcastChannel's
    // keep) waits for that global's end.
    if (integration.browsing_context) |bc| dom_module.navigables.destroyWindowDocuments(bc, window_fate);
    reasons.finish(integration);
    // Kept: the page, with every one of its frames (a store step's reason,
    // recorded by destroyWindowDocuments, can still have made a document
    // unsalvageable: then nothing of it is kept).
    if (kept) |out| if (offer and runtime.SlabAllocator.generationOf(document) == generation and treeKept(documents.items)) {
        if (keptPageOf(integration, documents.items, &reasons)) |page| {
            out.* = page;
            return true;
        } else |_| {}
    };
    // Not kept: what the unloads kept goes now, and so do the navigables of
    // its iframes.
    if (offer) destroyKeptTree(integration, documents.items);
    destroyChildNavigables(integration);
    return true;
}

/// Unload step 5's part for the frames (bfcache phase C): each descendant
/// navigable's document may be kept too - its features' and its own part
/// (dom.bfcache.mayKeep, which records the reasons of what keeps it out, so
/// not restored reasons name the frame) - every one asked, none skipped.
fn mayKeepTree(documents: []const dom_module.navigables.DocumentEntry) bool {
    var all = true;
    for (documents) |entry| {
        if (runtime.SlabAllocator.generationOf(entry.document) != entry.generation) return false;
        if (!dom_module.bfcache.mayKeep(entry.document)) all = false;
    }
    return all;
}

/// Whether every document of the tree is still there and its unload kept it.
fn treeKept(documents: []const dom_module.navigables.DocumentEntry) bool {
    for (documents) |entry| {
        if (runtime.SlabAllocator.generationOf(entry.document) != entry.generation) return false;
        if (!dom_module.bfcache.isKept(entry.document)) return false;
    }
    return true;
}

/// `documents` - a page's tree, parents first - in tree order: a document,
/// then each of its child navigables' documents with their own descendants,
/// in the order its containers come in its tree (the list's order among
/// siblings). Indices into `documents`, OWNED by the caller.
fn preorder(documents: []const dom_module.navigables.DocumentEntry, allocator: std.mem.Allocator) error{OutOfMemory}![]usize {
    const n = documents.len;
    const out = try allocator.alloc(usize, n);
    errdefer allocator.free(out);
    // Each entry's parent: the entry whose document is its navigable's
    // parent's active document.
    const parents = try allocator.alloc(?usize, n);
    defer allocator.free(parents);
    for (documents, 0..) |entry, i| {
        parents[i] = null;
        const bc = entry.browsing_context orelse continue;
        const parent_bc = bc.parent orelse continue;
        const parent_document = parent_bc.getActiveDocument() orelse continue;
        for (documents[0..i], 0..) |candidate, j| {
            if (@as(*anyopaque, @ptrCast(candidate.document)) == parent_document) {
                parents[i] = j;
                break;
            }
        }
    }
    // Depth first from the root, with an explicit stack of entries whose
    // children are still to be visited.
    var stack: std.ArrayListUnmanaged(usize) = .empty;
    defer stack.deinit(allocator);
    var emitted: usize = 0;
    if (n == 0) return out;
    out[0] = 0;
    emitted = 1;
    try stack.append(allocator, 0);
    // The next child of each entry still to visit.
    const next_child = try allocator.alloc(usize, n);
    defer allocator.free(next_child);
    @memset(next_child, 0);
    while (stack.items.len > 0) {
        const top = stack.items[stack.items.len - 1];
        var found: ?usize = null;
        var c = @max(next_child[top], top + 1);
        while (c < n) : (c += 1) {
            if (parents[c] == top) {
                found = c;
                break;
            }
        }
        if (found) |child| {
            next_child[top] = child + 1;
            out[emitted] = child;
            emitted += 1;
            try stack.append(allocator, child);
        } else _ = stack.pop();
    }
    // Entries no parent was found for (a navigable that left the tree while
    // the list was made) come last, in the list's order.
    if (emitted < n) {
        for (0..n) |i| {
            if (std.mem.indexOfScalar(usize, out[0..emitted], i) == null) {
                out[emitted] = i;
                emitted += 1;
            }
        }
    }
    return out;
}

/// "Unload" step 19, for a top-level traversable (a popup: Crane's top-level
/// page is never unloaded by a navigation): its not restored reasons, kept
/// with the document state of the history entry that showed `document`.
const NotRestoredReasonsStep = struct {
    builder: ?dom_module.bfcache.Builder = null,
    document_state: u64 = 0,

    fn begin(document: *runtime.Instance, integration: *IFrameIntegration) NotRestoredReasonsStep {
        const bc = integration.browsing_context orelse return .{};
        if (bc.parent != null) return .{};
        const history = bc.getTop().joint_history orelse return .{};
        const state = history.documentStateOf(@ptrCast(document)) orelse return .{};
        const builder = dom_module.bfcache.Builder.begin(document, integration.allocator) catch return .{};
        return .{ .builder = builder, .document_state = state };
    }

    fn finish(self: *NotRestoredReasonsStep, integration: *IFrameIntegration) void {
        const builder = if (self.builder) |*b| b else return;
        const bc = integration.browsing_context orelse return;
        const history = bc.getTop().joint_history orelse return;
        const tree = builder.finish() catch return;
        history.setNotRestoredReasons(self.document_state, tree);
    }

    fn deinit(self: *NotRestoredReasonsStep) void {
        if (self.builder) |*b| b.deinit();
    }

    /// `document`'s node in the tree `finish` kept (dom.bfcache.Builder
    /// .nodeOf): where a reason the back/forward cache records for it later
    /// goes (KeptFrame.reasons_node). Null with no tree, or for a document
    /// whose node the page does not see.
    fn nodeOf(self: *const NotRestoredReasonsStep, document: *const runtime.Instance) ?u32 {
        const builder = if (self.builder) |*b| b else return null;
        return builder.nodeOf(document);
    }
};

/// The navigables of the iframes in a document that is going - unloaded and
/// destroyed by `unloadDocumentAndDescendantsSwapping` - are destroyed after
/// it, before a new document takes its place. HTML's navigable tree hangs off
/// active documents: a navigable's child navigables are the content
/// navigables of the navigable containers in its active document
/// ("document-tree child navigables"), so once the document is unloaded and
/// destroyed they are nobody's children. Each goes as a removed iframe's
/// does - "destroy a child navigable" step 3, its container's content
/// navigable is null - through the integration that owns it: its browsing
/// context leaves `integration`'s children, closes and lets go of its own
/// (BrowsingContext.discard), and its iframe's contentWindow reads null. The
/// order is Blink's FrameLoader::DetachDocument: the unload event, then
/// LocalFrame::DetachChildren (each child frame's Frame::Detach, which
/// unlinks it from its parent - Frame::RemoveChild), then the old document's
/// shutdown, and only then CommitDocumentLoader for the new one.
///
/// They stayed on the list until the replaced document's iframe elements
/// were collected, which freed their browsing contexts there: "definitely
/// close" walked a freed one (BrowsingContext.collectDescendants, SIGSEGV at
/// 0xaaaa...), and History's traversal made a joint session history on a
/// freed and reused one - a leak, and a write into another object's memory.
///
/// Their session history entries stay: they are the replaced document's
/// nested histories, and the traversable's steps still count them. Their
/// realms end as they did, with their integrations.
fn destroyChildNavigables(integration: *IFrameIntegration) void {
    var i: usize = if (integration.browsing_context) |bc| bc.children.items.len else 0;
    while (i > 0) {
        i -= 1;
        // Read again each time: a child's navigation API hears its
        // navigation abort below, and script can take the navigable, or
        // more of its children, away meanwhile.
        const bc = integration.browsing_context orelse return;
        if (i >= bc.children.items.len) continue;
        const child = bc.children.items[i];
        if (integrationOfBrowsingContext(child)) |owner| {
            // HTML "destroy a document and its descendants" destroys the
            // child navigable, as "destroy a child navigable" does for a
            // removed container: its realm leaves the container element -
            // which stays in the destroyed document, garbage once that goes -
            // and is detached from a task, unless the navigation's detach of
            // this navigable's own realm detached it first
            // (dom.navigables.queueRemovedFrameRealmEnd). Left with the
            // element, it ended when the collector freed the element, and
            // with it the Window that script still held through the frame's
            // WindowProxy (event-listeners.window.js, "Illegal invocation"
            // 1 run in 11; crane/flk4-navigated-frame-window-survives-gc.html).
            if (owner.state != .discarded) {
                if (child.container) |container| dom_module.navigables.queueRemovedFrameRealmEnd(@ptrCast(@alignCast(container)), owner);
            }
            owner.onRemovedFromDocument();
        } else {
            // A context whose integration made no realm for it: no navigable
            // to destroy, but not `bc`'s child either.
            child.removeFromParent();
        }
    }
}

/// HTML "navigate to a fragment" (§7.4.2.3.3) - synchronous: the navigate
/// event, then the document's URL changes now, and hashchange is queued if
/// the fragment did. Scrolling (15: no layout) is not modelled, stated.
fn navigateToFragment(integration: *IFrameIntegration, url: []const u8, old_url: []const u8, handling: navigate_steps.HistoryHandling, options: NavigateOptions) void {
    const allocator = integration.allocator;
    // Steps 1-5: the navigate event, with the destination's navigation API
    // state - navigate()'s, else the active entry's. "If continue is false,
    // then return."
    var destination_state: html_core.navigation.joint_history.SerializedState = .undefined;
    defer destination_state.deinit(allocator);
    if (integration.browsing_context) |bc| {
        if (options.navigation_api_state) |state| {
            destination_state = state.clone(allocator) catch .undefined;
        } else if (bc.ensureHistoryEntries(&history_documents.infoOf)) |history| {
            if (history.currentEntry(bc.id)) |entry| destination_state = entry.api_state.clone(allocator) catch .undefined;
        } else |_| {}
        if (bc.getActiveWindow()) |window| {
            if (!dom_module.navigation_api.firePushReplaceReload(@ptrCast(@alignCast(window)), .{
                .navigation_type = if (handling == .push) .push else .replace,
                .destination_url = url,
                .is_same_document = true,
                .user_involvement = options.user_involvement,
                .source_element = options.source_element,
                .navigation_api_state = destination_state,
            })) return;
        }
    }
    // The event's handlers ran script: a navigable taken away is not
    // navigated.
    if (integration.state == .discarded) return;
    // Steps 6-14: the new entry on the same document, with the destination's
    // navigation API state and a null classic history API state, made the
    // navigable's active entry - pending in the joint session history until
    // "finalize a same-document navigation" (step 18) lists it - and the
    // document's History index and length its best guess (steps 10-12, and
    // step 15's update writes them).
    var pending: ?html_core.navigation.joint_history.SameDocumentNavigation = null;
    if (integration.browsing_context) |bc| {
        if (bc.ensureHistoryEntries(&history_documents.infoOf)) |history| {
            // The entry left keeps the viewport's scroll position ("save
            // persisted state", JointHistory.saveScrollPosition).
            if (bc.getActiveWindow()) |raw| {
                const frame_window: *runtime.Instance = @ptrCast(@alignCast(raw));
                history.saveScrollPosition(bc.id, interfaces.Window.get_scrollX(frame_window) catch 0, interfaces.Window.get_scrollY(frame_window) catch 0);
            }
            const api_state = destination_state.clone(allocator) catch null;
            pending = history.navigateSameDocument(bc.id, url, .null, jointHandling(handling), api_state) catch null;
            // The browser's record of a push the browser itself made at the
            // top level (user agent data): typed, or the transition the host
            // named - Chrome 160 lists Page.navigate to a fragment as typed,
            // or as its transitionType, where a page's is a link
            // (NavigationControllerImpl::RendererDidNavigateToNewEntry ->
            // UpdateNavigationEntryDetails: params.transition). A frame's
            // step clones its top-level step's record.
            if (pending) |nav| if (bc.parent == null and options.user_involvement == .browser_ui) {
                history.setPendingTransition(nav.entry, options.page_transition orelse .typed);
            };
        } else |_| {}
    }
    // Step 12: "Set navigable's active document's URL to url."
    integration.setDocumentUrl(url);
    // The navigation observer: a same-document navigation (CDP
    // navigatedWithinDocument).
    if (integration.browsing_context) |bc| observer.notify(bc.navigables, .{ .navigable_id = bc.id, .event = .{ .same_document = .{ .url = url, .kind = .fragment } } });
    // Step 15, "update document for history step application" 6.4.2:
    // "Update the navigation API entries for a same-document navigation
    // given navigation, historyEntry, and historyHandling."
    if (integration.browsing_context) |bc| {
        if (bc.getActiveWindow()) |window| {
            dom_module.navigation_api.sameDocumentNavigation(@ptrCast(@alignCast(window)), switch (handling) {
                .push => .push,
                .replace => .replace,
            });
        }
    }
    // Step 15, "update document for history step application" step 6.4.3:
    // "Fire an event named popstate at document's relevant global object,
    // using PopStateEvent, with the state attribute initialized to
    // document's history object's state" - null: step 6.3 restored it from
    // the new entry, whose classic history API state is never carried over.
    if (integration.state != .discarded) {
        if (integration.browsing_context) |bc| {
            if (bc.getActiveWindow()) |window| firePopStateNull(@ptrCast(@alignCast(window)));
        }
    }
    // Step 6.4.5: "If oldURL's fragment is not equal to entry's URL's
    // fragment, then queue a global task ... to fire an event named
    // hashchange".
    const old_fragment = navigate_steps.fragmentOf(old_url);
    const new_fragment = navigate_steps.fragmentOf(url);
    const same = if (old_fragment) |a| (if (new_fragment) |b| std.mem.eql(u8, a, b) else false) else new_fragment == null;
    if (!same) queueHashChange(integration, old_url, url);
    // Step 16: "Scroll to the fragment given navigable's active document" -
    // which sets its target element (:target), now that its URL is the
    // fragment's. The popstate listeners may have taken the frame away.
    if (integration.state == .discarded) return;
    if (activeDocumentOf(integration)) |document| dom_module.fragment_scroll.scrollToTheFragment(document);
    // Steps 17-18: "Append the following session history synchronous
    // navigation steps involving navigable to traversable: finalize a
    // same-document navigation" (lane nav2 E). Not for a navigable gone
    // meanwhile: its pending entries went with it.
    const nav = pending orelse return;
    if (integration.state == .discarded) return;
    const bc = integration.browsing_context orelse return;
    html_core.navigation.apply_history_step.finalizeSameDocument(bc, allocator, nav);
}

/// "Update document for history step application" step 6.4.3 for a
/// fragment navigation's entry: popstate at `window`, its state null.
fn firePopStateNull(window: *runtime.Instance) void {
    const event = interfaces.PopStateEvent.call_constructor(
        window.ctx,
        runtime.DOMString.initInterned("popstate"),
        webidl.Opt(dictionaries.PopStateEventInit).passed(.{ .base = .{}, .state = runtime.JSValue.jsNull }),
    ) catch return;
    const generation = runtime.SlabAllocator.generationOf(event);
    _ = dom_module.fire_event.dispatchTrusted(window, event) catch {};
    event.releaseIfUnwrapped(generation);
}

/// A queued hashchange: the window it fires at, held with its slab
/// generation, and the two URLs, owned.
const HashChange = struct {
    window: *runtime.Instance,
    generation: u64,
    old_url: []u8,
    new_url: []u8,
    allocator: std.mem.Allocator,

    fn destroy(self: *HashChange) void {
        self.allocator.free(self.old_url);
        self.allocator.free(self.new_url);
        self.allocator.destroy(self);
    }
};

fn queueHashChange(integration: *IFrameIntegration, old_url: []const u8, new_url: []const u8) void {
    const browsing_context = integration.browsing_context orelse return;
    const window: *runtime.Instance = @ptrCast(@alignCast(browsing_context.getActiveWindow() orelse return));
    const allocator = integration.allocator;
    const task = allocator.create(HashChange) catch return;
    task.* = .{
        .window = window,
        .generation = runtime.SlabAllocator.generationOf(window),
        .old_url = allocator.dupe(u8, old_url) catch {
            allocator.destroy(task);
            return;
        },
        .new_url = allocator.dupe(u8, new_url) catch {
            allocator.free(task.old_url);
            allocator.destroy(task);
            return;
        },
        .allocator = allocator,
    };
    // A task, never run in the caller: a window no event loop runs gets no
    // hashchange (lane life1; it ran inline for test-built contexts).
    if (window.ctx.getOptionalEventLoop() == null) return task.destroy();
    // "Queue a global task on the DOM manipulation task source given
    // document's relevant global object" (runtime.global_tasks).
    runtime.global_tasks.queueGlobalTask(window, .dom_manipulation, &runHashChange, task, &dropHashChange) catch dropHashChange(task);
}

fn dropHashChange(context: ?*anyopaque) void {
    const task: *HashChange = @ptrCast(@alignCast(context orelse return));
    task.destroy();
}

fn runHashChange(context: ?*anyopaque) void {
    const task: *HashChange = @ptrCast(@alignCast(context orelse return));
    defer task.destroy();
    if (runtime.SlabAllocator.generationOf(task.window) != task.generation) return;
    // A global task of the window: it runs in the window's realm.
    engine.runTaskInRealm(task.window.ctx, fireHashChange, task) catch |err| {
        log.debug("hashchange not fired: {}", .{err});
    };
}

fn fireHashChange(data: ?*anyopaque) void {
    const task: *HashChange = @ptrCast(@alignCast(data.?));
    const event = interfaces.HashChangeEvent.call_constructor(
        task.window.ctx,
        runtime.DOMString.initInterned("hashchange"),
        webidl.Opt(dictionaries.HashChangeEventInit).passed(.{ .base = .{}, .oldURL = task.old_url, .newURL = task.new_url }),
    ) catch return;
    const generation = runtime.SlabAllocator.generationOf(event);
    _ = @import("dom").fire_event.dispatchTrusted(task.window, event) catch {};
    event.releaseIfUnwrapped(generation);
}

/// HTML "navigate to a javascript: URL" (§7.4.2.3.2), as its task.
///
/// Step 3 (the initiator's origin) is not modelled. Steps 4-5 are: CSP
/// 4.2.4 over the record's initiator policy container, with its
/// cspNavigationType (dom.csp_violations.shouldJavascriptNavigationBeBlocked:
/// require-trusted-types-for's pre-navigation check, whose default policy
/// may rewrite the URL, form-action's for a form submission, and the
/// javascript: URL's inline check). The new document's origin is the
/// container's, not the initiator's - the same when, as in every case this
/// engine reaches, the page navigates its own frame.
fn runJavascriptNavigation(context: ?*anyopaque) void {
    const task = Ticket.redeem(context) orelse return;
    const id = task.id;
    const record: *Navigation = @ptrCast(@alignCast(task.navigables.takeNavigation(id) orelse return));
    defer record.destroy();
    const integration = record.integration;
    if (!isOngoing(integration, id)) {
        // Step 2 ("If targetNavigable's ongoing navigation is no longer
        // navigationId, then return") - except on the host page's
        // traversable, where a later navigation does not cancel a queued
        // javascript: URL. Stated: that is what its Location path did before
        // the traversable took its navigations, and what Chrome does
        // (url/javascript-urls.window.html: 6/6 at wpt.fyi stable, Firefox
        // 4/6; two clicks in one task, the first URL still runs); frames and
        // popups keep the text. Golden rule 2's audit of the whole step is
        // lane newwin1's batch 2.
        if (integration.host_realms == null) return;
    } else {
        // Step 3: "Set the ongoing navigation for targetNavigable to null."
        integration.ongoing_navigation = .none;
    }

    // Step 4: "If initiatorOrigin is not same origin-domain with
    // targetNavigable's active document's origin, then return." The
    // initiator's origin as it is now - a domain set since the navigation
    // started counts.
    if (!initiatorSameOriginDomainWithActive(integration, record)) return endLoadDelay(integration);

    // Step 5: the request - url, the initiator policy container - and
    // "should navigation request of type be blocked by Content Security
    // Policy?" given it and cspNavigationType. Its client is the source
    // document's global, the record's reporter's, where its violations go;
    // one that is gone has no default policy, so a javascript: URL under
    // enforced Trusted Types is then Blocked.
    const client: ?*runtime.Instance = if (record.csp_reporter) |reporter| blk: {
        if (runtime.SlabAllocator.generationOf(reporter.global) != reporter.generation) break :blk null;
        if (!reporter.global.ctx.hasEngine()) break :blk null;
        break :blk reporter.global;
    } else null;
    if (record.initiator_policy_container) |*container| {
        const check = dom_module.csp_violations.shouldJavascriptNavigationBeBlocked(record.allocator, &container.csp_list, client, containerElement(integration), record.url, record.csp_navigation_type, &isParsableUrl) catch return endLoadDelay(integration);
        switch (check) {
            .allowed => {},
            .rewritten => |url| {
                record.allocator.free(record.url);
                record.url = url;
            },
            .blocked => return endLoadDelay(integration),
        }
    }
    // Not in the spec, stated (whatwg/html#4651;
    // dom.csp_violations.shouldTargetBlockJavascriptUrl): Chrome and Firefox
    // check the target's CSP too, after the initiator's, and WPT's
    // to-javascript-parent-initiated-child-csp.html asserts it - skipped when
    // the target is the initiator, whose list step 5 just checked.
    if (integration.browsing_context) |bc| {
        if (bc.getActiveWindow()) |active| {
            const target_window: *runtime.Instance = @ptrCast(@alignCast(active));
            if (target_window != client and target_window.ctx.hasEngine() and
                dom_module.csp_violations.shouldTargetBlockJavascriptUrl(target_window, record.url)) return endLoadDelay(integration);
        }
    }

    integration.busy += 1;
    defer finishBusy(integration);
    javascriptNavigation(integration, record);

    // Step 17: "load an HTML document" given the result as its body - in the
    // realm "create and initialize a Document object" picks.
    const html = record.javascript_result orelse return;
    const url = record.javascript_url orelse return;
    if (integration.state == .discarded or integration.browsing_context == null) return;
    integration.realmForDocument(integration.container_origin) catch return endLoadDelay(integration);
    // A new realm commits with its document ("create and initialize a
    // Document object" step 10) or is undone, on every way out below.
    defer settleRealmReplacement(integration);
    // Step 11: the new document state's about base URL is oldDocState's.
    integration.setNextAboutBaseUrl(record.initiator_base_url);
    defer integration.setNextAboutBaseUrl(null);
    // Step 12: navigationParams's policy container, the replaced document's
    // ("create and initialize a Document object" step 9 gives it the new
    // document before its parser runs).
    integration.setNextPolicyContainer(record.javascript_policy_container);
    record.javascript_policy_container = null;
    defer integration.setNextPolicyContainer(null);
    // Step 8: "initiatorOrigin is newDocument's origin" - the record
    // itself; with no initiator, the replaced document's.
    integration.setNextOrigin(javascriptDocumentOrigin(integration, record));
    defer integration.setNextOrigin(null);
    // Step 16's final sandboxing flag set (taken in javascriptNavigation).
    integration.setNextSandboxingFlags(record.final_sandboxing_flags);
    defer integration.setNextSandboxingFlags(.empty);
    integration.setNextIframeReferrerPolicy(record.target_iframe_referrer_policy);
    defer integration.setNextIframeReferrerPolicy(null);
    const ctx = navigableContext(integration) orelse return endLoadDelay(integration);
    if (!inRealm(ctx, commitJavascriptResult, .{ integration, record, url, html })) endLoadDelay(integration);
}

fn commitJavascriptResult(integration: *IFrameIntegration, record: *Navigation, url: []const u8, html: []const u8) void {
    // Step 13 appends "finalize a cross-document navigation" to the traversal
    // queue. Stated (golden rule 2, Chrome + Safari): the String's document
    // is committed here, in the task that evaluated it - Blink's
    // ScriptController::ExecuteJavaScriptURL and WebKit's
    // executeJavaScriptURL replace the document on the same stack; Firefox
    // (nsJSChannel) and the spec do it later (JointHistory.settleApply).
    // Step 13: finalized as a "replace" - in the history before the new
    // document's scripts run, as for any other document. "Evaluate a
    // javascript: URL": the new document state's origin is initiatorOrigin,
    // the navigation params' too - the record step 8 gives the new document
    // (`javascriptDocumentOrigin`: the initiator's, else the replaced
    // document's). It was read from the navigable's active Window, which
    // realmForDocument may just have made for this document, with no
    // document yet - and a Window's origin is its associated Document's
    // (lane loadpath1), so the entry read "null": the navigation API saw an
    // opaque current entry and listed nothing
    // (navigation-api/navigation-history-entry/entries-after-javascript-url-
    // navigation.html, which Chrome and Safari pass).
    const initiator_origin = javascriptDocumentOrigin(integration, record);
    defer if (initiator_origin) |o| o.release();
    const origin: []const u8 = if (initiator_origin) |o| o.serialized orelse "null" else "null";
    const document_state = recordInHistory(integration, record, url, origin);
    integration.next_document_state = document_state;
    defer integration.next_document_state = null;
    integration.committing_navigation_id = record.id;
    // The observer's `committed` kind: a javascript: URL's result (Blink's
    // CommitReason::kJavascriptUrl - no page load for what a browser keeps
    // per page, Page::DidCommitLoad is not reached).
    integration.committing_kind = .javascript_url;
    defer {
        if (integration.committed_navigation_id == record.id) record.committed_reported = true;
        integration.committing_navigation_id = 0;
        integration.committing_kind = .regular;
    }
    // "Create and initialize a Document object" for a navigationParams with
    // no fetch controller: the entry of a document with no fetch - the
    // fallback timing info from the navigation's start - before the String's
    // parser, and any of its script, runs (whatwg/html 30f7046075; Chrome
    // and Firefox make one, navigation-timing/not-fetched-documents.html).
    // Its navigation timing type is navigationParams's: "navigate".
    if (navigableContext(integration)) |realm| {
        dom_module.performance_timeline.createNoFetchNavigationTimingEntry(realm, url, record.navigation_start, .navigate) catch |err|
            log.debug("[navigation] no navigation timing entry for {s}: {s}", .{ url, @errorName(err) });
    }
    integration.commitHtmlAt(url, html, if (record.final_sandboxing_flags.origin) Origin.createOpaque() else integration.container_origin) catch return endLoadDelay(integration);
    attachDocument(integration, document_state, false);
}

/// "Navigate to a javascript: URL" step 4 for `record`: whether its
/// initiatorOrigin is same origin-domain with the target navigable's active
/// document's origin. True with no initiator - the user agent's own
/// navigation - and with no active document to compare.
fn initiatorSameOriginDomainWithActive(integration: *IFrameIntegration, record: *const Navigation) bool {
    const initiator = record.initiator_origin orelse return true;
    const active = activeDocumentOf(integration) orelse return true;
    // Unresolved only when no getter could answer it: the record's
    // identity still decides.
    const initiator_serialized = initiator.serialized orelse "null";
    const active_serialized = documentOriginOf(active, integration.allocator) orelse return false;
    defer integration.allocator.free(active_serialized);
    return dom_module.origin_record.sameOriginDomain(
        .{ .serialized = initiator_serialized, .record = initiator },
        .{ .serialized = active_serialized, .record = dom_module.document_origin.record(active) },
    );
}

/// The origin record a javascript: URL's String document is made with (one
/// reference): its initiator's, or with none the replaced document's.
fn javascriptDocumentOrigin(integration: *IFrameIntegration, record: *const Navigation) ?*OriginRecord {
    if (record.initiator_origin) |initiator| return initiator.retain();
    const active = activeDocumentOf(integration) orelse return null;
    const shared = (dom_module.document_origin.shareable(active) catch null) orelse return null;
    return shared.retain();
}

/// The navigable's container element, if it has one (a popup has none).
fn containerElement(integration: *IFrameIntegration) ?*runtime.Instance {
    const element = integration.iframe_element orelse return null;
    return @ptrCast(@alignCast(element));
}

/// `runJavascriptNavigation`'s work, inside the navigable's realm.
fn javascriptNavigation(integration: *IFrameIntegration, record: *Navigation) void {
    const ctx = navigableContext(integration) orelse return endLoadDelay(integration);
    if (!inRealm(ctx, javascriptNavigationInRealm, .{ integration, record })) endLoadDelay(integration);
}

fn javascriptNavigationInRealm(integration: *IFrameIntegration, record: *Navigation) void {
    // Step 6: "evaluate a javascript: URL".
    const result = evaluateJavascriptUrl(integration, record.url);
    const html = result orelse {
        // Step 7: no new document. On initial insertion into an initial
        // about:blank document, the iframe load event steps still run.
        const initial = if (activeDocumentOf(integration)) |doc| document_lifecycle.isInitialAboutBlank(doc) else false;
        if (record.initial_insertion and initial) {
            if (integration.iframe_element) |element| return runIframeLoadEventSteps(@ptrCast(@alignCast(element)));
        }
        endLoadDelay(integration);
        return;
    };
    defer integration.allocator.free(html);
    if (integration.state == .discarded or integration.browsing_context == null) return;
    // Not in the spec, stated: a navigation the script itself started
    // (`javascript:location.href='...'`, whose value is a String) keeps
    // going, and the String makes no document - step 3 left the ongoing
    // navigation null, so one now is the script's. Committing a document
    // here would unload the active one at once, with the tasks its script
    // queued (a violation's event among them), and cancel that navigation.
    // Blink's ScriptController::ExecuteJavaScriptURL ignores the result the
    // same way when a navigation started during the script ("replacing the
    // document would cancel the navigation"); trusted-types/
    // trusted-types-navigation.html's report-only cases depend on it.
    if (integration.ongoing_navigation != .none) return;

    // Steps 9-12: the new document's URL is the active entry's URL - a
    // javascript: URL is never a document's URL.
    const active = activeDocumentOf(integration);
    const url = documentUrlOf(active, integration.allocator) catch return endLoadDelay(integration);
    defer integration.allocator.free(url);
    // Step 11: the new document state's about base URL is oldDocState's -
    // which only an about:blank or about:srcdoc document has, and the new
    // document keeps that URL.
    if (active) |old| {
        if (document_lifecycle.aboutFallbackBaseUrl(old)) |about| {
            record.initiator_base_url = integration.allocator.dupe(u8, about) catch null;
        }
    }
    // Step 12: "Let policyContainer be targetNavigable's active document's
    // policy container" - the String's document keeps the policies of the
    // document it replaces, not its initiator's (whatever navigated it).
    // Taken before that document unloads.
    if (active) |old| {
        // Fails closed: no String document without the policies it keeps
        // (null gave it a new, empty container) - out of memory, or a
        // replaced document whose container cannot be found.
        const container = dom_module.policy_containers.of(old) orelse return endLoadDelay(integration);
        record.javascript_policy_container = container.clone(integration.allocator) catch return endLoadDelay(integration);
    }
    // Step 13: "Let finalSandboxFlags be policyContainer's CSP list's
    // CSP-derived sandboxing flags". Deviation, stated (golden rule 2): the
    // replaced document's whole active sandboxing flag set, which holds
    // those and its iframe's and container's flags too. The text would let
    // a document sandboxed by its iframe's attribute (with allow-scripts,
    // without allow-same-origin: it can only navigate itself to a
    // javascript: URL) make an unsandboxed one; Blink keeps the frame's
    // sandbox flags for the new document (they are the frame's policy, not
    // the response's), as Gecko does (its docshell's sandbox flags).
    if (active) |old| record.final_sandboxing_flags = dom_module.document_scripts.activeSandboxingFlags(old);
    // "Create and initialize a Document object" step 6 for the String's
    // document, decided before the unload as commitAfterFinalize decides it:
    // the document keeps the active Window when the active document is the
    // initial about:blank and same origin-domain with the new document's
    // origin. The origin it is compared with here is the one the commit
    // compares (runJavascriptNavigation's realmForDocument: the container's
    // origin, the decision that actually keeps or replaces the Window), so
    // the unload never ends the teardown of a global the commit keeps. A kept
    // Window runs only the about:blank's document cleanup steps; its global
    // teardown (Reporting §4's registered observers, a BroadcastChannel's
    // keep) waits for the global's end (dom.unloading_cleanup).
    const window_fate: WindowFate = if (keepsInitialWindow(integration, integration.container_origin)) .kept_for_next_document else .discarded;
    if (active) |old| _ = unloadDocumentTree(old, integration, null, null, window_fate, null);
    if (integration.state == .discarded or integration.browsing_context == null) return;
    // Step 17, handed back to runJavascriptNavigation to commit outside this
    // realm: a new document may need a new one.
    record.javascript_result = integration.allocator.dupe(u8, html) catch return endLoadDelay(integration);
    record.javascript_url = integration.allocator.dupe(u8, url) catch return endLoadDelay(integration);
}

/// Whether the URL parser parses `url` (the pre-navigation check's step 6).
fn isParsableUrl(allocator: std.mem.Allocator, url: []const u8) bool {
    var parsed = basic_parser.parse(allocator, url, null) catch return false;
    parsed.deinit();
    return true;
}

/// HTML "evaluate a javascript: URL" steps 1-10: the script is the URL after
/// "javascript:", percent-decoded, run as a classic script in the navigable's
/// realm. Its completion value, if it is a String, is the new document's
/// markup (owned); anything else - or a throw - is null.
fn evaluateJavascriptUrl(integration: *IFrameIntegration, url: []const u8) ?[]u8 {
    const allocator = integration.allocator;
    const realm = navigableContext(integration) orelse return null;
    // Step 4's settings is "targetNavigable's active document's relevant
    // settings object", and step 7 creates the classic script with it:
    // "create a classic script" step 2, "if scripting is disabled for
    // settings, then set source to the empty string" - a script whose
    // completion is undefined, never a String. So for a document sandboxed
    // without allow-scripts nothing runs and no document is made.
    if (activeDocumentOf(integration)) |active| {
        if (dom_module.document_scripts.scriptsSandboxed(active)) return null;
    }
    // Steps 1-3: strip the scheme, percent-decode.
    const encoded = url["javascript:".len..];
    const source = percentDecode(allocator, encoded) catch return null;
    defer allocator.free(source);

    // Step 7: run it (engine.evaluateClassicScript). A throw is reported, and
    // is not a String.
    const completion = engine.evaluateClassicScript(realm, .{ .utf8 = source }, "", null, .{ .report = reportException, .host = realm }) catch return null;
    defer completion.release();
    // Step 9: only a String replaces the document.
    if (engine.typeOf(realm, completion.value) != .string) return null;
    return engine.convertToDOMString(realm, completion.value, allocator) catch null;
}

fn percentDecode(allocator: std.mem.Allocator, input: []const u8) ![]u8 {
    var out: std.ArrayListUnmanaged(u8) = .empty;
    errdefer out.deinit(allocator);
    var i: usize = 0;
    while (i < input.len) {
        if (input[i] == '%' and i + 2 < input.len) {
            if (std.fmt.parseInt(u8, input[i + 1 .. i + 3], 16)) |byte| {
                try out.append(allocator, byte);
                i += 3;
                continue;
            } else |_| {}
        }
        try out.append(allocator, input[i]);
        i += 1;
    }
    return out.toOwnedSlice(allocator);
}

/// The script behind `integration.busy` is done with the integration; if its
/// element was deinited meanwhile, the deinit it put off happens now.
fn finishBusy(integration: *IFrameIntegration) void {
    integration.busy -= 1;
    if (integration.busy == 0 and integration.deinit_pending) dom_module.navigables.destroyContentNavigable(integration);
}

// ----------------------------------------------------------------------------
// Delaying the container document's load event (HTML §4.8.5)
// ----------------------------------------------------------------------------

/// The navigable stops delaying its container document's load event: its
/// navigation finished (the iframe load event steps ran) or ended without a
/// document. The container document may be waiting on it.
fn endLoadDelay(integration: *IFrameIntegration) void {
    if (!integration.delaying_load) return;
    if (document_lifecycle.load_delay_traced) traceFrameDelay(integration, "ends its delay without its load event", "");
    integration.delaying_load = false;
    const element: *runtime.Instance = @ptrCast(@alignCast(integration.iframe_element orelse return));
    const document = nodeDocumentOf(element) orelse return;
    document_lifecycle.loadDelayMayHaveEnded(document);
}

/// One line of the load-delay trace (dom.document_lifecycle.load_delay_log):
/// the frame `integration` starts or ends delaying its container's
/// document, with `url` - the navigation's, when there is one - or the
/// active document's. Called only behind `load_delay_traced`.
fn traceFrameDelay(integration: *IFrameIntegration, what: []const u8, url: []const u8) void {
    const element: ?*runtime.Instance = if (integration.iframe_element) |e| @ptrCast(@alignCast(e)) else null;
    const container_document: ?*runtime.Instance = if (element) |e| nodeDocumentOf(e) else null;
    const active = activeDocumentOf(integration);
    const shown = if (url.len > 0) url else if (active) |doc| (dom_module.document_internals.documentURL(doc) orelse "") else "";
    document_lifecycle.load_delay_log.debug("{d} ms frame {x} of doc {x} {s} (was {}; active doc {x}): {s}", .{
        document_lifecycle.loadDelayTraceMs(),
        @intFromPtr(integration),
        @intFromPtr(container_document),
        what,
        integration.delaying_load,
        @intFromPtr(active),
        shown[0..@min(shown.len, 200)],
    });
}

/// HTML §4.8.5: a container delays its node document when its active
/// document is not ready for post-load tasks, its navigable is delaying
/// load events, or anything delays its active document's load event - the
/// last, as the browsers read it, only while that document's own load is
/// under way, and its child navigables' always (below).
///
/// Every container whose node document is `document`, shadow trees
/// included: "for each element element of that type, the user agent must
/// delay the load event of element's node document", and an element in a
/// shadow tree has its host's node document - so the walk is
/// dom.navigables.childNavigablesInAllTreesOf, never the document-tree list
/// window.length counts. Blink's Document::AllDescendantsAreComplete
/// (core/dom/document.cc), WebKit's FrameLoader::allChildrenAreComplete and
/// Gecko's nsDocLoader::IsBusy walk the whole frame tree, whatever tree each
/// owner element is in; Chrome 157, Firefox 161 and Safari 27 hold the load
/// event for a frame in an open, closed, declarative or nested shadow root
/// (crane/shadowframe1-shadow-iframe-delays-load.html, lane shadowframe1).
fn iframesDelayLoadEvent(document: *runtime.Instance) bool {
    const allocator = runtime.allocatorOf(document);
    var children = dom_module.navigables.childNavigablesInAllTreesOf(document, allocator);
    defer children.deinit(allocator);
    for (children.items) |child| {
        const integration = integrationOfBrowsingContext(child.browsing_context) orelse continue;
        // HTML 4.8.5: "An iframe element whose current navigation was lazy
        // loaded boolean is false potentially delays the load event" - one
        // whose boolean is true does not, whatever its navigation does.
        // Safari follows it (iframe-loading-lazy-load-event.html 2/2);
        // Chrome and Firefox delay the load once the frame starts loading
        // (0/2 each, wpt.fyi 2358bd4835). Golden rule 2: the rule came with
        // the spec update that added lazy iframes (whatwg/html PR #5579) and
        // one browser ships it, so the newer spec (the integrator's ruling of
        // 2026-11-14, lane ifr1).
        if (lazyLoaded(integration)) continue;
        if (integration.delaying_load) return true;
        const active = activeDocumentOf(integration) orelse continue;
        if (!document_lifecycle.isReadyForPostLoadTasks(active)) return true;
        // The third condition, "anything that delays the load event of" the
        // active document, holds only while that document's own load is
        // under way (Document's lifecycleLoadUnderWay). Once it is over, a
        // resource it starts - an image, a script, a style sheet, media -
        // no longer holds this document; a frame it inserts, at any depth,
        // still does (the same rule, one level down). HTML 4.8.5 read
        // literally holds this document for those resources too; golden
        // rule 2, no newer spec (whatwg/html has no issue on it), the
        // browsers agree on resources and split on frames - lane pages3's
        // probe, 2026-12-09, a parent held 1.5 s by its own image, the
        // child's post-load resource held 5 s:
        // - an img the child appends after its load, an unattached Image,
        //   one its load handler starts, one a grandchild starts after its
        //   own load: the parent loads at 1.5-2.2 s in Chrome 157, Firefox
        //   161 and Safari 27.2 (Crane before: 5.0 s);
        // - an iframe the child inserts after its load: Chrome (5.1 s) and
        //   Safari (6.3 s) wait, Firefox (1.5 s) does not - the majority
        //   waits, and so does Crane;
        // - an img during the child's parse: all wait.
        // Blink: Document::ShouldComplete reads AllDescendantsAreComplete,
        // each descendant frame's Frame::IsLoading, which a finished load
        // clears (FrameLoader::DidFinishNavigation -> ProgressTracker::
        // ProgressCompleted) and only a navigation or FrameLoader::
        // DidExplicitOpen (document.open() while the parent still needs its
        // load) sets again - an image the frame starts later moves only its
        // own document's load event delay count. WebKit: FrameLoader::
        // checkCompleted returns at once once m_isComplete, and the parent's
        // allChildrenAreComplete reads each child's
        // preventsParentFromBeingComplete. (crane/pages3-child-resource-
        // after-load.html; GitHub #119: an ad pixel whose server never
        // answered, started by a cookie-sync frame after its load, held a
        // news site's load past 90 s.)
        if (document_lifecycle.loadUnderWay(active)) {
            if (document_lifecycle.delaysLoadEvent(active)) return true;
        } else if (iframesDelayLoadEvent(active)) return true;
    }
    return false;
}

/// dom.content_navigables: window.stop() ended `document`'s load before its
/// load event (Document's lifecycleStopLoad), so the iframe load event steps,
/// which end its navigable's delay on the container's document, never run:
/// the delay ends now. HTML sets "is delaying load events" false at the
/// commit ("finalize a cross-document navigation" step 2); Crane holds it to
/// the iframe load event steps, and a stopped load must release it as
/// Blink's DocumentLoader::StopLoading -> LoadFailed -> DidFinishNavigation
/// runs the parent's CheckCompleted without the owner's load event.
fn contentDocumentLoadStopped(document: *runtime.Instance) void {
    const integration = navigableOfDocument(document) orelse return;
    endLoadDelay(integration);
}

/// A resource in an active child document stopped delaying load, possibly
/// without EOF or a new navigation. Its parent rechecks all three iframe
/// delay conditions. Rechecking can run script; nothing is read afterward.
fn childLoadDelayMayHaveEnded(document: *runtime.Instance) void {
    const integration = navigableOfDocument(document) orelse return;
    const element: *runtime.Instance = @ptrCast(@alignCast(integration.iframe_element orelse return));
    const parent = interfaces.Node.get_ownerDocument(element) catch return;
    document_lifecycle.loadDelayMayHaveEnded(parent orelse return);
}

/// dom.content_navigables: `container`'s load event steps - an iframe's
/// "iframe load event steps", and for any other container with a content
/// navigable (an object or embed element) "completely finish loading" step
/// 5's load event, which ends its navigation's delay on its node document
/// (dom.navigables.containerLoadEventSteps). False for an element that has
/// no content navigable; its caller fires the load event itself.
fn contentNavigableLoadEventSteps(container: *runtime.Instance) bool {
    if (container.stateAs(State) != null) {
        runIframeLoadEventSteps(container);
        return true;
    }
    const integration = integrationOfContainer(container) orelse return false;
    dom_module.navigables.containerLoadEventSteps(container, integration);
    return true;
}

/// The live content navigable whose container is `container`.
fn integrationOfContainer(container: *runtime.Instance) ?*IFrameIntegration {
    const list = navigablesOfObject(container) orelse return null;
    for (list.integrations.items) |integration| {
        if (integration.iframe_element == @as(?*anyopaque, @ptrCast(container))) return integration;
    }
    return null;
}

/// dom.content_navigables: HTML "stop loading" the content navigable whose
/// active document is `document`. Only step 2's navigation cancellation is
/// conditional on unloading; step 3 always aborts the document and descendants.
fn stopLoadingDocument(document: *runtime.Instance) void {
    const generation = runtime.SlabAllocator.generationOf(document);
    const pin = engine.retainValue(document.ctx, .{ .instance = document }) catch null;
    defer if (pin) |held| held.release();
    if (navigableOfDocument(document)) |integration| {
        // Ending navigation can dispatch events which remove its frame.
        // WebKit FrameLoader::stopAllLoaders retains its frame for this call.
        integration.busy += 1;
        defer finishBusy(integration);
        if (!document_lifecycle.isUnloading(document)) switch (integration.ongoing_navigation) {
            .id => {
                setOngoingNavigation(integration, .none);
                endLoadDelay(integration);
            },
            else => {},
        };
    }
    if (runtime.SlabAllocator.generationOf(document) != generation) return;
    // The planned form navigations aimed at this navigable and at its
    // descendants, whose tasks have not run, go too ([ruling form1-2];
    // dom.form_submission.cancelPlannedNavigations states the evidence:
    // Blink's FrameLoader::StopAllLoaders, Gecko's nsDocShell::StopInternal,
    // whatwg/html#12609).
    dom_module.form_submission.cancelPlannedNavigations(document);
    // "Abort a document and its descendants" steps 2-3: snapshot the
    // descendants and queue each document's global task before aborting the
    // root (step 4). Abort listeners may remove or replace descendants.
    var documents = dom_module.navigables.inclusiveDescendantDocuments(document, document.ctx.allocator);
    defer documents.deinit(document.ctx.allocator);
    const descendant_start: usize = if (documents.items.len > 0) 1 else 0;
    for (documents.items[descendant_start..]) |entry| {
        if (runtime.SlabAllocator.generationOf(entry.document) != entry.generation) continue;
        const descendant = navigableOfDocument(entry.document) orelse continue;
        const context = descendant.browsing_context orelse continue;
        // Each descendant navigable's navigation in flight ends too, as the
        // stopped navigable's does at step 2. Stated deviation from HTML,
        // whose "stop loading" sets only the stopped navigable's ongoing
        // navigation to null - golden rule 2, no newer spec, the majority:
        // Chrome 157 and Firefox 159 cancel a descendant's navigation -
        // srcdoc, a src whose fetch is in flight, a src not yet fetched -
        // whether it started in stop()'s own task or earlier (lane nav2's
        // three-browser probe, 2026-11-14: the child stays on its initial
        // about:blank, no load event, a later navigation of it loads); Safari
        // 27 cancels it only when it started in an earlier task (a child
        // frame's navigation waits on its NavigationScheduler's timer, and
        // FrameLoader::stopAllLoaders, unlike stopForBackForwardCache,
        // cancels no NavigationScheduler). Blink FrameLoader::StopAllLoaders
        // recurses into each local child frame (InformAboutCanceledNavigation,
        // CancelClientNavigation, DocumentLoader::StopLoading) and WebKit
        // FrameLoader::stopAllLoaders into each local child (its provisional
        // and current document loaders stopped), children before the frame
        // itself. Crane test dw-abort-descendant-navigation-control.html.
        // Setting the ongoing navigation informs the descendant's navigation
        // API about aborting navigation, as Blink's does.
        if (!document_lifecycle.isUnloading(entry.document)) switch (descendant.ongoing_navigation) {
            .id => {
                descendant.busy += 1;
                defer finishBusy(descendant);
                setOngoingNavigation(descendant, .none);
                endLoadDelay(descendant);
            },
            else => {},
        };
        if (runtime.SlabAllocator.generationOf(document) != generation) return;
        if (runtime.SlabAllocator.generationOf(entry.document) != entry.generation) continue;
        html_module.document_abort.DescendantAbort.queue(document, entry.document, context.id);
    }
    document_lifecycle.abort(document);
}

/// Document.open step 8's condition, independent of Window.stop.
fn documentIsNavigating(document: *runtime.Instance) bool {
    const integration = navigableOfDocument(document) orelse return false;
    return integration.ongoing_navigation == .id;
}

/// The initial about:blank document of a frame's navigable, as "process the
/// iframe attributes" step 2.3 and "process the frame attributes" step 3
/// find it before the container's load event steps run script. `show` gives
/// it its pageshow after those steps (dom.document_lifecycle
/// .showInitialAboutBlank, [ruling small8-1]) if their listeners left the
/// document alive: they may remove the frame, which destroys it.
const InitialAboutBlank = struct {
    document: ?*runtime.Instance = null,
    generation: u64 = 0,
    realm: ?runtime.Context = null,
    had_engine: bool = false,

    fn of(integration: *IFrameIntegration) InitialAboutBlank {
        const document = activeDocumentOf(integration) orelse return .{};
        return .{
            .document = document,
            .generation = runtime.SlabAllocator.generationOf(document),
            .realm = document.ctx,
            .had_engine = document.ctx.hasEngine(),
        };
    }

    fn show(self: InitialAboutBlank) void {
        const document = self.document orelse return;
        if (self.had_engine and !self.realm.?.hasEngine()) return;
        if (runtime.SlabAllocator.generationOf(document) != self.generation) return;
        document_lifecycle.showInitialAboutBlank(document);
    }
};

/// HTML "iframe load event steps" (§4.8.5): fire load at the element - and
/// with that, its navigation no longer delays its node document's load
/// event.
///
/// The delay ends before the event and the document hears of it after: a
/// load handler that navigates the frame again sets the delay again, and
/// "that will further delay the load event" (§4.8.5) - the document's load
/// waits for that navigation too, as it does in browsers.
fn runIframeLoadEventSteps(element: *runtime.Instance) void {
    const internal = getInternal(element) orelse return;
    if (document_lifecycle.load_delay_traced) traceFrameDelay(internal.integration, "load event steps end its delay", "");
    internal.integration.delaying_load = false;
    const realm = element.ctx;
    const had_engine = realm.hasEngine();
    const generation = runtime.SlabAllocator.generationOf(element);
    // Step 2: "Let childDocument be element's content navigable's active
    // document." (Step 1 asserts there is a content navigable.)
    const child_document = activeDocumentOf(internal.integration);
    // Step 3: "If childDocument has its mute iframe load flag set, then
    // return." The document was opened during an earlier load event at this
    // element (the document open steps, step 14), and not opened again
    // since: each open assigns the flag (step 14's stated deviation; the
    // load of a parser opened inside the document's load event never reaches
    // these steps at all - Document's completeLoading). Its load still no
    // longer delays the container document's, below.
    const muted = if (child_document) |child| document_lifecycle.isIframeLoadMuted(child) else false;
    if (!muted) {
        // Step 4: the pending resource-timing start time is still set - the
        // navigation's response did not pass the timing allow check (step
        // 26 of "create navigation params by fetching" clears it for one
        // that did) - so its entry is the fallback: from the pending start
        // time to now, for the pending URL (steps 4.1-4.6).
        reportPendingResourceTiming(element, internal);
        // Step 5: "Set childDocument's iframe load in progress flag."
        const child_generation = if (child_document) |child| runtime.SlabAllocator.generationOf(child) else 0;
        const child_realm = if (child_document) |child| child.ctx else null;
        const child_had_engine = if (child_realm) |child_ctx| child_ctx.hasEngine() else false;
        if (child_document) |child| document_lifecycle.setIframeLoadInProgress(child, true);
        // Step 6: "Fire an event named load at element."
        fireLoadEventOnIframe(element);
        // Step 7: "Unset childDocument's iframe load in progress flag." The
        // handlers may have navigated the frame and dropped the document.
        if (child_document) |child| {
            if ((!child_had_engine or child_realm.?.hasEngine()) and runtime.SlabAllocator.generationOf(child) == child_generation) {
                document_lifecycle.setIframeLoadInProgress(child, false);
            }
        }
    }
    // The handlers may have taken the element away.
    if ((had_engine and !realm.hasEngine()) or runtime.SlabAllocator.generationOf(element) != generation) return;
    // Written resource delays can end with no navigation delay flag set.
    const document = (interfaces.Node.get_ownerDocument(element) catch null) orelse return;
    document_lifecycle.loadDelayMayHaveEnded(document);
}

// ----------------------------------------------------------------------------
// Choosing a navigable by target name, and following hyperlinks
// ----------------------------------------------------------------------------

/// A navigable "the rules for choosing a navigable" can land on.
const Chosen = union(enum) {
    /// A frame's or popup's navigable.
    navigable: *IFrameIntegration,
    /// The top-level page: a document no integration holds.
    page: *runtime.Instance,
    /// None: a new top-level traversable is requested.
    none,
};

/// `document`'s navigable, as a `Chosen`.
fn chosenOf(document: *runtime.Instance) Chosen {
    if (navigableOfDocument(document)) |integration| return .{ .navigable = integration };
    return .{ .page = document };
}

/// The container document of `document`'s navigable - its parent's active
/// document - or null for a top-level one (the page, or a popup).
fn parentDocumentOf(document: *runtime.Instance) ?*runtime.Instance {
    const integration = navigableOfDocument(document) orelse return null;
    const element: *runtime.Instance = @ptrCast(@alignCast(integration.iframe_element orelse return null));
    return nodeDocumentOf(element);
}

/// The active document of `document`'s top-level traversable.
fn topDocumentOf(document: *runtime.Instance) *runtime.Instance {
    var current = document;
    var depth: usize = 0;
    while (depth < 64) : (depth += 1) {
        current = parentDocumentOf(current) orelse return current;
    }
    return current;
}

/// HTML "find a navigable by target name": choose step 3's list of top-level
/// traversable, then current navigable, and search it in reverse (step 4).
/// Blink's FindFrameForNavigationInternal likewise searches the current
/// subtree before the page. The caller's window open steps search popups.
fn findNavigableByName(document: *runtime.Instance, name: []const u8) Chosen {
    const top = topDocumentOf(document);
    for ([_]*runtime.Instance{ document, top }, 0..) |root, index| {
        if (index == 1 and root == document) break;
        const allocator = runtime.allocatorOf(root);
        var documents = dom_module.navigables.inclusiveDescendantDocuments(root, allocator);
        defer documents.deinit(allocator);
        for (documents.items) |entry| {
            // The inclusive root has no container integration. It still
            // participates in step 4 through its active Window's navigable.
            const browsing_context = entry.browsing_context orelse blk: {
                const window = (interfaces.Document.get_defaultView(entry.document) catch null) orelse continue;
                break :blk dom_module.browser_state.browsingContextOf(window) orelse continue;
            };
            if (!std.mem.eql(u8, browsing_context.target_name, name)) continue;
            if (integrationOfBrowsingContext(browsing_context)) |integration| return .{ .navigable = integration };
            return .{ .page = entry.document };
        }
    }
    return .none;
}

/// dom.navigables: "find a navigable by target name" among the frames of
/// `current_document`'s page - the active window of the first found, or null.
fn frameWindowByName(current_document: *runtime.Instance, name: []const u8) ?*runtime.Instance {
    return switch (findNavigableByName(current_document, name)) {
        .navigable => |integration| blk: {
            const browsing_context = integration.browsing_context orelse return null;
            break :blk @ptrCast(@alignCast(browsing_context.getActiveWindow() orelse return null));
        },
        .page => |page| interfaces.Document.get_defaultView(page) catch null,
        .none => null,
    };
}

/// dom.navigables: HTML "the rules for choosing a navigable" given
/// `request.target` for `source_document`'s node navigable, then "navigate"
/// the chosen one to `request.url` using `source_document`.
///
/// A new top-level traversable ("_blank", a name nothing has, noopener) is
/// made by the window open steps, which also find a popup by name. Deviation,
/// stated: the top-level page cannot be replaced - navigating it does only
/// what its Location can (a fragment navigation).
fn navigateByTarget(source_document: *runtime.Instance, request: dom_module.navigables.Request) void {
    navigateByTargetWithReferrerPolicy(source_document, request, if (request.noreferrer) .no_referrer else .empty);
}

/// `navigateByTarget`, with navigate's referrerPolicy - a hyperlink's. It
/// reaches a frame's navigation; a page's top-level navigation and a new
/// popup do not carry it yet (stated).
fn navigateByTargetWithReferrerPolicy(source_document: *runtime.Instance, request: dom_module.navigables.Request, referrer_policy: fetch_mod.internal.ReferrerPolicy) void {
    // "The rules for choosing a navigable" start from currentNavigable: the
    // source document's, unless the caller names another.
    const current = request.current_document orelse source_document;
    const integration = chooseNavigable(current, request.target, request.noopener, request.url) orelse return;
    navigate(integration, request.url, .{
        .source_document = source_document,
        .history_behavior = historyBehaviorOf(request.history_behavior),
        .source_element = request.source_element,
        .user_involvement = request.user_involvement,
        .navigation_api_state = request.navigation_api_state,
        .post_resource = request.post_resource,
        .form_data = request.form_data,
        .referrer_policy = referrer_policy,
        .csp_navigation_type = request.csp_navigation_type,
    });
}

fn historyBehaviorOf(behavior: dom_module.navigables.HistoryBehavior) navigate_steps.HistoryBehavior {
    return switch (behavior) {
        .auto => .auto,
        .push => .push,
        .replace => .replace,
    };
}

/// HTML "the rules for choosing a navigable" (7.3.1.7) given `name`,
/// `current`'s node navigable and `noopener`: the chosen frame's or popup's
/// navigable, or null - none chosen, or a host page no integration holds
/// (a document no navigable record shows, whose traversable could not be
/// made: nothing navigates it, stated). A new top-level traversable
/// ("_blank", a name nothing has, noopener) is made by the window open
/// steps, which also find a popup by name (dom.auxiliary_navigables
/// chooseTopLevel); `url` is what a host is told it opens.
fn chooseNavigable(current: *runtime.Instance, name: []const u8, noopener: bool, url: []const u8) ?*IFrameIntegration {
    // Steps 4-7.
    const chosen: Chosen = blk: {
        if (name.len == 0 or std.ascii.eqlIgnoreCase(name, "_self")) break :blk chosenOf(current);
        if (std.ascii.eqlIgnoreCase(name, "_parent")) {
            break :blk chosenOf(parentDocumentOf(current) orelse current);
        }
        if (std.ascii.eqlIgnoreCase(name, "_top")) break :blk chosenOf(topDocumentOf(current));
        // Step 7: "find a navigable by target name", whatever noopener is
        // (a rel=noreferrer link navigates the frame its target names).
        if (!std.ascii.eqlIgnoreCase(name, "_blank")) {
            break :blk findNavigableByName(current, name);
        }
        break :blk .none;
    };
    switch (chosen) {
        .navigable => |integration| return integration,
        .page => {
            log.debug("[navigation] {s}: the chosen page has no navigable to navigate", .{url});
            return null;
        },
        // Step 7's popups of the page's browsing context group, else step 8:
        // a new top-level traversable - Window keeps both.
        .none => {
            const window = (interfaces.Document.get_defaultView(current) catch null) orelse return null;
            const chosen_top = dom_module.auxiliary_navigables.chooseTopLevel(window, name, noopener, url) orelse return null;
            if (chosen_top.integration) |integration| return @ptrCast(@alignCast(integration));
            // The host's page, by name: its own navigable, as "_self" from
            // its document chooses it.
            const host_document = interfaces.Window.get_document(chosen_top.window) catch return null;
            return switch (chosenOf(host_document)) {
                .navigable => |integration| integration,
                else => {
                    log.debug("[navigation] {s}: the chosen page has no navigable to navigate", .{url});
                    return null;
                },
            };
        },
    }
}

/// dom.navigables `chooseNavigable`: the chosen navigable by its browsing
/// context's id, with its active window.
fn chooseNavigableHook(current_document: *runtime.Instance, target: []const u8, noopener: bool, url: []const u8) ?dom_module.navigables.Chosen {
    const integration = chooseNavigable(current_document, target, noopener, url) orelse return null;
    if (integration.state == .discarded) return null;
    const bc = integration.browsing_context orelse return null;
    if (bc.is_closed) return null;
    const window: *runtime.Instance = @ptrCast(@alignCast(bc.getActiveWindow() orelse return null));
    return .{ .navigable = bc.id, .window = window };
}

/// dom.navigables `snapshotSource`: `source_document`'s snapshot for
/// navigating `chosen` to `url`, on the Browser's allocator - it outlives
/// the document and its realm.
fn snapshotSourceHook(source_document: *runtime.Instance, chosen: dom_module.navigables.Chosen, url: []const u8) ?*dom_module.navigables.SourceSnapshot {
    const navigables = dom_module.browser_state.navigablesOf(chosen.window.ctx) orelse return null;
    const target = navigables.byId(chosen.navigable) orelse return null;
    const allocator = runtime.allocatorOf(source_document);
    const snapshot = allocator.create(SourceSnapshot) catch return null;
    snapshot.* = takeSourceSnapshot(source_document, target, url, .{}, allocator);
    return @ptrCast(snapshot);
}

/// dom.navigables `freeSourceSnapshot`.
fn freeSourceSnapshotHook(opaque_snapshot: *dom_module.navigables.SourceSnapshot) void {
    const snapshot: *SourceSnapshot = @ptrCast(@alignCast(opaque_snapshot));
    const allocator = snapshot.allocator;
    snapshot.deinit();
    allocator.destroy(snapshot);
}

/// dom.navigables `navigateNavigable`: "navigate" the navigable whose
/// browsing context's id is `navigable`, chosen already, using `source`.
/// Nothing when it is gone, as Blink's FormSubmission::Navigate does
/// nothing for a target frame with no page.
fn navigateNavigable(realm: runtime.Context, navigable: u64, source: dom_module.navigables.Source, request: dom_module.navigables.Request) void {
    const navigables = dom_module.browser_state.navigablesOf(realm) orelse return;
    const bc = navigables.byId(navigable) orelse return;
    const integration = integrationOfBrowsingContext(bc) orelse return;
    navigate(integration, request.url, .{
        .source_document = switch (source) {
            .document => |document| document,
            .snapshot => null,
        },
        .source_snapshot = switch (source) {
            .snapshot => |snapshot| @ptrCast(@alignCast(snapshot)),
            .document => null,
        },
        .history_behavior = historyBehaviorOf(request.history_behavior),
        .source_element = request.source_element,
        .user_involvement = request.user_involvement,
        .navigation_api_state = request.navigation_api_state,
        .post_resource = request.post_resource,
        .form_data = request.form_data,
        .referrer_policy = if (request.noreferrer) .no_referrer else .empty,
        .csp_navigation_type = request.csp_navigation_type,
    });
}

/// dom.navigables: HTML "follow the hyperlink created by" `subject`, an `a`
/// or `area` element (4.6.4), with no hyperlink suffix.
///
/// Not modelled, stated: blob URL entries (step 6's noopener for a blob:
/// URL).
fn followHyperlink(subject: *runtime.Instance, user_involvement: dom_module.navigation_api.UserInvolvement) void {
    const document = (interfaces.Node.get_ownerDocument(subject) catch null) orelse return;
    // Step 1: "If subject cannot navigate, then return": its node document is
    // not fully active (it has no Window), or it is not an a element and not
    // connected.
    if ((interfaces.Document.get_defaultView(document) catch null) == null) return;
    const is_anchor = subject.stateAs(interfaces.HTMLAnchorElement.State) != null;
    if (!is_anchor and !(interfaces.Node.get_isConnected(subject) catch false)) return;

    // Steps 2-3: "get an element's target" - its nonempty target attribute,
    // else the document's first base element with one. DEVIATION from step
    // 1.1's presence check: an empty a/area target also takes the base target,
    // as all three browsers do (base_multiple.html: 1/1 each, wpt.fyi
    // 23b0b89b1a; no newer spec). Blink HTMLAnchorElementBase::GetEffectiveTarget,
    // WebKit HTMLAnchorElement::effectiveTarget and Gecko
    // HTMLAnchorElement::GetLinkTargetImpl all test for an empty string:
    // https://github.com/chromium/chromium/blob/main/third_party/blink/renderer/core/html/html_anchor_element.cc
    // https://github.com/WebKit/WebKit/blob/main/Source/WebCore/html/HTMLAnchorElement.cpp
    // https://github.com/mozilla-firefox/firefox/blob/main/dom/html/HTMLAnchorElement.cpp
    // Then "if target is not null, and
    // contains an ASCII tab or newline and a U+003C (<), then set target to
    // "_blank"" (dangling markup).
    const target_attr = interfaces.Element.call_getAttribute(subject, runtime.DOMString.initInterned("target")) catch null;
    const explicit_target: []const u8 = if (target_attr) |t| t.asSlice() else "";
    const given_target = if (explicit_target.len != 0) explicit_target else baseTarget(document);
    const dangling = std.mem.indexOfAny(u8, given_target, "\t\n\r") != null and std.mem.indexOfScalar(u8, given_target, '<') != null;
    const target: []const u8 = if (dangling) "_blank" else given_target;

    // Steps 4-5: the URL, encoding-parsed relative to the node document. An
    // SVG a takes it from its href attribute, falling back to the XLink
    // namespace's href only when href is absent (SVG 2) - an empty href
    // still wins.
    const href = (interfaces.Element.call_getAttribute(subject, runtime.DOMString.initInterned("href")) catch null) orelse
        (if (subject.stateAs(interfaces.HTMLElement.State) == null)
            interfaces.Element.call_getAttributeNS(subject, runtime.DOMString.initInterned("http://www.w3.org/1999/xlink"), runtime.DOMString.initInterned("href")) catch null
        else
            null) orelse return;
    // Step 5 uses the document's encoding for the query, as the href getter
    // does, rather than the URL constructor's UTF-8 default.
    const url = (dom_module.encoding_parse.encodingParseAndSerialize(document, href.asSlice()) catch null) orelse return;
    defer document.ctx.allocator.free(url);

    // Step 6: "get an element's noopener" - steps 1-2 from its link types,
    // step 3 for a blob URL whose creator is not same site with the
    // element's top-level origin (dom.blob_partition.forcesNoopener).
    const rel = interfaces.Element.call_getAttribute(subject, runtime.DOMString.initInterned("rel")) catch null;
    const rel_value: []const u8 = if (rel) |r| r.asSlice() else "";
    const noopener = hasLinkType(rel_value, "noopener") or hasLinkType(rel_value, "noreferrer") or
        (!hasLinkType(rel_value, "opener") and std.ascii.eqlIgnoreCase(target, "_blank")) or
        blobForcesNoopener(document, url);

    // Step 11's referrerPolicy: subject's hyperlink referrer policy -
    // "no-referrer" when its link types include noreferrer, else the current
    // state of its referrerpolicy content attribute.
    const referrer_policy: fetch_mod.internal.ReferrerPolicy = if (hasLinkType(rel_value, "noreferrer")) .no_referrer else blk: {
        const attr = interfaces.Element.call_getAttribute(subject, runtime.DOMString.initInterned("referrerpolicy")) catch null;
        break :blk fetch_mod.internal.policy_container.referrerPolicyFromAttribute(if (attr) |a| a.asSlice() else null);
    };

    // Steps 7-11: navigate with the given user involvement.
    navigateByTargetWithReferrerPolicy(document, .{ .target = target, .url = url, .noopener = noopener, .source_element = subject, .user_involvement = user_involvement }, referrer_policy);
}

/// HTML "download the hyperlink" created by `subject` (an `a` or `area`
/// element with a download attribute), with no hyperlink suffix.
fn downloadHyperlink(subject: *runtime.Instance, user_involvement: dom_module.navigation_api.UserInvolvement) void {
    const document = (interfaces.Node.get_ownerDocument(subject) catch null) orelse return;
    // Step 1: "If subject cannot navigate, then return."
    const window = (interfaces.Document.get_defaultView(document) catch null) orelse return;
    const is_anchor = subject.stateAs(interfaces.HTMLAnchorElement.State) != null;
    if (!is_anchor and !(interfaces.Node.get_isConnected(subject) catch false)) return;
    // Step 2: "If subject's node document's active sandboxing flag set has
    // the sandboxed downloads browsing context flag set, then return."
    if (dom_module.document_scripts.activeSandboxingFlags(document).downloads) return;
    // Steps 3-4: "Let urlString be the result of encoding-parsing-and-
    // serializing a URL given subject's href attribute value, relative to
    // subject's node document. If urlString is failure, then return."
    const href = (interfaces.Element.call_getAttribute(subject, runtime.DOMString.initInterned("href")) catch null) orelse return;
    const url = parseRelativeToDocument(document, href.asSlice()) orelse return;
    defer document.ctx.allocator.free(url);
    // Step 6: not "browser UI": the download request navigate event, with
    // the download attribute's value as its filename.
    if (user_involvement != .browser_ui) {
        const filename = (interfaces.Element.call_getAttribute(subject, runtime.DOMString.initInterned("download")) catch null) orelse runtime.DOMString.initEmpty();
        // 6.4-6.5: "If continue is false, then return."
        if (!dom_module.navigation_api.fireDownloadRequest(window, url, user_involvement, subject, filename.asSlice())) return;
        // 6.6: "Inform the navigation API about aborting navigation given
        // subject's node navigable."
        dom_module.navigation_api.informAboutAbortingNavigation(window);
    }
    // Step 7's option ("the user agent may return") is not taken. Steps 8-9:
    // the request, fetched, and its response handled as a download - which
    // the platform keeps or, as on every default platform, cancels
    // (html.downloads).
    html_module.downloads.fetchHyperlink(window, url);
}

/// The target of the first base element in `document`, in tree order, that
/// has a target attribute, or "" (HTML "get an element's target" step 2).
/// BORROWED from the base element's attribute.
fn baseTarget(document: *runtime.Instance) []const u8 {
    const base = (interfaces.Document.call_querySelector(document, runtime.DOMString.initInterned("base[target]")) catch null) orelse return "";
    const value = (interfaces.Element.call_getAttribute(base, runtime.DOMString.initInterned("target")) catch null) orelse return "";
    return value.asSlice();
}

/// Whether the space-separated `value` (a rel attribute) has the link type
/// `keyword`, ASCII case-insensitively.
fn hasLinkType(value: []const u8, keyword: []const u8) bool {
    var tokens = std.mem.tokenizeAny(u8, value, " \t\n\r\x0c");
    while (tokens.next()) |token| {
        if (std.ascii.eqlIgnoreCase(token, keyword)) return true;
    }
    return false;
}

/// `url` parsed relative to `document`'s base URL and serialized, owned by
/// the document's context allocator; null when it does not parse.
fn parseRelativeToDocument(document: *runtime.Instance, url: []const u8) ?[]const u8 {
    const base = interfaces.Node.get_baseURI(document) catch return null;
    defer document.ctx.allocator.free(base);
    const base_arg = if (base.len > 0)
        webidl.Opt(runtime.USVString).passed(base)
    else
        webidl.Opt(runtime.USVString).notPassed();
    const parsed = (interfaces.URL.call_static_parse(document, url, base_arg) catch null) orelse return null;
    defer runtime.Instance.deinit(parsed);
    return interfaces.URL.get_href(parsed) catch null;
}

// ----------------------------------------------------------------------------
// Entry points
// ----------------------------------------------------------------------------

/// IFrameIntegration's navigate hook - window.open()'s navigation of a
/// popup, and any caller without engine access.
fn navigateFromIntegration(integration: *IFrameIntegration, url: []const u8, request: html_core.window.iframe_integration.NavigateRequest) void {
    navigate(integration, url, .{
        .source_document = if (request.source_document) |d| @ptrCast(@alignCast(d)) else null,
        .history_behavior = request.history_behavior,
        .referrer_policy = request.referrer_policy,
        .user_involvement = if (request.browser_ui) .browser_ui else .none,
        .has_transient_activation = request.has_transient_activation,
        .referrer_url = request.referrer_url,
        .started_navigation_id = request.started_navigation_id,
        .page_transition = request.page_transition,
        .request_headers = request.request_headers,
    });
}

/// Location's navigate callback: HTML "Location-object navigate" steps 3-4,
/// for a frame's or popup's Location. Step 3 - a relevant document that is
/// not completely loaded makes it a replace - is read here, from the
/// navigable's own record of its document.
fn navigateFromLocation(ctx: ?*anyopaque, url: []const u8, request: html_core.window.iframe_integration.NavigateRequest) bool {
    const integration: *IFrameIntegration = @ptrCast(@alignCast(ctx orelse return false));
    if (integration.browsing_context == null or integration.state == .discarded) return false;
    // A refused top-level navigation (html.user_activation.topNavigationBlocked)
    // throws a SecurityError at script, as WebKit's Location::setLocation and
    // Gecko's do; navigate() would refuse it silently.
    const source: ?*runtime.Instance = if (request.source_document) |d| @ptrCast(@alignCast(d)) else null;
    if (html_module.user_activation.topNavigationBlocked(source, integration.browsing_context.?, url)) return false;
    // Navigate step 6.2.1: "If exceptionsEnabled is true, then throw a
    // SecurityError" - a Location navigation's are.
    if (html_module.user_activation.sandboxBlocksNavigation(source, integration.browsing_context.?)) return false;
    var behavior = request.history_behavior;
    if (activeDocumentOf(integration)) |document| {
        // Step 3: "If location's relevant Document is not yet completely
        // loaded, and the incumbent global object does not have transient
        // activation, then set historyHandling to "replace"."
        if (!document_lifecycle.isCompletelyLoaded(document) and !html_module.user_activation.incumbentHasTransientActivation()) behavior = .replace;
    }
    navigate(integration, url, .{
        .source_document = if (request.source_document) |d| @ptrCast(@alignCast(d)) else null,
        .history_behavior = behavior,
    });
    return true;
}

/// HTML "process the iframe attributes" (§4.8.5), with its lazy loading
/// steps (1.1-1.2 and 2.5-2.6; HTML 2.5.7, dom.lazy_load_observer).
fn processIframeAttributes(element: *runtime.Instance, initial_insertion: bool) void {
    const internal = getInternal(element) orelse return;
    // Step 1: "If element's srcdoc attribute is specified":
    if (interfaces.Element.call_getAttribute(element, runtime.DOMString.initInterned("srcdoc")) catch null) |srcdoc| {
        const markup = internal.allocator.dupe(u8, srcdoc.asSlice()) catch return;
        defer internal.allocator.free(markup);
        // 1.1 "Set element's current navigation was lazy loaded boolean to
        // false."
        internal.current_navigation_was_lazy_loaded = false;
        // 1.2 "If the will lazy load element steps given element return
        // true": set its lazy load resumption steps to the rest of this
        // algorithm from "navigate to the srcdoc resource", set its current
        // navigation was lazy loaded to true, start intersection-observing
        // it, and return.
        if (willLazyLoad(element) and deferNavigation(element, internal, "about:srcdoc", markup, null, initial_insertion)) return;
        // 1.3 "Navigate to the srcdoc resource".
        navigateIframeOrFrame(element, "about:srcdoc", markup, null, initial_insertion);
        return;
    }
    // Step 2.1: the shared attribute processing steps. Out of memory starts
    // no navigation: the frame keeps the document it has.
    const url = (sharedAttributeProcessingSteps(element) catch |err| {
        log.warn("[navigation] an iframe's src could not be processed: {s}", .{@errorName(err)});
        return;
    }) orelse return;
    defer element.ctx.allocator.free(url);
    // Step 2.3: a URL that matches about:blank, on initial insertion, is not
    // navigated to: the frame keeps its initial about:blank document, and
    // the iframe load event steps run. Then its window's pageshow, as all
    // three browsers fire it (Document's lifecycleShowInitialAboutBlank,
    // the stated deviation).
    if (navigate_steps.matchesAboutBlank(url) and initial_insertion) {
        settleInsertionAboutBlank(internal.integration, url);
        const initial = InitialAboutBlank.of(internal.integration);
        runIframeLoadEventSteps(element);
        initial.show();
        return;
    }
    // 2.4 "Let referrerPolicy be the current state of element's
    // referrerpolicy content attribute."
    const referrer_policy = referrerPolicyOf(element);
    // 2.5 "Set element's current navigation was lazy loaded boolean to
    // false."
    internal.current_navigation_was_lazy_loaded = false;
    // 2.6 "If the will lazy load element steps given element return true":
    // the rest from "navigate" becomes its lazy load resumption steps.
    if (willLazyLoad(element) and deferNavigation(element, internal, url, null, referrer_policy, initial_insertion)) return;
    // 2.7 "Navigate".
    navigateIframeOrFrame(element, url, null, referrer_policy, initial_insertion);
}

/// The current state of `element`'s referrerpolicy content attribute.
fn referrerPolicyOf(element: *runtime.Instance) fetch_mod.internal.ReferrerPolicy {
    const attribute = interfaces.Element.call_getAttribute(element, runtime.DOMString.initInterned("referrerpolicy")) catch null;
    return fetch_mod.internal.policy_container.referrerPolicyFromAttribute(if (attribute) |a| a.asSlice() else null);
}

// ----------------------------------------------------------------------------
// Lazy loading (HTML 2.5.7)
// ----------------------------------------------------------------------------

/// HTML "will lazy load element steps" for an iframe.
fn willLazyLoad(element: *runtime.Instance) bool {
    // 1. "If scripting is disabled for element, then return false." - its
    // node document's browsing context is null, or scripting is disabled.
    const document = nodeDocumentOf(element) orelse return false;
    if (!dom_module.document_scripts.scriptingEnabled(document)) return false;
    // 2. "If element's lazy loading attribute is in the Lazy state, then
    // return true." - "lazy", ASCII case-insensitive; missing and invalid
    // are Eager. 3. "Return false."
    const value = (interfaces.Element.call_getAttribute(element, runtime.DOMString.initInterned("loading")) catch null) orelse return false;
    return std.ascii.eqlIgnoreCase(value.asSlice(), "lazy");
}

/// "Process the iframe attributes" steps 1.2.1-1.2.4 and 2.6.1-2.6.4: keep
/// what the rest of the algorithm navigates with as `element`'s lazy load
/// resumption steps, set its current navigation was lazy loaded boolean,
/// and start intersection-observing it. False when it cannot be kept (out
/// of memory): the caller navigates now instead - a frame that loads at
/// once rather than never.
fn deferNavigation(element: *runtime.Instance, internal: *InternalState, url: []const u8, srcdoc: ?[]const u8, referrer_policy: ?fetch_mod.internal.ReferrerPolicy, initial_insertion: bool) bool {
    const document = nodeDocumentOf(element) orelse return false;
    const owned_url = internal.allocator.dupe(u8, url) catch return false;
    const owned_srcdoc: ?[]const u8 = if (srcdoc) |markup| internal.allocator.dupe(u8, markup) catch {
        internal.allocator.free(owned_url);
        return false;
    } else null;
    clearLazyResumption(internal);
    // 1. "Set element's lazy load resumption steps to the rest of this
    // algorithm starting with the step labeled navigate".
    internal.lazy_resume_url = owned_url;
    internal.lazy_resume_srcdoc = owned_srcdoc;
    internal.lazy_resume_initial_insertion = initial_insertion;
    internal.lazy_resume_referrer_policy = referrer_policy;
    // 3. "Start intersection-observing a lazy loading element for element."
    if (!dom_module.lazy_load_observer.startObserving(document, element, &resumeFromObserver)) {
        clearLazyResumption(internal);
        return false;
    }
    // 2. "Set element's current navigation was lazy loaded boolean to true."
    internal.current_navigation_was_lazy_loaded = true;
    return true;
}

/// Set `internal`'s lazy load resumption steps to null.
fn clearLazyResumption(internal: *InternalState) void {
    if (internal.lazy_resume_url) |url| internal.allocator.free(url);
    if (internal.lazy_resume_srcdoc) |markup| internal.allocator.free(markup);
    internal.lazy_resume_url = null;
    internal.lazy_resume_srcdoc = null;
    internal.lazy_resume_referrer_policy = null;
}

/// Navigate step 11: "stop intersection-observing a lazy loading element
/// container and set container's lazy load resumption steps to null".
fn cancelLazyLoad(element: *runtime.Instance) void {
    const internal = getInternal(element) orelse return;
    if (nodeDocumentOf(element)) |document| dom_module.lazy_load_observer.stopObserving(document, element);
    clearLazyResumption(internal);
}

/// `element`'s lazy load resumption steps, taken and invoked: the lazy load
/// intersection observer's callback (its steps 7.1-7.2, run from
/// dom.lazy_load_observer) and the loading attribute changed to Eager (its
/// steps 1-4). Null steps do nothing. The navigation the steps make keeps
/// current navigation was lazy loaded true: it does not delay the load
/// event.
fn resumeLazyLoad(element: *runtime.Instance) void {
    const internal = getInternal(element) orelse return;
    // "Let resumptionSteps be the iframe element's lazy load resumption
    // steps. If resumptionSteps is null, then return. Set the iframe's lazy
    // load resumption steps to null. Invoke resumptionSteps."
    const url = internal.lazy_resume_url orelse return;
    const srcdoc = internal.lazy_resume_srcdoc;
    const referrer_policy = internal.lazy_resume_referrer_policy;
    const initial_insertion = internal.lazy_resume_initial_insertion;
    internal.lazy_resume_url = null;
    internal.lazy_resume_srcdoc = null;
    internal.lazy_resume_referrer_policy = null;
    defer {
        internal.allocator.free(url);
        if (srcdoc) |markup| internal.allocator.free(markup);
    }
    // The steps navigate the element's content navigable, which a removed
    // element no longer has: nothing to navigate.
    if (!hasContentNavigable(element)) return;
    navigateIframeOrFrame(element, url, srcdoc, referrer_policy, initial_insertion);
}

/// The lazy load intersection observer's callback for `element` (HTML
/// 2.5.7, its steps 6-7, from dom.lazy_load_observer): its lazy load
/// resumption steps - unless its content navigable is busy with a reload or
/// a traversal of its own, or a navigation that is committing, when the
/// steps wait for the next rendering opportunity's check.
///
/// Deviation, stated: HTML invokes the steps at once. Their navigation
/// would then be ended by the reload's population, ignored during a
/// traversal (navigate step 18), or ended by the commit of a navigation
/// matured before it ("deactivate a document for a cross-document
/// navigation" step 5.2), so whether a lazy frame loads would depend on
/// whether Crane's frame clock or its traversal queue comes first - the
/// spec gives the two no order. The browsers load it: after a
/// location.reload() of its initial about:blank Chrome, Firefox and Safari
/// pass iframe-loading-lazy-reload-location-reload.html, Firefox and Safari
/// iframe-loading-lazy-reload-navigation-reload.html, and all three
/// iframe-loading-lazy-nav-location-replace-set-src.html, where the frame
/// first navigates elsewhere (wpt.fyi 2358bd4835). Waiting gives that
/// outcome under any load: the reload or the navigation finishes, then the
/// lazy navigation starts (lane ifr1: 8 and 4 of 30 runs lost it at
/// twelve runners without the wait).
fn resumeFromObserver(element: *runtime.Instance) void {
    const internal = getInternal(element) orelse return;
    if (internal.lazy_resume_url != null and lazyResumptionMustWait(internal.integration)) {
        const document = nodeDocumentOf(element) orelse return;
        if (dom_module.lazy_load_observer.startObserving(document, element, &resumeFromObserver)) return;
        // Out of memory: the steps run now rather than never.
    }
    resumeLazyLoad(element);
}

/// Whether `integration`'s navigable has a reload or a traversal pending
/// or in flight, or a navigation whose finalize is queued.
fn lazyResumptionMustWait(integration: *IFrameIntegration) bool {
    const bc = integration.browsing_context orelse return false;
    switch (integration.ongoing_navigation) {
        .traversal => return true,
        .id => |id| if (navigationById(integration.navigables, id)) |record| {
            if (record.traversal_entry != 0) return true;
        },
        .none => {},
    }
    if (hasCommittingNavigation(integration)) return true;
    return html_core.navigation.apply_history_step.reloadPendingFor(bc);
}

/// Whether a navigation of `integration` is committing: its finalize queued
/// (lane nav2 F1's mature navigation).
fn hasCommittingNavigation(integration: *IFrameIntegration) bool {
    const list = integration.navigables orelse return false;
    var it = list.navigationIterator();
    while (it.next()) |kv| {
        const record: *Navigation = @ptrCast(@alignCast(kv.value_ptr.*));
        if (record.integration == integration and record.committing) return true;
    }
    return false;
}

/// Whether `integration`'s container is an iframe whose current navigation
/// was lazy loaded (HTML 4.8.5): it does not potentially delay the load
/// event.
fn lazyLoaded(integration: *IFrameIntegration) bool {
    const element: *runtime.Instance = @ptrCast(@alignCast(integration.iframe_element orelse return false));
    const internal = getInternal(element) orelse return false;
    return internal.current_navigation_was_lazy_loaded;
}

/// HTML "shared attribute processing steps for iframe and frame elements":
/// the src URL (owned by the element's context allocator), about:blank when
/// src is absent, empty or does not parse, or null when two inclusive
/// ancestor navigables already show it (step 3: no infinite nesting - see
/// ancestorShows for the one level engines allow).
/// Step 4 (the URL and history update steps for about:blank?query on
/// initial insertion) is its callers' (`settleInsertionAboutBlank`), where
/// they test that case. error.OutOfMemory when the URL cannot be made
/// (`resolveSrc`).
fn sharedAttributeProcessingSteps(element: *runtime.Instance) error{OutOfMemory}!?[]const u8 {
    const src = interfaces.Element.call_getAttribute(element, runtime.DOMString.initInterned("src")) catch null;
    const value: []const u8 = if (src) |s| s.asSlice() else "";
    const url = try resolveSrc(element, value);
    if (ancestorShows(element, url)) {
        element.ctx.allocator.free(url);
        return null;
    }
    return url;
}

/// HTML "shared attribute processing steps for iframe and frame elements"
/// step 4, for a `url` that matches about:blank on initial insertion: "If
/// url matches about:blank and initialInsertion is true, then perform the
/// URL and history update steps given element's content navigable's active
/// document and url" - about:blank?foo or #foo becomes the initial
/// about:blank's URL; plain about:blank changes nothing. All three browsers
/// show that URL at once (html/browsers/history/the-location-interface/
/// location_search.html, .../initial-empty-document/
/// load-event-iframe-element.html, wpt.fyi 5897dd7e32; [ruling blank1-1]
/// D4). And the navigable's initial about:blank is settled: this was its
/// first navigation, as each browser's own about:blank load at insertion is
/// (IFrameIntegration.first_navigation_pending).
fn settleInsertionAboutBlank(integration: *IFrameIntegration, url: []const u8) void {
    integration.settleInitialAboutBlank();
    if (std.mem.eql(u8, url, "about:blank")) return;
    const browsing_context = integration.browsing_context orelse return;
    const window: *runtime.Instance = @ptrCast(@alignCast(browsing_context.getActiveWindow() orelse return));
    // History installs the steps when it is made (Window.open does the same).
    if (!dom_module.history_traversal.isInstalled()) _ = interfaces.Window.get_history(window) catch {};
    dom_module.history_traversal.urlAndHistoryUpdate(window, url, null, .replace);
}

/// Step 3: whether `url` would nest a document inside itself too deeply -
/// whether TWO navigables among `element`'s node navigable and its
/// ancestors show a document whose URL equals `url` without fragments.
///
/// Deviation, on purpose: the spec refuses the first match (any inclusive
/// ancestor showing `url` returns null). The shipping engines allow one
/// level of self-reference and refuse the second: WebKit's
/// HTMLFrameOwnerElement::isProhibitedSelfReference ("We allow one level of
/// self-reference because some websites depend on that, but we don't allow
/// more than one"), Blink's frame URL check the same way (wpt.fyi's Edge
/// run of src-repeated-in-ancestor.html is 1/4, as Crane's is), and Gecko's
/// nsFrameLoader::CheckForRecursiveLoad (MAX_SAME_URL_CONTENT_FRAMES 2).
/// WPT relies on it - the feature-policy helpers embed the test page in
/// itself, and xhr/xmlhttprequest-sync-default-feature-policy.sub.html hung
/// under the literal rule.
///
/// The known cost: html/semantics/embedded-content/the-iframe-element/
/// src-repeated-in-ancestor.html tests the literal rule, and three of its
/// four subtests (an iframe set to the page's own URL, with or without a
/// fragment, directly or through an intermediate frame) fail here as they
/// do in Blink. No whatwg/html issue on the difference was found
/// (2026-09-29).
fn ancestorShows(element: *runtime.Instance, url: []const u8) bool {
    if (navigate_steps.matchesAboutBlank(url)) return false;
    var document = nodeDocumentOf(element);
    var depth: usize = 0;
    var found_one_self_reference = false;
    while (document) |doc| : (depth += 1) {
        if (depth > 32) return false;
        // Out of memory reads as a match: the navigation does not start,
        // rather than nest without the check.
        const doc_url = documentUrlOf(doc, element.ctx.allocator) catch return true;
        defer element.ctx.allocator.free(doc_url);
        if (navigate_steps.equalsExcludingFragments(doc_url, url)) {
            if (found_one_self_reference) return true;
            found_one_self_reference = true;
        }
        const window = (interfaces.Document.get_defaultView(doc) catch null) orelse return false;
        const container = dom_module.navigable_container.of(window) orelse return false;
        document = nodeDocumentOf(container);
    }
    return false;
}

/// HTML "navigate an iframe or frame" (§4.8.5) for an iframe element, with
/// "process the iframe attributes" step 2.4's referrerPolicy (null: the
/// attribute's state now).
fn navigateIframeOrFrame(element: *runtime.Instance, url: []const u8, srcdoc: ?[]const u8, referrer_policy: ?fetch_mod.internal.ReferrerPolicy, initial_insertion: bool) void {
    const internal = getInternal(element) orelse return;
    navigateContainer(element, internal.integration, url, srcdoc, referrer_policy, initial_insertion);
}

/// dom.navigables: HTML "process the frame attributes" (16.3.2) for the
/// frame element `element`, whose content navigable is `integration`.
fn processFrameAttributes(element: *runtime.Instance, integration: *IFrameIntegration, initial_insertion: bool) void {
    if (integration.state == .discarded or integration.browsing_context == null) return;
    // Step 1: "Let url be the result of running the shared attribute
    // processing steps for iframe and frame elements given element and
    // initialInsertion." Step 2: "If url is null, then return." Out of
    // memory starts no navigation either.
    const url = (sharedAttributeProcessingSteps(element) catch |err| {
        log.warn("[navigation] a frame's src could not be processed: {s}", .{@errorName(err)});
        return;
    }) orelse return;
    defer element.ctx.allocator.free(url);
    // Step 3: "If url matches about:blank and initialInsertion is true: fire
    // an event named load at element" - the frame keeps its initial
    // about:blank document, and with the event its navigable no longer
    // delays its node document's load. Then its window's pageshow, as for
    // an iframe (processIframeAttributes step 2.3).
    if (navigate_steps.matchesAboutBlank(url) and initial_insertion) {
        settleInsertionAboutBlank(integration, url);
        const initial = InitialAboutBlank.of(integration);
        dom_module.navigables.containerLoadEventSteps(element, integration);
        initial.show();
        return;
    }
    // Step 4: "Navigate an iframe or frame given element, url, the empty
    // string, null, and initialInsertion."
    navigateContainer(element, integration, url, null, null, initial_insertion);
}

/// HTML "navigate an iframe or frame" (§4.8.5) for `element`, an iframe or
/// frame element whose content navigable is `integration`.
fn navigateContainer(element: *runtime.Instance, integration: *IFrameIntegration, url: []const u8, srcdoc: ?[]const u8, given_referrer_policy: ?fetch_mod.internal.ReferrerPolicy, initial_insertion: bool) void {
    // Step 1: "Let historyHandling be "auto"."
    var behavior: navigate_steps.HistoryBehavior = .auto;
    // Step 2: "If element's content navigable's active document is not
    // completely loaded, then set historyHandling to "replace"."
    if (activeDocumentOf(integration)) |document| {
        if (!document_lifecycle.isCompletelyLoaded(document)) behavior = .replace;
    }
    // Deviation, stated, matching Chrome and Safari (crbug.com/1248444;
    // navigate-cross-origin-iframe-to-same-url-with-fragment-fire-load-event):
    // a fragment navigation of a cross-origin frame through its element
    // fires the element's load event, as a cross-document one would - its
    // absence would tell the container that the frame is still on that URL.
    const container_document = nodeDocumentOf(element);
    const load_for_fragment = crossOriginFragmentNavigation(integration, container_document, url, srcdoc != null);
    // The referrerPolicy "process the iframe attributes" step 2.4 read, or
    // else the current state of element's referrerpolicy content attribute.
    const referrer_policy = given_referrer_policy orelse referrerPolicyOf(element);
    // Step 3: "If element is an iframe": its pending resource-timing start
    // time, the current high resolution time given its node document's
    // relevant global object, and its pending resource-timing URL, url.
    if (getInternal(element)) |internal| setPendingResourceTiming(element, internal, url);
    // Step 4: navigate, using element's node document.
    navigate(integration, url, .{
        .source_document = container_document,
        .history_behavior = behavior,
        .srcdoc = srcdoc,
        .initial_insertion = initial_insertion,
        .referrer_policy = referrer_policy,
    });
    if (load_for_fragment) queueIframeLoadEventSteps(element);
}

/// The iframe load event steps' step 4, for an iframe whose pending
/// resource-timing start time is set: mark resource timing with the
/// fallback timing info in its node document's relevant global, then unset
/// the pending start time and URL. Only an HTTP(S) URL is marked - Fetch's
/// "finalize and report timing" step 1 returns for any other scheme, and no
/// browser has an entry for an about:srcdoc or about:blank frame.
fn reportPendingResourceTiming(element: *runtime.Instance, internal: *InternalState) void {
    const start = internal.pending_resource_timing_start orelse return;
    const url = internal.pending_resource_timing_url orelse return clearPendingResourceTiming(internal);
    defer clearPendingResourceTiming(internal);
    if (!std.mem.startsWith(u8, url, "http:") and !std.mem.startsWith(u8, url, "https:")) return;
    if (!element.ctx.hasEngine()) return;
    dom_module.performance_timeline.markIframeFallbackTiming(element.ctx, url, start) catch {};
}

/// "Navigate an iframe or frame" steps 3.1-3.2 for an iframe. Out of
/// memory, or with no Performance, the pending timing stays unset: the
/// navigation's own report is then all there is.
fn setPendingResourceTiming(element: *runtime.Instance, internal: *InternalState, url: []const u8) void {
    clearPendingResourceTiming(internal);
    const start = dom_module.performance_timeline.now(element.ctx) orelse return;
    internal.pending_resource_timing_url = internal.allocator.dupe(u8, url) catch return;
    internal.pending_resource_timing_start = start;
}

fn clearPendingResourceTiming(internal: *InternalState) void {
    internal.pending_resource_timing_start = null;
    if (internal.pending_resource_timing_url) |u| internal.allocator.free(u);
    internal.pending_resource_timing_url = null;
}

/// "Create navigation params by fetching" step 26 and the report a
/// container-initiated navigation's fetch makes (its timing reporter waits
/// for this): an iframe whose response passed the timing allow check
/// reports normally, its pending resource-timing start time set to null;
/// one whose response failed it keeps the pending start time, and its load
/// event steps report the fallback instead. Every container's report is
/// marked only for a response that makes a document: a download, a 204 or
/// a 205 is reported by no browser (resource-timing/iframe-with-download
/// .html: Chrome 157, Firefox 160 and Safari 27.2 pass, wpt.fyi at
/// 2358bd4835) - Fetch's report timing steps run, in the spec, only through
/// the navigation's own reporting, which a response that makes no document
/// never reaches. An <object>'s or a <frame>'s response that failed the
/// check is reported normally (its opaque timing at the fetch's end), as
/// Firefox and Safari do: HTML gives the fallback to iframes alone, and
/// nested-nav-fallback-timing.html's object case fails in both at the
/// same assertion (Chrome reports the load time for both).
fn decideNavigationTiming(record: *Navigation, result: ?*fetch_mod.algorithms.FetchResult) void {
    const reporter = if (record.timing_reporter) |*r| r else return;
    const response = if (record.response) |*r| r else return reporter.decide(false);
    const timing_allow_passed = if (result) |r| r.response.timing_allow_passed else false;
    var fallback = false;
    if (record.integration.iframe_element) |element_ptr| {
        if (getInternal(@ptrCast(@alignCast(element_ptr)))) |internal| {
            if (timing_allow_passed) {
                clearPendingResourceTiming(internal);
            } else if (internal.pending_resource_timing_start != null) {
                fallback = true;
            }
        }
    }
    reporter.decide(!fallback and record.integration.responseMakesDocument(response));
}

/// Whether navigating `integration`'s navigable to `url` from its container
/// document is a fragment navigation of a document of another origin.
fn crossOriginFragmentNavigation(integration: *IFrameIntegration, container_document: ?*runtime.Instance, url: []const u8, has_resource: bool) bool {
    const active = activeDocumentOf(integration) orelse return false;
    const container = container_document orelse return false;
    const active_url = documentUrlOf(active, integration.allocator) catch return false;
    defer integration.allocator.free(active_url);
    if (!navigate_steps.isFragmentNavigation(url, active_url, has_resource)) return false;
    const container_url = documentUrlOf(container, integration.allocator) catch return false;
    defer integration.allocator.free(container_url);
    // Only two tuple origins are compared: an about:blank or srcdoc
    // document's is inherited, and counts as its container's.
    const a = tupleOriginOf(active_url) orelse return false;
    const b = tupleOriginOf(container_url) orelse return false;
    return !std.mem.eql(u8, a, b);
}

/// "Process the iframe attributes" for a fragment navigation of a document
/// of another origin: "queue an element task on the DOM manipulation task
/// source given element to run the iframe load event steps". The task fires
/// at its element, so it holds it from queueing to its one end - it runs, or
/// the loop drops it (refcount step 5i, H-RC8-IFRAME-LOADTASK;
/// node_holds.ElementTask: a TaskHold and the drop). WebKit queues it with
/// queueTaskKeepingThisNodeAlive, Blink with a WrapPersistent(element). It
/// was a setTimeout(0) timer task keeping the element's address and slab
/// generation only, so an iframe script removed and dropped meanwhile could
/// be collected and its load event lost.
fn queueIframeLoadEventSteps(element: *runtime.Instance) void {
    _ = dom_module.node_holds.ElementTask(IframeLoadEventTask).queue(.{element}, .{});
}

const IframeLoadEventTask = struct {
    pub const held_count = 1;
    /// HTML "completely finish loading" (html.md:155109) runs the iframe load event steps from an
    /// element task on the DOM manipulation task source.
    pub const task_source: @import("runtime").EventLoopTask.Source = .dom_manipulation;

    pub fn steps(_: *IframeLoadEventTask, held: []const dom_module.node_holds.TaskHold) void {
        const element = held[0].get() orelse return;
        runIframeLoadEventSteps(element);
    }
};

/// Fire a load event on the iframe element.
/// Per HTML spec §4.8.5, this is the "iframe load event steps" algorithm:
/// 1. Assert: element's content navigable is not null.
/// 2. Let childDocument be element's content navigable's active document.
/// 3. If childDocument has its mute iframe load flag set, then return.
/// 4. Fire an event named "load" at element.
///
/// For about:blank documents, the load event fires synchronously after
/// the document is created since there are no resources to fetch.
fn fireLoadEventOnIframe(instance: *runtime.Instance) void {
    const ctx = instance.ctx;

    // Create the Event instance via constructor (like JavaScript's new Event('load'))
    // Per HTML spec, load events on iframe elements do NOT bubble
    const Event = interfaces.Event;
    const event_type = runtime.DOMString.initInterned("load");

    // EventInit: bubbles=false, cancelable=false
    const event_init = dictionaries.EventInit{
        .bubbles = false,
        .cancelable = false,
        .composed = false,
    };

    const event = Event.call_constructor(ctx, event_type, webidl.Opt(dictionaries.EventInit).passed(event_init)) catch return;
    // Not `defer deinit`: a listener can keep the event -
    // `await new Promise(r => iframe.addEventListener("load", r))` resolves
    // with it - and its wrapper then owns it.
    const generation = runtime.SlabAllocator.generationOf(event);
    defer event.releaseIfUnwrapped(generation);

    // Dispatch the event on the iframe element
    // HTMLIFrameElement inherits from HTMLElement -> Element -> Node -> EventTarget
    _ = @import("dom").fire_event.dispatchTrusted(instance, event) catch return;
}

/// Getter for contentWindow
/// HTML "content window": the content navigable's active WindowProxy, or null
/// when the element has no content navigable.
///
/// The navigable is made by the element's post-connection steps. One that
/// never ran them - an element connected before any iframe existed to
/// register them - gets one here, without its attributes processed.
///
/// Phase 4 (Window-as-V8-Global): The Window instance IS bound to the V8 global
/// object, enabling proper cross-realm access:
/// - `iframe.contentWindow.DOMRectReadOnly` returns the constructor
/// - `iframe.contentWindow === iframe.contentWindow.window` is true
/// - Cross-realm toJSON tests pass (result objects use the method's realm)
pub fn get_contentWindow(instance: *runtime.Instance) anyerror!?typedefs.WindowProxy {
    const internal = getInternal(instance) orelse return null;

    // HTML "content window": null when the element has no content
    // navigable. A disconnected element has none - except while its removing
    // steps run: the frame's documents are unloaded before "destroy a child
    // navigable", and their pagehide and unload handlers still reach the
    // frame's window through the element, as in every browser.
    if (internal.integration.state == .discarded) return null;
    // Nor does an element whose node document was destroyed - a frame inside
    // a removed frame, or inside a document its navigable navigated away
    // from. HTML "destroy a document and its descendants" destroys the
    // documents of a document's child navigables (steps 4-5) before the
    // document itself (step 6.1), and a destroyed document's navigable has
    // no active document ("destroy a document" step 7), so no active
    // WindowProxy: the content window is null by the time the node document
    // is destroyed. Blink: LocalFrame::DetachImpl's DetachChildren detaches
    // each child frame - Frame::Detach ends in DisconnectOwnerElement, which
    // clears the owner's content frame - before DomWindow()->
    // FrameDestroyed() shuts the document down. (html/semantics/embedded-
    // content/the-iframe-element/iframe-synchronously-discard.html: Chrome
    // 157, Firefox 160 and Safari 27.2 pass "grandchild should be
    // discarded".) The CONTAINER's document, and only "destroyed": a frame's
    // own document is destroyed while a Window kept for its successor is
    // still the frame's, and document_activity's "gone" also counts a
    // document never given a browsing context (lesson spec-compliance-gone-
    // is-not-destroyed-a-document-being-made-has-no-browsing-context-yet).
    if (interfaces.Node.get_ownerDocument(instance) catch null) |node_document| {
        if (document_lifecycle.isDestroyed(node_document)) return null;
    }
    const is_connected = interfaces.Node.get_isConnected(instance) catch false;
    if (!is_connected) {
        if (!internal.integration.hasRealmContext()) return null;
        if (navigableContext(internal.integration)) |realm| {
            if (windowOfRealm(realm)) |window| return window;
        }
        return null;
    }

    // No window to answer - a navigable left with no realm (a navigation
    // whose new realm could not be made), a child navigable that could not
    // be made, a realm with no Window - is null: "no content window". It
    // used to answer the integration's WindowProxy, a Zig struct inside
    // IFrameIntegration, cast to the WindowProxy typedef (*runtime.Instance):
    // script and Zig callers read the struct's bytes as a Window's state, a
    // type confusion (lane leaks5; probably the Document with no internal
    // state lane leaks4's iframe sweep saw through contentWindow).
    if (!internal.integration.hasRealmContext()) {
        if (!createChildNavigable(instance)) return null;
    }

    // Return the Window of the navigable's realm. The Window IS bound to the
    // realm's global, so accessing properties on it (like DOMRectReadOnly)
    // works correctly for cross-realm scenarios.
    if (navigableContext(internal.integration)) |realm| {
        if (windowOfRealm(realm)) |window| {
            // contentWindow (and contentDocument, which reads it) reaches
            // the child's Window: a host announces its context now
            // (BrowsingContext.touchedByScript).
            if (internal.integration.browsing_context) |bc| bc.touchedByScript();
            // WindowProxy typedef is *runtime.Instance
            return window;
        }
    }

    return null;
}

/// HTML "create a new child navigable" for `instance` (dom.navigables): a
/// browsing context in its node document's navigable, and a realm with a
/// Window and the initial about:blank document. False when the element's
/// node document has no browsing context - a document made by
/// createHTMLDocument() or DOMParser has no navigable to be the parent - or
/// creation failed.
fn createChildNavigable(instance: *runtime.Instance) bool {
    const internal = getInternal(instance) orelse return false;
    return dom_module.navigables.createChildNavigable(instance, internal.integration);
}

/// dom.navigables' `create_browsing_context_and_document`: "create a new
/// child navigable" step 3 for `container` - any navigable container - whose
/// content navigable is `integration`'s: the browsing context, a child of the
/// container document's, and its realm, Window and initial about:blank
/// document, with `container` as the navigable's container.
fn createBrowsingContextAndDocument(container: *runtime.Instance, integration: *IFrameIntegration) bool {
    // The parent is the window of the element's node document - for a frame
    // nested in another frame's document, that frame's window - and the
    // parent realm is that window's.
    const owner_doc = (interfaces.Node.get_ownerDocument(container) catch null) orelse return false;
    const parent_window: *runtime.Instance = (interfaces.Document.get_defaultView(owner_doc) catch null) orelse return false;
    const parent_bc = dom_module.browser_state.browsingContextOf(parent_window) orelse return false;

    // "Create a new browsing context and document" step 2: creatorOrigin,
    // the creator's - the element's node document's - origin: its origin
    // record, serialized. Not the origin the container document's Window
    // was created with, which for a frame that navigated to another origin
    // is still its first container's: a srcdoc child of a cross-origin frame
    // was made with the top-level page's origin, and an about:blank child of
    // a popup's frame with its opener's. The serialization is the record's,
    // which the container document holds for as long as it lives - as long
    // as the element's integration, which keeps `container_origin` (for the
    // same-origin checks on contentDocument) pointing into it.
    const container_record = (dom_module.document_origin.shareable(owner_doc) catch null) orelse return false;
    const parent_origin_str = container_record.serialized orelse "null";
    integration.container_origin = dom_module.navigables.parseOriginFromString(parent_origin_str);

    // The browsing context, a child of the container document's.
    const existing_bc = integration.ensureBrowsingContext(@ptrCast(parent_bc)) orelse return false;
    // This element is the new navigable's container.
    existing_bc.container = container;

    // This element is the navigable's container: its load event steps run
    // once a navigation completes.
    integration.iframe_element = @ptrCast(container);

    // "Create a new browsing context and document" step 3: "Let sandboxFlags
    // be the result of determining the creation sandboxing flags given
    // browsingContext and embedder" - the element's iframe sandboxing flag
    // set united with its node document's active one, so a frame in a
    // sandboxed document is sandboxed as much. They are the initial
    // about:blank document's active sandboxing flag set (step 15), and with
    // the sandboxed origin browsing context flag its origin is opaque (step
    // 12, "determining the origin") - decided before the context exists,
    // since V8's security token is set as it is created.
    const creation_flags = creationSandboxingFlagsOf(integration);
    const use_opaque_origin = creation_flags.origin;
    integration.setNextSandboxingFlags(creation_flags);
    defer integration.setNextSandboxingFlags(.empty);

    // The Browser's navigation observer hears of the child navigable before
    // its initial about:blank document commits (CDP frameAttached).
    observer.notify(existing_bc.navigables, .{ .navigable_id = existing_bc.id, .event = .{ .navigable_created = .{ .parent_id = parent_bc.id } } });
    // The navigable's context, Window and initial about:blank document,
    // whose creator is the element's node document.
    _ = attachNavigableContext(
        integration,
        parent_window.ctx,
        existing_bc,
        if (use_opaque_origin) null else parent_origin_str,
        owner_doc,
        integration.allocator,
    ) orelse return false;
    return true;
}

/// The traversable's joint history keeps `displayed` as the active entry of
/// `integration`'s navigable (JointHistory.keepActiveEntry): a traversal's
/// population of its target entry made no document.
fn keepDisplayedEntry(integration: *IFrameIntegration, displayed: u64) void {
    const bc = integration.browsing_context orelse return;
    const history = bc.getTop().joint_history orelse return;
    history.keepActiveEntry(bc.id, displayed) catch |err| {
        log.debug("[navigation] the displayed entry was not kept: {s}", .{@errorName(err)});
    };
}

/// A navigable's V8 context, Window and initial about:blank document, wired to
/// `integration`: an iframe's content navigable, or window.open()'s auxiliary
/// one. The Window's origin is `origin`; null leaves it opaque. The realm's
/// parent is `parent`, whose end ends it.
fn attachNavigableContext(
    integration: *IFrameIntegration,
    parent: runtime.Context,
    browsing_context: *html_core.BrowsingContext,
    origin: ?[]const u8,
    creator: ?*runtime.Instance,
    allocator: std.mem.Allocator,
) ?runtime.Context {
    // HTML 8.1.3.5 for the initial about:blank document: its creator's
    // answer - the parent's for a frame, the opener's for a popup (`parent`
    // is the opener's realm then) - as html.secure_context.ofDocument has it.
    // Its window agent: its initial about:blank document's origin's, which
    // is its creator's.
    const agent_cluster = html_module.agent_clusters.windowAgentKey(allocator, parent.browser_scope, browsing_context.getTop().virtual_group_id, origin, browsing_context.groupIsCrossOriginIsolated());
    const realm = attachRealm(integration, parent, browsing_context, origin, .new_window_proxy, parent.secure_context, agent_cluster, allocator) orelse return null;
    // A document with no creator (a noopener popup's) has no creator's realm
    // either: its window client takes no active service worker from one.
    makeInitialAboutBlank(integration, realm, browsing_context, origin, creator, if (creator != null) parent else null, allocator);
    return realm;
}

/// HTML "create a new browsing context and document" for `browsing_context`,
/// whose Window - in `realm` - exists: the document's own steps - its about
/// base URL (step 4), its origin (step 7), "is initial about:blank" (step
/// 15), its referrer, policy container and opener policy from its creator
/// (step 19), html/head/body (step 22) - and its Window's environment's
/// service worker client. For an iframe's, a popup's and the host page's
/// traversable alike: `creator` is the container's or opener's document,
/// null for the host's (a new tab has none), and `origin` the serialized
/// origin its Window was made with, null for an opaque one - the host's,
/// "determining the origin" given about:blank and a null creatorOrigin
/// (lane loadpath1: the host made its own until then).
fn makeInitialAboutBlank(
    integration: *IFrameIntegration,
    realm: runtime.Context,
    browsing_context: *html_core.BrowsingContext,
    origin: ?[]const u8,
    creator: ?*runtime.Instance,
    creator_realm: ?runtime.Context,
    allocator: std.mem.Allocator,
) void {
    // "Create a new browsing context and document" step 4: "If creator is
    // non-null, then set creatorBaseURL to creator's document base URL" -
    // the initial about:blank document's about base URL.
    if (creator) |document| {
        const base = documentBaseUrl(document, allocator);
        defer if (base) |b| allocator.free(b);
        integration.setNextAboutBaseUrl(base);
    }
    defer integration.setNextAboutBaseUrl(null);

    // "Create a new browsing context and document": the initial about:blank
    // document's origin is "the result of determining the origin given
    // about:blank, sandboxFlags, and creatorOrigin" - a new opaque origin
    // when sandboxed (`origin` is null then), else creator's origin itself,
    // shared: a domain set through either document is both documents'
    // (windows/document-domain-nested-set.window.js). With no creator, an
    // origin of its own.
    integration.setNextOrigin(initialDocumentOrigin(origin, creator, allocator));
    defer integration.setNextOrigin(null);

    // Create the initial about:blank Document for the iframe.
    // Per HTML spec §7.5.1, every browsing context has an active document.
    // For about:blank, the document is created immediately when the browsing
    // context is created, not through navigation.
    // HTML "create a new browsing context and document" step 15: this
    // document "is initial about:blank"; step 21 completely finishes loading
    // it. Its `committed` milestone says so (Blink's
    // CommitReason::kInitialization).
    integration.committing_kind = .initialization;
    const initial_document = createDocumentForIframe(@ptrCast(realm), browsing_context);
    integration.committing_kind = .regular;
    if (initial_document) |document_ptr| {
        const document: *runtime.Instance = @ptrCast(@alignCast(document_ptr));
        dom_module.document_lifecycle.markInitialAboutBlank(document);
        if (creator) |creator_document| {
            // Step 19.1: "Set document's referrer to the serialization of
            // creator's URL."
            if (interfaces.Document.get_URL(creator_document)) |creator_url| {
                defer creator_document.ctx.allocator.free(creator_url);
                document_internals.setReferrer(document, creator_url) catch {};
            } else |_| {}
            // Step 19.2: "Set document's policy container to a clone of
            // creator's policy container."
            inheritPolicyContainer(document, creator_document);
            // Step 19.3: the creator's top-level document's opener policy.
            inheritOpenerPolicy(document, creator_document, browsing_context);
        }
        // The initial about:blank document's navigation timing entry: the
        // user's ruling frames1-3 - Chrome 157/158 and Firefox 161 make one
        // (Blink's DocumentLoader::CommitNavigation commits the initial empty
        // document too; Gecko's PerformanceMainThread makes one per window),
        // Safari 27.0.1 (WebKit's DocumentLoader::commitData: none without a
        // main resource) and the spec none (it is never made by "create and
        // initialize a Document object"; w3c/navigation-timing#155) - from a
        // fallback timing info whose start time is step 14's navigation
        // start time, the window's time origin (step 2's creation time),
        // which it keeps.
        dom_module.performance_timeline.createNoFetchNavigationTimingEntry(realm, "about:blank", 0, .navigate) catch |err|
            log.debug("[navigation] no navigation timing entry for the initial about:blank: {s}", .{@errorName(err)});
    }
    // Service Workers 2.5.1: the browsing context's initial window client,
    // its active service worker its creator's - none for an opaque origin.
    dom_module.service_worker_clients.created(realm, .{
        .kind = .window,
        .creation_url = "about:blank",
        .origin = origin orelse "null",
        .secure_context = realm.secure_context,
        .creator = creator_realm,
    });
}

/// The origin record an initial about:blank document is made with (one
/// reference, or null for an origin of its own): a new opaque origin for a
/// navigable whose Window is opaque (`window_origin` null: sandboxed without
/// allow-same-origin), else its creator's.
fn initialDocumentOrigin(window_origin: ?[]const u8, creator: ?*runtime.Instance, allocator: std.mem.Allocator) ?*OriginRecord {
    if (window_origin == null) return OriginRecord.create(allocator, "null") catch null;
    const document = creator orelse return null;
    const record = (dom_module.document_origin.shareable(document) catch null) orelse return null;
    return record.retain();
}

/// Give `document` a clone of `from`'s policy container (HTML "clone a
/// policy container"): an initial about:blank document's creator's, a
/// srcdoc document's parent's, a local URL's initiator's.
///
/// Fails closed: when `from`'s container cannot be found, or its clone
/// cannot be made (out of memory), `document`'s own CSP list becomes
/// unenforceable (csp.CSPList.unenforceable, allocation-free), and every CSP
/// decision against it is "Blocked". Both returns used to leave `document`
/// the new, empty container it was made with: no CSP at all.
fn inheritPolicyContainer(document: *runtime.Instance, from: *runtime.Instance) void {
    const source = dom_module.policy_containers.of(from) orelse return failInheritanceClosed(document);
    const clone = source.clone(document.ctx.allocator) catch return failInheritanceClosed(document);
    dom_module.policy_containers.set(document, clone);
}

/// HTML "create a new browsing context and document" step 19.3: "If
/// creator's origin is same origin with creator's relevant settings
/// object's top-level origin, then set document's opener policy to
/// creator's browsing context's top-level browsing context's active
/// document's opener policy." A popup's initial document and a child
/// navigable's alike: a child navigable's documents keep it (its
/// navigations enforce no response's: navigationParamsPolicyContainer), and
/// the rules for choosing a navigable step 8.4 read it. The policy rides on
/// the document's container (policy_container.zig), which its clone (step
/// 19.2) left at a new opener policy.
fn inheritOpenerPolicy(document: *runtime.Instance, creator: *runtime.Instance, browsing_context: *html_core.BrowsingContext) void {
    _ = browsing_context;
    const own = dom_module.policy_containers.of(document) orelse return;
    const top_document = topLevelOpenerPolicySource(creator) orelse return;
    const top_container = dom_module.policy_containers.of(top_document) orelse return;
    // The whole policy, its endpoint names included (its reports'). Out of
    // memory leaves it a new policy (logged): the popup may switch groups
    // where it would not have, never the other way round.
    const policy = top_container.openerPolicy().clone(own.allocator) catch return log.warn("[navigation] an initial about:blank document could not take its creator's opener policy", .{});
    own.setOpenerPolicy(policy) catch return log.warn("[navigation] an initial about:blank document could not take its creator's opener policy", .{});
    // Its reports are made as the document it came from - that document's
    // URL and Reporting-Endpoints, snapshotted now (the creator may navigate
    // on): Chromium gives the popup's initial empty document a COOP reporter
    // of its creator's URL and reporting source, WebKit's
    // CrossOriginOpenerPolicyEnforcementResult::from reports with the
    // opener's URL (PolicyContainer.OpenerPolicyReporter). A policy that
    // reports nowhere needs none.
    const inherited = own.openerPolicy();
    if (inherited.reporting_endpoint == null and inherited.report_only_reporting_endpoint == null) return;
    const url = documentUrlOf(top_document, own.allocator) catch return;
    defer own.allocator.free(url);
    own.setOpenerPolicyReporter(url, top_container.endpoints) catch log.warn("[navigation] an initial about:blank document's opener policy reports nowhere: out of memory", .{});
}

/// HTML "is local": an about:, blob: or data: URL's scheme.
fn isLocalScheme(scheme: []const u8) bool {
    return std.mem.eql(u8, scheme, "about") or std.mem.eql(u8, scheme, "blob") or std.mem.eql(u8, scheme, "data");
}

/// The opener policy a document `document` creates, or initiates a
/// navigation of a top-level traversable to a local URL for, gives the new
/// document: its top-level browsing context's active document's opener
/// policy when `document`'s origin is same origin with that document's
/// (its relevant settings object's top-level origin), else a new one -
/// HTML "create a new browsing context and document" step 19.3's rule.
/// Values only, for a top-level local document's navigation: its endpoint
/// names would resolve in no list - a local document's Reporting-Endpoints
/// are empty, and WebKit, the one engine whose code shows the path
/// (computeResponseOriginAndCOOP), reports through the new document's own -
/// and a copy that allocates nothing cannot fail. An initial about:blank
/// document takes the whole policy and its reporter (inheritOpenerPolicy).
fn topLevelOpenerPolicyFor(document: *runtime.Instance) fetch_mod.internal.OpenerPolicy {
    const top_document = topLevelOpenerPolicySource(document) orelse return .{};
    const top_container = dom_module.policy_containers.of(top_document) orelse return .{};
    return .{ .value = top_container.openerPolicy().value, .report_only_value = top_container.openerPolicy().report_only_value };
}

/// The document whose opener policy step 19.3's rule gives what `document`
/// creates: its top-level browsing context's active document, when
/// `document`'s origin is same origin with it; null otherwise.
fn topLevelOpenerPolicySource(document: *runtime.Instance) ?*runtime.Instance {
    const window = (interfaces.Document.get_defaultView(document) catch null) orelse return null;
    const bc = dom_module.browser_state.browsingContextOf(window) orelse return null;
    const top_document: *runtime.Instance = @ptrCast(@alignCast(bc.getTop().getActiveDocument() orelse return null));
    const allocator = document.ctx.allocator;
    const origin = documentOriginOf(document, allocator) orelse return null;
    defer allocator.free(origin);
    const top_origin = documentOriginOf(top_document, allocator) orelse return null;
    defer allocator.free(top_origin);
    if (std.mem.eql(u8, origin, "null") or !std.mem.eql(u8, origin, top_origin)) return null;
    return top_document;
}

fn failInheritanceClosed(document: *runtime.Instance) void {
    log.warn("[navigation] a document could not inherit its creator's policy container: its CSP list fails closed", .{});
    const own = dom_module.policy_containers.of(document) orelse return;
    own.csp_list.markUnenforceable();
}

/// A realm for `integration`'s navigable (engine.createWindowRealm with
/// `parent`), with a Window bound to its global - built around the
/// navigable's WindowProxy when `global_this` names the realm a navigation
/// replaces - wired to the integration and made the browsing context's
/// active window. `parent`: a frame's parent realm, or a popup's creator
/// (engine.WindowRealmOptions.parent). No document: the caller makes that.
///
/// `agent_cluster` is the window agent of the document the realm is made for
/// (engine.WindowRealmOptions.agent_cluster): `origin` is the integration's
/// creation origin, kept for every realm its navigations make, so the
/// caller names the new document's own (`windowAgentKeyOfOrigin`).
fn attachRealm(
    integration: *IFrameIntegration,
    parent: runtime.Context,
    browsing_context: *html_core.BrowsingContext,
    origin: ?[]const u8,
    global_this: engine.GlobalThis,
    secure_context: bool,
    agent_cluster: u64,
    allocator: std.mem.Allocator,
) ?runtime.Context {
    // HTML "create a new realm", made while the parent's script may be
    // running: its timers and event loop are the parent's.
    var frame_window: FrameWindow = .{ .browsing_context = browsing_context, .allocator = allocator };
    const agent = parent.agent orelse return null;
    const realm = engine.createWindowRealm(&.{
        .agent = agent,
        .allocator = allocator,
        // Restored from the engine's snapshot when the agent was: a
        // snapshotless Browser's frames tried a restore that could not
        // happen, every time (docs/testing/test-variant-findings-2026-11-02.tsv
        // F3).
        .from_snapshot = engine.agentRestoredFromSnapshot(agent),
        .timer = parent.timer,
        .event_loop = parent.event_loop,
        .origin = origin,
        .global_this = global_this,
        .parent = parent,
        // A popup's realm (window.open's navigable, no container) follows its
        // opener's WindowProxy to the realm the opener's navigation makes
        // (lane newwin1, E2); a frame's is destroyed with its parent's
        // document.
        .auxiliary = integration.iframe_element == null,
        // Its Browser is the parent's, recorded before its Window is made.
        .browser_scope = parent.browser_scope,
        .create_global_object = FrameWindow.create,
        // HTML IsPlatformObjectSameOrigin [cross_origin_objects]; it reads no
        // host (this one lives only while the realm is made).
        .is_platform_object_same_origin = if (engine.capabilities.cross_origin_objects != .unsupported) dom_module.cross_origin.isPlatformObjectSameOrigin else null,
        .report_window_access = if (engine.capabilities.window_access_reporting != .unsupported) dom_module.coop_reporting.checkAccess else null,
        .host = &frame_window,
        // HTML 8.1.3.5, for [SecureContext] exposure (WebIDL 3.3.13): the
        // caller's answer for the document the realm is made for. A realm
        // reused for a later same-origin document keeps it.
        .secure_context = secure_context,
        // HTML "create a new realm" step 5: the agent cluster's cross-origin
        // isolation mode is the browsing context group's ("obtain a
        // similar-origin window agent" step 6.2) - a frame's its parent's
        // (BrowsingContext.initChild), a popup's its opener's or, with
        // noopener, its own group's "none", and a navigation's after its
        // group switch (runCommit switches before the realm is made).
        .agent_cluster_cross_origin_isolated = browsing_context.groupIsCrossOriginIsolated(),
        // [window_agent_microtask_queues] The window agent whose microtask
        // queue the realm uses ("obtain a similar-origin window agent"): the
        // caller's key for the document's origin - a same-site frame shares
        // its parent's, a cross-site one has its own; an opaque origin is 0,
        // the parent's (a popup's creator's) queue.
        .agent_cluster = agent_cluster,
    }) catch |err| {
        log.debug("a frame's realm was not made: {}", .{err});
        return null;
    };
    // Its loop's cross-thread inbox is the parent's too.
    realm.task_sink = parent.task_sink;
    const window_instance = frame_window.window.?;

    // The Window keeps no origin: its origin is its associated Document's
    // (Window.effectiveOrigin). The integration keeps the creation origin
    // for the realms later navigations make.
    integration.setWindowOrigin(origin) catch {};

    // Store the realm in the integration for cleanup on removal
    integration.setRealmContext(
        realm.engine_ctx,
        @ptrCast(realm),
        @ptrCast(realm),
        @ptrCast(realm),
        createDocumentForIframe,
        iframeContextCleanup,
        parseHtmlForIframe,
    );
    integration.parse_xml_callback = &parseXmlForIframe;

    integration.update_location_callback = &updateIframeLocation;
    // Navigation: this engine's "navigate", the hook that ends a navigation
    // in flight when the navigable goes, and how a retired realm ends.
    integration.navigate_callback = &navigateFromIntegration;
    integration.abandon_navigations_callback = &abandonNavigationsOf;
    integration.end_ongoing_navigation_callback = &endOngoingNavigationOf;
    integration.retired_realm_destroy = &destroyRetiredRealm;
    integration.deinit_callback = &leaveLiveNavigables;
    joinLiveNavigables(integration);

    // The Window's Location (HTML 7.2.1 - made with the Window, in its
    // realm), and its navigate callback for programmatic navigation
    // (iframe.contentWindow.location = 'url', location.assign()).
    giveLocationNavigateCallback(window_instance, integration);

    integration.realm_for_document_callback = &realmForNewDocument;
    return realm;
}

/// HTML "create a new realm", the customization for the global object: a
/// frame's Window, in its navigable's browsing context.
const FrameWindow = struct {
    browsing_context: *html_core.BrowsingContext,
    allocator: std.mem.Allocator,
    window: ?*runtime.Instance = null,

    fn create(realm: runtime.Context, global_this: runtime.JSValue, host: ?*anyopaque) ?*runtime.Instance {
        const self: *FrameWindow = @ptrCast(@alignCast(host orelse return null));
        const window = interfaces.Window.init(self.allocator, realm) catch |err| {
            log.debug("a frame's Window was not made: {}", .{err});
            return null;
        };
        // The navigable's browsing context, not the one Window.init made -
        // frames[index] and contentDocument find the Window through it -
        // and this Window its active window.
        dom_module.window_globals.adoptBrowsingContext(window, @ptrCast(self.browsing_context));
        // The global the Window is bound to, for cross-realm access: a frame's
        // Window reached from its parent is this global, not a new wrapper.
        switch (global_this) {
            .handle => |h| dom_module.window_globals.bind(window, h.ptr),
            else => {},
        }
        self.window = window;
        return window;
    }
};

/// IFrameIntegration's `realm_for_document_callback`: HTML "create and
/// initialize a Document object" steps 5-7, for a document of `new_origin`
/// about to become the navigable's active document.
///
/// Step 6: the active window is reused when the active document is the
/// initial about:blank one and "same origin-domain with navigationParams's
/// origin" - both documents then share one Window. The new document has set
/// no domain yet, so that is the same origin with no domain set on the
/// initial document: one that set document.domain is no longer same
/// origin-domain with it (HTML "same origin-domain" 2.1), as Blink's
/// ShouldReuseDOMWindow asks SecurityOrigin::CanAccess, which compares the
/// domains, and WebKit's DocumentWriter::begin canAccessAgentCluster. Step 7,
/// otherwise: a new realm, whose global object is a new Window and whose
/// global this binding is the browsing context's WindowProxy
/// (`replaceRealm`).
fn realmForNewDocument(integration: *IFrameIntegration, new_origin: html_core.Origin) bool {
    // After a browsing context group switch the browsing context is a new
    // one, whose initial about:blank document is opaque: step 6 never
    // keeps the Window.
    if (integration.next_new_window_proxy) return replaceRealm(integration, new_origin);
    if (activeDocumentOf(integration) == null) return true;
    if (keepsInitialWindow(integration, new_origin)) return true;
    return replaceRealm(integration, new_origin);
}

/// HTML "create and initialize a Document object" step 6: "If
/// browsingContext's active document's is initial about:blank is true, and
/// browsingContext's active document's origin is same origin-domain with
/// navigationParams's origin, then set window to browsingContext's active
/// window" - the one case a navigable's next document keeps its Window, as
/// Blink's DocumentLoader ShouldReuseDOMWindow (IsInitialEmptyDocument and
/// CanAccess), Gecko's nsGlobalWindowOuter::WouldReuseInnerWindow
/// (IsUncommittedInitialDocument and FastEqualsConsideringDomain) and
/// WebKit's DocumentWriter::begin (isDisplayingInitialEmptyDocument and
/// isSecureTransitionTo) decide it. An opaque origin is same origin-domain
/// with no other.
fn keepsInitialWindow(integration: *IFrameIntegration, new_origin: html_core.Origin) bool {
    const old_document = activeDocumentOf(integration) orelse return false;
    const old_origin = if (integration.window_proxy) |proxy| proxy.document_origin else html_core.Origin.createOpaque();
    return document_lifecycle.isInitialAboutBlank(old_document) and old_origin.isSameOrigin(new_origin) and
        dom_module.document_origin.domain(old_document) == null;
}

/// Give the navigable a new realm and Window, keeping its WindowProxy: the
/// old context's global proxy is detached and a new context is built around
/// it (Blink's LocalWindowProxy::CreateContext after DisposeContext with
/// kFrameWillBeReused). Every reference to the proxy - iframe.contentWindow,
/// open()'s return value, a window[name] on the parent - now reaches the new
/// Window. The replacement stays pending until the new Window has its
/// document: settleRealmReplacement then ends the old realm, or, if the
/// navigation stops first, goes back to it.
///
/// The old realm is not destroyed: its document was unloaded (runCommit) and
/// is destroyed ("destroy a document": its timers were cleared, its tasks go,
/// its child navigables are destroyed), and its Window and realm live on for
/// as long as script reaches anything of them - its document, its nodes, its
/// functions - and no longer: the engine ends the realm once the collector
/// takes it, or with its page (engine.WindowRealmEnd.global_detached).
/// Kept by the integration until the iframe went, as they once were, 200
/// navigations of one iframe kept 200 realms (crane/td-frame-navigation-
/// churn.html). Code still running in it sees a detached global (V8 gives
/// API callbacks a holder with no Window).
/// [window_agent_microtask_queues] The window agent key of a document of
/// `origin` in `browsing_context`'s group (html.agent_clusters.windowAgentKey,
/// "obtain a similar-origin window agent"), the origin serialized as HTML
/// serializes a tuple origin: 0 for an opaque one, or when there is no memory
/// to serialize it (the parent's or creator's queue).
fn windowAgentKeyOfOrigin(parent: runtime.Context, browsing_context: *html_core.BrowsingContext, origin: html_core.Origin, allocator: std.mem.Allocator) u64 {
    if (origin.is_opaque) return 0;
    const serialized = (if (origin.port) |port|
        std.fmt.allocPrint(allocator, "{s}://{s}:{d}", .{ origin.scheme, origin.host, port })
    else
        std.fmt.allocPrint(allocator, "{s}://{s}", .{ origin.scheme, origin.host })) catch return 0;
    defer allocator.free(serialized);
    return html_module.agent_clusters.windowAgentKey(allocator, parent.browser_scope, browsing_context.getTop().virtual_group_id, serialized, browsing_context.groupIsCrossOriginIsolated());
}

fn replaceRealm(integration: *IFrameIntegration, new_origin: html_core.Origin) bool {
    // A replacement still pending, if a caller did not settle it, is settled first.
    settleRealmReplacement(integration);
    const old: runtime.Context = @ptrCast(@alignCast(integration.context_cleanup_data orelse return false));
    const browsing_context = integration.browsing_context orelse return false;
    const allocator = integration.allocator;
    // The parent realm: the window of the navigable's parent - or, for a
    // popup, its creator: its own current realm, never its opener's, which
    // may be gone (a popup is no realm's child: WindowRealmOptions.parent).
    const parent: runtime.Context = blk: {
        if (browsing_context.parent) |parent_bc| {
            if (parent_bc.getActiveWindow()) |w| break :blk @as(*runtime.Instance, @ptrCast(@alignCast(w))).ctx;
            return false;
        }
        break :blk old;
    };

    // The integration's origin string outlives this call's use of it below:
    // attachRealm records it again from a copy.
    const origin_copy: ?[]u8 = if (integration.window_origin) |o| allocator.dupe(u8, o) catch return false else null;
    defer if (origin_copy) |o| allocator.free(o);

    // The old realm leaves the integration with its Window and documents;
    // the new one is built around its WindowProxy (engine: window_proxy_of
    // detaches it).
    const secure_context = newDocumentIsSecureContext(browsing_context.parent != null, parent.secure_context, new_origin, allocator);
    const old_window = windowOfRealm(old);
    // A browsing context group switch: the new document's browsing context
    // is a new one, with a WindowProxy of its own ("obtain a browsing
    // context to use for a navigation response" step 10).
    const switched = integration.next_new_window_proxy;
    const kept = integration.currentRealm();
    _ = integration.releaseCurrentRealm() orelse return false;
    // Its window agent: the new document's origin's, in its group (a switch
    // made the new group first).
    const agent_cluster = windowAgentKeyOfOrigin(parent, browsing_context, new_origin, allocator);
    if (attachRealm(integration, parent, browsing_context, origin_copy, if (switched) .new_window_proxy else .{ .window_proxy_of = old }, secure_context, agent_cluster, allocator) == null) {
        // No new realm - out of memory, which HTML does not let "create and
        // initialize a Document object" step 7 ("create a new realm") do:
        // the navigation fails before its document exists, as one whose
        // response makes no document, and the navigable keeps its active
        // document, its active window and that Window's realm, so every
        // invariant the spec states still holds. The old realm is the
        // integration's again and NOTHING ends it: a realm is never ended
        // while a browsing context answers its Window as its active window.
        // It used to be kept as retired (or, when that append ran out of
        // memory too, ended) while the browsing context still answered its
        // Window: the next navigation's abort made a DOMException in the
        // ended realm and panicked ("a platform object made in a realm no
        // Browser owns"), and the navigable, with no realm, never navigated
        // again. The new Window, when one was made before the failure, was
        // set as the browsing context's active window (FrameWindow.create):
        // the old one is active again. If the engine had already handed the
        // WindowProxy on (window_proxy_of detaches the old global first), the
        // old Window keeps its realm but the proxy no longer reaches it:
        // V8 has no way to attach a global to a context again.
        integration.restoreCurrentRealm(kept);
        if (old_window) |window| browsing_context.setActiveWindow(@ptrCast(window));
        return false;
    }
    // The old realm, its Window and the Window's popups wait until the new
    // Window has its document: settleRealmReplacement ends the old realm or
    // goes back to it.
    integration.pending_realm_replacement = .{ .kept = kept, .window = if (old_window) |w| @ptrCast(w) else null, .switched = switched };
    return true;
}

/// Commit or undo the realm replacement `replaceRealm` left pending
/// (IFrameIntegration.pending_realm_replacement), once the navigation that
/// made it has made its document, or has stopped. Every caller of
/// realmForDocument runs this before it returns.
///
/// HTML "create and initialize a Document object" does it all in one
/// algorithm that cannot fail. Step 7 creates the new realm and its Window,
/// step 9 creates the document, and step 10 sets the Window's associated
/// Document, so every Window has one. Crane makes the realm (replaceRealm,
/// through realmForDocument) before the document (commitResponse), and
/// either can run out of memory, which HTML never allows for. So the
/// replacement commits only at step 10: once the new Window has its
/// associated Document, the old realm ends and the old Window's popups move
/// to the new one. A navigation that stops before step 10 leaves the
/// navigable exactly as it was: its old realm, its old Window active, and
/// its old document. The new realm is ended. Its global is detached
/// (engine.WindowRealmEnd.global_detached on a realm whose WindowProxy was
/// not handed on).
///
/// One trace stays, and it is the engine's: when the new realm was made
/// around the navigable's WindowProxy, V8 had already detached the proxy
/// from the old global. V8 has no API to attach a global to a context again
/// (Context::ReattachGlobal was removed), so until the next navigation
/// commits, the proxy has no global. Member reads through it throw V8's
/// TypeError "no access". The old Window, its realm and its document are
/// whole, and the browsing context answers that Window as its active window.
///
/// Before this, a failure between the two steps (the new Window's Location,
/// then everything after it) left the navigable on the new Window with no
/// document. Script through the proxy got a SecurityError, because a Window
/// with no document has no origin. The old realm was already ended.
/// tests/html/iframe_policy_container_oom_test.zig hit it at failing
/// allocation 146 (chat2) and 145 (server1).
fn settleRealmReplacement(integration: *IFrameIntegration) void {
    const pending = integration.pending_realm_replacement orelse return;
    integration.pending_realm_replacement = null;
    const old: runtime.Context = @ptrCast(@alignCast(pending.kept.context_cleanup_data orelse return));
    const old_window: ?*runtime.Instance = if (pending.window) |w| @ptrCast(@alignCast(w)) else null;
    const old_end: engine.WindowRealmEnd = if (pending.switched)
        // After a browsing context group switch, the browsing context the old Window showed is
        // discarded for whoever still holds its WindowProxy, which is its opener. The proxy
        // stays attached to the old Window, which reads `closed` true and has no frames, as a
        // removed frame's does (engine.WindowRealmEnd.navigable_destroyed; Chromium's opener
        // sees a closed popup after a COOP swap).
        .navigable_destroyed
    else
        // HTML "destroy a document" for the old document: the engine keeps its realm while
        // script reaches it.
        .global_detached;
    // The navigable lost its realm while the document was being made: its
    // iframe went and its teardown ended the new realm. Nothing goes back.
    const new: runtime.Context = @ptrCast(@alignCast(integration.context_cleanup_data orelse return engine.destroyWindowRealm(old, old_end)));
    const new_window = windowOfRealm(new);
    const has_document = if (new_window) |w| if (interfaces.Window.get_document(w)) |_| true else |_| false else false;
    if (has_document) {
        // Step 10 happened: the replacement commits. The popups the old
        // Window opened are not its: their Browser keeps them, and no realm's
        // end ends one (dom.auxiliary_navigables.Popups).
        engine.destroyWindowRealm(old, old_end);
        // A popup's replaced realm - by a navigation or a group switch - is
        // detached, not ended, and, a popup's realm being no realm's child,
        // nothing would end it but the collector: the record keeps it with
        // the realms it retired, so that its own end (or its Browser's) ends
        // it if the collector has not. Out of memory, it ends now.
        if (ownedByBrowser(integration)) {
            integration.retired_realms.append(integration.allocator, .{ .data = @ptrCast(old), .destroy = destroyRetiredRealm }) catch engine.destroyWindowRealm(old, .global_detached);
        }
        return;
    }
    // The navigation stopped before step 10: back to the old realm and
    // Window. The browsing context answers the old Window as active before
    // the new realm ends, so no realm ends while it is the active window.
    integration.restoreCurrentRealm(pending.kept);
    integration.realm_replacements_abandoned +|= 1;
    if (old_window) |window| if (integration.browsing_context) |bc| bc.setActiveWindow(@ptrCast(window));
    engine.destroyWindowRealm(new, .global_detached);
}

/// HTML 8.1.3.5 for the realm of a document of `new_origin` that replaces a
/// navigable's (html.secure_context.ofDocument: its own URL potentially
/// trustworthy, and its parent's answer `upstream` when it has a parent).
/// The new document's URL is not known here, only its origin, so a tuple
/// origin is asked Secure Contexts 3.1 ("Is origin potentially
/// trustworthy?"), and an opaque one - a data: or srcdoc document, a
/// sandboxed one - takes `upstream`, the parent's (or a popup's opener's)
/// answer: a data: or about: URL is potentially trustworthy (3.2), and an
/// insecure sandboxed frame of a secure page is blocked as mixed content
/// before it commits. Out of memory answers not secure: less is exposed,
/// never more.
fn newDocumentIsSecureContext(has_parent: bool, upstream: bool, new_origin: html_core.Origin, allocator: std.mem.Allocator) bool {
    if (has_parent and !upstream) return false;
    if (new_origin.is_opaque) return upstream;
    const serialized = std.fmt.allocPrint(allocator, "{s}://{s}", .{ new_origin.scheme, new_origin.host }) catch return false;
    defer allocator.free(serialized);
    return fetch_mod.mixed_content.isOriginAuthenticated(allocator, serialized) catch false;
}

// ============================================================================
// The back/forward cache (lane bfcache-b, phase B): keeping a top-level
// traversable's page when a navigation leaves it, and showing it again when
// a traversal comes back. The cache itself is the browser layer's
// (src/browser/back_forward_cache.zig), reached through dom.bfcache.
// ============================================================================

/// A document whose unload kept it for the back/forward cache, and its
/// Window, each with its slab generation then.
const KeptDocument = struct {
    document: *runtime.Instance,
    generation: u64,
    window: *runtime.Instance,
    window_generation: u64,
    /// Its frames (bfcache phase C): every descendant navigable's document
    /// the unload kept, parents first. OWNED (the integration's allocator)
    /// until `storeKeptPage` hands it to the page's record or a destroy step
    /// frees it.
    frames: std.ArrayListUnmanaged(dom_module.bfcache.KeptFrame) = .empty,
    /// The navigables of its iframes, off its navigable's children list while
    /// the page is kept (a navigable's children are its active document's) -
    /// each still names its parent - and back on it when the page is shown
    /// again. OWNED as `frames`.
    parked: std.ArrayListUnmanaged(*html_core.BrowsingContext) = .empty,

    fn freeLists(self: *KeptDocument, allocator: std.mem.Allocator) void {
        self.frames.deinit(allocator);
        self.parked.deinit(allocator);
    }
};

/// The navigable's part of unload step 5's intendToKeepInBfcache (the rest
/// is dom.bfcache.mayKeep): Blink's eligibility for a main frame
/// (BackForwardCacheImpl::CanStoreDocument / PopulateReasonsForMainDocument),
/// within phase B's limit.
///
/// - A top-level traversable (no container): a popup, or the host's own page
///   - a tab the host made, the Browser's first page - whose realms the host
///   makes (HostRealms) and whose kept page goes to the cache the same way
///   (`keepAndReplaceHostRealm`, `restoreFromBfcache`). Phase B kept the
///   host's page out on the premise that a navigation never unloads it,
///   false since the host page has a traversable of its own (GitHub #534).
/// - Alone in its browsing context group: no opener, and no other
///   top-level browsing context in its group (Blink's browsing instance
///   swap with no "related active contents"). Nothing outside the page can
///   then hold its WindowProxy, so the new document's new one is unseen.
/// - Child navigables are no bar (bfcache phase C): each frame's document
///   must pass dom.bfcache.mayKeep too (`mayKeepTree`), and is kept with
///   the page. Chrome 157 and Safari 27.2 keep a page with a cross-origin
///   frame (pagereveal/order-in-bfcache-restore-iframe.html, wpt.fyi stable
///   at 2358bd4835).
/// - Its document came from a GET of an HTTP(S) URL, not a network error,
///   whatever its status (`keepableResponse`, recorded at its commit).
/// - Its Browser's cache keeps pages (BrowserConfig.back_forward_cache_size).
///
/// Unload listeners do not keep a page out: HTML leaves the choice to the
/// user agent, and Chrome and Safari keep such a page (back-forward-cache/
/// events.html "unload": PASS in Chrome 155 and Safari 27, PRECONDITION_FAILED
/// in Firefox 158 and Edge 155, wpt.fyi 23b0b89b1a) - its unload event never
/// fires (step 12: salvageable).
///
/// A top-level page the cache does not keep says why (HTML "make document
/// unsalvageable": its not restored reasons, which the document a traversal
/// back makes reports): "non-trivial-browsing-context-group" for an opener
/// or another top-level page in its group, "masked" for a cache turned off
/// or an internal refusal - Chrome masks kBackForwardCacheDisabled - and its
/// response's own reasons, recorded at its commit (`recordUnkeepableResponse`).
/// Every exit said nothing before ([ruling bfh1-11]).
fn mayKeepInBfcache(integration: *IFrameIntegration, document: *runtime.Instance) bool {
    if (integration.iframe_element != null) return false;
    const bc = integration.browsing_context orelse return false;
    if (bc.parent != null or bc.is_closed or bc.orphaned) return false;
    if ((bc.opener != null and !bc.disowned) or !aloneInGroup(bc)) return refuse(document, .non_trivial_browsing_context_group);
    const realm = navigableContext(integration) orelse return refuse(document, .masked);
    if (!dom_module.bfcache.cacheEnabled(realm)) return refuse(document, .masked);
    const history = bc.joint_history orelse return refuse(document, .masked);
    const state = history.documentStateOf(@ptrCast(document)) orelse return refuse(document, .masked);
    // An unload event listener does not stop the keep: "unload-listener" is
    // one of HTML's user-agent-specific blocking reasons (specs/whatwg/html.md,
    // nrr-details-reason), and [ruling bfh1-16] does not record it, as
    // Chrome 157 and Safari 27.3 keep such a page while Firefox 162 does not -
    // and Chrome never runs an unload listener on desktop at all (lane bfh1's
    // probes, wpt-results/lanes/bfh1/evidence/cdp-restore-probe/
    // result-unload-1.txt, result-unload-runs-chrome-1.txt,
    // result-unload-webdriver-2.txt). A kept page hears pagehide (persisted),
    // never unload.
    if (history.keepableResponse(state)) return true;
    // Its response's reason was recorded at its commit; a document no
    // commit recorded one for (the embedder's own) says "masked".
    if (dom_module.bfcache.blockingDetails(document).len == 0) dom_module.bfcache.makeUnsalvageable(document, .masked);
    return false;
}

/// `document` is not kept, for `reason` (HTML "make document unsalvageable"):
/// false.
fn refuse(document: *runtime.Instance, reason: dom_module.bfcache.Reason) bool {
    dom_module.bfcache.makeUnsalvageable(document, reason);
    return false;
}

/// The reason the back/forward cache can never keep the top-level document
/// `response` made for `record` - HTML's reasons for a response
/// (specs/whatwg/html.md, "nrr-details-reason"): a network error's error
/// page ("navigation-failure"), a request that was not a GET
/// ("request-method-not-get"), a response whose URL is not HTTP(S)
/// ("response-scheme-not-http-or-https"); a srcdoc or javascript: URL
/// document "masked". Null: keepable (`keepableResponse`). A non-OK status
/// is no reason: such a page is kept (the integrator's ruling of
/// 2026-11-18), so "response-status-not-ok" is never reported.
fn unkeepableResponseReason(record: *const Navigation, response: *const navigation_fetch.NavigationFetchResult, final_url: []const u8) ?dom_module.bfcache.Reason {
    if (response.is_network_error) return .navigation_failure;
    if (record.post_body != null) return .request_method_not_get;
    if (record.srcdoc != null or record.javascript_url != null) return .masked;
    const scheme = navigate_steps.schemeOf(final_url);
    if (!std.mem.eql(u8, scheme, "http") and !std.mem.eql(u8, scheme, "https")) return .response_scheme_not_http_or_https;
    return null;
}

/// The committed top-level document's reason never to be kept, recorded now
/// that it exists (its not restored reasons), when its response gives one.
fn recordUnkeepableResponse(integration: *IFrameIntegration, record: *const Navigation, response: *const navigation_fetch.NavigationFetchResult, final_url: []const u8) void {
    if (integration.iframe_element != null) return;
    const bc = integration.browsing_context orelse return;
    if (bc.parent != null) return;
    const reason = unkeepableResponseReason(record, response, final_url) orelse return;
    const document: *runtime.Instance = @ptrCast(@alignCast(bc.getActiveDocument() orelse return));
    dom_module.bfcache.makeUnsalvageable(document, reason);
}

/// Whether `bc`, a top-level browsing context, is the only top-level one
/// of its browsing context group in its Browser.
fn aloneInGroup(bc: *html_core.BrowsingContext) bool {
    const navigables = bc.navigables orelse return false;
    for (navigables.contexts()) |other| {
        if (other == bc or other.orphaned or other.is_closed) continue;
        if (other.parent != null) continue;
        if (other.virtual_group_id == bc.virtual_group_id) return false;
    }
    return true;
}

/// Whether the document `response` makes for `record` may be kept: a GET -
/// no POST resource - of an HTTP(S) URL, not a network error, whatever its
/// status. Golden rule 2: HTML has no status rule for the back/forward cache,
/// and the browsers split - Firefox 160 and Safari 27.2 keep a page served
/// 404, Chrome 157 does not (its "response-status-not-ok" reason):
/// performance-timeline/not-restored-reasons/navigation-failure.window.js,
/// "document unexpectedly BFCached" in Firefox (wpt.fyi run
/// 4814170760151040) and Safari (5260861921558528). The majority's. (Crane
/// kept only 200 responses before, Blink's rule, chosen by an earlier lane;
/// the integrator's ruling of 2026-11-18.)
fn keepableResponse(record: *const Navigation, response: *const navigation_fetch.NavigationFetchResult, final_url: []const u8) bool {
    if (record.post_body != null) return false;
    if (record.srcdoc != null or record.javascript_url != null) return false;
    if (response.is_network_error) return false;
    const scheme = navigate_steps.schemeOf(final_url);
    return std.mem.eql(u8, scheme, "http") or std.mem.eql(u8, scheme, "https");
}

/// What a kept page needs back on its navigable when it is restored - the
/// integration's record of its realm - and to evict it. OWNED by the cache's
/// entry (dom.bfcache.KeptPage.data).
const KeptRecord = struct {
    allocator: std.mem.Allocator,
    integration: *IFrameIntegration,
    /// The integration's Window origin for its realms (`window_origin`).
    window_origin: ?[]u8 = null,
    /// The WindowProxy record's document origin, its host owned here.
    document_origin: Origin = Origin.createOpaque(),
    document_origin_host: ?[]u8 = null,
    /// The last commit's URL and content type.
    loaded_url: ?[]u8 = null,
    loaded_content_type: ?[]u8 = null,
    /// The page's frames and its parked iframe navigables (KeptDocument's),
    /// handed over by `storeKeptPage`: KeptPage.frames borrows `frames`.
    frames: std.ArrayListUnmanaged(dom_module.bfcache.KeptFrame) = .empty,
    parked: std.ArrayListUnmanaged(*html_core.BrowsingContext) = .empty,
    /// The page's latest entry (HTML "latest entry"): the session history
    /// entry it was left from - its navigable's entry at the current step as
    /// it is kept (`storeKeptPage`), or the entry a traversal away from it left
    /// (`restoreFromBfcache`). 0 when not known. Shown again at another entry
    /// of its document state, it takes that entry's URL and state.
    latest_entry_id: u64 = 0,

    /// The integration's record as it is now, copied; null out of memory.
    fn capture(integration: *IFrameIntegration) ?*KeptRecord {
        return captureOrFail(integration) catch null;
    }

    fn captureOrFail(integration: *IFrameIntegration) error{OutOfMemory}!*KeptRecord {
        const allocator = integration.allocator;
        const self = try allocator.create(KeptRecord);
        self.* = .{ .allocator = allocator, .integration = integration };
        errdefer self.destroy();
        self.window_origin = if (integration.window_origin) |o| try allocator.dupe(u8, o) else null;
        if (integration.window_proxy) |proxy| self.document_origin = proxy.document_origin;
        if (!self.document_origin.is_opaque and self.document_origin.host.len > 0) {
            const host = try allocator.dupe(u8, self.document_origin.host);
            self.document_origin_host = host;
            self.document_origin.host = host;
        }
        self.loaded_url = if (integration.loaded_url) |u| try allocator.dupe(u8, u) else null;
        self.loaded_content_type = if (integration.loaded_content_type) |t| try allocator.dupe(u8, t) else null;
        return self;
    }

    /// Put the record back on its integration, which takes what it owns.
    fn apply(self: *KeptRecord) void {
        const integration = self.integration;
        integration.setWindowOrigin(self.window_origin) catch {};
        if (integration.document_origin_host) |old| integration.allocator.free(old);
        integration.document_origin_host = self.document_origin_host;
        self.document_origin_host = null;
        if (integration.window_proxy) |*proxy| proxy.setDocumentOrigin(self.document_origin);
        if (integration.loaded_url) |old| integration.allocator.free(old);
        integration.loaded_url = self.loaded_url;
        self.loaded_url = null;
        if (integration.loaded_content_type) |old| integration.allocator.free(old);
        integration.loaded_content_type = self.loaded_content_type;
        self.loaded_content_type = null;
    }

    fn destroy(self: *KeptRecord) void {
        self.frames.deinit(self.allocator);
        self.parked.deinit(self.allocator);
        if (self.window_origin) |o| self.allocator.free(o);
        if (self.document_origin_host) |h| self.allocator.free(h);
        if (self.loaded_url) |u| self.allocator.free(u);
        if (self.loaded_content_type) |t| self.allocator.free(t);
        self.allocator.destroy(self);
    }
};

const kept_page_steps: dom_module.bfcache.PageSteps = .{ .evict = &evictKeptPage, .record_reason = &recordKeptPageReason };

/// The page `kept` - the navigable's active document a navigation's unload
/// kept, its Window and its realm, `realm` - goes to the back/forward cache,
/// with the integration's record of it. The realm is never detached: its
/// global stays attached to its own WindowProxy. Not stored (the cache is
/// full of pages being evicted, out of memory): evicted at once.
///
/// The realm is no realm's child - a popup's is auxiliary, and a host page's
/// successor has a WindowProxy of its own - so nothing's end ends it but its
/// eviction: its traversable's end evicts its pages first (the popup's
/// record; Context.deinit for a host page's), and Browser.deinit every one.
fn storeKeptPage(integration: *IFrameIntegration, kept_in: KeptDocument, realm: runtime.Context, record: *KeptRecord) void {
    var kept = kept_in;
    const bc = integration.browsing_context orelse {
        record.destroy();
        return destroyKeptDocumentAndRealm(integration, kept, realm);
    };
    // The record owns the frames and the parked navigables from here.
    record.frames = kept.frames;
    record.parked = kept.parked;
    kept.frames = .empty;
    kept.parked = .empty;
    const history = bc.joint_history;
    const state = if (history) |h| h.documentStateOf(@ptrCast(kept.document)) else null;
    // Left by a navigation, the page's latest entry is its navigable's entry
    // at the current step still: the navigation's own step is being applied
    // ("apply the push/replace history step" runs as the new document
    // commits), so its new entry is already listed, and the active and
    // listed current entries are that one (JointHistory.activeEntry,
    // listedCurrentEntry); the current step moves only once it is applied.
    if (record.latest_entry_id == 0) {
        if (history) |h| if (h.entryAt(bc.id, h.current_step)) |left| {
            record.latest_entry_id = left.id;
        };
    }
    const page: dom_module.bfcache.KeptPage = .{
        .traversable = @ptrCast(bc),
        .document_state = state orelse 0,
        .document = kept.document,
        .document_generation = kept.generation,
        .window = kept.window,
        .window_generation = kept.window_generation,
        .realm = realm,
        .data = record,
        .steps = &kept_page_steps,
        .frames = record.frames.items,
    };
    if (state == null) return evictKeptPage(&page);
    if (!dom_module.bfcache.store(page)) {
        // Kept by its unload, then not cached after all (out of memory): it
        // is destroyed as an evicted page is, and says so the same way -
        // HTML "destroy a document and its descendants" step 1, "masked"
        // (GitHub #592).
        dom_module.bfcache.makeUnsalvageable(page.document, .masked);
        recordKeptPageReason(&page, 0, .masked);
        evictKeptPage(&page);
    }
}

/// HTML "create and initialize a Document object" steps 5-7 when the
/// navigable's active document was kept: a new realm, whose global object is
/// a new Window and whose global this binding is a NEW WindowProxy
/// (engine.GlobalThis.new_window_proxy) - the kept realm keeps its own, its
/// global attached, so its script (`window`, `self`, closures over the
/// global) still reaches its own Window when it is restored. HTML's browsing
/// context group switch gives a navigation a new top-level browsing context
/// and WindowProxy the same way, and Blink's back/forward cache swaps the
/// browsing instance - a new RenderFrameHost with a WindowProxyManager of its
/// own - for exactly this. Nothing else holds the old WindowProxy: the page
/// is alone in its browsing context group (`mayKeepInBfcache`).
fn keepAndReplaceRealm(integration: *IFrameIntegration, kept: KeptDocument, new_origin: html_core.Origin) bool {
    const old: runtime.Context = @ptrCast(@alignCast(integration.context_cleanup_data orelse return false));
    const browsing_context = integration.browsing_context orelse return false;
    const allocator = integration.allocator;
    // The new realm's creator: the popup's kept realm itself (a popup is no
    // realm's child: WindowRealmOptions.parent). Only a popup's page is kept:
    // a frame has a parent, and the host's page makes its own realms.
    if (browsing_context.parent != null) {
        destroyKeptDocument(integration, kept);
        return replaceRealm(integration, new_origin);
    }
    // The host's page: the host makes its realms (HostRealms).
    if (integration.host_realms != null) return keepAndReplaceHostRealm(integration, kept, old, new_origin);
    const parent = old;
    const record = KeptRecord.capture(integration) orelse {
        destroyKeptDocument(integration, kept);
        return replaceRealm(integration, new_origin);
    };
    const origin_copy: ?[]u8 = if (integration.window_origin) |o| allocator.dupe(u8, o) catch {
        record.destroy();
        destroyKeptDocument(integration, kept);
        return replaceRealm(integration, new_origin);
    } else null;
    defer if (origin_copy) |o| allocator.free(o);
    const secure_context = newDocumentIsSecureContext(false, parent.secure_context, new_origin, allocator);
    _ = integration.releaseCurrentRealm() orelse {
        record.destroy();
        return false;
    };
    const agent_cluster = windowAgentKeyOfOrigin(parent, browsing_context, new_origin, allocator);
    if (attachRealm(integration, parent, browsing_context, origin_copy, .new_window_proxy, secure_context, agent_cluster, allocator) == null) {
        // No new realm: the kept page goes, as an unkept one would have.
        record.destroy();
        destroyKeptDocumentAndRealm(integration, kept, old);
        return false;
    }
    storeKeptPage(integration, kept, old, record);
    return true;
}

/// `keepAndReplaceRealm` for the host's page (a tab the host made, the
/// Browser's first page): the host makes the new document's realm around a
/// NEW WindowProxy and leaves the kept one to this record
/// (dom.top_level_traversables.Host.create_window_realm, `kept`), which
/// stores it - the same keep a popup's page gets, with the host's realm
/// maker in attachRealm's place (lane bfh1, GitHub #534).
fn keepAndReplaceHostRealm(integration: *IFrameIntegration, kept: KeptDocument, old: runtime.Context, new_origin: html_core.Origin) bool {
    const host = integration.host_realms.?;
    // No host realms: the active window is kept, as for every new document.
    const create_window_realm = host.create_window_realm orelse {
        destroyKeptDocument(integration, kept);
        return true;
    };
    const record = KeptRecord.capture(integration) orelse {
        destroyKeptDocument(integration, kept);
        return create_window_realm(host.context, new_origin, integration.next_document_url orelse "about:blank", false);
    };
    // The kept realm leaves the record: the host's next one is attached in
    // its place (attachHostRealm).
    _ = integration.releaseCurrentRealm() orelse {
        record.destroy();
        destroyKeptDocument(integration, kept);
        return false;
    };
    if (!create_window_realm(host.context, new_origin, integration.next_document_url orelse "about:blank", true)) {
        // No new realm: the kept page goes, as an unkept one would have.
        record.destroy();
        destroyKeptDocumentAndRealm(integration, kept, old);
        return false;
    }
    storeKeptPage(integration, kept, old, record);
    return true;
}

/// A kept document that will not be cached after all: destroyed now (HTML
/// "destroy" - unload step 20, which its unload skipped), its history entry
/// let go of it, and its window's cleanup steps run. Its realm is still the
/// integration's: a later replacement ends it as usual.
fn destroyKeptDocument(integration: *IFrameIntegration, kept_in: KeptDocument) void {
    var kept = kept_in;
    defer kept.freeLists(integration.allocator);
    const history: ?*html_core.navigation.joint_history.JointHistory = if (integration.browsing_context) |bc| bc.getTop().joint_history else null;
    destroyKeptFrames(kept.frames.items, kept.parked.items, history);
    if (runtime.SlabAllocator.generationOf(kept.document) != kept.generation) return;
    if (history) |h| h.forgetDocument(@ptrCast(kept.document));
    // "Destroy a document" step 2, "abort a document", as for its frames
    // (refcount step 7b: nothing else would let a fetch's hold go).
    dom_module.document_fetches.abortAll(kept.document.ctx);
    document_lifecycle.destroy(kept.document);
    dom_module.window_documents.destroyed(kept.document.ctx);
}

/// A kept document whose realm left the integration and will not be
/// cached: destroyed, and its realm ended (`evictKeptPage` without a page).
fn destroyKeptDocumentAndRealm(integration: *IFrameIntegration, kept_in: KeptDocument, realm: runtime.Context) void {
    var kept = kept_in;
    defer kept.freeLists(kept.document.ctx.allocator);
    if (!realm.hasEngine()) return destroyParkedNavigables(kept.parked.items);
    destroyKeptFrames(kept.frames.items, kept.parked.items, null);
    if (runtime.SlabAllocator.generationOf(kept.document) == kept.generation) {
        // "Destroy a document" step 2, "abort a document", as for its frames.
        dom_module.document_fetches.abortAll(kept.document.ctx);
        document_lifecycle.destroy(kept.document);
    }
    endLeftRealm(integration, realm);
}

/// The frames of a kept page that will not be shown again (bfcache phase C),
/// before the page's own document: each frame's document is destroyed -
/// deepest first, as HTML destroys a document's descendants before it - its
/// history entry lets go of it, and its window's unloading document cleanup
/// steps run (its unload ran only the store steps); then the navigables of
/// the page's iframes are destroyed, as `destroyChildNavigables` destroys an
/// unkept page's when it goes. Their realms end with the page's realm, whose
/// children they are.
fn destroyKeptFrames(frames: []const dom_module.bfcache.KeptFrame, parked: []const *html_core.BrowsingContext, history: ?*html_core.navigation.joint_history.JointHistory) void {
    var i = frames.len;
    while (i > 0) {
        i -= 1;
        const frame = frames[i];
        if (runtime.SlabAllocator.generationOf(frame.document) != frame.document_generation) continue;
        if (history) |h| h.forgetDocument(@ptrCast(frame.document));
        if (!frame.realm.hasEngine()) continue;
        dom_module.document_fetches.abortAll(frame.realm);
        document_lifecycle.destroy(frame.document);
        dom_module.window_documents.destroyed(frame.realm);
    }
    destroyParkedNavigables(parked);
}

/// The navigables of a kept page's iframes (parked off their navigable's
/// children list) are destroyed: "destroy a child navigable", each through
/// the integration that owns it.
fn destroyParkedNavigables(parked: []const *html_core.BrowsingContext) void {
    for (parked) |child| {
        if (integrationOfBrowsingContext(child)) |owner| {
            owner.onRemovedFromDocument();
        } else child.removeFromParent();
    }
}

/// A page the unload did not keep after all (one of its documents was made
/// unsalvageable by a store step, or it has no Window to keep it with): the
/// documents its unload did keep are destroyed as unkept ones would have
/// been - their history entries let go of them and their windows' cleanup
/// steps run.
fn destroyKeptTree(integration: *IFrameIntegration, documents: []const dom_module.navigables.DocumentEntry) void {
    const history: ?*html_core.navigation.joint_history.JointHistory = if (integration.browsing_context) |bc| bc.getTop().joint_history else null;
    var i = documents.len;
    while (i > 0) {
        i -= 1;
        const entry = documents[i];
        if (runtime.SlabAllocator.generationOf(entry.document) != entry.generation) continue;
        if (!dom_module.bfcache.isKept(entry.document)) continue;
        if (history) |h| h.forgetDocument(@ptrCast(entry.document));
        // "Destroy a document" step 2, "abort a document", which its unload
        // skipped for a kept document (dom.navigables.destroyWindowDocuments
        // runs only the store steps for one), as destroyKeptDocument does
        // ([ruling icon2-10]).
        if (entry.document.ctx.hasEngine()) dom_module.document_fetches.abortAll(entry.document.ctx);
        document_lifecycle.destroy(entry.document);
        dom_module.window_documents.destroyed(entry.document.ctx);
    }
}

/// The kept page `documents` - `integration`'s active document's tree, every
/// document of it kept - as the navigation code holds it until the cache
/// does: the page's document and Window, each frame's document, Window and
/// realm in tree order, and the navigables of its iframes taken off the
/// navigable's children list (parked: a navigable's children are its active
/// document's, and the next document has none of these). Fails with no
/// Window to keep the page with, or out of memory: nothing is parked then.
fn keptPageOf(integration: *IFrameIntegration, documents: []const dom_module.navigables.DocumentEntry, reasons: *const NotRestoredReasonsStep) error{ NoWindow, OutOfMemory }!KeptDocument {
    const allocator = integration.allocator;
    const bc = integration.browsing_context orelse return error.NoWindow;
    const window: *runtime.Instance = @ptrCast(@alignCast(bc.getActiveWindow() orelse return error.NoWindow));
    const root = documents[0];
    var page: KeptDocument = .{
        .document = root.document,
        .generation = root.generation,
        .window = window,
        .window_generation = runtime.SlabAllocator.generationOf(window),
    };
    errdefer page.freeLists(allocator);
    const order = try preorder(documents, allocator);
    defer allocator.free(order);
    for (order) |i| {
        if (i == 0) continue;
        const entry = documents[i];
        const frame_bc = entry.browsing_context orelse continue;
        const frame_window: *runtime.Instance = @ptrCast(@alignCast(frame_bc.getActiveWindow() orelse continue));
        try page.frames.append(allocator, .{
            .document = entry.document,
            .document_generation = entry.generation,
            .window = frame_window,
            .window_generation = runtime.SlabAllocator.generationOf(frame_window),
            .realm = frame_window.ctx,
            // Its node in the not restored reasons the unload just built, for
            // a reason the cache records about it later (GitHub #592).
            .reasons_node = reasons.nodeOf(entry.document),
        });
    }
    try page.parked.appendSlice(allocator, bc.children.items);
    // Parked: off the list, each still naming `bc` as its parent, so that
    // it reads as a frame (never as another top-level browsing context of
    // the group) and comes back where it was.
    bc.children.clearRetainingCapacity();
    return page;
}

/// The parked navigables of a page shown again go back on its navigable's
/// children list, in their order. One that left meanwhile (its own end
/// unlinked it) stays off.
fn unparkNavigables(bc: *html_core.BrowsingContext, parked: []const *html_core.BrowsingContext) void {
    for (parked) |child| {
        if (child.parent != bc) continue;
        if (std.mem.indexOfScalar(*html_core.BrowsingContext, bc.children.items, child) != null) continue;
        bc.children.append(bc.allocator, child) catch {};
    }
}

/// dom.bfcache.PageSteps.evict: a cached page leaves the back/forward cache
/// for good, from a task (the cache dropped its tasks already). HTML
/// "destroy a document": the document is destroyed and its history entry
/// lets go of it (a traversal to it fetches it again); then its realm ends
/// (engine.destroyWindowRealm .global_detached): its WindowProxy was never
/// handed on and nothing outside the page holds it, so the adapter ends it
/// at once rather than detaching it for the collector - which runs every
/// unloading document cleanup step for it (its Window's end), the ones its
/// store skipped. A realm its opener's end already ended leaves only the
/// record.
fn evictKeptPage(page: *const dom_module.bfcache.KeptPage) void {
    const record: *KeptRecord = @ptrCast(@alignCast(page.data));
    const integration = record.integration;
    defer record.destroy();
    // The traversable is still this integration's (its close evicts its
    // pages before it goes): its history lets go of the documents.
    const history: ?*html_core.navigation.joint_history.JointHistory = if (integration.browsing_context) |bc|
        (if (@as(*anyopaque, @ptrCast(bc)) == page.traversable) bc.joint_history else null)
    else
        null;
    if (!page.realm.hasEngine()) return destroyParkedNavigables(record.parked.items);
    destroyKeptFrames(page.frames, record.parked.items, history);
    if (runtime.SlabAllocator.generationOf(page.document) == page.document_generation) {
        if (history) |h| h.forgetDocument(@ptrCast(page.document));
        // "Destroy a document" step 2, "abort a document": the fetches in
        // the document's context are canceled, firing nothing, before it is
        // destroyed and its realm ends - as destroyKeptFrames does for the
        // page's frames and destroyKeptDocumentAndRealm for a page that was
        // not cached after all. A page that a traversal left was never
        // aborted (HTML "apply the history step" has no "abort a document"),
        // so a fetch owner's record of it - html.icon_loading's default
        // /favicon.ico waiting for its idle point - was still in the realm,
        // and stayed in its list past the realm's end ([ruling icon2-10];
        // tests/html/icon1_icon_fetch_test.zig).
        dom_module.document_fetches.abortAll(page.realm);
        document_lifecycle.destroy(page.document);
    }
    endLeftRealm(integration, page.realm);
}

/// dom.bfcache.PageSteps.record_reason: the cache decided `page` will not be
/// restored, for `reason` (GitHub #592, [ruling nrr1-1]). The reason joins
/// the not restored reasons of the page's own session history entry's
/// document state - on the node `node` names, or "masked" on the root for
/// null (JointHistory.addNotRestoredReason, whose comment states the
/// deviation from HTML "destroy a document and its descendants" step 1.3) -
/// so the document a traversal loads for that entry reports it. A page
/// whose traversable is no longer this integration's (it is closing) has no
/// entry to come back to.
fn recordKeptPageReason(page: *const dom_module.bfcache.KeptPage, node: ?u32, reason: dom_module.bfcache.Reason) void {
    const record: *KeptRecord = @ptrCast(@alignCast(page.data));
    const bc = record.integration.browsing_context orelse return;
    if (@as(*anyopaque, @ptrCast(bc)) != page.traversable) return;
    const history = bc.joint_history orelse return;
    history.addNotRestoredReason(page.document_state, node, reason);
}

/// The end of `realm`, a top-level realm the record no longer shows - a page
/// the back/forward cache evicts, or the page a traversal left that the
/// cache did not keep. A host's page's window gives up its timers, its
/// animation frames and its unloading cleanup first (dom.window_documents
/// .destroyed, the browser layer's clearWindowState): the engine does that
/// for a frame's and a popup's realm as it ends them (their window
/// operations' windowDestroyed), never for a parentless one, whose host
/// ends its window state itself - Context.deinit for its current realm,
/// here for one it left (lane bfh1, GitHub #534).
fn endLeftRealm(integration: *IFrameIntegration, realm: runtime.Context) void {
    if (integration.host_realms != null) dom_module.window_documents.destroyed(realm);
    engine.destroyWindowRealm(realm, .global_detached);
}

/// Every page `integration`'s traversable keeps in the cache goes now.
fn evictCachedPagesOf(integration: *IFrameIntegration) void {
    if (integration.iframe_element != null) return;
    const bc = integration.browsing_context orelse return;
    const realm = navigableContext(integration) orelse return;
    dom_module.bfcache.evictTraversable(realm, @ptrCast(bc));
}

/// After a push cleared the forward history of `top`: the pages kept for
/// entries that are gone go.
fn pruneCachedPages(integration: *IFrameIntegration, top: *html_core.BrowsingContext) void {
    const history = top.joint_history orelse return;
    const realm = navigableContext(integration) orelse return;
    dom_module.bfcache.prune(realm, @ptrCast(top), @ptrCast(history), &historyHasState);
}

fn historyHasState(context: *anyopaque, document_state: u64) bool {
    const history: *html_core.navigation.joint_history.JointHistory = @ptrCast(@alignCast(context));
    return history.hasDocumentState(document_state);
}

/// HTML "apply the history step" for a traversal whose target entry's
/// document the back/forward cache keeps (step 12: its document is not null,
/// so nothing is fetched): the displayed document is unloaded - kept in its
/// turn when it may be, or destroyed - the cached one becomes the active
/// document again with its own Window and realm ("make active"), and it is
/// reactivated ("update document for history step application" step 9):
/// its timers and tasks resume, and pageshow fires, persisted. False when
/// the cache does not hold the entry's document: the caller fetches it.
///
/// The navigation API's part of the reactivation (its activation, its
/// entries, dispose) is its Navigation object's (dom.navigation_api.reactivate).
/// Since bfcache phase C the page's frames come back with it: their navigables
/// are its navigable's children again, and each frame document is reactivated
/// after the page's (dom.bfcache.reactivate: pageshow persisted, pagereveal).
fn restoreFromBfcache(integration: *IFrameIntegration, bc: *html_core.BrowsingContext, entry_id: u64, from_entry_id: u64) bool {
    if (integration.iframe_element != null) return false;
    const history = bc.joint_history orelse return false;
    const entry = history.entryById(entry_id) orelse return false;
    const target_document = entry.document orelse return false;
    if (target_document == bc.getActiveDocument()) return false;
    // The kept document is shown again at ANY entry of its document state:
    // the entry it was left from, or another its pushState, its fragment
    // navigations or a later replace left it (HTML "apply the history step":
    // the target entry's document is not null, so nothing is fetched and the
    // document is reactivated; "update document for history step
    // application" gives it the entry's URL and state). [ruling bfh1-14],
    // with Firefox 162, which restores it in both cases below. Chrome 157 and
    // Safari 27.3 restore a kept page only at the entry it was left from and
    // load a new document at the others - Chrome's limit is its
    // BrowsingInstance architecture: F1, history.go(-2) to another entry of
    // the kept document ("ConflictingBrowsingInstance"); F3, back after a
    // location.replace replaced the entry it was left from
    // ("BrowsingInstanceNotSwapped"). A restore saves the load and keeps a
    // pushState-routed page's live state, which then hears popstate. Lane
    // bfh1's probes: wpt-results/lanes/bfh1/evidence/cdp-restore-probe/
    // (probe-entries.mjs, result-entries-chrome-1.txt; probe-entries-
    // webdriver.sh, result-entries-webdriver-3.txt).
    const page = dom_module.bfcache.take(@ptrCast(bc), target_document) orelse return false;
    const record: *KeptRecord = @ptrCast(@alignCast(page.data));
    const latest_entry_id = record.latest_entry_id;

    // Script runs below (pageswap, pagehide): the integration stays.
    integration.busy += 1;
    defer finishBusy(integration);
    // The traversal replaces any navigation in flight: superseded.
    endAllNavigationsOf(integration, .superseded);
    integration.ongoing_navigation = .none;

    // "Deactivate a document for a cross-document navigation": pageswap,
    // then "unload a document and its descendants" - the displayed page
    // may be kept in its turn (navigate-history-back-bfcache.html needs B
    // kept as well as A).
    var swap = pageSwapOfTraversal(integration, entry_id);
    defer if (swap) |*step| step.deinit();
    var kept: ?KeptDocument = null;
    const unloaded = unloadActiveDocument(integration, if (swap) |*step| step else null, &kept, .discarded, null);
    if (!unloaded or integration.state == .discarded or integration.browsing_context == null) {
        if (kept) |leaving| destroyKeptDocument(integration, leaving);
        // The page cannot be shown here any more: it goes.
        dom_module.bfcache.evictTaken(&page);
        return true;
    }
    // The leaving page's realm leaves the integration: cached, or ended.
    const leaving_record: ?*KeptRecord = if (kept != null) KeptRecord.capture(integration) else null;
    const leaving_realm: ?runtime.Context = if (integration.releaseCurrentRealm()) |data| @as(runtime.Context, @ptrCast(@alignCast(data))) else null;

    // "Make active": the cached document, its Window and its realm are the
    // navigable's again - its own WindowProxy, never detached.
    // The host's page's realms stay the host's to end (hostRealmCleanup).
    integration.setRealmContext(
        page.realm.engine_ctx,
        @ptrCast(page.realm),
        @ptrCast(page.realm),
        @ptrCast(page.realm),
        createDocumentForIframe,
        if (integration.host_realms != null) hostRealmCleanup else iframeContextCleanup,
        parseHtmlForIframe,
    );
    record.apply();
    bc.setActiveDocument(@ptrCast(page.document), @ptrCast(page.window));
    // The host's names for its page's realm, Window and document follow
    // the restore (dom.top_level_traversables.Host.realm_shown; GitHub #534).
    if (integration.host_realms) |host| if (host.realm_shown) |shown| shown(host.context, @ptrCast(page.realm), @ptrCast(page.document));
    // Its frames' navigables are its navigable's children again (bfcache
    // phase C): a navigable's children are its active document's.
    unparkNavigables(bc, record.parked.items);
    // Its view of the history is the traversable's again, before pageshow
    // (JointHistory.holdView).
    if (bc.getTop().joint_history) |joint| joint.releaseView(bc.id);
    // The navigation observer: the kept document is the navigable's active
    // one again (CDP frameNavigated, type BackForwardCacheRestore), before
    // its pageshow.
    reportRestored(bc, page.document);

    if (leaving_realm) |realm| {
        if (kept) |leaving| {
            // The traversal left it from the entry it showed.
            if (leaving_record) |kept_record| kept_record.latest_entry_id = from_entry_id;
            if (leaving_record) |kept_record| storeKeptPage(integration, leaving, realm, kept_record) else destroyKeptDocumentAndRealm(integration, leaving, realm);
        } else {
            // Not kept: its document was destroyed by its unload. Its
            // WindowProxy is its own, handed on to nobody, so the realm ends
            // at once - as Blink destroys the RenderFrameHost of a page that
            // cannot enter the cache when the traversal commits. Stated: an
            // openee the leaving page made since holds a WindowProxy that
            // reaches nothing from here on.
            endLeftRealm(integration, realm);
        }
    }

    // "Update document for history step application" step 7: shown again at
    // an entry that is not its latest one - another entry of its document
    // state ([ruling bfh1-14]) - the document's latest entry becomes the
    // target: its URL and history state are the entry's, the navigation API
    // moves, popstate fires, and hashchange when the fragment changed
    // (dom.history_traversal.updateSameDocument, History's same-document
    // traversal) - before the reactivation, step 10. Its location and URL
    // read the target entry's ([ruling bfh1-15]; Firefox 162 keeps the URL
    // it was left at).
    if (latest_entry_id != 0 and latest_entry_id != entry_id) {
        if (history.entryById(entry_id)) |target| {
            if (interfaces.Document.get_URL(page.document)) |old_url| {
                defer page.document.ctx.allocator.free(old_url);
                dom_module.history_traversal.updateSameDocument(bc, old_url, target);
            } else |_| {}
        }
    }
    // "Update document for history step application" step 7: the navigation
    // API's activation, a traverse from the entry the traversal left.
    const previous = if (history.entryById(from_entry_id)) |from| history.snapshot(from) catch null else null;
    history.recordActivation(entry_id, .traverse, previous) catch {};
    // Step 7 on the document's existing activation, and "reactivate" step 3
    // ("update the navigation API entries for reactivation": its dispose
    // events queued, to fire after pageshow) - the navigation API's part,
    // which its Navigation object does (dom.navigation_api.reactivate).
    dom_module.navigation_api.reactivate(page.window);
    // And each of its frames' documents, reactivated with it (bfcache phase
    // C): each frame's navigation API takes its entry list from the history
    // as it is now - a push of the top-level page while it was cached pruned
    // the frame's forward entries, which the cached frame did not hear of
    // (Navigation's entriesRemovedHook skips a kept page) - and the entries
    // that went fire dispose after its pageshow. Chrome 157 and Safari 27.2
    // (and Firefox nightly) dispose them then: navigation-api/
    // navigation-history-entry/entries-after-bfcache-in-iframe.html.
    for (page.frames) |frame| {
        if (runtime.SlabAllocator.generationOf(frame.window) != frame.window_generation) continue;
        dom_module.navigation_api.reactivate(frame.window);
    }

    // Step 9: "reactivate" - its tasks and timers resume, then pageshow.
    dom_module.bfcache.reactivate(&page);
    record.destroy();
    // The navigable is done loading - the restored document's load ran when
    // it first loaded - unless a navigation its pageshow listeners started
    // is under way: the navigation observer's stopped_loading (CDP
    // frameStoppedLoading, the C API's STOPPED_LOADING), as a document's
    // load end reports it (Document "completely finish loading"). A restore
    // reported none: a host waiting for its tab to stop loading after a
    // traversal back waited for ever once host pages were restored too
    // (tests/c_abi tabs_traverse_history; lane bfh1).
    if (integration.state != .discarded and integration.ongoing_navigation == .none) {
        if (bc.navigables) |list| observer.notify(list, .{ .navigable_id = bc.id, .event = .stopped_loading });
    }
    return true;
}

/// "Fire the pageswap event" for a traversal to the entry `entry_id`: its
/// navigation type "traverse"; the activation when the target's origin is
/// the displayed document's.
fn pageSwapOfTraversal(integration: *IFrameIntegration, entry_id: u64) ?PageSwapStep {
    const bc = integration.browsing_context orelse return null;
    const history = bc.joint_history orelse return null;
    const entry = history.entryById(entry_id) orelse return null;
    const target = history.snapshot(entry) catch return null;
    const displayed_window: ?*runtime.Instance = if (bc.getActiveWindow()) |w| @ptrCast(@alignCast(w)) else null;
    const displayed_origin = originOfWindow(displayed_window, integration.allocator) catch null;
    defer if (displayed_origin) |o| integration.allocator.free(o);
    const same_origin = if (displayed_origin) |o| !std.mem.eql(u8, o, "null") and std.mem.eql(u8, o, entry.origin) else false;
    return .{
        .allocator = history.allocator,
        .target = target,
        .navigation_type = .traverse,
        .has_activation = same_origin,
    };
}

/// dom.auxiliary_navigables: HTML "definitely close" the top-level
/// traversable whose active window is `window` - prompting to unload or not
/// (`prompt`) - and what it came to (.not_top_level when `window` is not a
/// top-level traversable's).
///
/// "1. Let toUnload be traversable's active document's inclusive descendant
/// navigables. 2. If the result of checking if unloading is canceled for
/// toUnload is not "continue", then return. 3. Append the following session
/// history traversal steps to traversable: 1. Let afterAllUnloads be an
/// algorithm step which destroys traversable. 2. Unload a document and its
/// descendants given traversable's active document, null, and
/// afterAllUnloads." The traversal steps run here, in the same task.
///
/// "Destroy a top-level traversable", for one this machinery made
/// (window.open(), a link's or form's target): its documents are destroyed
/// (no other entry keeps one: there is no bfcache) and its browsing context
/// closed; its realm detaches (engine.WindowRealmEnd.navigable_destroyed) -
/// kept while script holds its WindowProxy, which reads `closed` true, and
/// ended once collected or at its Browser's end. The host's own page is
/// unloaded but not destroyed, stated: the host owns it, and it is the
/// host's to take down.
fn definitelyCloseTraversable(window: *runtime.Instance, prompt: dom_module.auxiliary_navigables.Prompt) dom_module.auxiliary_navigables.CloseOutcome {
    const bc = @import("dom").browser_state.browsingContextOf(window) orelse return .not_top_level;
    if (bc.parent != null) return .not_top_level;
    // Null for the host's page.
    const integration = integrationOfBrowsingContext(bc);
    if (integration) |made| {
        if (made.state == .discarded) return .closed;
        // Script runs below: the integration stays until this is done with
        // it.
        made.busy += 1;
    }
    defer if (integration) |made| finishBusy(made);
    if (bc.is_closed) return .closed;
    const document: *runtime.Instance = @ptrCast(@alignCast(bc.getActiveDocument() orelse {
        if (integration != null) bc.close();
        return .closed;
    }));
    const allocator = runtime.allocatorOf(document);

    // Steps 1-2: beforeunload at each document, parents first. The answer is
    // "continue" unless a prompt was shown and the user stayed; none is
    // shown without sticky activation. A close "without prompting to
    // unload" (`prompt` .skip: BiDi browsingContext.close step 7, Chrome's
    // ClosePage) skips them.
    if (prompt == .prompt) {
        var documents = dom_module.navigables.inclusiveDescendantDocuments(document, allocator);
        defer documents.deinit(allocator);
        var canceled = false;
        // At most one unload prompt per check: each document is told
        // whether one was shown (the steps to fire beforeunload's
        // unloadPromptShown).
        var prompt_shown = false;
        for (documents.items) |entry| {
            if (runtime.SlabAllocator.generationOf(entry.document) != entry.generation) continue;
            const result = document_lifecycle.fireBeforeUnloadGiven(entry.document, prompt_shown);
            if (result.prompt_shown) prompt_shown = true;
            if (result.canceled) canceled = true;
        }
        if (canceled) {
            bc.is_closing = false;
            return .canceled;
        }
    }
    // The handlers ran script: the traversable may have gone meanwhile.
    if (bc.is_closed) return .closed;
    if (integration) |made| if (made.state == .discarded) return .closed;

    // Step 3: its navigation in flight ends, then "unload a document and its
    // descendants" - pagehide and unload, children first - and, after all
    // unloads, "destroy" it.
    const active: *runtime.Instance = @ptrCast(@alignCast(bc.getActiveDocument() orelse return .closed));
    var documents = dom_module.navigables.inclusiveDescendantDocuments(active, allocator);
    defer documents.deinit(allocator);
    const made = integration orelse {
        // The host's page: unloaded, children first, and its windows'
        // timers ended; not destroyed.
        var i = documents.items.len;
        while (i > 0) {
            i -= 1;
            const entry = documents.items[i];
            if (runtime.SlabAllocator.generationOf(entry.document) != entry.generation) continue;
            if (entry.browsing_context) |child_bc| {
                if (integrationOfBrowsingContext(child_bc)) |child| abandonNavigationsOf(child);
            }
            document_lifecycle.unload(entry.document);
        }
        dom_module.navigables.destroyWindowDocuments(bc, .discarded);
        return .closed;
    };
    abandonNavigationsOf(made);
    // "Destroy a top-level traversable" destroys every session history
    // entry's document: the pages its back/forward cache keeps go first.
    evictCachedPagesOf(made);
    unloadDocumentAndDescendants(active, made);
    // "Destroy a document and its descendants", children first.
    var i = documents.items.len;
    while (i > 0) {
        i -= 1;
        const entry = documents.items[i];
        if (runtime.SlabAllocator.generationOf(entry.document) != entry.generation) continue;
        document_lifecycle.destroy(entry.document);
    }
    // "Remove browsingContext": closed, and its descendants with it.
    bc.close();
    // "Destroy a top-level traversable" ends no realm: the active Window's
    // realm lives on while script reaches it, its script activity stopped -
    // detached (engine.WindowRealmEnd.navigable_destroyed). A traversable is
    // destroyed by its owner: one its Browser owns (a popup) here, its realm
    // kept by its record so that the Browser's end can end it if the
    // collector has not; one its host owns - the host's page, the embedder's
    // tab - by the host, at its own end (browser Context.deinit), which ends
    // its realm. Its close here unloads and destroys its documents and
    // leaves its realm to the host (stated: the embedder, not script, ends a
    // tab).
    if (ownedByBrowser(made)) {
        if (made.context_cleanup_data) |data| engine.destroyWindowRealm(@ptrCast(@alignCast(data)), .navigable_destroyed);
    }
    return .closed;
}

/// Whether the top-level traversable `record` is its Browser's - a popup,
/// which window.open() or a link's or form's target made
/// (dom.auxiliary_navigables.Popups) - rather than its host's: the host's
/// page, whose realms the host makes and ends (dom.top_level_traversables,
/// `host_realms`).
fn ownedByBrowser(record: *const IFrameIntegration) bool {
    return record.iframe_element == null and record.host_realms == null;
}

/// dom.auxiliary_navigables: a popup's navigable at its Browser's end - HTML
/// "destroy a top-level traversable": its documents destroyed and their
/// fetches aborted before its realm ends (as the host page's are,
/// dom.navigables.destroyDocumentsAtBrowserEnd), then its record deinit'd -
/// which ends its realm (iframeContextCleanup) and its retired ones - and
/// freed. The Browser calls it for each of its popups before its page ends
/// (dom.auxiliary_navigables.closeAll).
fn destroyPopupAtBrowserEnd(integration_ptr: *anyopaque) void {
    const integration: *IFrameIntegration = @ptrCast(@alignCast(integration_ptr));
    if (integration.state != .discarded) {
        if (integration.browsing_context) |bc| {
            if (!bc.is_closed) dom_module.navigables.destroyDocumentsAtBrowserEnd(bc);
        }
    }
    const allocator = integration.allocator;
    integration.deinit();
    allocator.destroy(integration);
}

/// dom.auxiliary_navigables: a Window that held `browsing_context_ptr`
/// ended. A closed popup's record is needed only while a Window still shows
/// its browsing context - script that holds the popup's WindowProxy reads
/// `closed` and `document` through it - so it goes with the last such Window:
/// its realm is ending (this was its Window) and its browsing context is
/// released with it (BrowsingContext.window_holds). An open popup's record,
/// and any other navigable's, stays.
fn popupWindowEnded(scope: *runtime.BrowserScope, browsing_context_ptr: *anyopaque) void {
    const bc: *html_core.BrowsingContext = @ptrCast(@alignCast(browsing_context_ptr));
    if (!bc.is_closed or bc.window_holds != 0) return;
    for (dom_module.auxiliary_navigables.kept(scope)) |item| {
        const integration: *IFrameIntegration = @ptrCast(@alignCast(item));
        if (integration.browsing_context != bc) continue;
        if (!dom_module.auxiliary_navigables.forget(scope, item)) return;
        // Its current realm is the one ending now: nothing ends it again.
        _ = integration.releaseCurrentRealm();
        const allocator = integration.allocator;
        integration.deinit();
        allocator.destroy(integration);
        return;
    }
}

/// The realm of `bc`'s active window: its active document's.
fn activeWindowRealm(bc: *html_core.BrowsingContext) ?runtime.Context {
    const window: *runtime.Instance = @ptrCast(@alignCast(bc.getActiveWindow() orelse return null));
    return window.ctx;
}

/// dom.auxiliary_navigables: window.open()'s new navigable - an auxiliary
/// browsing context opened by `opener_bc_ptr`, whose context, Window and
/// initial about:blank document are made exactly as an iframe's are, minus
/// the container. With `noopener`, a new top-level traversable "given null"
/// opener ("the rules for choosing a navigable" step 8.7): its initial
/// about:blank document has no creator. The integration is the caller's to
/// deinit and destroy.
fn createAuxiliaryNavigable(
    allocator: std.mem.Allocator,
    opener_bc_ptr: *anyopaque,
    is_popup: bool,
    popup_sandboxing_flags: SandboxingFlagSet,
    noopener: bool,
    first_url: []const u8,
) ?dom_module.auxiliary_navigables.Created {
    const opener_bc: *html_core.BrowsingContext = @ptrCast(@alignCast(opener_bc_ptr));
    // The new realm's creator - its window operations, agent and Browser -
    // and no more: the popup is its Browser's (dom.auxiliary_navigables.
    // Popups), and no realm's end ends its realm (WindowRealmOptions.
    // auxiliary). The entry global's realm, whose script called open() or
    // activated the link; with no script running - a link or a form the user
    // activated (WebDriver's and CDP's input), "the rules for choosing a
    // navigable" step 8 run for the link's own navigable - the opener
    // browsing context's active window's realm: the creator is that
    // context's active document ("create a new auxiliary browsing context
    // and document" step 4). It read the entry realm alone, which outside
    // script was the Browser's first page only while that stayed entered
    // for its life; a user's click in a host tab or a popup opened nothing
    // (lane bfh1, tests/html/bfh1_host_click_popup_test.zig).
    const opener_realm = engine.entryRealm() orelse activeWindowRealm(opener_bc) orelse return null;
    // "Create a new auxiliary browsing context and document" step 4: its
    // creator is the opener's active document, and "create a new browsing
    // context and document" step 5.1 sets creatorOrigin to that DOCUMENT's
    // origin - its origin record, serialized, as an iframe's
    // (createBrowsingContextAndDocument) - never a copy its Window keeps:
    // the console's page's Window had none, and a frame's had its first
    // container's, so a popup's initial about:blank got an origin that was
    // not its opener's, its first navigation to the opener's origin made a
    // new Window, and the onload set on the one open() returned never fired.
    //
    // With noopener the popup is a new top-level traversable "given null"
    // opener, whose initial about:blank HTML makes with a null creator.
    // Steps 19.1-19.3 are then not run - no referrer, and a new policy
    // container whose opener policy is "unsafe-none" - so the popup's first
    // navigation enforces its response's opener policy against
    // "unsafe-none": a "same-origin-plus-COEP" response switches to a
    // cross-origin isolated browsing context group (HTML "obtain a browsing
    // context to use for a navigation response" step 13; html/cross-origin-
    // opener-policy/noopener-popup-cross-origin-isolation.https.html
    // "Same-origin popup with COOP and COEP": C157, F160, S27.2 PASS - the
    // inherited same-origin-plus-COEP policy matched and the popup stayed
    // unisolated). Deviation, stated (golden rule 2): its origin is still
    // the opener's document's, where step 7 would give a null creatorOrigin
    // a new opaque origin. All three browsers keep the popup's name through
    // its first navigation away from that document, which "finalize a
    // cross-document navigation" step 4 clears for a top-level navigable
    // with no opener whose new document is not same origin with it
    // (html/browsers/windows/clear-window-name.https.html "Window.name is not
    // reset at the first navigation away from initial about:blank with
    // noopener": C157, F160, S27.2 PASS; window-open-popup-behavior.html's
    // noopener cases and named-lookup-noopener.html read the name too).
    const creator_document: *runtime.Instance = @ptrCast(@alignCast(opener_bc.getActiveDocument() orelse return null));
    const creator_record = (dom_module.document_origin.shareable(creator_document) catch null) orelse return null;
    const creator: ?*runtime.Instance = if (noopener) null else creator_document;

    const integration = allocator.create(IFrameIntegration) catch return null;
    integration.* = IFrameIntegration.init(allocator);
    // The integration's own copy of the creator origin: the creator document
    // may go first.
    integration.setCreatorOrigin(creator_record.serialized orelse "null") catch {
        integration.deinit();
        allocator.destroy(integration);
        return null;
    };
    const opener_origin = integration.creator_origin.?;
    const browsing_context = html_core.BrowsingContext.initAuxiliary(allocator, opener_bc, is_popup) catch {
        integration.deinit();
        allocator.destroy(integration);
        return null;
    };
    // From here the integration owns the browsing context: its deinit frees it.
    integration.browsing_context = browsing_context;
    // A new top-level traversable's system visibility state, the platform's
    // for its tab (HTML 6.2).
    initialSystemVisibility(opener_realm, browsing_context);
    // The Browser's navigation observer: a top-level traversable the page
    // made, with its opener unless noopener, and where its first navigation
    // goes.
    observer.notify(browsing_context.navigables, .{ .navigable_id = browsing_context.id, .event = .{ .navigable_created = .{
        .opener_id = if (noopener) null else opener_bc.id,
        .created_by = .page,
        .url = first_url,
    } } });
    // A noopener popup is "created given null" opener: "create a new
    // top-level browsing context and document" step 1 makes it in a new
    // browsing context group, whose cross-origin isolation mode is "none" -
    // before its initial about:blank document's realm is made in that
    // group's agent cluster.
    if (noopener) browsing_context.startOwnGroup();
    // A new top-level context, but the same user agent: the opener's cookie
    // jar (it has no parent to reach one through).
    browsing_context.cookie_jar = opener_bc.cookieJar();
    // "The rules for choosing a navigable" step 8.9: the flags of the
    // document that opened it, when its sandbox propagates. Deviation,
    // stated (golden rule 2): the spec sets them once the new top-level
    // traversable exists, after its initial about:blank document was made
    // with an empty set; every engine gives that document the flags too
    // (Blink's frame policy carries them into the new frame before its
    // first document - crbug.com/1256822), so a popup still on its initial
    // document is sandboxed: html/browsers/sandboxing/popup-from-initial-
    // empty-sandboxed-document.window.js, sandbox-javascript-window-open.html
    // and sandbox-window-open-srcdoc.html ("popup is isolated from an
    // isolated iframe").
    browsing_context.popup_sandboxing_flags = popup_sandboxing_flags;
    // The initial about:blank document's flags: its creation sandboxing
    // flags (the popup sandboxing flag set). Deviation, stated (golden rule
    // 2): also the CSP-derived sandboxing flags of the policy container it
    // inherits from its creator ("create a new browsing context and
    // document" step 19.2), as Chrome 154 and Safari 27 do - they pass
    // the-iframe-element/sandbox-inherit-to-blank-document-unsandboxed.html
    // 4/4 ("The initial empty document inherit sandbox via CSP": a popup
    // that escapes its CSP-sandboxed opener's attribute-free sandbox still
    // starts on a sandboxed, cross-origin about:blank); Firefox 157 2/4.
    // The spec gives the initial document only its creation flags; a later
    // navigation's flags follow the spec (its policy container's
    // CSP-derived flags).
    const inherited_csp_flags = if (creator) |document| (if (dom_module.policy_containers.of(document)) |container| sandboxing.cspDerivedSandboxingFlags(&container.csp_list) else SandboxingFlagSet.empty) else SandboxingFlagSet.empty;
    const creation_flags = sandboxing.creationSandboxingFlags(.{ .popup = popup_sandboxing_flags }).unionWith(inherited_csp_flags);
    integration.state = .creating_initial_document;
    // Its WindowProxy, whose document origin - the initial about:blank's, the
    // opener's (an opaque one, sandboxed) - decides whether its first
    // navigation keeps its Window.
    integration.window_proxy = html_core.WindowProxy.init(allocator, browsing_context);
    if (integration.window_proxy) |*proxy| proxy.setDocumentOrigin(if (creation_flags.origin) Origin.createOpaque() else integration.container_origin);
    // The initial about:blank document's active sandboxing flag set
    // (createDocumentForIframe takes it). No defer resets it: the error
    // paths below free the integration.
    integration.setNextSandboxingFlags(creation_flags);

    _ = attachNavigableContext(integration, opener_realm, browsing_context, if (creation_flags.origin) null else opener_origin, creator, allocator) orelse {
        integration.deinit();
        allocator.destroy(integration);
        return null;
    };
    integration.setNextSandboxingFlags(.empty);
    const window: *runtime.Instance = @ptrCast(@alignCast(browsing_context.getActiveWindow() orelse {
        integration.deinit();
        allocator.destroy(integration);
        return null;
    }));
    // "Create a new top-level traversable" steps 6-9: its first entry.
    _ = browsing_context.ensureHistoryEntries(&history_documents.infoOf) catch {};
    return .{ .integration = @ptrCast(integration), .window = window };
}

/// dom.top_level_traversables: the host page's top-level traversable - the
/// navigable record createAuxiliaryNavigable makes for a popup, with no
/// opener and no container - around the host's realm-creation `window` and
/// the top-level browsing context it shows. From here the record owns that
/// context, its session history and its WindowProxy record, across every
/// Window the page's navigations make; the host keeps making and ending the
/// realms (`HostRealms`), parentless and with the host's window operations.
fn createHostTraversable(allocator: std.mem.Allocator, window: *runtime.Instance, browsing_context_ptr: *anyopaque, host: dom_module.top_level_traversables.Host) ?*anyopaque {
    const integration = allocator.create(IFrameIntegration) catch return null;
    integration.* = IFrameIntegration.init(allocator);
    const browsing_context: *html_core.BrowsingContext = @ptrCast(@alignCast(browsing_context_ptr));
    // From here the record owns the browsing context: its deinit frees it.
    integration.browsing_context = browsing_context;
    integration.host_realms = .{ .context = host.context, .create_window_realm = host.create_window_realm, .realm_shown = host.realm_shown, .document_created = host.document_created, .committed = host.committed };
    // Its WindowProxy record, whose document origin - the active document's -
    // decides whether a navigation keeps the Window. The host's initial
    // about:blank document is opaque ("create a new browsing context and
    // document" step 7, given a null creatorOrigin), as the record starts.
    integration.window_proxy = html_core.WindowProxy.init(allocator, browsing_context);
    const realm = window.ctx;
    integration.setRealmContext(realm.engine_ctx, @ptrCast(realm), @ptrCast(realm), @ptrCast(realm), createDocumentForIframe, hostRealmCleanup, parseHtmlForIframe);
    integration.parse_xml_callback = &parseXmlForIframe;
    integration.update_location_callback = &updateIframeLocation;
    integration.navigate_callback = &navigateFromIntegration;
    integration.abandon_navigations_callback = &abandonNavigationsOf;
    integration.end_ongoing_navigation_callback = &endOngoingNavigationOf;
    // HTML "create and initialize a Document object" steps 6-7: step 6 as
    // for every navigable; step 7's realm is the host's to make - its
    // realms are parentless and take the host's window operations.
    integration.realm_for_document_callback = &realmForHostDocument;
    integration.state = .ready;
    // One of the Browser's navigables: Location, hyperlinks and forms that
    // target the page, a javascript: URL, a reload or a traversal reach it as
    // they reach a popup.
    integration.deinit_callback = &leaveLiveNavigables;
    joinLiveNavigables(integration);
    giveLocationNavigateCallback(window, integration);
    // "Create a new top-level traversable" step 3: "create a new browsing
    // context and document" given null creator - its initial about:blank
    // document, made as every navigable's is (`makeInitialAboutBlank`): of a
    // new opaque origin ("determining the origin" given about:blank and a
    // null creatorOrigin), as a new tab's initial empty document is in
    // Chrome, Firefox and Safari. The host reads it as the browsing
    // context's active document.
    // Its system visibility state, the platform's for its tab (HTML 6.2),
    // before the initial about:blank document takes it.
    initialSystemVisibility(realm, browsing_context);
    // The Browser's navigation observer: the host's own top-level
    // traversable, before its initial about:blank document commits.
    observer.notify(browsing_context.navigables, .{ .navigable_id = browsing_context.id, .event = .{ .navigable_created = .{ .created_by = .host } } });
    makeInitialAboutBlank(integration, realm, browsing_context, null, null, null, allocator);
    return integration;
}

/// HTML 6.2: "A traversable navigable's system visibility state, including
/// its initial value upon creation, is determined by the user agent" - for a
/// top-level traversable this engine makes (the host's page, a popup), the
/// platform's answer for its tab, whose TabId is its browsing context's id
/// (docs/platform-protocol.md 6.10.4). The headless platforms answer visible.
/// The tab holds it (runtime.TabScope.system_visibility).
fn initialSystemVisibility(realm: runtime.Context, browsing_context: *html_core.BrowsingContext) void {
    const browser = html_module.platform_state.of(realm) orelse return;
    const tab = browsing_context.tabScope() orelse return;
    tab.system_visibility = switch (@import("platform").systemVisibility(browser, browsing_context.id)) {
        .visible => .visible,
        .hidden => .hidden,
    };
}

/// The host page's "create and initialize a Document object" steps 6-7
/// (`realm_for_document_callback`): step 6 keeps the initial about:blank's
/// Window for a document same origin-domain with it (`keepsInitialWindow`,
/// as every navigable's); step 7 is the host's new realm (HostRealms) - or,
/// with no host to make one, the active window kept.
fn realmForHostDocument(integration: *IFrameIntegration, new_origin: html_core.Origin) bool {
    if (keepsInitialWindow(integration, new_origin)) return true;
    const host = integration.host_realms orelse return true;
    const create_window_realm = host.create_window_realm orelse return true;
    return create_window_realm(host.context, new_origin, integration.next_document_url orelse "about:blank", false);
}

/// dom.top_level_traversables: HTML "navigate" the host page's traversable
/// to `url` as a "browser UI" navigation - no source document, the
/// embedder's own (navigate step 5: a null sourceDocument is a "browser UI"
/// navigation) - with the response the embedder supplies, if any.
fn navigateHostTraversable(record: *anyopaque, url: []const u8, options: dom_module.top_level_traversables.NavigateOptions) void {
    const integration: *IFrameIntegration = @ptrCast(@alignCast(record));
    navigate(integration, url, .{
        .user_involvement = .browser_ui,
        .markup = options.markup,
        .referrer_url = options.referrer,
        .referrer_policy = options.referrer_policy,
        .started_navigation_id = options.started_navigation_id,
        .page_transition = options.transition,
        .request_headers = options.request_headers,
    });
}

/// dom.top_level_traversables: whether the host page's traversable has a
/// navigation in flight - its ongoing navigation is set (HTML "set the
/// ongoing navigation"; "deactivate a document for a cross-document
/// navigation" step 5.2 clears it as the new document commits).
fn hostTraversableIsNavigating(record: *anyopaque) bool {
    const integration: *IFrameIntegration = @ptrCast(@alignCast(record));
    return integration.ongoing_navigation != .none;
}

/// `window`'s Location navigates `integration`'s navigable (HTML
/// Location-object navigate), and names `window` as its own.
fn giveLocationNavigateCallback(window: *runtime.Instance, integration: *IFrameIntegration) void {
    if (interfaces.Window.get_location(window)) |location| {
        dom_module.window_globals.setLocationWindow(location, window);
        dom_module.window_globals.setLocationNavigable(location, &navigateFromLocation, @ptrCast(integration));
    } else |err| log.debug("a navigable's Location was not made: {}", .{err});
}

/// The host page's realms are the host's to end (Context.deinit): the
/// record's end leaves them alone.
fn hostRealmCleanup(_: *IFrameIntegration) void {}

/// dom.top_level_traversables: the host made `realm` for the traversable's
/// next Window - documents and navigations go in it from here.
fn attachHostRealm(record: *anyopaque, realm: runtime.Context) void {
    const integration: *IFrameIntegration = @ptrCast(@alignCast(record));
    integration.setRealmContext(realm.engine_ctx, @ptrCast(realm), @ptrCast(realm), @ptrCast(realm), createDocumentForIframe, hostRealmCleanup, parseHtmlForIframe);
    integration.parse_xml_callback = &parseXmlForIframe;
    if (windowOfRealm(realm)) |window| giveLocationNavigateCallback(window, integration);
}

/// dom.top_level_traversables: the record's end, after the host ended its
/// realms - every Window it showed is gone.
fn destroyHostTraversable(record: *anyopaque) void {
    const integration: *IFrameIntegration = @ptrCast(@alignCast(record));
    const allocator = integration.allocator;
    integration.deinit();
    allocator.destroy(integration);
}

/// Getter for contentDocument
/// Returns the nested document if same-origin, null otherwise.
/// Per HTML Standard §4.8.5: "The contentDocument getter steps are to return
/// this's content navigable's active document if this is same origin-domain;
/// otherwise null."
///
/// IMPORTANT: Per spec, contentDocument returns null if the iframe is not connected
/// (not inserted into the document). The content navigable is only created when
/// the iframe element is inserted into the DOM.
///
/// This getter delegates to contentWindow first to ensure the V8 context and
/// Document are lazily created if needed. Per spec, every browsing context
/// has an active document, so if the iframe is connected to the DOM, it should
/// have a Document.
pub fn get_contentDocument(instance: *runtime.Instance) anyerror!?*runtime.Instance {
    const internal = getInternal(instance) orelse return null;

    // Per HTML spec: If the iframe is not connected (not in the document),
    // there is no content navigable, so contentDocument must return null.
    const is_connected = interfaces.Node.get_isConnected(instance) catch false;
    if (!is_connected) {
        return null;
    }

    // 1. Ensure the V8 context and Document exist by accessing contentWindow.
    //    Per spec, contentWindow triggers lazy creation of the browsing context,
    //    Window, and Document for a connected iframe. This is necessary because
    //    about:blank Documents are created when the context is initialized, not
    //    through navigation.
    _ = try get_contentWindow(instance);

    // 2-3. Compare the active document's current origin-domain with the
    // container's node document's, which need not be the script caller's.
    const document = (interfaces.Node.get_ownerDocument(instance) catch null) orelse return null;
    return dom_module.navigables.contentDocument(internal.integration, document);
}

// ============================================================================
// URL Attributes (§4.8.5)
// ============================================================================

/// Getter for src
/// HTML "reflect" for a USVString URL attribute: the content attribute,
/// encoding-parsed and serialized relative to the node document - or, when
/// that fails, the attribute's value as given; "" without one. Owned: the
/// binding frees what a getter returns.
pub fn get_src(instance: *runtime.Instance) anyerror!runtime.USVString {
    return dom_module.reflection.get(runtime.USVString, instance, .{ .name = "src", .url = true });
}

/// Setter for src
/// HTML "reflect": set the src content attribute - whose change steps
/// (`iframeAttributeChangeSteps`) process the iframe attributes.
pub fn set_src(instance: *runtime.Instance, value: runtime.USVString) anyerror!void {
    try interfaces.Element.call_setAttribute(instance, runtime.DOMString.initInterned("src"), .{ .domstring = runtime.DOMString.initInterned(value) });
}

/// Getter for srcdoc
/// HTML "reflect": the srcdoc content attribute, or "". A copy - the binding
/// frees what a getter returns, and the attribute can change under it.
pub fn get_srcdoc(instance: *runtime.Instance) anyerror!runtime.DOMString {
    const value = (try interfaces.Element.call_getAttribute(instance, runtime.DOMString.initInterned("srcdoc"))) orelse
        return runtime.DOMString.initInterned("");
    return runtime.DOMString.initDupe(instance.ctx.allocator, value.asSlice());
}

/// Setter for srcdoc
/// HTML "reflect": set the srcdoc content attribute - whose change steps
/// (`iframeAttributeChangeSteps`) process the iframe attributes.
pub fn set_srcdoc(instance: *runtime.Instance, value: typedefs.TrustedHTMLOrDOMString) anyerror!void {
    const allocator = instance.ctx.allocator;
    // 1. "Let compliantString be the result of invoking the get trusted type
    // compliant string algorithm with TrustedHTML, this's relevant global
    // object, the given value, "HTMLIFrameElement srcdoc", and "script"."
    const compliant = try dom_module.trusted_types.compliantStringFor(allocator, .html, instance, value, "HTMLIFrameElement srcdoc");
    defer allocator.free(compliant);
    // 2. "Set an attribute value given this, srcdoc's local name, and
    // compliantString" - DOM's, which runs no Trusted Types check again.
    const attributes = dom_module.element_attributes;
    var index: usize = 0;
    while (attributes.at(instance, index)) |attribute| : (index += 1) {
        if (attribute.namespace == null and std.mem.eql(u8, attribute.local_name, "srcdoc")) {
            return attributes.change(instance, null, "srcdoc", compliant);
        }
    }
    try attributes.append(instance, .{ .namespace = null, .prefix = null, .local_name = "srcdoc", .value = compliant });
}

/// dom.attribute_change_steps for iframe elements (HTML §4.8.5):
///
/// - "Whenever an iframe element with a non-null content navigable has its
///   srcdoc attribute set, changed, or removed, the user agent must process
///   the iframe attributes."
/// - "Similarly, whenever an iframe element with a non-null content navigable
///   but with no srcdoc attribute specified has its src attribute set,
///   changed, or removed, the user agent must process the iframe attributes."
/// - The sandbox attribute's new value is parsed into the element's iframe
///   sandboxing flag set, which the next navigation applies (§4.8.5
///   "When an iframe element's sandbox attribute is set or changed while it
///   has a non-null content navigable, the user agent must parse the
///   sandboxing directive"; removal clears it).
fn iframeAttributeChangeSteps(
    element: *runtime.Instance,
    local_name: []const u8,
    old_value: ?[]const u8,
    value: ?[]const u8,
    namespace: ?[]const u8,
) void {
    _ = old_value;
    if (namespace != null) return;
    const internal = getInternal(element) orelse return;
    if (std.mem.eql(u8, local_name, "sandbox")) {
        if (value) |v| internal.integration.setSandbox(v) else internal.integration.clearSandbox();
        return;
    }
    // HTML 4.8.5: "When the loading attribute's state is changed to the
    // Eager state": run the element's lazy load resumption steps, if any
    // (`resumeLazyLoad`, steps 1-4). Missing and invalid are Eager. The
    // observer lets the element go too; with null steps its callback would
    // do nothing.
    if (std.mem.eql(u8, local_name, "loading")) {
        const eager = if (value) |v| !std.ascii.eqlIgnoreCase(v, "lazy") else true;
        if (eager and internal.lazy_resume_url != null) {
            if (nodeDocumentOf(element)) |document| dom_module.lazy_load_observer.stopObserving(document, element);
            resumeLazyLoad(element);
        }
        return;
    }
    const is_srcdoc = std.mem.eql(u8, local_name, "srcdoc");
    if (!is_srcdoc and !std.mem.eql(u8, local_name, "src")) return;
    if (!hasContentNavigable(element)) return;
    if (!is_srcdoc) {
        if (interfaces.Element.call_hasAttribute(element, runtime.DOMString.initInterned("srcdoc")) catch false) return;
    }
    processIframeAttributes(element, false);
}

/// Whether the element has a content navigable: it is connected and its
/// post-connection steps made one.
fn hasContentNavigable(instance: *runtime.Instance) bool {
    const internal = getInternal(instance) orelse return false;
    if (internal.integration.state == .discarded or internal.integration.state == .uninitialized) return false;
    if (internal.integration.browsing_context == null) return false;
    return interfaces.Node.get_isConnected(instance) catch false;
}

/// Getter for name
pub fn get_name(instance: *runtime.Instance) anyerror!runtime.DOMString {
    // HTML 4.8.5 / 2.6.1: ordinary DOMString reflection of the name attribute.
    return dom_module.reflection.get(runtime.DOMString, instance, .{ .name = "name" });
}

/// Setter for name
pub fn set_name(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
    // The attribute initializes the navigable target name only at creation
    // (HTML 7.3.1.3 steps 4-6). Chrome and Safari preserve an existing target
    // name on mutation; Firefox synchronizes it (name-attribute.window.js).
    try dom_module.reflection.set(runtime.DOMString, instance, .{ .name = "name" }, value);
}

// ============================================================================
// Sandbox Attribute (§4.8.5)
// ============================================================================

/// Getter for sandbox
/// Returns a DOMTokenList for the sandbox attribute.
/// Per spec, this is a [SameObject] attribute - returns the same DOMTokenList each time.
pub fn get_sandbox(instance: *runtime.Instance) anyerror!*runtime.Instance {
    const internal = getInternal(instance) orelse return error.InvalidState;

    // A new DOMTokenList each call: the generated [SameObject] cache is the
    // one copy, made per miss (codegen same_object_children.zig). A second
    // copy here, never freed, kept a list whose first wrap failed for the
    // element's life (lane keptchild1, queue 116).
    const token_list = DOMTokenList.init(internal.allocator, instance.ctx) catch return error.OutOfMemory;
    errdefer runtime.gc.releaseOwned(token_list);

    // Associate it with this element and its sandbox attribute, as every
    // reflected DOMTokenList is (dom.token_lists); the association gives it
    // the sandboxing keywords as its supported tokens, for supports().
    // Nothing more: an associated list reads its tokens from the attribute's
    // current value (DOM "when a DOMTokenList object is created" runs the
    // attribute change steps with that value, which set no attribute). It
    // used to write the attribute back to its own value here - a
    // [CEReactions] attribute change and a MutationRecord from a getter,
    // which no browser makes (lane bugs1; Blink HTMLIFrameElement::sandbox,
    // WebKit HTMLIFrameElement::sandbox and Gecko HTMLIFrameElement::Sandbox
    // each make a list over the attribute and never set it).
    try dom_module.token_lists.associate(token_list, instance, "sandbox");

    return token_list;
}

// ============================================================================
// Permissions Policy Attributes (§4.8.5)
// ============================================================================

/// HTML §2.6.1: allow reflects the content attribute. Its new value is
/// consumed only when creating the NEXT document, never retroactively.
pub fn get_allow(instance: *runtime.Instance) anyerror!runtime.DOMString {
    return dom_module.reflection.get(runtime.DOMString, instance, .{ .name = "allow" });
}

pub fn set_allow(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
    try dom_module.reflection.set(runtime.DOMString, instance, .{ .name = "allow" }, value);
}

// ============================================================================
// Loading and Security Attributes (§4.8.5)
// ============================================================================

/// Getter for referrerPolicy
pub fn get_referrerPolicy(instance: *runtime.Instance) anyerror!runtime.DOMString {
    return dom_module.reflection.getEnumerated(runtime.DOMString, instance, .{
        .name = "referrerpolicy",
        .keywords = dom_module.reflection.referrer_policy_keywords,
    });
}

/// Setter for referrerPolicy
pub fn set_referrerPolicy(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
    try dom_module.reflection.set(runtime.DOMString, instance, .{ .name = "referrerpolicy" }, value);
}

/// Getter for loading
pub fn get_loading(instance: *runtime.Instance) anyerror!runtime.DOMString {
    return dom_module.reflection.getEnumerated(runtime.DOMString, instance, .{
        .name = "loading",
        .keywords = &.{ "eager", "lazy" },
        .missing = "eager",
        .invalid = "eager",
    });
}

/// Setter for loading
pub fn set_loading(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
    try dom_module.reflection.set(runtime.DOMString, instance, .{ .name = "loading" }, value);
}

/// Getter for csp
pub fn get_csp(instance: *runtime.Instance) anyerror!runtime.DOMString {
    // CSP Embedded Enforcement §2.1: reflect the content attribute.
    return dom_module.reflection.get(runtime.DOMString, instance, .{ .name = "csp" });
}

/// Setter for csp
pub fn set_csp(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
    try dom_module.reflection.set(runtime.DOMString, instance, .{ .name = "csp" }, value);
}

/// Getter for credentialless
pub fn get_credentialless(instance: *runtime.Instance) anyerror!bool {
    const internal = getInternal(instance) orelse return false;
    return internal.credentialless;
}

/// Setter for credentialless
pub fn set_credentialless(instance: *runtime.Instance, value: bool) anyerror!void {
    const internal = getInternal(instance) orelse return error.InvalidState;
    internal.credentialless = value;
}

// ============================================================================
// Experimental Attributes
// ============================================================================

/// Getter for privateToken
pub fn get_privateToken(instance: *runtime.Instance) anyerror!runtime.DOMString {
    const internal = getInternal(instance) orelse return runtime.DOMString.initInterned("");

    if (internal.private_token_attr) |pt| {
        return runtime.DOMString.initInterned(pt);
    }
    return runtime.DOMString.initInterned("");
}

/// Setter for privateToken
pub fn set_privateToken(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
    const internal = getInternal(instance) orelse return error.InvalidState;

    if (internal.private_token_attr) |old| {
        internal.allocator.free(old);
    }
    internal.private_token_attr = try internal.allocator.dupe(u8, value.asSlice());
}

/// Getter for permissionsPolicy
pub fn get_permissionsPolicy(instance: *runtime.Instance) anyerror!*runtime.Instance {
    _ = instance;
    // TODO: Implement PermissionsPolicy interface
    return error.NotImplemented;
}

// ============================================================================
// Operations (§4.8.5)
// ============================================================================

/// Operation: getSVGDocument (HTML 4.8.5, the GetSVGDocument steps):
/// "1. Let document be this's content document. 2. If document is non-null
/// and was created by the page load processing model for XML files section
/// because the computed type of the resource in the navigate algorithm was
/// image/svg+xml, then return document. 3. Return null."
///
/// The content document is `contentDocument`'s, origin-domain check
/// included, so the two agree (cross-origin-to-whom.window.js). A document
/// made for image/svg+xml has that content type, as embed's and object's
/// check (html.embedded_content.svgDocument).
pub fn call_getSVGDocument(instance: *runtime.Instance) anyerror!?*runtime.Instance {
    // 1.
    const document = (try get_contentDocument(instance)) orelse return null;
    // 2-3.
    var content_type = try interfaces.Document.get_contentType(document);
    defer content_type.deinit(document.ctx.allocator);
    return if (std.mem.eql(u8, content_type.asSlice(), "image/svg+xml")) document else null;
}

// ============================================================================
// Removing Steps Callback for Iframe Cleanup
// ============================================================================

/// Removing steps callback for iframe elements.
/// This callback is registered with the DOM mutation system and is called whenever
/// a node is removed from the document. If the node is an iframe element, this
/// function calls onRemovedFromDocument() on the iframe's integration to clean up
/// the nested browsing context.
///
/// Per HTML spec §4.8.5, when an iframe is removed from the document:
/// 1. The nested browsing context is discarded
/// 2. The browsing context is removed from its parent's children list
/// 3. window.frames.length should reflect the change immediately
fn iframeRemovingStepsCallback(node: *NodeBase, old_parent: ?*NodeBase) void {
    _ = old_parent;

    // Only process ELEMENT_NODE (nodeType == 1)
    if (node.node_type != 1) return;

    // Check if this is an iframe element by looking at the node_name.
    // For HTML elements, node_name is the uppercase tag name (e.g., "IFRAME").
    // We also check for lowercase "iframe" for robustness.
    if (!std.ascii.eqlIgnoreCase(node.nodeName(), "iframe")) return;

    // Get the runtime.Instance from the NodeBase using the instance bridge
    const instance_ptr = instance_bridge.getInstance(node) orelse return;
    const instance: *runtime.Instance = @ptrCast(@alignCast(instance_ptr));

    // HTML "destroy a child navigable" (dom.navigables).
    const internal = getInternal(instance) orelse return;
    dom_module.navigables.destroyChildNavigable(instance, internal.integration);
}

// ============================================================================
// Post-connection steps (HTML §4.8.5)
// ============================================================================

/// The iframe HTML element post-connection steps, given `node`:
/// 1. create a new child navigable for it;
/// 2. parse its sandbox attribute, if it has one;
/// 3. process the iframe attributes, with initialInsertion true.
///
/// Every insertion reaches this - the parsers' as much as script's - once
/// the whole batch is in the tree, so a frame's load event and its scripts
/// never run in the middle of an insertion.
///
/// An element that was removed and is inserted again gets a NEW navigable
/// and a new initial about:blank document; its old context is retired, not
/// destroyed (see `IFrameIntegration.retireRealmContext`).
fn iframePostConnectionSteps(node: *NodeBase) void {
    if (node.node_type != 1) return;
    if (!std.ascii.eqlIgnoreCase(node.nodeName(), "iframe")) return;
    const instance_ptr = instance_bridge.getInstance(node) orelse return;
    const instance: *runtime.Instance = @ptrCast(@alignCast(instance_ptr));
    const internal = getInternal(instance) orelse return;
    if (!(interfaces.Node.get_isConnected(instance) catch false)) return;

    // Inserted again after a removal: the old navigable is gone.
    if (internal.integration.state == .discarded) {
        internal.integration.retireRealmContext() catch return;
    }

    // Step 2 comes first here: the sandboxing flags decide the new context's
    // security token as it is created. Fails closed: an attribute that
    // cannot be read sandboxes the frame fully, as `sandbox=""` does - an
    // error read as no attribute made the frame unsandboxed.
    if (interfaces.Element.call_getAttribute(instance, runtime.DOMString.initInterned("sandbox"))) |attribute| {
        if (attribute) |sandbox| internal.integration.setSandbox(sandbox.asSlice());
    } else |_| internal.integration.setSandbox("");

    // Step 1: create a new child navigable.
    if (!internal.integration.hasRealmContext()) {
        if (!createChildNavigable(instance)) return;
    }

    // The navigable's target name is the element's name attribute. The
    // parent's global reaches it by that name through its named properties
    // object (WindowProperties: Window's named getter answers its
    // document-tree child navigables' target names), never an own property:
    // `Object.getOwnPropertyDescriptor(window, name)` is undefined in Chrome,
    // Firefox and Safari, and the name goes when the navigable does
    // (html/browsers/the-window-object/length-attribute.window.js).
    const name: ?[]const u8 = blk: {
        if (internal.name_attr) |n| break :blk n;
        if (interfaces.Element.call_getAttribute(instance, runtime.DOMString.initInterned("name")) catch null) |attr| break :blk attr.asSlice();
        break :blk null;
    };
    if (name) |n| {
        if (n.len > 0) {
            const owned = internal.allocator.dupe(u8, n) catch return;
            defer internal.allocator.free(owned);
            internal.integration.setName(owned) catch {};
        }
    }

    // Step 3.
    processIframeAttributes(instance, true);
}

/// dom.child_navigables: the Window of `bc_ptr`'s navigable (an html_core
/// BrowsingContext), which its container - an iframe - makes now if it has
/// not yet (get_contentWindow: "create a new child navigable").
fn windowOfChildNavigable(bc_ptr: *anyopaque) ?*runtime.Instance {
    const bc: *html_core.BrowsingContext = @ptrCast(@alignCast(bc_ptr));
    const element: *runtime.Instance = @ptrCast(@alignCast(bc.container orelse return null));
    if (element.stateAs(interfaces.HTMLIFrameElement.State) == null) return null;
    const proxy = (get_contentWindow(element) catch return null) orelse return null;
    return @ptrCast(proxy);
}

/// Getter for connectionAllowlist
pub fn get_connectionAllowlist(instance: *runtime.Instance) anyerror!runtime.DOMString {
    _ = instance;
    return error.NotImplemented;
}

/// Setter for connectionAllowlist
pub fn set_connectionAllowlist(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
    _ = instance;
    _ = value;
    return error.NotImplemented;
}
