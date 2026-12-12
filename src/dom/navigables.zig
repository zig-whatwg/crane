//! Navigables of navigable containers, and navigating by target name.
//!
//! HTML's navigable containers - iframe, object, embed (frame is HTML's too)
//! - each have a content navigable, which this module's steps create,
//! destroy and walk for any of them: "create a new child navigable",
//! "destroy a child navigable", a document's document-tree child navigables
//! and the inclusive descendant navigables of a document (7.3.1). An
//! element's content navigable is an html_core IFrameIntegration, which the
//! element's own impl holds and hands to these steps; no step names an impl.
//! The navigation machinery behind a navigable - "navigate", its fetch and
//! commit, the realm and Window a navigable's documents live in - is the
//! navigable containers' (HTMLIFrameElement's, which window.open() reaches
//! through `auxiliary_navigables.zig`), so it installs this hook: the realm
//! step of "create a new child navigable" (`create_browsing_context_and_document`)
//! and HTML "the rules for choosing a navigable" (7.3.1.7) followed by
//! "navigate", and "follow the hyperlink" (4.6.4) on top of them - what a
//! hyperlink's activation behaviour and a form's planned navigation do. The
//! elements that navigate - `a`, `area`, `form` - and the containers ask it
//! without importing it. The shape of `navigable_container.zig`.
//!
//! Spec: https://html.spec.whatwg.org/multipage/document-sequences.html#create-a-new-child-navigable
//! Spec: https://html.spec.whatwg.org/multipage/document-sequences.html#destroy-a-child-navigable
//! Spec: https://html.spec.whatwg.org/multipage/document-sequences.html#the-rules-for-choosing-a-navigable
//! Spec: https://html.spec.whatwg.org/multipage/links.html#following-hyperlinks-2
//!
//! lint-impls: hook for HTMLIFrameElement

const std = @import("std");
const process_start = @import("process_start.zig");
const Hook = @import("hook.zig").Hook;
const runtime = @import("runtime");
const engine = @import("engine");
const interfaces = @import("interfaces");
const html_core = @import("html_core");
const joint_history = html_core.navigation.joint_history;
const navigation_api = @import("navigation_api.zig");
const document_lifecycle = @import("document_lifecycle.zig");
const document_fetches = @import("document_fetches.zig");
const window_documents = @import("window_documents.zig");
const instance_bridge = @import("instance_bridge.zig");
const tree_helpers = @import("tree_helpers.zig");
const fire_event = @import("fire_event.zig");
const webidl = @import("webidl");
const dictionaries = @import("dictionaries");
const NodeBase = @import("node_base.zig").NodeBase;
const csp = @import("csp");

const BrowsingContext = html_core.BrowsingContext;
const IFrameIntegration = html_core.IFrameIntegration;
const Origin = html_core.Origin;

/// `NavigationHistoryBehavior`.
pub const HistoryBehavior = enum { auto, push, replace };

/// A navigation by target name.
pub const Request = struct {
    /// The target: "", "_self", "_parent", "_top", "_blank", or a name.
    target: []const u8,
    /// The document whose node navigable "the rules for choosing a
    /// navigable" start from, when it is not the source document's: the
    /// window open steps choose from `this`'s navigable while the entry
    /// global's document navigates (`frame.contentWindow.open(url, "_self")`
    /// called by the page navigates the frame).
    current_document: ?*runtime.Instance = null,
    /// The URL, parsed and serialized.
    url: []const u8,
    noopener: bool = false,
    /// A form's noreferrer link type selects the no-referrer policy.
    noreferrer: bool = false,
    history_behavior: HistoryBehavior = .auto,
    /// The element that navigates: a hyperlink, or a form's submitter.
    source_element: ?*runtime.Instance = null,
    user_involvement: navigation_api.UserInvolvement = .none,
    /// navigate()'s navigation API state. BORROWED.
    navigation_api_state: ?joint_history.SerializedState = null,
    /// A form's submission "as entity body": the navigation's document
    /// resource. BORROWED for the call.
    post_resource: ?PostResource = null,
    /// With it, the form's entry list as a FormData, for the navigate event.
    /// BORROWED for the call.
    form_data: ?*runtime.Instance = null,
    /// "Navigate"'s cspNavigationType: "form-submission" for a form's
    /// planned navigation, "other" for everything else (CSP 4.2.4's type).
    csp_navigation_type: csp.navigation_check.NavigationType = .other,
};

/// HTML "POST resource": a request body and its request content-type.
pub const PostResource = struct {
    body: []const u8,
    content_type: []const u8,
    /// A multipart body with file-backed Files (HTML 4.10.22.8's encoding of
    /// an entry list whose Files a host chose): the whole body as a
    /// composite file.BlobData, read when the navigation's fetch sends it -
    /// `body` is empty then. BORROWED for the call; a navigation that keeps
    /// it takes a reference of its own (lane blobsrc2, ruling blobsrc2-7).
    lazy: ?*@import("file").BlobData = null,
};

/// A navigable "the rules for choosing a navigable" chose
/// (`chooseNavigable`): its html_core BrowsingContext's id, and its active
/// window when it was chosen.
pub const Chosen = struct {
    navigable: u64,
    window: *runtime.Instance,
};

/// What HTML "navigate" reads of its sourceDocument - "snapshotting source
/// snapshot params" (step 2) and the initiator origin and base URL
/// snapshots (steps 6.2-6.4) - taken from a document at one moment
/// (`snapshotSource`). Opaque here: the navigable containers' type, freed
/// with `freeSourceSnapshot`. Native values only - no engine handle, no
/// pointer into the document - so it outlives the document and its realm.
pub const SourceSnapshot = opaque {};

/// The sourceDocument `navigateNavigable` navigates with.
pub const Source = union(enum) {
    /// A document, fully active now: navigate snapshots it itself.
    document: *runtime.Instance,
    /// A document's state as `snapshotSource` took it, for a document that
    /// is no longer fully active - or no longer there. BORROWED for the call.
    snapshot: *const SourceSnapshot,
};

/// What the navigable container supplies.
pub const Implementation = struct {
    navigate_by_target: *const fn (source_document: *runtime.Instance, request: Request) void,
    /// HTML "the rules for choosing a navigable" given `target`,
    /// `current_document`'s node navigable and `noopener` (`chooseNavigable`).
    choose_navigable: *const fn (current_document: *runtime.Instance, target: []const u8, noopener: bool, url: []const u8) ?Chosen,
    /// `snapshotSource`.
    snapshot_source: *const fn (source_document: *runtime.Instance, chosen: Chosen, url: []const u8) ?*SourceSnapshot,
    /// `freeSourceSnapshot`.
    free_source_snapshot: *const fn (snapshot: *SourceSnapshot) void,
    /// `navigateNavigable`.
    navigate_navigable: *const fn (realm: runtime.Context, navigable: u64, source: Source, request: Request) void,
    follow_hyperlink: *const fn (subject: *runtime.Instance, user_involvement: navigation_api.UserInvolvement) void,
    download_hyperlink: *const fn (subject: *runtime.Instance, user_involvement: navigation_api.UserInvolvement) void,
    traverse_navigable: *const fn (browsing_context: *anyopaque, entry_id: u64, url: []const u8, resource: ?[]const u8, from_entry_id: u64, waiter: ?TraversalWaiter, refresh: bool) bool,
    /// The .push_replace apply's step-12 job for `browsing_context` (lane
    /// nav2 F1): the rest of the cross-document navigation `navigation_id`
    /// whose finalize the traversable's queue runs - the entry listed, the
    /// active document unloaded, the new one made active - reporting its end
    /// to `waiter`. False when nothing was started (the navigation is gone):
    /// the caller ends the wait. A null `waiter`: the apply ends without its
    /// job having run - the navigation ends, uncommitted.
    commit_navigation: *const fn (browsing_context: *anyopaque, navigation_id: u64, waiter: ?TraversalWaiter) bool,
    find_by_name: *const fn (source_document: *runtime.Instance, name: []const u8) ?*runtime.Instance,
    /// The owner's integration for this browsing context, borrowed for the
    /// synchronous navigation step. Null when no integration owns it.
    integration_of: *const fn (browsing_context: *anyopaque) ?*IFrameIntegration,
    /// "Create a new child navigable" step 3 for `container`, whose content
    /// navigable is `integration`'s: "create a new browsing context and
    /// document" - a browsing context in `container`'s node document's
    /// navigable, a realm whose global is a new Window, and the initial
    /// about:blank document - with `container` as the navigable's
    /// container. False when the node document has no navigable to be the
    /// parent (createHTMLDocument(), DOMParser) or creation failed.
    create_browsing_context_and_document: *const fn (container: *runtime.Instance, integration: *IFrameIntegration) bool,
    /// HTML "process the frame attributes" for a frame element `element`
    /// whose content navigable is `integration`: the shared attribute
    /// processing steps for iframe and frame elements, then - unless its URL
    /// matches about:blank on initial insertion, which fires load at it -
    /// "navigate an iframe or frame".
    process_frame_attributes: *const fn (element: *runtime.Instance, integration: *IFrameIntegration, initial_insertion: bool) void,
    /// The URL a navigation in flight navigates to (HTML "navigate" step
    /// 1's url, serialized), given its record - what `Navigables.navigation`
    /// keeps by the navigation's id. BORROWED: valid while the navigation is
    /// in flight, read on the Browser's window thread. What a host shows
    /// ("Navigating to <url>", the browser console); null: not installed.
    navigation_url: ?*const fn (record: *anyopaque) []const u8 = null,
    /// Resume navigable `navigable_id`'s navigations its Browser's navigation
    /// observer held before their fetch (html_core.navigation.observer,
    /// N3): each goes on from a task. The window thread.
    resume_held_navigations: ?*const fn (navigables: *html_core.Navigables, navigable_id: u64) void = null,
};

var implementation: Hook(?Implementation) = .init(null);

/// Called by the container's installHooks, once, at process start (process_start.zig).
pub fn install(impl: Implementation) void {
    implementation.install(impl);
}

/// Whether the owner has installed its implementation: from process start on,
/// unless a test cleared it.
pub fn isInstalled() bool {
    return implementation.get() != null;
}

/// The URL navigation `record` (a record `Navigables.navigation` keeps)
/// navigates to - see Implementation.navigation_url. Null when no owner
/// installed it.
pub fn navigationUrl(record: *anyopaque) ?[]const u8 {
    const impl = implementation.get() orelse return null;
    const url_of = impl.navigation_url orelse return null;
    return url_of(record);
}

/// Resume navigable `navigable_id`'s navigations held before their fetch
/// (html_core.navigation.observer.release). Nothing when no owner installed
/// it.
pub fn resumeHeldNavigations(navigables: *html_core.Navigables, navigable_id: u64) void {
    const impl = implementation.get() orelse return;
    const resume_held = impl.resume_held_navigations orelse return;
    resume_held(navigables, navigable_id);
}

/// Choose a navigable for `request.target` from `source_document`'s node
/// navigable and navigate it to `request.url`, using `source_document`.
pub fn navigateByTarget(source_document: *runtime.Instance, request: Request) void {
    const impl = implementation.get() orelse return;
    impl.navigate_by_target(source_document, request);
}

/// HTML "the rules for choosing a navigable" given `target`,
/// `current_document`'s node navigable and `noopener` (7.3.1.7): the
/// navigable chosen, or null - none, or one nothing can navigate. Step 8's
/// new top-level traversable is made now, as the window open steps make one
/// (`url` is what a host is told it opens). A form's submission chooses its
/// target this way at submission (HTML 4.10.22.3 "submit" step 22).
pub fn chooseNavigable(current_document: *runtime.Instance, target: []const u8, noopener: bool, url: []const u8) ?Chosen {
    const impl = implementation.get() orelse return null;
    return impl.choose_navigable(current_document, target, noopener, url);
}

/// `source_document`'s state as HTML "navigate" would read it to navigate
/// `chosen` to `url` - kept for a navigation that may run once the document
/// is no longer fully active (a form's planned navigation: Chromium keeps
/// the initiator's navigation state alive past its frame, FormSubmission::
/// Create's IssueKeepAliveHandle, content/browser/renderer_host/
/// navigation_state_keep_alive.h). OWNED: `freeSourceSnapshot`. Null when it
/// could not be taken (out of memory, nothing installed).
pub fn snapshotSource(source_document: *runtime.Instance, chosen: Chosen, url: []const u8) ?*SourceSnapshot {
    const impl = implementation.get() orelse return null;
    return impl.snapshot_source(source_document, chosen, url);
}

/// Free what `snapshotSource` returned. Touches no engine and no document:
/// safe on any of the Browser's paths that drop a task.
pub fn freeSourceSnapshot(snapshot: *SourceSnapshot) void {
    const impl = implementation.get() orelse return;
    impl.free_source_snapshot(snapshot);
}

/// HTML "navigate" the navigable whose html_core BrowsingContext id is
/// `navigable`, on the Browser of `realm`, to `request.url` using `source`.
/// The navigable was chosen already: `request`'s target, current_document
/// and noopener are not read, and its history_behavior is the one the
/// chooser decided. Nothing when that navigable is gone (Blink's
/// FormSubmission::Navigate returns when its target frame has no page).
pub fn navigateNavigable(realm: runtime.Context, navigable: u64, source: Source, request: Request) void {
    const impl = implementation.get() orelse return;
    impl.navigate_navigable(realm, navigable, source, request);
}

/// HTML "follow the hyperlink created by" `subject` - an `a` or `area`
/// element - with no hyperlink suffix, with `user_involvement` (the
/// activating event's "user navigation involvement").
pub fn followHyperlink(subject: *runtime.Instance, user_involvement: navigation_api.UserInvolvement) void {
    const impl = implementation.get() orelse return;
    impl.follow_hyperlink(subject, user_involvement);
}

/// HTML "download the hyperlink created by" `subject` - an `a` or `area`
/// element with a download attribute - with no hyperlink suffix, with
/// `user_involvement`.
pub fn downloadHyperlink(subject: *runtime.Instance, user_involvement: navigation_api.UserInvolvement) void {
    const impl = implementation.get() orelse return;
    impl.download_hyperlink(subject, user_involvement);
}

/// A history traversal changes `browsing_context`'s document (an
/// `html_core` BrowsingContext): navigate it to its session history entry
/// `entry_id`, whose URL is `url`, without adding an entry - the entry takes
/// the document the navigation makes. `resource` is the entry's document
/// state's resource when it is a string (a srcdoc document's markup).
/// `from_entry_id` is the entry the navigable is on before the traversal -
/// the entry itself, for a reload - which the new document's
/// navigation.activation names (HTML "apply the history step" 12.1's
/// previousEntry).
///
/// `waiter`, when given, is the traversal item of the traversable's session
/// history traversal queue that waits for this population ("apply the
/// history step" 12.8): the navigation reports its end - committed,
/// failed, aborted, superseded or its navigable gone - to
/// `html_core.navigation.traversal_queue.TraversalQueue.populationEnded`,
/// by these IDs. True when a population started that will report; false
/// when none did (nothing to fetch, or a document shown again from the
/// back/forward cache, which is done when this returns).
///
/// `refresh`: the reload a declarative refresh to the document's own URL
/// stands in for (Document.refreshComesDue) - its request's referrer is the
/// navigable's active document, the one that refreshed, as the navigation
/// the refresh steps make "using document" would have it.
pub fn traverseNavigable(browsing_context: *anyopaque, entry_id: u64, url: []const u8, resource: ?[]const u8, from_entry_id: u64, waiter: ?TraversalWaiter, refresh: bool) bool {
    const impl = implementation.get() orelse return false;
    return impl.traverse_navigable(browsing_context, entry_id, url, resource, from_entry_id, waiter, refresh);
}

/// The .push_replace apply's step-12 job: the commit of the cross-document
/// navigation `navigation_id` of `browsing_context` (an
/// `html_core.BrowsingContext`), its end reported to `waiter`. False when
/// nothing started: the caller ends the wait. With `waiter` null the
/// navigation ends uncommitted (its apply ended before its job ran).
pub fn commitNavigation(browsing_context: *anyopaque, navigation_id: u64, waiter: ?TraversalWaiter) bool {
    const impl = implementation.get() orelse return false;
    return impl.commit_navigation(browsing_context, navigation_id, waiter);
}

/// The traversal item a traversal's population reports its end to: its
/// traversable's ID and the item's token (`traverseNavigable`).
pub const TraversalWaiter = struct {
    traversable_id: u64,
    token: u64,
};

/// HTML "find a navigable by target name" among the frames of
/// `current_document`'s page: the active window of the first whose target
/// name is `name`, or null. (The page's popups are the window open steps'
/// own to find.)
pub fn findByName(current_document: *runtime.Instance, name: []const u8) ?*runtime.Instance {
    const impl = implementation.get() orelse return null;
    const found = impl.find_by_name(current_document, name);
    // window.open(url, name) and a link's target reach the frame's Window: a
    // host announces its context now (BrowsingContext.touchedByScript).
    if (found) |window| if (@import("browser_state.zig").browsingContextOf(window)) |bc| bc.touchedByScript();
    return found;
}

/// The owning container's integration for an html_core.BrowsingContext.
/// Borrowed for immediate use; the lookup neither retains it nor runs script.
pub fn integrationOf(browsing_context: *anyopaque) ?*IFrameIntegration {
    const impl = implementation.get() orelse return null;
    return impl.integration_of(browsing_context);
}

/// A form's planned navigation aimed at navigable `navigable_id` (in
/// `scope`'s Browser) cancels the javascript: URL navigation queued there
/// whose task has not run: it stops being the navigable's ongoing
/// navigation, so that task returns at "navigate to a javascript: URL" step
/// 2 ("If targetNavigable's ongoing navigation is no longer navigationId,
/// then return") and fires no load event of its own.
///
/// Not a spec step: HTML queues the javascript: URL's task and the form's
/// planned navigation on different task sources and leaves their order open
/// (html/semantics/forms/form-submission-0/jsurl-navigation-then-form-
/// submit.html: "The expected behavior of this test is not explicitly
/// specified"). Golden rule 2, all three browsers aligned: Chrome 157,
/// Firefox 160 and Safari 27.2 pass it 1/1 - the frame loads the form's
/// action, and its load event fires once. Blink: HTMLFormElement::
/// ScheduleFormSubmission cancels the target frame's client navigation
/// (FrameLoader::CancelClientNavigation), its pending javascript: URLs
/// included; WebKit: a frame's NavigationScheduler holds one scheduled
/// navigation, and scheduling the form submission cancels the scheduled
/// javascript: URL. The host page's traversable keeps its queued
/// javascript: URL, as a later navigation there does (HTMLIFrameElement
/// runJavascriptNavigation states why).
pub fn cancelQueuedJavascriptNavigation(scope: *runtime.Instance, navigable_id: u64) void {
    if (navigable_id == 0) return;
    const document = (interfaces.Node.get_ownerDocument(scope) catch null) orelse scope;
    const window = (interfaces.Document.get_defaultView(document) catch null) orelse return;
    const own: *BrowsingContext = @import("browser_state.zig").browsingContextOf(window) orelse return;
    const navigables = own.navigables orelse return;
    for (navigables.contexts()) |browsing_context| {
        if (browsing_context.id != navigable_id) continue;
        const integration = integrationOf(browsing_context) orelse return;
        if (integration.host_realms != null) return;
        const id = switch (integration.ongoing_navigation) {
            .id => |id| id,
            else => return,
        };
        const record = navigables.navigation(id) orelse return;
        const url = navigationUrl(record) orelse return;
        if (!html_core.navigation.navigate_steps.isJavascript(url)) return;
        integration.ongoing_navigation = .none;
        return;
    }
}

/// Whether a navigation of the navigable that shows `document`, or of one
/// of its descendant navigables, is planned or started but has not
/// committed, at the end of `document`'s parse: "the end" then does not
/// complete the load in the parser's task (Document's
/// completeLoadUnlessDelayed). The load stays the queued task of step 9,
/// which the navigation's own task, queued earlier - its beforeunload and
/// abort of the document (HTMLIFrameElement runBeforeUnload, navigate step
/// 24), a form submission's, a javascript: URL's - runs before. HTML's "the
/// end" has no such condition: it never completes the load in the parser's
/// task. The browsers that do wait:
///
/// - WebKit Document::implicitClose skips the load while the frame's
///   NavigationScheduler::locationChangePending() - a scheduled location
///   change (location.href, assign, replace, window.open to itself), a
///   reload, a history navigation or a form submission aimed at the current
///   frame, not a meta refresh (ScheduledRedirect passes isLocationChange
///   false) - and FrameLoader::checkCompleted waits for
///   allChildrenAreComplete();
/// - Blink Document::ShouldComplete refuses while javascript_url_task_handle_
///   is active and while AllDescendantsAreComplete() is false;
/// - Gecko posts its onload (Document::PostUnblockOnloadEvent), so every task
///   queued during the parse runs first.
///
/// Counted, as the majority (WebKit's own frame, Gecko's posted onload):
/// - the document's own navigable: any navigation it has in flight. Its
///   commit set its ongoing navigation to null before this document was made
///   ("deactivate a document for a cross-document navigation" step 5.2), so
///   one in flight now started during the parse - location.href in a
///   parser-blocking script, the commonest case, when its navigation has not
///   yet aborted the document (HTMLIFrameElement runBeforeUnload, navigate
///   step 24.3);
/// - every navigable: a javascript: URL queued in it, or a form submission's
///   planned navigation aimed at it (replace-before-load/form-submit.html,
///   navigating-across-documents/014.html, execution-timing/028.html - all
///   pass in Chrome, Firefox and Safari). A descendant's navigation already
///   in flight delays the load anyway (its container delays it).
/// Not counted: a meta refresh, which waits for the load in every engine
/// (HTML's shared declarative refresh steps).
pub fn navigationPlanned(document: *runtime.Instance) bool {
    const window = (interfaces.Document.get_defaultView(document) catch null) orelse return false;
    const own: *BrowsingContext = @import("browser_state.zig").browsingContextOf(window) orelse return false;
    if (integrationOf(own)) |integration| switch (integration.ongoing_navigation) {
        .id => return true,
        else => {},
    };
    if (navigablePlanned(own)) return true;
    var descendants = inclusiveDescendantDocuments(document, document.ctx.allocator);
    defer descendants.deinit(document.ctx.allocator);
    for (descendants.items) |entry| {
        const browsing_context = entry.browsing_context orelse continue;
        if (navigablePlanned(browsing_context)) return true;
    }
    return false;
}

/// navigationPlanned's test for any navigable: a queued javascript: URL, or
/// a planned form navigation aimed at it.
fn navigablePlanned(browsing_context: *BrowsingContext) bool {
    if (integrationOf(browsing_context)) |integration| switch (integration.ongoing_navigation) {
        .id => |id| if (browsing_context.navigables) |navigables| {
            if (navigables.navigation(id)) |record| {
                if (navigationUrl(record)) |url| {
                    if (html_core.navigation.navigate_steps.isJavascript(url)) return true;
                }
            }
        },
        else => {},
    };
    return @import("form_submission.zig").hasPlannedNavigationTo(browsing_context);
}

// ============================================================================
// Child navigables of navigable containers (HTML 7.3.1)
// ============================================================================

/// The navigable containers: elements in the HTML namespace that can have a
/// content navigable. Only these are walked for a document's child
/// navigables.
const container_names = [_][]const u8{ "iframe", "frame", "object", "embed" };

fn isContainerName(name: []const u8) bool {
    for (container_names) |container| {
        if (std.ascii.eqlIgnoreCase(name, container)) return true;
    }
    return false;
}

/// HTML "process the frame attributes" for the frame element `element`, whose
/// content navigable is `integration` (16.3.2): its src URL (the shared
/// attribute processing steps for iframe and frame elements) navigated to,
/// or - for a URL matching about:blank on its initial insertion - a load
/// event fired at it.
pub fn processFrameAttributes(element: *runtime.Instance, integration: *IFrameIntegration, initial_insertion: bool) void {
    const impl = implementation.get() orelse return;
    impl.process_frame_attributes(element, integration, initial_insertion);
}

/// HTML "create a new child navigable" for `container`, whose content
/// navigable `integration` will be: steps 1-3 and 7-9 are the navigation
/// machinery's (`create_browsing_context_and_document`: the browsing
/// context in the node document's navigable, its realm, Window and initial
/// about:blank document, `container` the navigable's container); step 12
/// here - the navigable's initial session history entry, at its
/// traversable's current step. Steps 4-5, the target name, are the
/// container's to set (an iframe's from its name attribute or `name`
/// setter). False when the node document has no navigable to be the parent
/// or creation failed.
///
/// A container whose earlier navigable was destroyed (`state` discarded)
/// retires that one's realm first (IFrameIntegration.retireRealmContext).
pub fn createChildNavigable(container: *runtime.Instance, integration: *IFrameIntegration) bool {
    const impl = implementation.get() orelse return false;
    if (!impl.create_browsing_context_and_document(container, integration)) return false;
    // Step 12: "Append the following session history traversal steps to
    // traversable: ... [insert historyEntry into the navigable's session
    // history entries] ... Update for navigable creation/destruction given
    // traversable."
    //
    // Deviation, stated (golden rule 2, integrator 2026-10-28): the entry is
    // inserted now, not in the queued steps. It adds no used step - it sits
    // at the step its parent's document began at - so no traversal's
    // endpoint can see it, and the new document's History length is the
    // joint one at once, as in Chrome 156, Firefox 158 and Safari 27, where
    // the spec has it read 1 until the queued update's step 18 (the
    // integrator's probe, lane nav2's worktree tmp/probes/nav3-creation-length/:
    // a new iframe's history.length is the joint length synchronously, in a
    // microtask and in a task, with and without src=about:blank). The update
    // itself is queued as the spec says.
    if (integration.browsing_context) |bc| {
        _ = bc.ensureHistoryEntries(&historyDocumentInfo) catch {};
        html_core.navigation.apply_history_step.updateForNavigableCreationDestruction(bc.getTop());
    }
    return true;
}

/// BrowsingContext.ensureHistoryEntries's `info_of`: a document's URL and
/// origin, serialized, owned by `allocator` - "about:blank" for a document
/// with no URL, "null" for one with no window.
fn historyDocumentInfo(document: *anyopaque, allocator: std.mem.Allocator) anyerror!joint_history.DocumentInfo {
    const doc: *runtime.Instance = @ptrCast(@alignCast(document));
    const url: []u8 = blk: {
        const raw = interfaces.Document.get_URL(doc) catch break :blk try allocator.dupe(u8, "about:blank");
        defer doc.ctx.allocator.free(raw);
        break :blk try allocator.dupe(u8, if (raw.len == 0) "about:blank" else raw);
    };
    errdefer allocator.free(url);
    const origin: []u8 = blk: {
        const window = (interfaces.Document.get_defaultView(doc) catch null) orelse break :blk try allocator.dupe(u8, "null");
        const serialized = interfaces.Window.get_origin(window) catch break :blk try allocator.dupe(u8, "null");
        defer window.ctx.allocator.free(serialized);
        break :blk try allocator.dupe(u8, serialized);
    };
    return .{ .url = url, .origin = origin };
}

/// HTML "destroy a child navigable" given `container`, whose content
/// navigable is `integration`'s: its documents and their descendants'
/// unloaded and destroyed, its session history entries gone, its browsing
/// context discarded - it leaves its parent, `window.length` reflects that
/// at once - and its realm ended from a task. Run when the container is
/// removed from its document, and when an object or embed element stops
/// representing its navigable.
///
/// Deviation, stated: before "destroy a child navigable" runs, the frame's
/// document and its descendants are unloaded - pagehide and unload fire at
/// each, children first - as Chrome, Firefox and Safari all do when an
/// iframe is removed. HTML's "destroy a child navigable" does not unload,
/// and WPT's dom/nodes/insertion-removing-steps/insertion-removing-steps-iframe
/// removal subtests, which assert it, fail in all three browsers; pages
/// rely on the browsers' order (fetch/api/cors/cors-keepalive's "in unload"
/// posts to its parent from the frame's unload handler).
pub fn destroyChildNavigable(container: *runtime.Instance, integration: *IFrameIntegration) void {
    // Step 4: "Inform the navigation API about child navigable destruction
    // given navigable" - before the unload below, which destroys the
    // documents it unloads (unload step 20: a removed frame's document is not
    // salvageable): its navigateerror, its navigate event's abort and its
    // traversals' rejections reach listeners while the frame's document is
    // still fully active, as the spec's step 4 runs before step 5 destroys
    // it. Blink's order too: LocalFrame::DetachImpl stops the loaders -
    // FrameLoader::StopAllLoaders, which informs the navigation API of the
    // canceled navigation - before FrameLoader::DetachDocument dispatches
    // unload (navigation-api/navigate-event/signal-abort-detach-in-
    // onnavigate.html and navigation-methods/traverseTo-detach-between-
    // navigate-and-navigatesuccess.html: Chrome 157 and Firefox 160 pass
    // both, Safari 27.2 the first).
    if (integration.state != .discarded) {
        if (integration.browsing_context) |bc| {
            if (bc.getActiveWindow()) |window| navigation_api.informAboutChildNavigableDestruction(@ptrCast(@alignCast(window)));
        }
    }
    if (integration.state != .discarded) {
        if (activeDocumentOf(integration)) |active| {
            var documents = inclusiveDescendantDocuments(active, integration.allocator);
            defer documents.deinit(integration.allocator);
            var i = documents.items.len;
            while (i > 0) {
                i -= 1;
                const entry = documents.items[i];
                if (runtime.SlabAllocator.generationOf(entry.document) != entry.generation) continue;
                // A navigable inside the frame goes with it, and so does its
                // navigation in flight: left ongoing, it committed later - a
                // document made, and its script run, in a navigable already
                // destroyed, and a service worker client made for a realm
                // whose unloading cleanup had run, which nothing ever ended
                // (navigation-during-beforeunload.html subtest 3). The frame's
                // own navigation ends below (onRemovedFromDocument), as a
                // navigation's unload abandons the old document's
                // descendants' (HTMLIFrameElement unloadDocumentTree). Blink
                // stops them all: LocalFrame::DetachImpl calls
                // loader_.StopAllLoaders() and then DetachChildren(), which
                // detaches each child frame the same way.
                if (entry.browsing_context) |child_bc| {
                    if (integrationOf(child_bc)) |child| {
                        if (child != integration) child.abandonNavigations();
                    }
                }
                document_lifecycle.unload(entry.document);
            }
        }
    }
    // The documents of the frame and of every frame in it are destroyed:
    // their windows' timers and animation frames end here, though the
    // contexts live on while script holds the windows.
    if (integration.state != .discarded) {
        if (integration.browsing_context) |bc| destroyWindowDocuments(bc, .discarded);
    }
    // Its entries, and its descendants', leave the traversable's history.
    if (integration.browsing_context) |bc| {
        if (bc.getTop().joint_history) |history| {
            // The Browser's allocator, read once: the walk below can end
            // navigables, and the list outlives none of them.
            const allocator = bc.allocator;
            var tree: std.ArrayListUnmanaged(*BrowsingContext) = .empty;
            defer tree.deinit(allocator);
            bc.collectDescendants(allocator, &tree) catch {};
            for (tree.items) |gone| history.removeNavigable(gone.id);
            // A traversal waiting on one of them no longer does (lane nav2
            // C1: the queue's liveness when a navigable goes).
            if (bc.navigables) |navigables| {
                const top_id = bc.getTop().id;
                for (tree.items) |gone| html_core.navigation.traversal_queue.TraversalQueue.navigableGone(navigables, top_id, gone.id);
            }
            // Step 9: "Append the following session history traversal steps
            // to traversable: Update for navigable creation/destruction given
            // traversable" - the used step and the current step (its step 20)
            // move there. The other documents' History length is written at
            // once (JointHistory.removeNavigable states why).
            html_core.navigation.apply_history_step.updateForNavigableCreationDestruction(bc.getTop());
        }
    }
    // Step 5: "destroy a document and its descendants" given its active
    // document - children first.
    if (activeDocumentOf(integration)) |active| {
        var documents = inclusiveDescendantDocuments(active, integration.allocator);
        defer documents.deinit(integration.allocator);
        var i = documents.items.len;
        while (i > 0) {
            i -= 1;
            const entry = documents.items[i];
            if (runtime.SlabAllocator.generationOf(entry.document) != entry.generation) continue;
            document_lifecycle.destroy(entry.document);
        }
    }
    // The navigable and every navigable inside it are gone - unloaded, their
    // documents destroyed: the Browser's navigation observer hears it,
    // children first (CDP frameDetached).
    if (integration.browsing_context) |bc| reportDestroyedTree(bc);
    // Its realm ends at a task of its own.
    if (integration.state != .discarded) queueRemovedFrameRealmEnd(container, integration);
    integration.onRemovedFromDocument();
    // Navigation and resources in an already-ready, document.open-created
    // stream both delay the parent. There is no content navigable now.
    if (interfaces.Node.get_ownerDocument(container) catch null) |document| document_lifecycle.loadDelayMayHaveEnded(document);
}

/// html_core.navigation.observer `navigable_destroyed` for `bc` and every
/// navigable inside it, children first.
fn reportDestroyedTree(bc: *BrowsingContext) void {
    const navigables = bc.navigables orelse return;
    if (navigables.observer == null) return;
    // The Browser's allocator, read once: the walk below can end
    // navigables, and the list outlives none of them.
    const allocator = bc.allocator;
    var tree: std.ArrayListUnmanaged(*BrowsingContext) = .empty;
    defer tree.deinit(allocator);
    // collectDescendants lists `bc` itself first: each navigable once.
    bc.collectDescendants(allocator, &tree) catch {};
    var i = tree.items.len;
    while (i > 0) {
        i -= 1;
        html_core.navigation.observer.notify(navigables, .{ .navigable_id = tree.items[i].id, .event = .navigable_destroyed });
    }
}

/// HTML "destroy a child navigable", for the documents: the active
/// documents of `bc`'s navigable and of every navigable inside it are
/// destroyed, so their windows' timers and animation frames end
/// (dom.window_documents) - though their realms live on for as long as
/// script holds the windows.
///
/// `fate` is what becomes of `bc`'s own window: `.kept_for_next_document`
/// when the navigation that unloads its document gives the next document
/// the same Window (HTML "create and initialize a Document object" step 6),
/// so only the document's cleanup steps run for it and its global's
/// teardown waits for the global's end (dom.unloading_cleanup). The windows
/// of the navigables inside it are always discarded with their documents.
pub fn destroyWindowDocuments(bc: *BrowsingContext, fate: window_documents.WindowFate) void {
    // The Browser's allocator, read once: the walk below can end
    // navigables, and the list outlives none of them.
    const allocator = bc.allocator;
    var tree: std.ArrayListUnmanaged(*BrowsingContext) = .empty;
    defer tree.deinit(allocator);
    tree.append(allocator, bc) catch return;
    bc.collectDescendants(allocator, &tree) catch {};
    for (tree.items) |navigable| {
        const window: *runtime.Instance = @ptrCast(@alignCast(navigable.getActiveWindow() orelse continue));
        // A document its unload kept for the back/forward cache is not
        // destroyed (unload step 20): its unload step 18 runs only the store
        // steps - an open WebSocket is failed - and the other unloading
        // document cleanup steps run when the cache lets it go (its realm's
        // end). Stated deviation from HTML, which runs every cleanup step at
        // every unload: Blink runs them at ExecutionContext::ContextDestroyed,
        // when the document is destroyed and never when it is frozen into
        // the cache, and WebKit keeps the page's objects alive in its
        // CachedFrame (history/CachedFrame.cpp) until it leaves the cache.
        if (navigable.getActiveDocument()) |active| {
            if (@import("bfcache.zig").isKept(@ptrCast(@alignCast(active)))) {
                @import("bfcache.zig").runStoreSteps(window.ctx);
                continue;
            }
        }
        // "Destroy a document" step 2, "abort a document" step 2: the
        // fetches its script started are canceled, firing nothing.
        document_fetches.abortAll(window.ctx);
        if (navigable == bc and fate == .kept_for_next_document) {
            window_documents.documentReplaced(window.ctx);
        } else window_documents.destroyed(window.ctx);
    }
}

/// HTML "close a top-level traversable" -> "destroy a top-level traversable"
/// step 2, at a Browser's end, for `bc` - its active top-level browsing
/// context: "destroy a document and its descendants" for its active
/// document. Each descendant navigable's document is destroyed - "destroy a
/// document": step 2, "abort a document", cancels the fetches it started,
/// firing nothing (dom.document_fetches), and step 5 runs its unloading
/// document cleanup steps (dom.window_documents) - and the top-level
/// document's fetches are aborted the same way; its cleanup steps are its
/// page's end (the browser Context's deinit runs them before its realm
/// ends). The browser layer's realm teardown ended an iframe's realm without
/// this, so an <img> whose update was in flight in a frame document kept its
/// counted hold on the element past every realm's end (tests/html/
/// wr7_browser_end_destroys_documents_test.zig).
///
/// Order: each navigable's own document before its children's, as
/// `destroyWindowDocuments` does. HTML destroys a document's children first
/// ("wait until numberDestroyed equals childNavigables's size", then
/// "destroy document"); Blink's LocalFrame::DetachImpl stops the frame's own
/// loaders (loader_.StopAllLoaders()) before DetachChildren(), Gecko's
/// nsDocShell::Destroy stops its own loads (Stop) before destroying its
/// children, and WebKit's FrameLoader::detachFromParent stops all loaders
/// first too - the browsers agree, so their order (golden rule 2). No event
/// fires and no script runs in either order: the abort is "firing nothing".
pub fn destroyDocumentsAtBrowserEnd(bc: *BrowsingContext) void {
    // The Browser's allocator, read once: the walk below can end
    // navigables, and the list outlives none of them.
    const allocator = bc.allocator;
    var tree: std.ArrayListUnmanaged(*BrowsingContext) = .empty;
    defer tree.deinit(allocator);
    tree.append(allocator, bc) catch return;
    bc.collectDescendants(allocator, &tree) catch {};
    for (tree.items) |navigable| {
        const window: *runtime.Instance = @ptrCast(@alignCast(navigable.getActiveWindow() orelse continue));
        // A document the back/forward cache keeps: as destroyWindowDocuments.
        if (navigable.getActiveDocument()) |active| {
            if (@import("bfcache.zig").isKept(@ptrCast(@alignCast(active)))) continue;
        }
        // "Destroy a document" step 2: "abort a document".
        document_fetches.abortAll(window.ctx);
        // Step 5 for a descendant's document; the top-level one's are its
        // page's end.
        if (navigable != bc) window_documents.destroyed(window.ctx);
    }
}

/// HTML "destroy a child navigable", for the realm: a navigable whose
/// container goes takes its realm with it, and the realm ends at a task
/// queued here - never with the frame's own script on the stack (a frame
/// can remove its own container), and never at whatever point the collector
/// frees the removed element, which is when it used to end:
/// html/browsers/the-window-object/self-et-al.window.js read anything from 0
/// to 7 of 8 by when that happened. Blink ends it in
/// LocalWindowProxy::DisposeContext(kFrameIsDetached), which leaves the
/// global attached (engine.WindowRealmEnd.navigable_destroyed).
///
/// The container hands the realm over (`context_cleanup_data`), so neither
/// its collection nor an insertion that makes a new navigable ends or
/// retires it again. A task its loop drops needs nothing: the loop goes as
/// its page ends, and the page's realm ends its frames' realms first.
///
/// The realm does not end with this task (engine.WindowRealmEnd
/// .navigable_destroyed): its script activity stops, and its Window lives on
/// for as long as script holds its WindowProxy - `closed` reads true (its
/// browsing context is discarded), `document` answers - as the spec says and
/// Chrome, Edge and Firefox do (crane/fl-removed-frame-window-survives-gc.html).
/// The engine ends it once the collector takes it, or with its page.
///
/// The navigable's RETIRED realms - Windows its earlier navigations replaced
/// (IFrameIntegration.retired_realms) - end from tasks queued here too: the
/// whole navigable is destroyed. Left to the integration, they ended with the
/// element, which a removed element meets when the collector frees it - inside
/// V8's first-pass weak callback, where no engine call may be made: a wrapper
/// of the retired realm that died in the same collection had been zapped,
/// and the realm's end read it (fetch/origin/assorted.window.js, SIGSEGV in
/// v8::Value::IsProxy; crane/c4-removed-frame-retired-realm-gc.html).
///
/// A navigation destroys navigables too: "destroy a document and its
/// descendants" for the document it replaces destroys that document's child
/// navigables, whose containers stay in the destroyed document - and the
/// collector frees them with it, later. The navigation hands each one's realm
/// over here as the removal does (HTMLIFrameElement destroyChildNavigables):
/// left with its container, the realm ended when the collector freed the
/// <iframe> element, and a Window script still held through its WindowProxy
/// was freed then (lane flk4: event-listeners.window.js's "active but not
/// fully active document" subtest threw "Illegal invocation" 1 run in 11).
/// The task detaches the realm only if nothing has (engine.detachWindowRealm):
/// a navigation that replaces the parent's Window detaches the parent's realm
/// - and every frame realm under it - first, before this task runs; one that
/// keeps the parent's Window (from its initial about:blank) detaches nothing,
/// and the frame's realm, never detached, was never collected either
/// (crane/flk4-navigated-frame-window-survives-gc.html).
pub fn queueRemovedFrameRealmEnd(container: *runtime.Instance, integration: *IFrameIntegration) void {
    const loop = container.ctx.getOptionalEventLoop() orelse return;
    // Every retired realm here was retired with the navigation machinery's
    // `retired_realm_destroy`, whose only input is the realm.
    for (integration.retired_realms.items) |retired| {
        loop.queueTask(.{ .callback = endRetiredRealm, .context = retired.data, .drop = null, .source = .internal });
    }
    integration.retired_realms.clearRetainingCapacity();
    const data = integration.context_cleanup_data orelse return;
    integration.context_cleanup_data = null;
    loop.queueTask(.{ .callback = endRemovedFrameRealm, .context = data, .drop = null, .source = .internal });
}

/// Detached, unless its parent's detach took it first - a navigation of the
/// parent's navigable after the removal, before this task - when it is left
/// as it is: `destroyWindowRealm` here ENDED a detached realm, freeing the
/// Window of a WindowProxy script may still hold.
fn endRemovedFrameRealm(data: ?*anyopaque) void {
    engine.detachWindowRealm(@ptrCast(@alignCast(data.?)));
}

/// A retired realm of a destroyed navigable: its WindowProxy went on to a
/// later realm, so nothing reaches its Window through it any more - it ends
/// as a navigation's old realm does.
fn endRetiredRealm(data: ?*anyopaque) void {
    engine.destroyWindowRealm(@ptrCast(@alignCast(data.?)), .global_detached);
}

/// The navigable's active document, as its browsing context records it.
fn activeDocumentOf(integration: *IFrameIntegration) ?*runtime.Instance {
    const browsing_context = integration.browsing_context orelse return null;
    const document = browsing_context.getActiveDocument() orelse return null;
    return @ptrCast(@alignCast(document));
}

/// One of a document's document-tree child navigables: a navigable
/// container in the document and its content navigable's browsing context.
pub const ChildNavigable = struct {
    container: *runtime.Instance,
    browsing_context: *BrowsingContext,
};

/// `document`'s document-tree child navigables, in its containers' tree
/// order: each navigable container element in `document` (iframe, frame,
/// object, embed) whose content navigable is a child of `document`'s
/// navigable - matched by the navigable's container. None when `document`
/// has no navigable (no window, or one a navigation replaced).
pub fn childNavigablesOf(document: *runtime.Instance, allocator: std.mem.Allocator) std.ArrayListUnmanaged(ChildNavigable) {
    var out: std.ArrayListUnmanaged(ChildNavigable) = .empty;
    const window = (interfaces.Document.get_defaultView(document) catch null) orelse return out;
    const navigable = @import("browser_state.zig").browsingContextOf(window) orelse return out;
    if (navigable.children.items.len == 0) return out;
    const root = instance_bridge.getNodeBase(document) orelse return out;
    collectContainers(navigable, root, &out, allocator, 0);
    return out;
}

/// A Window's document-tree child navigables as window.length and window[i]
/// count them: `document`'s (childNavigablesOf - membership, shadow trees
/// excluded), in the order `navigable`'s children were inserted - `navigable`
/// the Window's navigable, `document` its associated Document. Shared by
/// Window's length and indexed getter and the engine adapter's indexed
/// interceptor, which makes a child Window script has not asked for yet.
///
/// Golden rule 2 (Codex row 81 Q15, 2026-10-19): step 3's tree-order wording
/// arrived with the navigables cleanup (whatwg/html#1336, 2022), with no
/// browser adoption or demonstrated lag. WPT indexed-browsing-contexts-01
/// still asserts "The child browsing contexts must be sorted in the order
/// that their containers were inserted into the Document." Aligned stable
/// Chrome 6244643405824000, Firefox 6213611998674944 and Safari
/// 6209999629189120 all pass it. Re-check if the spec or test changes. Like
/// WebKit FrameTree::scopedChild, filter membership while preserving the
/// parent's frame-list order. Reorder in place; no new holder or list.
///
/// The list is the navigable's children, in that order, whose containers
/// are in `document`'s document tree - found from each child's container,
/// up its ancestors to `document`, not by walking `document` for
/// containers: Blink's DOMWindow::length() reads FrameTree::
/// ScopedChildCount(), its scoped children counted, and ad scripts read
/// window.length and frames[i] often (GitHub #119, [ruling load119-8]:
/// 2.7% of theguardian.com's window agent in the walk). The answers through
/// moves, shadow roots, removals and disconnected subtrees are pinned
/// (tests/html/load119_window_length_test.zig).
pub fn documentTreeChildNavigables(navigable: *BrowsingContext, document: *runtime.Instance, allocator: std.mem.Allocator) std.ArrayListUnmanaged(ChildNavigable) {
    var out: std.ArrayListUnmanaged(ChildNavigable) = .empty;
    // childNavigablesOf's own test: `document` is the active document of
    // `navigable`'s Window.
    const window = (interfaces.Document.get_defaultView(document) catch null) orelse return out;
    const own = @import("browser_state.zig").browsingContextOf(window) orelse return out;
    if (own.children.items.len == 0) return out;
    const root = instance_bridge.getNodeBase(document) orelse return out;
    for (navigable.children.items) |child| {
        // Only `document`'s own navigable's children are its child
        // navigables (childNavigablesOf matches against them).
        if (!containsChild(own, child)) continue;
        const ptr = child.container orelse continue;
        const node = instance_bridge.getNodeBase(@ptrCast(@alignCast(ptr))) orelse continue;
        if (node.node_type != 1 or !node.is_connected or !isContainerName(node.nodeName())) continue;
        if (!inDocumentTree(node, root)) continue;
        out.append(allocator, .{ .container = @ptrCast(@alignCast(ptr)), .browsing_context = child }) catch return out;
    }
    return out;
}

fn containsChild(navigable: *BrowsingContext, child: *BrowsingContext) bool {
    for (navigable.children.items) |c| if (c == child) return true;
    return false;
}

/// Whether `node` is in the document tree whose root is `root`: its
/// ancestors reach `root` with no shadow root between (a shadow root's
/// parent is null, so its tree's root is the shadow root itself).
fn inDocumentTree(node: *NodeBase, root: *NodeBase) bool {
    var at = node;
    var depth: usize = 0;
    while (at.parent_node) |parent| : (depth += 1) {
        if (depth > 4096) return false;
        at = parent;
    }
    return at == root;
}

/// `document`'s child navigables in every tree of it: HTML "descendant
/// navigables" step 2's "all shadow-including descendants of document that
/// are navigable containers, in shadow-including tree order", each with its
/// content navigable's browsing context - matched, as `childNavigablesOf`
/// matches, by the navigable's container among `document`'s navigable's
/// children. A frame in a shadow tree is a child navigable of its container
/// document's navigable like any other (its parent is the container's node
/// navigable); only "document-tree child navigables" - window.length and
/// window[i], `childNavigablesOf` - leave shadow trees out. Blink's frame
/// tree holds every subframe whatever tree its owner is in, and its
/// ChildFrameDisconnector::CollectFrameOwners recurses into each element's
/// shadow root (third_party/blink/renderer/core/dom/child_frame_disconnector.cc);
/// Gecko's docshell tree holds every child docshell (nsDocShell::DestroyChildren).
/// None when `document` has no navigable (no window, or one a navigation
/// replaced).
pub fn childNavigablesInAllTreesOf(document: *runtime.Instance, allocator: std.mem.Allocator) std.ArrayListUnmanaged(ChildNavigable) {
    var out: std.ArrayListUnmanaged(ChildNavigable) = .empty;
    const window = (interfaces.Document.get_defaultView(document) catch null) orelse return out;
    const navigable = @import("browser_state.zig").browsingContextOf(window) orelse return out;
    const children = navigable.children.items.len;
    if (children == 0) return out;
    const root = instance_bridge.getNodeBase(document) orelse return out;
    // A loop over the links (tree_helpers.ShadowIncludingWalk), no native
    // frame per level; it ends once every child navigable is found.
    var walk = tree_helpers.ShadowIncludingWalk.init(root);
    while (walk.next()) |node| {
        if (node.node_type != 1 or !isContainerName(node.nodeName())) continue;
        const ptr = instance_bridge.getInstance(node) orelse continue;
        for (navigable.children.items) |bc| {
            if (bc.container != ptr) continue;
            out.append(allocator, .{ .container = @ptrCast(@alignCast(ptr)), .browsing_context = bc }) catch return out;
            break;
        }
        if (out.items.len == children) break;
    }
    return out;
}

fn collectContainers(navigable: *BrowsingContext, node: *NodeBase, out: *std.ArrayListUnmanaged(ChildNavigable), allocator: std.mem.Allocator, depth: usize) void {
    if (depth > 512) return;
    var child_walk = node.children();
    while (child_walk.next()) |child| {
        if (child.node_type == 1 and isContainerName(child.nodeName())) {
            if (instance_bridge.getInstance(child)) |ptr| {
                for (navigable.children.items) |bc| {
                    if (bc.container == ptr) {
                        out.append(allocator, .{ .container = @ptrCast(@alignCast(ptr)), .browsing_context = bc }) catch return;
                        break;
                    }
                }
            }
        }
        collectContainers(navigable, child, out, allocator, depth + 1);
    }
}

/// A document of `inclusiveDescendantDocuments`.
pub const DocumentEntry = struct {
    document: *runtime.Instance,
    generation: u64,
    /// The navigable whose active document this is; null for the root.
    browsing_context: ?*BrowsingContext,
};

/// `document` and the active documents of its descendant navigables, parents
/// first - HTML "inclusive descendant navigables" by their active documents.
/// Each is held with its slab generation, since script runs between the
/// collection and the use.
///
/// Shadow-including, as HTML's "descendant navigables" is: each document's
/// child navigables in every tree of it (`childNavigablesInAllTreesOf`), so a
/// frame in a shadow tree, and every frame inside one, is unloaded and
/// destroyed with its page, kept and shown again with it by the back/forward
/// cache, asked about beforeunload, aborted, found by name. The walk once
/// used the document-tree child navigables, and a page's frames in shadow
/// trees never heard pagehide or unload, came back from the cache with their
/// timers cleared, and their documents were never destroyed (lane unload1,
/// GitHub #121; tests/html/unload1_shadow_frames_test.zig).
pub fn inclusiveDescendantDocuments(document: *runtime.Instance, allocator: std.mem.Allocator) std.ArrayListUnmanaged(DocumentEntry) {
    var out: std.ArrayListUnmanaged(DocumentEntry) = .empty;
    out.append(allocator, .{ .document = document, .generation = runtime.SlabAllocator.generationOf(document), .browsing_context = null }) catch return out;
    var index: usize = 0;
    while (index < out.items.len and out.items.len < 256) : (index += 1) {
        const parent = out.items[index].document;
        var children = childNavigablesInAllTreesOf(parent, allocator);
        defer children.deinit(allocator);
        for (children.items) |child| {
            const child_document: *runtime.Instance = @ptrCast(@alignCast(child.browsing_context.getActiveDocument() orelse continue));
            out.append(allocator, .{
                .document = child_document,
                .generation = runtime.SlabAllocator.generationOf(child_document),
                .browsing_context = child.browsing_context,
            }) catch break;
        }
    }
    return out;
}

/// HTML "content window": the content navigable's active WindowProxy - the
/// Window of its realm - or null when the container has none.
pub fn contentWindow(integration: *IFrameIntegration) ?*runtime.Instance {
    if (integration.state == .discarded) return null;
    if (!integration.hasRealmContext()) return null;
    const realm: runtime.Context = @ptrCast(@alignCast(integration.runtime_context orelse return null));
    const record = realm.getRealm() orelse return null;
    const global: *runtime.Instance = @ptrCast(@alignCast(record.global_object orelse return null));
    if (global.stateAs(interfaces.Window.State) == null) return null;
    return global;
}

/// HTML "content document": the content navigable's active document if
/// its origin is same origin-domain with the container's node document's
/// origin; otherwise null. Both documents are already known, so their
/// origins are read through dom.document_origin - the records, whose
/// identity and domains decide - never the security-checked Window.document
/// getter. An inherited document on either side - an about:blank or srcdoc
/// content document, or a container document that is one - holds its
/// creator's record, and so its creator's domain.
pub fn contentDocument(integration: *IFrameIntegration, container_document: *runtime.Instance) ?*runtime.Instance {
    if (integration.state == .discarded) return null;
    const document = activeDocumentOf(integration) orelse return null;
    if (document == container_document) return document;
    const document_origin = @import("document_origin.zig");
    const container_record = document_origin.record(container_document);
    const record = document_origin.record(document);
    // Step 1 of same origin-domain: one origin on both sides - the content
    // document inherited the container document's.
    if (container_record != null and container_record == record) return document;
    const container_domain = if (container_record) |r| r.domain else null;
    const document_domain = if (record) |r| r.domain else null;
    // Step 2.2: with both domains null, same origin-domain is exactly same
    // origin. In the original container document, the navigation's origins
    // answer that without any allocating URL/origin getter on the common
    // access path.
    if (container_domain == null and document_domain == null) {
        const context = integration.browsing_context orelse return null;
        if (context.parent) |parent| {
            if (parent.getActiveDocument() == @as(*anyopaque, @ptrCast(container_document))) {
                return if (integration.isContentDocumentAccessible(integration.container_origin)) document else null;
            }
        }
    }
    const container_window = (interfaces.Document.get_defaultView(container_document) catch null) orelse return null;
    const window = (interfaces.Document.get_defaultView(document) catch null) orelse return null;
    const container_origin = interfaces.Window.get_origin(container_window) catch return null;
    defer container_window.ctx.allocator.free(container_origin);
    const origin = interfaces.Window.get_origin(window) catch return null;
    defer window.ctx.allocator.free(origin);
    const origin_record = @import("origin_record.zig");
    if (!origin_record.sameOriginDomain(
        .{ .serialized = container_origin, .record = container_record },
        .{ .serialized = origin, .record = record },
    )) return null;
    return document;
}

/// A navigable container's kind - its local name, which "create navigation
/// params by fetching" step 10 makes the navigation request's destination
/// and, for a navigation its container document started, its initiator
/// type.
pub const ContainerKind = enum { iframe, frame, object, embed };

/// The kind of navigable container `container` is; null for an element that
/// is none.
pub fn containerKind(container: *runtime.Instance) ?ContainerKind {
    if (container.stateAs(interfaces.HTMLIFrameElement.State) != null) return .iframe;
    if (container.stateAs(interfaces.HTMLObjectElement.State) != null) return .object;
    if (container.stateAs(interfaces.HTMLEmbedElement.State) != null) return .embed;
    if (container.stateAs(interfaces.HTMLFrameElement.State) != null) return .frame;
    return null;
}

/// HTML "completely finish loading" step 5 for a navigable container that is
/// not an iframe - an object or embed element: "queue an element task on the
/// DOM manipulation task source given container to fire an event named load
/// at container" (the caller is that task) - and with that its navigable's
/// navigation no longer delays its node document's load event. As for an
/// iframe's load event steps, the delay ends before the event and the
/// document hears of it after: a load handler that navigates the navigable
/// again delays the document further.
pub fn containerLoadEventSteps(container: *runtime.Instance, integration: *IFrameIntegration) void {
    const was_delaying = integration.delaying_load;
    integration.delaying_load = false;
    const generation = runtime.SlabAllocator.generationOf(container);
    fireSimpleEvent(container, "load");
    // The handlers may have taken the element away.
    if (!was_delaying or runtime.SlabAllocator.generationOf(container) != generation) return;
    const document = (interfaces.Node.get_ownerDocument(container) catch null) orelse return;
    document_lifecycle.loadDelayMayHaveEnded(document);
}

/// DOM "fire an event" named `event_type` at `target`: an Event made in its
/// relevant realm, not bubbling, not cancelable, trusted.
pub fn fireSimpleEvent(target: *runtime.Instance, event_type: []const u8) void {
    const event = interfaces.Event.call_constructor(
        target.ctx,
        runtime.DOMString.initInterned(event_type),
        webidl.Opt(dictionaries.EventInit).passed(.{ .bubbles = false, .cancelable = false, .composed = false }),
    ) catch return;
    // Not `defer deinit`: a listener can keep the event, and its wrapper
    // then owns it.
    const generation = runtime.SlabAllocator.generationOf(event);
    defer event.releaseIfUnwrapped(generation);
    _ = fire_event.dispatchTrusted(target, event) catch {};
}

/// Parse a serialized origin ("http://host:port", "null") into an Origin:
/// an opaque one for "null" or anything that is not http(s).
pub fn parseOriginFromString(origin_str: []const u8) Origin {
    if (std.mem.eql(u8, origin_str, "null")) return Origin.createOpaque();
    const schemes = [_]struct { prefix: []const u8, scheme: []const u8, port: u16 }{
        .{ .prefix = "http://", .scheme = "http", .port = 80 },
        .{ .prefix = "https://", .scheme = "https", .port = 443 },
    };
    for (schemes) |s| {
        if (!std.mem.startsWith(u8, origin_str, s.prefix)) continue;
        const rest = origin_str[s.prefix.len..];
        const host_port_end = std.mem.indexOf(u8, rest, "/") orelse rest.len;
        const host_port = rest[0..host_port_end];
        if (std.mem.lastIndexOf(u8, host_port, ":")) |colon_idx| {
            const port = std.fmt.parseInt(u16, host_port[colon_idx + 1 ..], 10) catch s.port;
            return Origin.init(s.scheme, host_port[0..colon_idx], port);
        }
        return Origin.init(s.scheme, host_port, s.port);
    }
    return Origin.createOpaque();
}

/// A container's content navigable is going with its element: deinit it and
/// return its block to the arena it came from - unless a navigation step is
/// running script with it in hand (`busy`), which then does it when done
/// (`deinit_pending`, see `destroyContentNavigable`).
pub fn releaseContentNavigable(integration: *IFrameIntegration) void {
    if (integration.busy > 0) {
        integration.deinit_pending = true;
    } else {
        destroyContentNavigable(integration);
    }
}

/// Deinit `integration` and return its block to the arena it came from
/// (`block_arena`: its container's Browser's runtime.ArenaAllocator, where
/// every container allocates its content navigable).
pub fn destroyContentNavigable(integration: *IFrameIntegration) void {
    const block_arena = integration.block_arena;
    integration.deinit();
    if (block_arena) |ptr| {
        const arena: *runtime.ArenaAllocator = @ptrCast(@alignCast(ptr));
        arena.destroy(IFrameIntegration, integration);
    }
}

test "without an installed implementation nothing navigates" {
    const override = implementation.overrideForTest(null);
    defer override.restore();
    // Never dereferenced: with no implementation nothing reads it.
    var element: runtime.Instance = undefined;
    navigateByTarget(&element, .{ .target = "", .url = "about:blank" });
    followHyperlink(&element, .activation);
    downloadHyperlink(&element, .activation);
    // No population starts.
    try std.testing.expect(!traverseNavigable(@ptrCast(&element), 1, "about:blank", null, 1, .{ .traversable_id = 1, .token = 1 }, false));
    // No commit continues.
    try std.testing.expect(!commitNavigation(@ptrCast(&element), 1, .{ .traversable_id = 1, .token = 1 }));
    try std.testing.expect(findByName(&element, "name") == null);
}

test "without an installed implementation no navigable integration is borrowed" {
    const override = implementation.overrideForTest(null);
    defer override.restore();
    // The absent hook must return null without reading the context.
    var context: BrowsingContext = undefined;
    try std.testing.expect(integrationOf(@ptrCast(&context)) == null);
}

test "a serialized origin parses back to the origin it names; anything else is opaque" {
    const http = parseOriginFromString("http://web-platform.test:8000");
    try std.testing.expect(!http.is_opaque);
    try std.testing.expectEqualStrings("http", http.scheme);
    try std.testing.expectEqualStrings("web-platform.test", http.host);
    try std.testing.expectEqual(@as(?u16, 8000), http.port);
    const https = parseOriginFromString("https://www1.web-platform.test");
    try std.testing.expectEqualStrings("https", https.scheme);
    try std.testing.expectEqual(@as(?u16, 443), https.port);
    try std.testing.expect(parseOriginFromString("null").is_opaque);
    try std.testing.expect(parseOriginFromString("blob:whatever").is_opaque);
}

test "navigable containers are iframe, frame, object and embed" {
    for ([_][]const u8{ "iframe", "IFRAME", "frame", "object", "embed" }) |name| try std.testing.expect(isContainerName(name));
    for ([_][]const u8{ "img", "video", "frameset", "objects" }) |name| try std.testing.expect(!isContainerName(name));
}
