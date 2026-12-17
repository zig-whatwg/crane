//! A Browser's navigation observer: the one listener told each navigation
//! milestone of its navigables, at the spec step, on the Browser's window
//! thread (lane life1; the CDP design tmp/plans/cdp-part1-design.md section
//! 3.3, N2-N5, agreed with lanes cdph and cdpt through the integrator,
//! 2026-11-21).
//!
//! A generic host hook, not a CDP one: a host that shows navigation progress,
//! an automation protocol (CDP's Page and Network events: frameStartedLoading,
//! frameNavigated, lifecycleEvent, the Page.navigate reply), a test. There is
//! ONE slot per Browser (`Navigables.observer`): the Browser sets its own
//! dispatcher there and fans out to its listeners. Nobody observing costs one
//! null check per milestone.
//!
//! The observer is told synchronously, inside the step. It must not run
//! script, re-enter navigation or free anything the milestone borrows: it
//! records, or enqueues work for later. Everything a milestone carries is
//! BORROWED for the call.
//!
//! Identities: `navigable_id` is the navigable's browsing context id (a
//! top-level traversable's is its TabId; CDP derives its frame ids from it).
//! `navigation_id` is navigate step 7's navigation ID - CDP's loaderId, and
//! its navigation request's requestId - 0 for a document no navigation made
//! (an initial about:blank). A document is named by identity and slab
//! generation, never dereferenced by the observer: a document the observer
//! saw committed carries its navigation id from then on (N4) - the observer
//! keys its own documents, so a Document carries no field for it.
//!
//! The hold point (N3, CDP's waitForDebuggerOnStart; Chrome's TargetHandler
//! throttle defers a paused target's navigation request at WillStartRequest):
//! when `hold_first_navigation` answers true for a navigable, its navigation parks
//! after beforeunload, before its fetch, until `release` resumes it.
const std = @import("std");
const browsing_context = @import("../window/browsing_context.zig");

const Navigables = browsing_context.Navigables;

/// Who started a navigation (HTML navigate's user involvement "browser UI",
/// or a document - a script, a link, a form, a frame's element).
pub const Initiator = enum { browser_ui, document };

/// What a navigation's response makes, decided when it is ready to commit.
pub const ReadyOutcome = enum {
    /// A document, which becomes the navigable's active document.
    document,
    /// A network error: an error document is committed (HTML "display
    /// inline content"); `error_text` says why.
    network_error,
    /// A 204 or 205: no document, the navigable keeps the one it has.
    no_document,
    /// A response handed to external software (a download): no document.
    download,
};

/// How a same-document navigation moved (HTML "URL and history update
/// steps", "navigate to a fragment", a same-document traversal, the
/// navigation API's intercept).
pub const SameDocumentKind = enum { fragment, push, replace, traverse, intercept };

/// Why a started navigation ended without committing.
pub const AbortReason = enum {
    /// A later navigation of the navigable replaced it.
    superseded,
    /// Stopped (window.stop(), the browser's stop, a traversal's update-only
    /// change) or ended with nothing to commit.
    stopped,
    /// Its beforeunload was canceled.
    canceled_by_beforeunload,
    /// Its navigable went (removed, closed, its Browser ended).
    navigable_gone,
    /// A policy refused it before its request, and nothing commits
    /// ([ruling capi1-13], GitHub #532): the navigation rate limit (HTML
    /// navigate step 12, "allowed to perform a navigation or history
    /// update"), a web page's navigation to a file: URL, a frame's
    /// self-referential navigation. The first two are refused before the
    /// navigation started: their `aborted` comes with no `started`, and no
    /// `stopped_loading` follows (HTML's step 12 likewise reports WebDriver
    /// BiDi "navigation failed" for a navigation BiDi never heard started).
    /// A policy whose answer is an error document - CSP, frame-ancestors,
    /// X-Frame-Options, COEP and CORP, mixed content: a network error the
    /// navigation commits ("create navigation params by fetching") - is
    /// `ready_to_commit` network_error then `committed`, not an abort; a
    /// navigation sandboxing refuses (navigate step 6.2) never exists.
    blocked,
};

/// Who made a top-level traversable.
pub const CreatedBy = enum { host, page };

/// Why a document was committed - Blink's CommitReason
/// (third_party/blink/renderer/core/loader/frame_loader_types.h, BSD). Only
/// a regular commit is a page load for what a browser keeps per page:
/// Blink's DocumentLoader::DidCommitNavigation returns before
/// probe::DidCommitLoad and Page::DidCommitLoad (which clears the page's
/// console message storage) for every other reason.
pub const CommitKind = enum {
    /// A navigation's document - a response, an error page, about:blank or
    /// srcdoc navigated to (kRegular).
    regular,
    /// A navigable's initial about:blank document, made with it
    /// (kInitialization).
    initialization,
    /// A javascript: URL's String result replacing the navigable's document
    /// ("navigate to a javascript: URL" step 13; kJavascriptUrl).
    javascript_url,
    /// An XSLT transformation's result replacing an XML document (kXSLT).
    /// Crane runs no XSLT processing instruction yet (xml-stylesheet loads
    /// CSS only), so nothing commits one; the kind is named for the host
    /// that reads it when one does.
    xslt,
};

/// A document, by identity and slab generation: compared, never
/// dereferenced by the observer.
pub const DocumentRef = struct {
    document: *anyopaque,
    generation: u64,
};

/// A network quiet milestone's document and when its quiet began: the
/// process's monotonic clock in nanoseconds (platform.monotonicNow), the
/// timestamp CDP's lifecycleEvent carries.
pub const NetworkQuiet = struct {
    document: DocumentRef,
    at_ns: i64,
};

/// One milestone of one navigable.
pub const Milestone = struct {
    navigable_id: u64,
    /// Navigate step 7's navigation ID (CDP's loaderId); 0 when no
    /// navigation is involved.
    navigation_id: u64 = 0,
    event: Event,
};

pub const Event = union(enum) {
    /// A cross-document navigation started loading: past its navigate event,
    /// before beforeunload and its fetch (CDP frameStartedLoading, and
    /// frameRequestedNavigation for one a document started). A traversal's
    /// or reload's population is one too.
    started: struct { url: []const u8, initiator: Initiator },
    /// A started navigation's request starts: past its beforeunload (a
    /// traversal's or reload's population had its own before it started),
    /// before its fetch and before a held target's wait for the debugger.
    /// Chrome's DidStartNavigation point: Navigator::Navigate runs the
    /// beforeunload handler first and calls NavigationRequest::
    /// BeginNavigation from its answer, then StartNavigation tells the
    /// delegate (content/browser/renderer_host/navigator.cc,
    /// navigation_request.cc; chromium/src 65b1b80ff52b), and the DevTools
    /// throttle that waits for the debugger acts later, at WillStartRequest.
    /// From here until the navigation commits or ends, CDP holds the
    /// commands a page answers (devtools/held_commands.zig). Every
    /// navigation that reports it reports `committed` or `aborted` after.
    request_started,
    /// Its response is in and decided, before anything unloads (CDP
    /// Page.navigate's reply: loaderId, errorText, isDownload). `body`: for
    /// the `.download` outcome only - HTML "load a document"'s "handing the
    /// resource off to external software" - the response's whole body (such
    /// a response is committed whole, so it has arrived), which a host that
    /// is that software reads here (GitHub #465: the CLI prints a
    /// text/markdown answer as served, [ruling md1-11]); "" for every other
    /// outcome. BORROWED for the call, as every field: a host copies what
    /// it keeps. Nothing of it reaches the page.
    ready_to_commit: struct { url: []const u8, outcome: ReadyOutcome, status: u16 = 0, mime_type: []const u8 = "", error_text: []const u8 = "", body: []const u8 = "" },
    /// The new document is its Window's associated Document and the
    /// navigable's active document, before its parser runs a script (CDP
    /// executionContextsCleared, lifecycleEvent init/commit, frameNavigated).
    /// Also an initial about:blank document, with navigation_id 0, and a
    /// document the back/forward cache shows again (`restored`, CDP
    /// frameNavigated type BackForwardCacheRestore; navigation_id 0 - the
    /// document keeps the id its own navigation gave it). `kind` says why
    /// the document was made (a restored one was made before: its kind is
    /// `regular` and means nothing).
    committed: struct { url: []const u8, document: DocumentRef, mime_type: []const u8, error_page: bool = false, restored: bool = false, kind: CommitKind = .regular },
    /// A same-document navigation updated the URL (CDP navigatedWithinDocument).
    same_document: struct { url: []const u8, kind: SameDocumentKind },
    /// A started navigation ended without committing (CDP loadingFailed) -
    /// or, `blocked` only, one refused before it started, never reported
    /// `started` (AbortReason.blocked).
    aborted: struct { reason: AbortReason },
    /// A document's DOMContentLoaded fired (HTML "the end" step 6).
    dom_content_loaded: struct { document: DocumentRef },
    /// A document's load fired (HTML "the end" step 9).
    load: struct { document: DocumentRef },
    /// The document's network has been almost quiet - no more than two of
    /// its fetches in flight - for 500 ms (idleness.zig, Blink's
    /// IdlenessDetector: LocalFrame::NetworkBecameAlmostIdle; CDP
    /// lifecycleEvent networkAlmostIdle, Puppeteer's networkidle2). Once
    /// for the document's life; not for a document that no navigation's
    /// DOMContentLoaded or a host's wait started its detector for. Comes
    /// when the check finds it, which may be later than the 500 ms; `at_ns`
    /// is when the quiet began (GitHub #529).
    network_almost_idle: NetworkQuiet,
    /// The same with none of its fetches in flight (LocalFrame::
    /// NetworkBecameIdle; CDP lifecycleEvent networkIdle, Puppeteer's
    /// networkidle0). After network_almost_idle when both are due at once.
    network_idle: NetworkQuiet,
    /// The navigable is done loading: its document's load has run and no
    /// navigation of it is in flight, or a navigation ended with nothing
    /// left loading (CDP frameStoppedLoading).
    stopped_loading,
    /// A navigable was made: a child navigable (parent_id set), or a
    /// top-level traversable (opener_id: its opener's id, null for noopener
    /// or a host-made one; created_by). A page-made traversable's `url` is
    /// where its first navigation goes - the window open steps' urlRecord, a
    /// hyperlink's or form's URL - known where "the rules for choosing a
    /// navigable" make it; "about:blank" when it stays on its initial
    /// document, and for a host-made one, whose host knows its own (GitHub
    /// #535). BORROWED for the call.
    navigable_created: struct { parent_id: ?u64 = null, opener_id: ?u64 = null, created_by: CreatedBy = .page, url: []const u8 = "about:blank" },
    /// A navigable is gone - after its close steps: its documents unloaded
    /// and destroyed. Never sent while the navigable still runs.
    navigable_destroyed,
    /// document.open() ran the document open steps on the navigable's
    /// active document - no navigation: its URL may now be the entry
    /// document's (CDP Page.documentOpened and lifecycleEvent init; Blink's
    /// FrameLoader::DidExplicitOpen -> probe::DidOpenDocument).
    document_opened: struct { url: []const u8, document: DocumentRef },
};

/// The Browser's observer (`Navigables.observer`).
pub const Observer = struct {
    context: *anyopaque,
    notify: *const fn (context: *anyopaque, milestone: *const Milestone) void,
    /// Whether the navigable's navigation must wait before its fetch until
    /// `release` (N3: a target created paused - CDP waitForDebuggerOnStart -
    /// holds its first navigation). Asked for each navigation that reaches
    /// its fetch; the observer answers true while the navigable is paused.
    /// Null never holds.
    hold_first_navigation: ?*const fn (context: *anyopaque, navigable_id: u64) bool = null,
};

/// Tell `navigables`' observer, if it has one.
pub fn notify(navigables: ?*const Navigables, milestone: Milestone) void {
    const list = navigables orelse return;
    const observer = list.observer orelse return;
    observer.notify(observer.context, &milestone);
}

/// Whether `navigables`' observer holds navigable `navigable_id`'s
/// navigation before its fetch.
pub fn holds(navigables: ?*const Navigables, navigable_id: u64) bool {
    const list = navigables orelse return false;
    const observer = list.observer orelse return false;
    const hold = observer.hold_first_navigation orelse return false;
    return hold(observer.context, navigable_id);
}

/// Resume navigable `navigable_id`'s navigations held before their fetch
/// (CDP Runtime.runIfWaitingForDebugger): each goes on from a task of its
/// navigable's event loop. The window thread.
pub fn release(navigables: *Navigables, navigable_id: u64) void {
    @import("dom").navigables.resumeHeldNavigations(navigables, navigable_id);
}
