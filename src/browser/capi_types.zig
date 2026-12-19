//! The C ABI's declarations (include/crane.h): every status, enum, constant
//! and struct the header names, as Zig declares them - and nothing else. No
//! import at all, so a check of the header against them compiles none of
//! Crane: tools/c_abi_view.zig's test compares each with the C compiler's
//! view of crane.h (GitHub #521). src/browser/capi.zig, which exports the
//! functions, re-exports every declaration here under the same name, and
//! its own test fails if it declares an extern type of its own.
//!
//! The names follow the header's by one rule the check holds: a struct
//! `crane_<x>_t` is `<X>` in Pascal case (`crane_browser_options_t` is
//! `BrowserOptions`), a typedef `crane_<x>` is `<X>` (`crane_status` is
//! `Status`), a `#define CRANE_<X>` is `<x>` in snake case, and each field
//! keeps its C name.

/// A tab: its top-level traversable's navigable id (crane.h `crane_tab_id`).
pub const TabId = u64;

pub const Status = enum(c_int) {
    ok = 0,
    invalid_argument = 1,
    no_such_tab = 2,
    unsupported = 3,
    profile_in_use = 4,
    out_of_memory = 5,
    navigation_failed = 6,
    wrong_thread = 7,
    process_not_started = 8,
    timeout = 9,
    internal = 10,
    /// crane_tab_answer_dialog: no dialog is open in the tab, or it was
    /// answered already (WebDriver's "no such alert").
    no_such_dialog = 11,
    /// A dialog opened in the tab while the call waited for it (WebDriver's
    /// "unexpected alert open"): answer it, then call again.
    user_prompt_open = 12,
    /// crane_tab_close with prompt_unload: the page's beforeunload prompt
    /// was answered "stay", and the tab stays open (GitHub #538).
    close_canceled = 13,
};

pub const Readiness = enum(c_int) { none = 0, interactive = 1, complete = 2 };

pub const ProcessOptions = extern struct {
    struct_size: u32,
    /// The engine's startup snapshot, an optional override (process.zig
    /// Options.snapshot_path): null is the one built into the library
    /// (GitHub #211); a path is that file, which wins - refused by the
    /// engine, the built-in one takes its place, with a warning; "" none.
    /// Never searched for.
    snapshot_path: ?[*:0]const u8 = null,
};

pub const ProxyKind = enum(u32) { system = 0, direct = 1, manual = 2, pac = 3, autodetect = 4 };

pub const Proxy = extern struct {
    kind: u32,
    http: ?[*:0]const u8 = null,
    ssl: ?[*:0]const u8 = null,
    /// Comma-separated hosts that bypass the proxy.
    no_proxy: ?[*:0]const u8 = null,
    pac_url: ?[*:0]const u8 = null,
};

/// What a Zig host hears (host_events.Event), for a C host: the tab and
/// frame events, each navigation milestone (html.navigation.observer), a new
/// document's start, the simple dialogs and a page's request for a window.
pub const EventKind = enum(u32) {
    tab_created = 1,
    tab_destroyed = 2,
    frame_created = 3,
    frame_destroyed = 4,
    /// A cross-document navigation started loading: `url`; `detail` a
    /// NavigationInitiator.
    navigation_started = 5,
    /// Its response is in and decided, before anything unloads (CDP
    /// Page.navigate's answer): `url`, `detail` a ReadyOutcome, `http_status`,
    /// `extra` the MIME type, `message` the error text of a network error.
    navigation_ready = 6,
    /// The new document is the navigable's active document: `url`, `extra`
    /// its MIME type, `detail` CommittedFlags.
    navigation_committed = 7,
    /// A same-document navigation: `url`, `detail` a SameDocumentKind.
    navigation_same_document = 8,
    /// A started navigation ended without committing: `detail` an
    /// AbortReason.
    navigation_aborted = 9,
    /// The document's DOMContentLoaded fired.
    dom_content_loaded = 10,
    /// The document's load fired.
    load = 11,
    /// The navigable is done loading.
    stopped_loading = 12,
    /// A new document's realm is set up, before any of its own scripts.
    document_start = 13,
    /// A simple dialog opens in `related` (the tab: `tab`): `detail` a
    /// DialogKind, `message`, `extra` prompt()'s default, `url` the
    /// document's. With BrowserOptions.answers_dialogs the embedder answers
    /// it (crane_tab_answer_dialog, from any thread - the callback included);
    /// else the platform's dialog does.
    dialog_opening = 14,
    /// The dialog closed: `flag` accepted, `message` what a prompt was
    /// answered with.
    dialog_closed = 15,
    /// A page asks for a new window, before it is made (CDP
    /// Page.windowOpen): `related` the navigable asking, `url`, `message`
    /// the window name, `extra` the features, comma-separated, `flag` a user
    /// gesture. tab_created follows when the window is made.
    window_open = 16,
    /// document.open() ran on the navigable's document: `url` its URL now.
    document_opened = 17,
    /// The Browser crashed (host_events `crashed`; GH #418): every tab of it
    /// is gone - no tab_destroyed is promised for them - and every later
    /// call on it fails. `detail` a CrashReason.
    crashed = 18,
    /// The document's network has been almost quiet - no more than two of
    /// its fetches in flight - for 500 ms (CDP lifecycleEvent
    /// networkAlmostIdle; GitHub #529). Once for the document's life.
    network_almost_idle = 19,
    /// The document's network has been quiet - none of its fetches in
    /// flight - for 500 ms (CDP lifecycleEvent networkIdle, Puppeteer's
    /// networkidle0). Once for the document's life.
    network_idle = 20,
};

/// Why a Browser crashed (`EventKind.crashed`'s `detail`).
pub const CrashReason = enum(u32) {
    /// A page's script reached its memory limit (HTML 8.1.4.5).
    out_of_memory = 0,
};

pub const NavigationInitiator = enum(u32) { browser_ui = 0, document = 1 };
pub const ReadyOutcome = enum(u32) { document = 0, network_error = 1, no_document = 2, download = 3 };
pub const SameDocumentKind = enum(u32) { fragment = 0, push = 1, replace = 2, traverse = 3, intercept = 4 };
pub const AbortReason = enum(u32) { superseded = 0, stopped = 1, canceled_by_beforeunload = 2, navigable_gone = 3, blocked = 4 };
pub const DialogKind = enum(u32) { alert = 0, confirm = 1, prompt = 2, beforeunload = 3 };
/// navigation_committed's `detail` bits.
pub const committed_error_page: u32 = 1;
pub const committed_restored: u32 = 2;

pub const Event = extern struct {
    struct_size: u32,
    kind: u32,
    /// The tab, or the navigable the event is about (a frame's, a
    /// navigation's, a new document's).
    tab: u64,
    /// tab_created: the traversable whose page opened it, 0 for none;
    /// frame_created: the parent navigable; dialog_* and window_open: the
    /// navigable it happens in.
    related: u64,
    /// tab_created: made by a page's script (a popup).
    created_by_web_content: bool,
    /// tab_created: where its first navigation goes; the URL of a
    /// navigation, a dialog's document, a window asked for. BORROWED for the
    /// call.
    url: ?[*:0]const u8,
    // Since the navigation events: a C host reads them when struct_size
    // covers them.
    /// The navigation's id (CDP's loaderId; navigate step 7), 0 for none.
    navigation_id: u64 = 0,
    /// The kind's detail (see EventKind).
    detail: u32 = 0,
    /// navigation_ready: the response's status.
    http_status: u32 = 0,
    /// See EventKind. BORROWED for the call.
    message: ?[*:0]const u8 = null,
    /// See EventKind. BORROWED for the call.
    extra: ?[*:0]const u8 = null,
    /// dialog_closed: accepted; window_open: a user gesture.
    flag: bool = false,
};

pub const EventFn = *const fn (context: ?*anyopaque, event: *const Event) callconv(.c) void;

pub const BrowserOptions = extern struct {
    struct_size: u32,
    /// The Browser's profile directory (BrowserConfig.profile_dir): its
    /// stores persist there, and the Browser holds it for its life - a
    /// second live Browser on it is CRANE_ERR_PROFILE_IN_USE. NULL: in
    /// memory, nothing written to disk.
    profile_dir: ?[*:0]const u8 = null,
    user_agent: ?[*:0]const u8 = null,
    proxy: ?*const Proxy = null,
    accept_insecure_certs: bool = false,
    on_event: ?EventFn = null,
    event_context: ?*anyopaque = null,
    /// The embedder answers every simple dialog itself
    /// (crane_tab_answer_dialog after CRANE_EVENT_DIALOG_OPENING); false:
    /// the platform's dialog answers. Read when struct_size covers it.
    answers_dialogs: bool = false,
    /// A FocusMode: every tab has system focus (the default, as headless
    /// Chrome), or only the tab crane_tab_activate names - an embedder that
    /// shows one tab at a time narrows focus to it (BrowserConfig.focus).
    /// Read when struct_size covers it.
    focus_mode: u32 = 0,
    /// A ColorScheme: the user's preferred color scheme, which
    /// prefers-color-scheme answers (BrowserConfig.preferences) - light by
    /// default on every OS, never the OS appearance. Read when struct_size
    /// covers it.
    color_scheme: u32 = 0,
    /// The memory limit of each of the Browser's agents' script, in bytes
    /// (BrowserConfig.js_memory_limit): script that reaches it crashes the
    /// Browser (CRANE_EVENT_CRASHED) or kills its worker, never the
    /// process. 0: the engine's own ceiling. Read when struct_size covers it.
    js_memory_limit: u64 = 0,
    /// Chrome's --disable-back-forward-cache (GitHub #591): the Browser keeps
    /// no page in its back/forward cache (BrowserConfig
    /// .back_forward_cache_size 0) - a traversal back loads the page again,
    /// whose not restored reasons say "masked". The embedder's switch, as
    /// Android WebView's WebSettings setBackForwardCacheEnabled. Read when
    /// struct_size covers it.
    disable_back_forward_cache: bool = false,
    /// How many pages the back/forward cache keeps (BrowserConfig
    /// .back_forward_cache_size); 0: the default, 8. Android WebView's
    /// BackForwardCacheSettings maxPagesInCache (Chrome's
    /// SetEmbedderSuppliedCacheSize). Read when struct_size covers it.
    back_forward_cache_size: u32 = 0,
    /// How long a page stays in the back/forward cache, in seconds
    /// (BrowserConfig.back_forward_cache_ttl_seconds); 0: the default, 600.
    /// Android WebView's BackForwardCacheSettings timeoutInSeconds (Chrome's
    /// SetEmbedderSuppliedTimeToLive). Read when struct_size covers it.
    back_forward_cache_ttl_seconds: u32 = 0,
    /// The testing APIs - the TestUtils Standard's TestUtils namespace,
    /// TestUtils.gc() (BrowserConfig.enable_test_utils, GitHub #601): off,
    /// the default, as the Standard asks of a shipping configuration; an
    /// embedder that runs tests (web-platform-tests) turns them on. Read when
    /// struct_size covers it.
    enable_test_utils: bool = false,
};

pub const FocusMode = enum(u32) { every_tab = 0, active_tab = 1 };

pub const ColorScheme = enum(u32) { light = 0, dark = 1 };

pub const TabInfo = extern struct {
    id: u64,
    /// 0: none.
    opener: u64,
    created_by_web_content: bool,
    url: [*:0]u8,
    title: [*:0]u8,
};

pub const NavigateResult = extern struct {
    url: ?[*:0]u8 = null,
};

pub const EvaluateResult = extern struct {
    /// The script threw (or its awaited promise rejected): `json` is the
    /// exception's details; else a BiDi script.RemoteValue.
    exception: bool = false,
    json: ?[*:0]u8 = null,
};

pub const eval_await_promise: u32 = 1;
pub const eval_user_activation: u32 = 2;

/// EvaluateOptions.timeout_ms: no limit (WebDriver's null script timeout).
pub const eval_timeout_none: u32 = 0xffff_ffff;

/// What crane_tab_evaluate_with_options takes besides the source (GitHub
/// #545): its flags and how long the call waits.
pub const EvaluateOptions = extern struct {
    struct_size: u32,
    /// eval_await_promise, eval_user_activation.
    flags: u32 = 0,
    /// How long the call waits for the evaluation's answer, an awaited
    /// promise's settling included, before CRANE_ERR_TIMEOUT; the script is
    /// not stopped. 0: 30,000 ms, crane_tab_evaluate's.
    timeout_ms: u32 = 0,
};

pub const McpOptions = extern struct {
    struct_size: u32,
    host: ?[*:0]const u8 = null,
    port: u16 = 0,
    tls: bool = false,
    cert_pem: ?[*:0]const u8 = null,
    key_pem: ?[*:0]const u8 = null,
    memory_debugging: bool = false,
    filesystem_roots: ?[*]const [*:0]const u8 = null,
    filesystem_root_count: usize = 0,
    allow_unrestricted_paths: bool = false,
    allowed_origins: ?[*]const [*:0]const u8 = null,
    allowed_origin_count: usize = 0,
};

pub const McpInfo = extern struct {
    port: u16 = 0,
    tls: bool = false,
    bearer_token: ?[*:0]u8 = null,
    cert_fingerprint: ?[*:0]u8 = null,
};
