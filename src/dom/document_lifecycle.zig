//! A document's lifecycle (HTML §7.5, §13.2.7) as seen from outside Document:
//! Active parser ownership and "the end" for navigation and written input,
//! and the steps navigation takes on the document it is leaving: firing
//! beforeunload, unloading it, and asking whether it is still loading.
//!
//! A document's readiness, page showing flag, unload counter, salvageable
//! state and visibility state are Document's state, and no IDL member reaches
//! them, so Document installs this hook and the parsers and navigation ask it.
//! The shape of `navigable_container.zig`.
//!
//! Spec: https://html.spec.whatwg.org/multipage/parsing.html#the-end
//! Spec: https://html.spec.whatwg.org/multipage/document-lifecycle.html#unloading-documents
//!
//! lint-impls: hook for Document
const std = @import("std");
const process_start = @import("process_start.zig");
const Hook = @import("hook.zig").Hook;

const runtime = @import("runtime");

/// What Document supplies.
pub const Implementation = struct {
    autofocus: *const fn (*runtime.Instance, create: bool) ?*@import("document_autofocus.zig").State,
    /// Rendering is a document lifecycle operation; share its installed table.
    rendering: @import("document_rendering.zig").Implementation,
    /// Only Document casts these parser pointers to the HTML owner type.
    associate_parser: *const fn (document: *runtime.Instance, parser: *anyopaque) bool,
    discard_parser: *const fn (document: *runtime.Instance, expected: ?*anyopaque) void,
    /// Refcount step 7a: drop `document`'s pending lifecycle tasks when
    /// nothing listens to it (their holds released; see
    /// `dropUnobservedLifecycleTasks`).
    drop_unobserved_lifecycle_tasks: *const fn (document: *runtime.Instance) void,
    /// Refcount step 7b: a destroyed `document` nothing outside its own work
    /// holds lets go of the references its own state keeps on its nodes (see
    /// `releaseOwnReferences`).
    release_own_references: *const fn (document: *runtime.Instance) void,
    parser_finished: *const fn (document: *runtime.Instance, parser: *anyopaque) void,
    finish_without_parser: *const fn (document: *runtime.Instance) void,
    parsing_stopped: *const fn (document: *runtime.Instance) void,
    finish_loading: *const fn (document: *runtime.Instance) void,
    load_delay_may_have_ended: *const fn (document: *runtime.Instance) void,
    script_load_delay_may_have_ended: *const fn (document: *runtime.Instance) void,
    script_delivery_discarded: *const fn (document: *runtime.Instance, removed_parser_blocker: bool) void,
    delays_load_event: *const fn (document: *runtime.Instance) bool,
    /// Whether `document`'s own load is under way (`loadUnderWay`).
    load_under_way: *const fn (document: *runtime.Instance) bool,
    is_ready_for_post_load_tasks: *const fn (document: *runtime.Instance) bool,
    /// HTML print() step 5: set the document's "print when loaded" flag,
    /// which "the end" step 12 reads.
    set_print_when_loaded: *const fn (document: *runtime.Instance) void,
    mark_ready_for_post_load_tasks: *const fn (document: *runtime.Instance) void,
    is_completely_loaded: *const fn (document: *runtime.Instance) bool,
    is_initial_about_blank: *const fn (document: *runtime.Instance) bool,
    mark_initial_about_blank: *const fn (document: *runtime.Instance) void,
    /// `document` "is initial about:blank" - the flag alone (`setIsInitialAboutBlank`).
    set_is_initial_about_blank: *const fn (document: *runtime.Instance) void,
    /// `document` is not "initial about:blank" (`clearInitialAboutBlank`).
    clear_initial_about_blank: *const fn (document: *runtime.Instance) void,
    is_unloading: *const fn (document: *runtime.Instance) bool,
    fire_beforeunload: *const fn (document: *runtime.Instance, unload_prompt_shown: bool) BeforeUnloadResult,
    unload: *const fn (document: *runtime.Instance, destroy: UnloadDestroy, timing: ?*UnloadTimingInfo) void,
    abort: *const fn (document: *runtime.Instance) void,
    /// Navigation's provisional abort, before the replacement commits.
    abort_for_navigation: *const fn (document: *runtime.Instance) void,
    /// A navigation the page itself started aborted `document` before its
    /// load event fired: its load ends without load, pageshow or its
    /// container's load (Document's completeLoading).
    end_load: *const fn (document: *runtime.Instance) void,
    /// window.stop() stopped `document`'s load before its load event: its
    /// readiness becomes "complete" now, it fires no load, and it stops
    /// delaying its container's document (Document's lifecycleStopLoad).
    stop_load: *const fn (document: *runtime.Instance) void,
    /// Abort a document and its descendants, step 3.2: propagate the
    /// descendant's unsalvageable state to the root after its abort task.
    propagate_abort: *const fn (parent: *runtime.Instance, child: *runtime.Instance) void,
    destroy: *const fn (document: *runtime.Instance) void,
    /// Whether "destroy a document" has run on `document`.
    is_destroyed: *const fn (document: *runtime.Instance) bool,
    set_about_base_url: *const fn (document: *runtime.Instance, url: ?[]const u8) void,
    about_fallback_base_url: *const fn (document: *runtime.Instance) ?[]const u8,
    declarative_refresh: *const fn (document: *runtime.Instance, input: []const u8, meta: ?*runtime.Instance) void,
    set_iframe_load_in_progress: *const fn (document: *runtime.Instance, in_progress: bool) void,
    is_iframe_load_muted: *const fn (document: *runtime.Instance) bool,
    /// An iframe's or frame's initial about:blank `document` whose container
    /// load event steps ran as it was inserted: its window's pageshow
    /// (Document's lifecycleShowInitialAboutBlank, [ruling small8-1]).
    show_initial_about_blank: *const fn (document: *runtime.Instance) void,
    delay_load_event: *const fn (document: *runtime.Instance) void,
    undelay_load_event: *const fn (document: *runtime.Instance) void,
};

/// The "steps to fire beforeunload" result that navigation reads: whether the
/// user was asked, and whether they cancelled.
pub const BeforeUnloadResult = struct {
    prompt_shown: bool = false,
    canceled: bool = false,
    /// A handler asked for the prompt - cancelled the event or set its
    /// returnValue - which is shown only with sticky activation.
    prompt_requested: bool = false,
};

var implementation: Hook(?Implementation) = .init(null);

/// Called by Document's installHooks, once, at process start (process_start.zig).
pub fn install(impl: Implementation) void {
    implementation.install(impl);
}

/// The rendering seam shares this process-start table without mutable state
/// of its own; all returned state still belongs to the queried Document.
pub fn renderingImplementation() ?@import("document_rendering.zig").Implementation {
    const impl = implementation.get() orelse return null;
    return impl.rendering;
}

/// HTML 6.6.7 state, owned by the queried Document.
pub fn autofocusState(document: *runtime.Instance, create: bool) ?*@import("document_autofocus.zig").State {
    const impl = implementation.get() orelse return null;
    return impl.autofocus(document, create);
}

/// Document acquires a parser reference independently of the initiating
/// caller's reference, which stays alive through every parsing callback.
pub fn associateParser(document: *runtime.Instance, parser: *anyopaque) bool {
    const impl = implementation.get() orelse return false;
    return impl.associate_parser(document, parser);
}

/// Cancel the current parser, or only `expected` when supplied. This never
/// runs normal EOF or loading completion, and cannot discard a replacement.
pub fn discardParser(document: *runtime.Instance, expected: ?*anyopaque) void {
    const impl = implementation.get() orelse return;
    impl.discard_parser(document, expected);
}

/// `document`'s own last reference went (refcount_teardown.documentDereffed):
/// nothing can reach it, so if nothing listens to it either, the events its
/// pending lifecycle tasks would fire are unobservable - the tasks are dropped
/// and their counted holds released. A listener keeps them.
pub fn dropUnobservedLifecycleTasks(document: *runtime.Instance) void {
    const impl = implementation.get() orelse return;
    impl.drop_unobserved_lifecycle_tasks(document);
}

/// A destroyed `document` became unreachable but through the references its
/// own state keeps on its nodes (refcount_teardown.documentDereffed): they
/// end - its top layer empties, without events, and its autofocus candidates
/// go - so the counts can free its tree (refcount step 7b; WebKit's
/// Document::removedLastRef clears its element pointers "or we will create a
/// reference cycle").
pub fn releaseOwnReferences(document: *runtime.Instance) void {
    const impl = implementation.get() orelse return;
    impl.release_own_references(document);
}

/// Actual EOF, once, with a pump reference held. Document detaches before
/// running its guarded readiness and deferred script steps.
pub fn parserFinished(document: *runtime.Instance, parser: *anyopaque) void {
    const impl = implementation.get() orelse return;
    impl.parser_finished(document, parser);
}

/// Finish a received document for which navigation has no parser. This
/// uses the same guarded "the end" steps, and cannot finish an active parser.
pub fn finishWithoutParser(document: *runtime.Instance) void {
    const impl = implementation.get() orelse return;
    impl.finish_without_parser(document);
}

/// "The end" step 3: the parser has stopped, and readiness becomes
/// "interactive" - before the deferred scripts, which see it.
pub fn parsingStopped(document: *runtime.Instance) void {
    const impl = implementation.get() orelse return;
    impl.parsing_stopped(document);
}

/// "The end" steps 6-9, as the tasks they are: DOMContentLoaded; then, once
/// nothing delays the load event (step 8), readiness "complete", load at the
/// window, pageshow, and "completely finish loading", which fires load at the
/// document's container.
pub fn finishLoading(document: *runtime.Instance) void {
    const impl = implementation.get() orelse return;
    impl.finish_loading(document);
}

/// Something that delayed `document`'s load event may have stopped: if "the
/// end" is waiting at step 8 and nothing delays it now, it goes on.
pub fn loadDelayMayHaveEnded(document: *runtime.Instance) void {
    const impl = implementation.get() orelse return;
    impl.load_delay_may_have_ended(document);
}

/// `loadDelayMayHaveEnded` for a script's delay: the as-soon-as-possible
/// scripts drained, or a script's fetch settled. A load this queues looks at
/// the delay again when its task runs, as Blink's and WebKit's posted checks
/// do after a script; one queued by any other delay's end fires (Document's
/// QueuedLoad says why).
pub fn scriptLoadDelayMayHaveEnded(document: *runtime.Instance) void {
    const impl = implementation.get() orelse return;
    impl.script_load_delay_may_have_ended(document);
}

/// A delivery owner relinquished its preparation and load delay. Recheck
/// the surviving document on a later task, including a parser whose blocker
/// was removed. Task.drop may call this during allocation failure: this
/// never runs script or lifecycle events synchronously, even without a loop.
pub fn scriptDeliveryDiscarded(document: *runtime.Instance, removed_parser_blocker: bool) void {
    const impl = implementation.get() orelse return;
    impl.script_delivery_discarded(document, removed_parser_blocker);
}

/// Whether anything delays this document's load event ("the end", step 8).
/// A container asks this about its active document even when that document
/// was opened after it became ready for post-load tasks.
pub fn delaysLoadEvent(document: *runtime.Instance) bool {
    const impl = implementation.get() orelse return false;
    return impl.delays_load_event(document);
}

/// HTML print() step 5: `document`'s "print when loaded" flag is set - "the
/// end" runs the printing steps once it reaches step 12.
pub fn setPrintWhenLoaded(document: *runtime.Instance) void {
    const impl = implementation.get() orelse return;
    impl.set_print_when_loaded(document);
}

/// Whether `document`'s own load is under way: it is not yet ready for
/// post-load tasks, its load event's task is queued, or a document.open()
/// parser's "the end" has not finished. Only then do its own resources -
/// images, scripts, style sheets, media, anything that delays its load event
/// - hold its container's document; once its load is over only its child
/// navigables still do (HTMLIFrameElement's iframesDelayLoadEvent, the
/// browsers' reading of HTML 4.8.5's third condition). With no
/// implementation installed a document is loaded, as `isCompletelyLoaded`
/// answers.
pub fn loadUnderWay(document: *runtime.Instance) bool {
    const impl = implementation.get() orelse return false;
    return impl.load_under_way(document);
}

/// HTML "ready for post-load tasks", independent of current readiness and
/// completely-loaded time. Document.open does not reset this state.
pub fn isReadyForPostLoadTasks(document: *runtime.Instance) bool {
    const impl = implementation.get() orelse return true;
    return impl.is_ready_for_post_load_tasks(document);
}

/// DOMImplementation-created documents are ready immediately (HTML §3.1).
pub fn markReadyForPostLoadTasks(document: *runtime.Instance) void {
    const impl = implementation.get() orelse return;
    impl.mark_ready_for_post_load_tasks(document);
}

/// Whether `document` is "completely loaded": "completely finish loading" has
/// run for it.
pub fn isCompletelyLoaded(document: *runtime.Instance) bool {
    const impl = implementation.get() orelse return true;
    return impl.is_completely_loaded(document);
}

/// A document's "is initial about:blank".
pub fn isInitialAboutBlank(document: *runtime.Instance) bool {
    const impl = implementation.get() orelse return false;
    return impl.is_initial_about_blank(document);
}

/// "Create a new browsing context and document" step 15's document is the
/// initial about:blank one: its creator says so.
pub fn markInitialAboutBlank(document: *runtime.Instance) void {
    const impl = implementation.get() orelse return;
    impl.mark_initial_about_blank(document);
}

/// A navigable's synchronously committed first navigation to about:blank
/// made `document`, which "is initial about:blank" as the document it
/// replaced was - in all three browsers ([ruling blank1-1] M6; Chrome keeps
/// the frame on its initial empty document, Firefox keeps the very document,
/// WebKit marks the new one) - from before its parser runs. The flag alone:
/// unlike `markInitialAboutBlank`, the document is loaded by its parser and
/// shown by its load (readiness, completely loaded, page showing).
pub fn setIsInitialAboutBlank(document: *runtime.Instance) void {
    const impl = implementation.get() orelse return;
    impl.set_is_initial_about_blank(document);
}

/// USER AGENT, not HTML: a tab revived after its renderer crashed (GH #420)
/// shows a new traversable's initial about:blank `document` while its
/// session history is the crashed tab's restored one
/// (Browser.CreateTabOptions.restore) - which is not "initial about:blank"
/// for "navigate" step 13: a navigation from it pushes after the restored
/// current entry. Chrome 157 (wpt-results/lanes/crash420/evidence/probe/
/// result2-chrome-navnav.txt): a tab at two of one, two, three crashes, and
/// Page.navigate four makes one, two, four at index 2, navigationType
/// "push" - a crashed frame is not on its initial empty document
/// (FrameTreeNode::is_on_initial_empty_document stays false). The flag
/// alone. Only Browser.createTab's restore path calls it ([ruling
/// crash420-8]).
pub fn clearInitialAboutBlank(document: *runtime.Instance) void {
    const impl = implementation.get() orelse return;
    impl.clear_initial_about_blank(document);
}

/// Whether `document`'s unload counter is above zero - it is firing
/// beforeunload, pagehide or unload - which "navigate" step 9 refuses.
pub fn isUnloading(document: *runtime.Instance) bool {
    const impl = implementation.get() orelse return false;
    return impl.is_unloading(document);
}

/// The "steps to fire beforeunload" given `document`.
pub fn fireBeforeUnload(document: *runtime.Instance) BeforeUnloadResult {
    return fireBeforeUnloadGiven(document, false);
}

/// The "steps to fire beforeunload" given `document` and
/// `unload_prompt_shown`: whether an earlier document of the same check
/// already showed the unload prompt (step 6 shows at most one per check -
/// "checking if unloading is canceled" passes it along).
pub fn fireBeforeUnloadGiven(document: *runtime.Instance, unload_prompt_shown: bool) BeforeUnloadResult {
    const impl = implementation.get() orelse return .{};
    return impl.fire_beforeunload(document, unload_prompt_shown);
}

/// HTML's "document unload timing info": the unload event's start and end
/// times, which "unload" steps 11 and 13 set (milliseconds of `now`'s clock,
/// the unsafe shared current time the caller made it relative to its new
/// document's time origin from: Navigation Timing's unloadEventStart and
/// unloadEventEnd). Times only the document's own unload event - not its
/// pagehide, and not its descendants' unloads.
pub const UnloadTimingInfo = struct {
    unload_event_start: f64 = 0,
    unload_event_end: f64 = 0,
    now: *const fn () f64,
};

/// Who runs "unload" step 20 - "if oldDocument's salvageable state is false,
/// then destroy oldDocument" - for an unload.
pub const UnloadDestroy = enum {
    /// The unload itself, as its last step.
    now,
    /// The caller, later: `unloadLeavingDestroy`.
    by_caller,
};

/// "Unload" `document`: pagehide, visibilitychange and unload, with its
/// unload counter raised throughout; then, if it is not salvageable, it is
/// destroyed (step 20).
pub fn unload(document: *runtime.Instance) void {
    const impl = implementation.get() orelse return;
    impl.unload(document, .now, null);
}

/// `unload` without step 20: `document` is not destroyed here, even when it
/// is not salvageable - the caller destroys it (`destroy`) once its
/// descendants have unloaded too, unless the back/forward cache kept it
/// (dom.bfcache.isKept). The browsers' order for a document and its
/// descendants, where a child's unload handlers still find the parent's
/// realm and document there: Blink's FrameLoader::DetachDocument dispatches
/// the document's unload events, then LocalFrame::DetachChildren detaches
/// its child frames (their unload events, the same way), and only after them
/// is the document shut down (Document::Shutdown). HTMLIFrameElement's
/// unloadDocumentTree states the order.
pub fn unloadLeavingDestroy(document: *runtime.Instance) void {
    unloadLeavingDestroyTimed(document, null);
}

/// `unloadLeavingDestroy` given HTML's unloadTimingInfo: `timing`, when
/// given, gets the unload event's start and end (steps 11 and 13).
pub fn unloadLeavingDestroyTimed(document: *runtime.Instance, timing: ?*UnloadTimingInfo) void {
    const impl = implementation.get() orelse return;
    impl.unload(document, .by_caller, timing);
}

/// HTML "abort" `document` (§7.5.6): a parser still running - a navigation
/// of its navigable began while the page was loading - is aborted, and the
/// document never fires DOMContentLoaded or load (or load at its container)
/// and is no longer salvageable.
pub fn abort(document: *runtime.Instance) void {
    const impl = implementation.get() orelse return;
    impl.abort(document);
}

/// Navigation's abort uses the same parser steps, while fetch owners can
/// distinguish provisional loading from an explicit stop/document.open.
pub fn abortForNavigation(document: *runtime.Instance) void {
    const impl = implementation.get() orelse return;
    impl.abort_for_navigation(document);
}

/// End `document`'s load after a navigation its own page started aborted it:
/// see Implementation.end_load. Nothing without an implementation.
pub fn endLoad(document: *runtime.Instance) void {
    const impl = implementation.get() orelse return;
    impl.end_load(document);
}

/// End `document`'s load after window.stop() aborted it: see
/// Implementation.stop_load. Nothing without an implementation.
pub fn stopLoad(document: *runtime.Instance) void {
    const impl = implementation.get() orelse return;
    impl.stop_load(document);
}

/// HTML "abort a document and its descendants" step 3.2: if child's
/// salvageable state is false, parent's becomes false as well. Neither
/// document's activity changes merely because it cannot enter the bfcache.
pub fn propagateAbort(parent: *runtime.Instance, child: *runtime.Instance) void {
    const impl = implementation.get() orelse return;
    impl.propagate_abort(parent, child);
}

/// HTML "destroy" `document` (§7.5.5): it is no longer salvageable and its
/// browsing context is null - `document.defaultView` answers null from here
/// on. What "destroy a child navigable" does to the documents of a removed
/// frame, and what "unload" ends with for a document nothing keeps.
pub fn destroy(document: *runtime.Instance) void {
    const impl = implementation.get() orelse return;
    impl.destroy(document);
}

/// Whether HTML "destroy a document" (7.5.10) has run on `document` - only
/// that. A document still being made, not yet any navigable's active
/// document, is not destroyed, nor is one whose realm merely ended
/// (document_activity calls all three "gone"; lesson spec-compliance-gone-
/// is-not-destroyed-a-document-being-made-has-no-browsing-context-yet).
pub fn isDestroyed(document: *runtime.Instance) bool {
    const impl = implementation.get() orelse return false;
    return impl.is_destroyed(document);
}

/// "Create and initialize a Document object" and "create a new browsing
/// context and document": `document`'s about base URL - its creator's, or
/// the navigation's source document's, document base URL - which an
/// about:blank or iframe srcdoc document uses as its fallback base URL.
/// Copied. Called by the navigable as it makes the document, before any of
/// its script runs.
pub fn setAboutBaseUrl(document: *runtime.Instance, url: ?[]const u8) void {
    const impl = implementation.get() orelse return;
    impl.set_about_base_url(document, url);
}

/// HTML "fallback base URL" steps 1-2: the about base URL, when `document` is
/// an iframe srcdoc document or its URL matches about:blank and it has one;
/// otherwise null, and the fallback base URL is the document's URL (step 3).
/// Borrowed from the document.
pub fn aboutFallbackBaseUrl(document: *runtime.Instance) ?[]const u8 {
    const impl = implementation.get() orelse return null;
    return impl.about_fallback_base_url(document);
}

/// HTML "shared declarative refresh steps" given `document`, `input` - a
/// meta refresh's content value, or a `Refresh` header's - and, for the
/// meta element's pragma, `meta`: once the refresh has come due,
/// `document`'s node navigable is navigated. "Will declaratively refresh"
/// is the document's, so only its first refresh counts.
pub fn declarativeRefresh(document: *runtime.Instance, input: []const u8, meta: ?*runtime.Instance) void {
    const impl = implementation.get() orelse return;
    impl.declarative_refresh(document, input, meta);
}

/// The iframe load event steps, steps 5 and 7: set `document`'s "iframe
/// load in progress" flag while load is fired at its iframe, and unset it
/// after. A document opened meanwhile is muted (the document open steps,
/// step 14).
pub fn setIframeLoadInProgress(document: *runtime.Instance, in_progress: bool) void {
    const impl = implementation.get() orelse return;
    impl.set_iframe_load_in_progress(document, in_progress);
}

/// Whether `document` has its "mute iframe load" flag set: the iframe load
/// event steps fire no load at its iframe (step 3).
pub fn isIframeLoadMuted(document: *runtime.Instance) bool {
    const impl = implementation.get() orelse return false;
    return impl.is_iframe_load_muted(document);
}

/// "Process the iframe attributes" step 2.3 and "process the frame
/// attributes" step 3 kept `document`, the frame's initial about:blank, and
/// ran its container's load event steps: now its window's pageshow, as all
/// three browsers fire it after the frame's load (a stated deviation:
/// Document's lifecycleShowInitialAboutBlank). The caller has checked that
/// the container's listeners left the document alive.
pub fn showInitialAboutBlank(document: *runtime.Instance) void {
    const impl = implementation.get() orelse return;
    impl.show_initial_about_blank(document);
}

/// The load-delay trace (GitHub #119): what delays each document's load
/// event and when - every delay and undelay, each wait of "the end" step 8
/// with the predicates that hold it, an img's or a frame's delay with its
/// URL, and the load event itself - one line per step on the `load_delay`
/// scope at debug level, with the monotonic time in ms and the document's
/// address as its name. A build that enables the scope at debug
/// (`std_options.log_scope_levels`) prints it; every other build compiles
/// the lines out, arguments included: each call stands behind `load_delay_traced`.
pub const load_delay_log = std.log.scoped(.load_delay);
pub const load_delay_traced = std.log.logEnabled(.debug, .load_delay);

/// The trace's clock: monotonic milliseconds.
pub fn loadDelayTraceMs() u64 {
    return @import("platform").monotonicNow().ns / std.time.ns_per_ms;
}

/// HTML "delay the load event": `document`'s load event - "the end" step 8 -
/// waits until a matching `undelayLoadEvent`. For work that has no other
/// term in step 8: an object element's fetch and the task that processes it
/// (4.8.7), say. Blink's Document::IncrementLoadEventDelayCount. Every
/// delay must be undelayed on every path its work can end by - done,
/// failed, the element removed, the document unloaded - or the document
/// never loads; a holder keeps the document and its slab generation, and
/// skips the undelay of a document that is gone.
pub fn delayLoadEvent(document: *runtime.Instance) void {
    const impl = implementation.get() orelse return;
    impl.delay_load_event(document);
}

/// The end of one `delayLoadEvent`: if nothing else delays `document`'s load
/// event, "the end" goes on (Blink's DecrementLoadEventDelayCount).
pub fn undelayLoadEvent(document: *runtime.Instance) void {
    const impl = implementation.get() orelse return;
    impl.undelay_load_event(document);
}

test "without an installed implementation nothing is asked of a document" {
    const override = implementation.overrideForTest(null);
    defer override.restore();
    // Never dereferenced: with no implementation nothing reads it.
    var document: runtime.Instance = undefined;
    try std.testing.expect(!associateParser(&document, &document));
    discardParser(&document, null);
    parserFinished(&document, &document);
    parsingStopped(&document);
    finishLoading(&document);
    loadDelayMayHaveEnded(&document);
    markReadyForPostLoadTasks(&document);
    delayLoadEvent(&document);
    undelayLoadEvent(&document);
    markInitialAboutBlank(&document);
    setIsInitialAboutBlank(&document);
    unload(&document);
    unloadLeavingDestroy(&document);
    abort(&document);
    endLoad(&document);
    propagateAbort(&document, &document);
    destroy(&document);
    setAboutBaseUrl(&document, "http://x.test/");
    declarativeRefresh(&document, "0; url=http://x.test/", null);
    setIframeLoadInProgress(&document, true);
    // The answers that let a caller go on: a document nobody can ask about
    // is loaded, is no initial about:blank, is not unloading, and nobody
    // cancels leaving it.
    try std.testing.expect(isCompletelyLoaded(&document));
    try std.testing.expect(isReadyForPostLoadTasks(&document));
    try std.testing.expect(!delaysLoadEvent(&document));
    try std.testing.expect(!loadUnderWay(&document));
    try std.testing.expect(!isInitialAboutBlank(&document));
    try std.testing.expect(!isUnloading(&document));
    try std.testing.expect(!fireBeforeUnload(&document).canceled);
    try std.testing.expect(aboutFallbackBaseUrl(&document) == null);
    // Nor is its load at its iframe muted: the load event fires.
    try std.testing.expect(!isIframeLoadMuted(&document));
}
