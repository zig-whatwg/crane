//! Document Internal Algorithms
//!
//! Contains internal helper functions for Document manipulation that are NOT
//! defined in WebIDL and should NOT be called through impls.
//!
//! ## Architecture Note
//!
//! Per Golden Rule #12 and #13:
//! - External code MUST call through interfaces, NEVER directly call impls
//! - This module provides the internal algorithm implementations that impls delegate to
//!
//! ## Migration Status
//!
//! This module is part of the migration from src/webidl/impls/Document.zig
//! (see issue whatwg-wvruv). Functions are being progressively moved here
//! from Document.zig impl.
//!
//! Spec: https://dom.spec.whatwg.org/#interface-document

const std = @import("std");
const invariant = @import("invariant");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const csp = @import("csp");
const html_core = @import("html_core");
const Hook = @import("hook.zig").Hook;

// Document's state type (dom.document_state): the impl owns each Document's
// state and registers it in `Registry`; these algorithms read it there.
const document_state = @import("document_state.zig");
pub const InternalState = document_state.InternalState;
pub const DocType = document_state.DocType;
/// The document mode (DOM): "no-quirks", "quirks" or "limited-quirks".
pub const Mode = document_state.Mode;
/// A document's base URL kept parsed (dom.encoding_parse).
pub const ParsedBaseUrl = document_state.ParsedBaseUrl;
pub const SpeculationEagerness = @import("document_scripts.zig").SpeculationEagerness;

// =============================================================================
// FontFaceSource hook for WorkerGlobalScope
// =============================================================================
// lint-impls: hook for WorkerGlobalScope

pub const WorkerFontsGetter = *const fn (instance: *runtime.Instance) anyerror!?*runtime.Instance;

var worker_fonts_getter: Hook(?WorkerFontsGetter) = .init(null);

/// Installed by WorkerGlobalScope.installHooks() at process start.
pub fn installWorkerFonts(getter: WorkerFontsGetter) void {
    worker_fonts_getter.install(getter);
}

/// Return a WorkerGlobalScope's FontFaceSet, or null if `instance` is not a
/// WorkerGlobalScope.
pub fn workerFontsOf(instance: *runtime.Instance) anyerror!?*runtime.Instance {
    const getter = worker_fonts_getter.get() orelse return null;
    return getter(instance);
}

// =============================================================================
// Internal State Access
// =============================================================================

/// Get the internal state from a Document instance.
/// This is the canonical way to access Document's internal state.
pub fn getInternal(instance: *runtime.Instance) ?*InternalState {
    return document_state.Registry.get(instance);
}

// =============================================================================
// Document Type and Content Type Management
// =============================================================================

/// Set the document type (html or xml)
/// Used during document creation and initialization.
pub fn setDocumentType(instance: *runtime.Instance, doc_type: DocType) !void {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    internal.doc_type = doc_type;
}

/// Set the document's mode (DOM "document mode"): the HTML parser's "initial"
/// insertion mode sets it from the DOCTYPE, or to quirks without one.
pub fn setMode(instance: *runtime.Instance, mode: Mode) !void {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    internal.mode = mode;
}

/// The document's mode.
pub fn getMode(instance: *runtime.Instance) ?Mode {
    const internal = getInternal(instance) orelse return null;
    return internal.mode;
}

/// Set the document's encoding (DOM "encoding", what characterSet returns)
/// to the encoding named `name`, as the Encoding Standard spells it. HTML's
/// encoding sniffing algorithm sets it when a navigation's response is
/// decoded, and "change the encoding" when a meta element changes it.
pub fn setEncoding(instance: *runtime.Instance, name: []const u8) !void {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    const new = try runtime.DOMString.initDupe(internal.allocator, name);
    internal.encoding.deinit(internal.allocator);
    internal.encoding = new;
}

/// Intersection Observer's IntersectionObserverTaskQueued flag of the
/// document `instance` (false for an instance with no Document state).
pub fn intersectionObserverTaskQueued(instance: *runtime.Instance) bool {
    const internal = getInternal(instance) orelse return false;
    const rare = internal.rareData() orelse return false;
    return rare.intersection_observer_task_queued;
}

/// Set the document's IntersectionObserverTaskQueued flag ("queue an
/// intersection observer task" step 2; "notify intersection observers"
/// step 1), in its rare data (made to set it). Out of memory the flag stays
/// unset: the caller queues no task (`ensure` failed means nothing was
/// promised).
pub fn setIntersectionObserverTaskQueued(instance: *runtime.Instance, queued: bool) error{OutOfMemory}!void {
    const internal = getInternal(instance) orelse return;
    if (!queued) {
        const rare = internal.rareData() orelse return;
        rare.intersection_observer_task_queued = false;
        return;
    }
    const rare = try internal.ensureRareData(instance);
    rare.intersection_observer_task_queued = true;
}

/// Set the document's referrer (HTML "the document's referrer", what
/// document.referrer returns): the serialization of a navigation request's
/// referrer as main fetch left it ("create and initialize a Document object"
/// step 14), or of the creator's URL for a new browsing context's initial
/// about:blank ("create a new browsing context and document" step 19.1). A
/// copy, owned by the document; the empty string for none.
pub fn setReferrer(instance: *runtime.Instance, referrer: []const u8) !void {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    // Document deinit frees a non-empty referrer: the empty one stays the
    // static literal it starts as.
    const new: []const u8 = if (referrer.len == 0) "" else try internal.allocator.dupe(u8, referrer);
    if (internal.referrer.len > 0) internal.allocator.free(internal.referrer);
    internal.referrer = new;
}

/// The name of the document's encoding.
pub fn getEncoding(instance: *runtime.Instance) ?[]const u8 {
    const internal = getInternal(instance) orelse return null;
    return internal.encoding.asSlice();
}

/// HTML "set the frozen base URL": own a copy until the next base mutation
/// or document destruction. Null restores the live fallback base URL.
pub fn setFrozenBaseURL(instance: *runtime.Instance, url: ?[]const u8) !void {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    // Null where none was set needs no rare data.
    if (url == null and internal.rareData() == null) return;
    const rare = try internal.ensureRareData(instance);
    const copy = if (url) |value| try internal.allocator.dupe(u8, value) else null;
    if (rare.frozen_base_url) |old| internal.allocator.free(old);
    rare.frozen_base_url = copy;
}

/// Borrowed until a base mutation; an IDL getter copies the serialization.
pub fn getFrozenBaseURL(instance: *runtime.Instance) ?[]const u8 {
    const internal = getInternal(instance) orelse return null;
    const rare = internal.rareData() orelse return null;
    return rare.frozen_base_url;
}

/// DOM "clone a single node", Document step 2: set the copy's base URL
/// override - a copy owned until the document's end.
pub fn setBaseURLOverride(instance: *runtime.Instance, url: []const u8) !void {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    const rare = try internal.ensureRareData(instance);
    const copy = try internal.allocator.dupe(u8, url);
    if (rare.base_url_override) |old| internal.allocator.free(old);
    rare.base_url_override = copy;
}

/// The document's base URL override, or null. Borrowed.
pub fn getBaseURLOverride(instance: *runtime.Instance) ?[]const u8 {
    const internal = getInternal(instance) orelse return null;
    const rare = internal.rareData() orelse return null;
    return rare.base_url_override;
}

/// Set the content type (e.g., "text/html", "application/xml")
/// Used during document creation and initialization.
pub fn setContentType(instance: *runtime.Instance, content_type: []const u8) !void {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    const replacement = try runtime.DOMString.initDupe(internal.allocator, content_type);
    internal.content_type.deinit(internal.allocator);
    internal.content_type = replacement;
}

/// Get the content type.
/// Returns the MIME type of the document (e.g., "text/html", "application/xml").
pub fn getContentType(instance: *runtime.Instance) ?[]const u8 {
    const internal = getInternal(instance) orelse return null;
    return internal.content_type.asSlice();
}

/// Set the document's URL.
/// Per spec, this is set during document creation based on the relevant settings object.
pub fn setURL(instance: *runtime.Instance, url: []const u8) !void {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    // Free existing URL if allocated
    if (internal.url.len > 0) {
        internal.allocator.free(internal.url);
    }
    internal.url = try internal.allocator.dupe(u8, url);
}

/// Get the document's URL.
pub fn getURL(instance: *runtime.Instance) ?[]const u8 {
    const internal = getInternal(instance) orelse return null;
    return internal.url;
}

/// DOM: a document's URL, serialized - what `document.URL` copies. Borrowed
/// until the document's URL next changes; null when `instance` is not a
/// Document.
///
/// HTML "create and initialize a Document object": the document's URL is
/// the navigation's URL. The realm records that URL when the navigation
/// commits (context_manager.setDocumentUrl) and the parser never copies it
/// here, so a navigated window document's own URL stays unset: it is read
/// from its realm, live - an iframe's realm records a new URL on every
/// navigation, and history's URL updates write there too. A document no
/// window shows (createHTMLDocument, DOMParser) keeps its own URL, and is
/// "about:blank" unless stated otherwise (DOM).
pub fn documentURL(instance: *runtime.Instance) ?[]const u8 {
    const internal = getInternal(instance) orelse return null;
    if (internal.url.len == 0 and internal.default_view != null) {
        if (instance.ctx.documentUrl()) |url| if (url.len > 0) return url;
    }
    if (internal.url.len == 0) return "about:blank";
    return internal.url;
}

/// HTML "document base URL" of `document`, serialized and borrowed until a
/// base mutation, a change of the document's URL or of its about base URL;
/// null when `document` is not a Document. `Node.baseURI` copies it, and
/// dom.encoding_parse keeps it parsed (`InternalState.parsed_base_url`).
pub fn documentBaseURL(document: *runtime.Instance) ?[]const u8 {
    // Step 1: the first base[href]'s URL is frozen by its mutation steps,
    // not re-resolved against a later history URL.
    if (getFrozenBaseURL(document)) |frozen| return frozen;
    // Step 2: "If document's base URL override is non-null, then return
    // document's base URL override" - set when the document was cloned
    // (DOM "clone a single node", Document step 2; whatwg/dom#454:
    // Firefox 160 and Safari 27.2 pass dom/nodes/Document-cloneNode-*base-url*
    // at wpt.fyi 2358bd4835, Chrome 157 does not - golden rule 2, the
    // majority, which is also the spec).
    if (getBaseURLOverride(document)) |override| return override;
    // Step 3: the fallback base URL - step 1, an about:blank or iframe
    // srcdoc document's about base URL (its creator's base) when it has one,
    // and otherwise (step 2) the document's URL.
    const url = documentURL(document) orelse return null;
    return @import("document_lifecycle.zig").aboutFallbackBaseUrl(document) orelse url;
}

/// Get the document type (html or xml).
pub fn getDocumentType(instance: *runtime.Instance) ?DocType {
    const internal = getInternal(instance) orelse return null;
    return internal.doc_type;
}

/// Set the document element (the root <html> element).
pub fn setDocumentElement(instance: *runtime.Instance, element: ?*runtime.Instance) void {
    if (getInternal(instance)) |internal| {
        internal.document_element = element;
    }
}

/// Get the document element (the root <html> element).
pub fn getDocumentElement(instance: *runtime.Instance) ?*runtime.Instance {
    const internal = getInternal(instance) orelse return null;
    return internal.document_element;
}

/// Set the doctype node.
pub fn setDoctype(instance: *runtime.Instance, doctype: ?*runtime.Instance) void {
    if (getInternal(instance)) |internal| {
        internal.doctype = doctype;
    }
}

/// Get the doctype node.
/// The editing subsystem's editor state for `instance` (opaque here), or
/// null before its first editing command or for a node that is not a
/// Document with state. The Document frees it with itself (dom.editor_states).
pub fn editorState(instance: *runtime.Instance) ?*anyopaque {
    const internal = getInternal(instance) orelse return null;
    return internal.editor_state;
}

/// Give `instance` its editor state, made with the document's allocator;
/// false when `instance` is not a Document with state - the caller still
/// owns `state` then.
pub fn setEditorState(instance: *runtime.Instance, state: *anyopaque) bool {
    const internal = getInternal(instance) orelse return false;
    invariant.assert(internal.editor_state == null, @src());
    internal.editor_state = state;
    return true;
}

pub fn getDoctype(instance: *runtime.Instance) ?*runtime.Instance {
    const internal = getInternal(instance) orelse return null;
    return internal.doctype;
}

// =============================================================================
// Range and NodeIterator Registration
// =============================================================================

/// A document's live ranges, or its NodeIterators: a list the mutation
/// algorithms walk while a step's engine call may tear one of its entries
/// down, which removes it (live_range_list.zig). Walk it only through a
/// `LiveObjects.Walk`, never a slice.
pub const LiveObjects = @import("live_range_list.zig").LiveList(*runtime.Instance);

/// Register a live range with this document.
/// Spec: https://dom.spec.whatwg.org/#concept-live-range
pub fn registerRange(instance: *runtime.Instance, range: *runtime.Instance) !void {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    try internal.ranges.add(internal.allocator, range);
}

/// Unregister a live range from this document: the range's teardown, or its
/// move to another document's list. A walk of the list in progress - this
/// may run inside one - visits every range still on it.
pub fn unregisterRange(instance: *runtime.Instance, range: *runtime.Instance) void {
    const internal = getInternal(instance) orelse return;
    internal.ranges.remove(range);
}

/// This document's live ranges, for the live-range steps of the mutation
/// algorithms; null for an instance with no Document state.
pub fn liveRanges(instance: *runtime.Instance) ?*LiveObjects {
    const internal = getInternal(instance) orelse return null;
    return &internal.ranges;
}

/// Register a node iterator with this document.
pub fn registerNodeIterator(instance: *runtime.Instance, iterator: *runtime.Instance) !void {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    try internal.node_iterators.add(internal.allocator, iterator);
}

/// Unregister a node iterator from this document (its teardown), during a
/// walk of the list or not.
pub fn unregisterNodeIterator(instance: *runtime.Instance, iterator: *runtime.Instance) void {
    const internal = getInternal(instance) orelse return;
    internal.node_iterators.remove(iterator);
}

/// This document's NodeIterators, for the NodeIterator pre-removing steps.
pub fn nodeIterators(instance: *runtime.Instance) ?*LiveObjects {
    const internal = getInternal(instance) orelse return null;
    return &internal.node_iterators;
}

// =============================================================================
// Document Write / Parsing State Management (HTML Standard §8.4)
// =============================================================================

/// Get the current insertion point.
/// Spec: https://html.spec.whatwg.org/multipage/parsing.html#insertion-point
/// Returns null if parsing has finished or not started.
pub fn getInsertionPoint(instance: *runtime.Instance) ?usize {
    const internal = getInternal(instance) orelse return null;
    return internal.insertion_point;
}

/// Set the insertion point (called when parser starts/updates position).
pub fn setInsertionPoint(instance: *runtime.Instance, position: ?usize) void {
    if (getInternal(instance)) |internal| {
        internal.insertion_point = position;
    }
}

/// Clear the insertion point (called when parsing finishes).
pub fn clearInsertionPoint(instance: *runtime.Instance) void {
    if (getInternal(instance)) |internal| {
        internal.insertion_point = null;
    }
}

/// Check if parsing is currently active (insertion point is defined).
pub fn isParsingActive(instance: *runtime.Instance) bool {
    const internal = getInternal(instance) orelse return false;
    return internal.insertion_point != null;
}

/// Set the InputStreamManager for document.write() during parsing.
pub fn setInputStreamManager(instance: *runtime.Instance, manager: ?*html_core.parser.document_write.InputStreamManager) void {
    if (getInternal(instance)) |internal| {
        internal.input_stream_manager = manager;
    }
}

/// Get the InputStreamManager (for document.write() during parsing).
pub fn getInputStreamManager(instance: *runtime.Instance) ?*html_core.parser.document_write.InputStreamManager {
    const internal = getInternal(instance) orelse return null;
    return internal.input_stream_manager;
}

/// Increment throw-on-dynamic-markup-insertion counter.
/// Spec: https://html.spec.whatwg.org/multipage/dynamic-markup-insertion.html#throw-on-dynamic-markup-insertion-counter
pub fn incrementThrowOnDynamicMarkupInsertionCounter(instance: *runtime.Instance) void {
    if (getInternal(instance)) |internal| {
        internal.throw_on_dynamic_markup_insertion_counter += 1;
    }
}

/// Decrement throw-on-dynamic-markup-insertion counter.
pub fn decrementThrowOnDynamicMarkupInsertionCounter(instance: *runtime.Instance) void {
    if (getInternal(instance)) |internal| {
        if (internal.throw_on_dynamic_markup_insertion_counter > 0) {
            internal.throw_on_dynamic_markup_insertion_counter -= 1;
        }
    }
}

/// Increment unload counter.
/// Spec: https://html.spec.whatwg.org/multipage/browsing-the-web.html#unload-counter
pub fn incrementUnloadCounter(instance: *runtime.Instance) void {
    if (getInternal(instance)) |internal| {
        internal.unload_counter += 1;
    }
}

/// Whether `instance` is running HTML "unload a document" from its step 10 on:
/// its pagehide, visibilitychange and unload listeners - and the microtasks
/// after them - run now, or its frames' do inside its unload. That is: its
/// unload counter is raised, it was completely loaded (HTML "completely
/// finish loading" step 2, its completely loaded time), and it is no longer
/// showing. The steps to fire beforeunload raise the unload counter too, but
/// a completely loaded page stays showing through them: unload step 10 is
/// what sets page showing to false, just before pagehide. A document that
/// never completed its load is never "running unload" here; the back/forward
/// cache keeps none such (dom.bfcache.mayKeep), which is what this answers
/// for. (A window.stop() also marks a document completely loaded without
/// showing it - lifecycleStopLoad - but that abort leaves it unsalvageable,
/// so the cache never keeps it either.)
///
/// What it is for: a request a page's own pagehide or unload listeners start
/// is not cancelled when the back/forward cache stores the page, while one
/// its beforeunload listeners start is (the integrator's rulings flakes5-1
/// and flakes5-2; the reasoning is at FetchCall.storeInCache in
/// WindowOrWorkerGlobalScope's impl and at XMLHttpRequest's storeInCache).
/// Spec: https://html.spec.whatwg.org/multipage/document-lifecycle.html#unload-a-document
pub fn isRunningUnload(instance: *runtime.Instance) bool {
    const internal = getInternal(instance) orelse return false;
    return internal.unload_counter > 0 and internal.completely_loaded and !internal.page_showing;
}

/// Decrement unload counter.
pub fn decrementUnloadCounter(instance: *runtime.Instance) void {
    if (getInternal(instance)) |internal| {
        if (internal.unload_counter > 0) {
            internal.unload_counter -= 1;
        }
    }
}

/// Check if the active parser was aborted.
pub fn wasParserAborted(instance: *runtime.Instance) bool {
    const internal = getInternal(instance) orelse return false;
    return internal.active_parser_was_aborted;
}

/// The active parser's input, including script-created writes.
pub fn getWriteBuffer(instance: *runtime.Instance) []const u8 {
    const internal = getInternal(instance) orelse return "";
    const stream = internal.input_stream_manager orelse return "";
    return stream.buffer.items;
}

/// HTML 8.1.3.4's scripting rule, answered by Document's installed hook.
/// Keep the browsing-context and sandbox checks in that one rule.
/// Spec: https://html.spec.whatwg.org/multipage/webappapis.html#concept-n-noscript
pub fn isScriptingEnabled(instance: *runtime.Instance) bool {
    return @import("document_scripts.zig").scriptingEnabled(instance);
}

/// DOM "allow declarative shadow roots", the value an HTML parser for the
/// document takes (HTML "parse HTML from a string", document.open's step 16).
/// Every navigable's document - navigation's and the initial about:blank -
/// is created with it true (HTML "create and initialize a Document object",
/// "create a new browsing context"), so a document with a browsing context
/// answers true; any other answers its stored flag (parseHTMLUnsafe sets it,
/// cloning copies it; DOMParser, createHTMLDocument and XHR documents keep
/// false).
pub fn allowsDeclarativeShadowRoots(instance: *runtime.Instance) bool {
    const internal = getInternal(instance) orelse return false;
    return internal.allow_declarative_shadow_roots or internal.default_view != null;
}

/// Whether `instance` is a Document with a browsing context - a window's
/// document, whose defaultView is that window (dom.document_browsing_context
/// sets it, "destroy a document" clears it). False for anything else: a
/// document no window shows, a node that is no Document. The engine
/// adapter's wrapper cache keeps such a document's wrapper with its window,
/// as WebKit's window keeps its document.
pub fn hasDefaultView(instance: *runtime.Instance) bool {
    const internal = getInternal(instance) orelse return false;
    return internal.default_view != null;
}

/// A listed or form-associated element the HTML parser associated with the
/// form element pointer's form ("create an element for a token" step 15)
/// where the tree alone would not: the two instances and their slab
/// generations when the association was made. A document keeps a list of
/// them (html/form_associated.zig owns their rules); empty for nearly every
/// document.
pub const ParserFormAssociation = struct {
    control: *runtime.Instance,
    control_generation: u64,
    form: *runtime.Instance,
    form_generation: u64,
};

/// `document`'s parser form associations, for reading and removing in place,
/// or null when it has none (it never recorded one: they are rare data).
pub fn parserFormAssociations(instance: *runtime.Instance) ?*std.ArrayListUnmanaged(ParserFormAssociation) {
    const internal = getInternal(instance) orelse return null;
    const rare = internal.rareData() orelse return null;
    return &rare.parser_form_associations;
}

/// Record a parser form association in `document`.
pub fn addParserFormAssociation(instance: *runtime.Instance, association: ParserFormAssociation) !void {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    const rare = try internal.ensureRareData(instance);
    try rare.parser_form_associations.append(internal.allocator, association);
}

/// Set the document's stored "allow declarative shadow roots".
pub fn setAllowDeclarativeShadowRoots(instance: *runtime.Instance, value: bool) void {
    const internal = getInternal(instance) orelse return;
    internal.allow_declarative_shadow_roots = value;
}

/// Set scripting enabled flag.
pub fn setScriptingEnabled(instance: *runtime.Instance, enabled: bool) void {
    if (getInternal(instance)) |internal| {
        internal.scripting_enabled = enabled;
    }
}

// =============================================================================
// Import Map Management (HTML Standard §8.1.6)
// =============================================================================

/// Check if import map has been acquired.
pub fn hasImportMapAcquired(instance: *runtime.Instance) bool {
    const internal = getInternal(instance) orelse return false;
    return internal.import_map_acquired;
}

/// Mark import map as acquired.
pub fn setImportMapAcquired(instance: *runtime.Instance) void {
    if (getInternal(instance)) |internal| {
        internal.import_map_acquired = true;
    }
}

// =============================================================================
// Content Security Policy Management (CSP Level 3)
// =============================================================================

/// Get the CSP list for this document.
pub fn getCSPList(instance: *runtime.Instance) ?*csp.CSPList {
    const internal = getInternal(instance) orelse return null;
    return &internal.policy_container.csp_list;
}

/// Set the CSP list for this document.
pub fn setCSPList(instance: *runtime.Instance, csp_list: *csp.CSPList) !void {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    // The policy container\'s list is replaced by this one, which was
    // allocated with the document\'s allocator.
    internal.policy_container.csp_list.deinit();
    internal.policy_container.csp_list = csp_list.*;
    internal.allocator.destroy(csp_list);
}

/// Add a policy to the document's CSP list.
pub fn addCSPPolicy(instance: *runtime.Instance, policy: csp.Policy) !void {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    try internal.policy_container.csp_list.append(policy);
}

/// Check if an inline script is allowed by CSP.
pub fn isInlineScriptAllowedByCSP(
    instance: *runtime.Instance,
    nonce: ?[]const u8,
    hash_algorithm: ?[]const u8,
    hash_value: ?[]const u8,
) bool {
    const internal = getInternal(instance) orelse return true;
    const csp_list = &internal.policy_container.csp_list;

    for (csp_list.policies.items) |*policy| {
        if (policy.disposition != .enforce) continue;

        const directive = csp.fallback.getEffectiveScriptSrcElem(policy) orelse continue;
        const has_strict_dynamic = csp.matching.hasStrictDynamic(&directive.value);

        if (nonce) |n| {
            if (csp.matching.doesNonceMatch(n, &directive.value)) {
                continue;
            }
        }

        if (hash_algorithm) |algo| {
            if (hash_value) |hash| {
                if (csp.matching.doesHashMatch(algo, hash, &directive.value)) {
                    continue;
                }
            }
        }

        if (!has_strict_dynamic and csp.matching.allowsUnsafeInline(&directive.value)) {
            var has_nonce_or_hash = false;
            for (directive.value.expressions.items) |expr| {
                if (expr.type == .nonce or expr.type == .hash) {
                    has_nonce_or_hash = true;
                    break;
                }
            }

            if (!has_nonce_or_hash) {
                continue;
            }
        }

        return false;
    }

    return true;
}
