/*
 * Crane's host API: isolated Browsers on threads of their own, and their
 * tabs (the instances design, section 5.2; src/browser/capi.zig).
 *
 * Every call is thread-safe and blocks its caller until the Browser's thread
 * has answered. Called from the Browser's own thread - inside an event
 * callback - a tab call returns CRANE_ERR_WRONG_THREAD: no re-entrant
 * commands. Strings out are UTF-8, owned by the result and freed by its
 * _free function. Every options struct starts with struct_size, so the ABI
 * can grow: set it to sizeof the struct.
 *
 * A tab id is the tab's top-level traversable's navigable id (WebDriver
 * BiDi's browsing context id): process-unique, kept for the tab's life.
 *
 * Linking (GitHub #116): a libcrane release ships lib/libcrane.a as ONE
 * self-contained static library - Crane, its JavaScript engine, the
 * engine's C++ runtime and the C libraries Crane uses - and
 * lib/crane-link.txt, the system libraries and frameworks to link beside it:
 *
 *   cc app.c -I<dir>/include <dir>/lib/libcrane.a $(cat <dir>/lib/crane-link.txt)
 *
 * The engine's startup snapshot is inside libcrane.a: a program starts
 * from it with no file beside it (crane_process_options_t.snapshot_path is
 * an optional override). examples/c-consumer/main.c is the program the
 * nightly links and runs against every library it publishes.
 *
 * Copyright (c) Crane contributors. MIT License.
 */
#ifndef CRANE_H
#define CRANE_H

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct crane_browser crane_browser_t;
typedef uint64_t crane_tab_id;

typedef enum {
    CRANE_OK = 0,
    CRANE_ERR_INVALID_ARGUMENT = 1,
    CRANE_ERR_NO_SUCH_TAB = 2,
    CRANE_ERR_UNSUPPORTED = 3,
    CRANE_ERR_PROFILE_IN_USE = 4,
    CRANE_ERR_OUT_OF_MEMORY = 5,
    CRANE_ERR_NAVIGATION_FAILED = 6,
    CRANE_ERR_WRONG_THREAD = 7,
    CRANE_ERR_PROCESS_NOT_STARTED = 8,
    CRANE_ERR_TIMEOUT = 9,
    CRANE_ERR_INTERNAL = 10,
    CRANE_ERR_NO_SUCH_DIALOG = 11,  /* no dialog open in the tab */
    CRANE_ERR_USER_PROMPT_OPEN = 12, /* a dialog opened while the call
                                        waited: answer it, call again */
    CRANE_ERR_CLOSE_CANCELED = 13   /* crane_tab_close: the page's
                                       beforeunload prompt was answered
                                       "stay"; the tab stays open */
} crane_status;

/* When a navigation call returns (BiDi browsingContext.ReadinessState). */
typedef enum {
    CRANE_READY_NONE = 0,        /* once the navigation has started */
    CRANE_READY_INTERACTIVE = 1, /* the new document's DOMContentLoaded */
    CRANE_READY_COMPLETE = 2     /* the new document's load */
} crane_readiness;

/* ---- The library ------------------------------------------------------ */

/* Crane's version: build.zig.zon's .version, as every version string Crane
 * states (X.Y.Z, or X.Y.Z-dev between releases). A static string, never
 * freed; callable before crane_process_init. */
const char *crane_version(void);

/* ---- The process ------------------------------------------------------ */

typedef struct {
    uint32_t struct_size;
    /* The engine's startup snapshot, an optional override. NULL: the one
     * built into the library. A path: that snapshot file instead (a file
     * the engine refuses falls back to the built-in one, with a warning).
     * "": none (each page's realm built from scratch: a slower start).
     * Never searched for. */
    const char *snapshot_path;
} crane_process_options_t;

/* Once, first in main, before the embedder makes any thread that will run
 * Crane. */
crane_status crane_process_init(const crane_process_options_t *options);
/* After the last Browser. The engine keeps its platform until exit. */
void crane_process_shutdown(void);

/* ---- Events ----------------------------------------------------------- */

/* What a Zig host hears, for a C host: tabs and frames, each navigation
 * milestone, a new document's start, the simple dialogs, and a page asking
 * for a window. Field use per kind is listed beside each kind. */
typedef enum {
    CRANE_EVENT_TAB_CREATED = 1,
    CRANE_EVENT_TAB_DESTROYED = 2,
    CRANE_EVENT_FRAME_CREATED = 3,
    CRANE_EVENT_FRAME_DESTROYED = 4,
    CRANE_EVENT_NAVIGATION_STARTED = 5,       /* url; detail: crane_navigation_initiator */
    CRANE_EVENT_NAVIGATION_READY = 6,         /* response decided, nothing unloaded yet:
                                                 url; detail: crane_ready_outcome;
                                                 http_status; extra: MIME type;
                                                 message: a network error's text */
    CRANE_EVENT_NAVIGATION_COMMITTED = 7,     /* url; extra: MIME type;
                                                 detail: CRANE_COMMITTED_* bits */
    CRANE_EVENT_NAVIGATION_SAME_DOCUMENT = 8, /* url; detail: crane_same_document_kind */
    CRANE_EVENT_NAVIGATION_ABORTED = 9,       /* ended without committing; detail:
                                                 crane_abort_reason. Follows the
                                                 navigation's STARTED, except
                                                 CRANE_ABORT_BLOCKED, which may come
                                                 with no STARTED (and no
                                                 STOPPED_LOADING) for a navigation
                                                 refused before it started */
    CRANE_EVENT_DOM_CONTENT_LOADED = 10,
    CRANE_EVENT_LOAD = 11,
    CRANE_EVENT_STOPPED_LOADING = 12,
    CRANE_EVENT_DOCUMENT_START = 13,          /* realm set up, no page script run */
    CRANE_EVENT_DIALOG_OPENING = 14,          /* tab; related: its navigable;
                                                 detail: crane_dialog_kind; message;
                                                 extra: prompt()'s default; url */
    CRANE_EVENT_DIALOG_CLOSED = 15,           /* flag: accepted; message: the
                                                 prompt's answer */
    CRANE_EVENT_WINDOW_OPEN = 16,             /* before the window exists: related:
                                                 the navigable asking; url; message:
                                                 the window name; extra: features,
                                                 comma-separated; flag: user gesture */
    CRANE_EVENT_DOCUMENT_OPENED = 17,         /* document.open() ran: url, its URL now */
    CRANE_EVENT_CRASHED = 18,                 /* the Browser crashed: every tab of it
                                                 is gone, no tab_destroyed is promised,
                                                 and every later call on it fails;
                                                 detail: crane_crash_reason */
    CRANE_EVENT_NETWORK_ALMOST_IDLE = 19,     /* the document's network has had no more
                                                 than two fetches in flight for 500 ms;
                                                 once per document */
    CRANE_EVENT_NETWORK_IDLE = 20             /* none in flight for 500 ms (Puppeteer's
                                                 networkidle0); once per document */
} crane_event_kind;

/* Why a Browser crashed (CRANE_EVENT_CRASHED). */
typedef enum {
    CRANE_CRASH_OUT_OF_MEMORY = 0   /* a page's script reached its memory limit */
} crane_crash_reason;

typedef enum { CRANE_INITIATOR_BROWSER_UI = 0, CRANE_INITIATOR_DOCUMENT = 1 } crane_navigation_initiator;
typedef enum {
    CRANE_READY_DOCUMENT = 0,
    CRANE_READY_NETWORK_ERROR = 1,
    CRANE_READY_NO_DOCUMENT = 2,   /* 204 or 205 */
    CRANE_READY_DOWNLOAD = 3
} crane_ready_outcome;
typedef enum {
    CRANE_SAME_DOCUMENT_FRAGMENT = 0,
    CRANE_SAME_DOCUMENT_PUSH = 1,
    CRANE_SAME_DOCUMENT_REPLACE = 2,
    CRANE_SAME_DOCUMENT_TRAVERSE = 3,
    CRANE_SAME_DOCUMENT_INTERCEPT = 4
} crane_same_document_kind;
typedef enum {
    CRANE_ABORT_SUPERSEDED = 0,              /* a later navigation or a traversal replaced it */
    CRANE_ABORT_STOPPED = 1,                 /* stopped (window.stop(), the embedder) */
    CRANE_ABORT_CANCELED_BY_BEFOREUNLOAD = 2,
    CRANE_ABORT_NAVIGABLE_GONE = 3,          /* its tab or frame went */
    CRANE_ABORT_BLOCKED = 4                  /* a policy refused it before its request,
                                                and nothing commits: the navigation
                                                rate limit, a web page's file: URL
                                                (both before STARTED), a frame's
                                                self-referential navigation. A
                                                policy that answers with an error
                                                page (CSP, frame-ancestors) is
                                                READY network error + COMMITTED */
} crane_abort_reason;
typedef enum {
    CRANE_DIALOG_ALERT = 0,
    CRANE_DIALOG_CONFIRM = 1,
    CRANE_DIALOG_PROMPT = 2,
    CRANE_DIALOG_BEFOREUNLOAD = 3
} crane_dialog_kind;
#define CRANE_COMMITTED_ERROR_PAGE 1u
#define CRANE_COMMITTED_RESTORED 2u   /* shown again from the back/forward cache */

typedef struct {
    uint32_t struct_size;
    uint32_t kind;              /* crane_event_kind */
    uint64_t tab;               /* the tab, or the navigable the event is
                                   about (a frame's, a navigation's) */
    uint64_t related;           /* tab_created: its opener (0: none);
                                   frame_created: the parent navigable;
                                   dialog_*, window_open: the navigable */
    bool created_by_web_content;/* tab_created: a page's popup */
    const char *url;            /* see the kinds; borrowed for the call */
    /* Read the fields below only when struct_size covers them. */
    uint64_t navigation_id;     /* navigation events: CDP's loaderId; 0 none */
    uint32_t detail;            /* see the kinds */
    uint32_t http_status;       /* navigation_ready */
    const char *message;        /* see the kinds; borrowed for the call */
    const char *extra;          /* see the kinds; borrowed for the call */
    bool flag;                  /* dialog_closed: accepted;
                                   window_open: a user gesture */
} crane_event_t;

/* Called on the Browser's thread, in order. Must not block or call back. */
typedef void (*crane_event_fn)(void *context, const crane_event_t *event);

/* ---- Browsers --------------------------------------------------------- */

typedef enum {
    CRANE_PROXY_SYSTEM = 0,     /* http_proxy/https_proxy/no_proxy */
    CRANE_PROXY_DIRECT = 1,
    CRANE_PROXY_MANUAL = 2,
    CRANE_PROXY_PAC = 3,        /* CRANE_ERR_UNSUPPORTED until 0.2 */
    CRANE_PROXY_AUTODETECT = 4  /* CRANE_ERR_UNSUPPORTED until 0.2 */
} crane_proxy_kind;

typedef struct {
    uint32_t kind;              /* crane_proxy_kind */
    const char *http;           /* manual: for http: and ws: URLs */
    const char *ssl;            /* manual: for https: and wss: URLs */
    const char *no_proxy;       /* manual: comma-separated hosts */
    const char *pac_url;
} crane_proxy_t;

typedef struct {
    uint32_t struct_size;
    const char *profile_dir;    /* NULL: in memory; a directory: the
                                   Browser's stores persist there, and it
                                   holds it while it lives (a second live
                                   Browser on it: CRANE_ERR_PROFILE_IN_USE) */
    const char *user_agent;     /* NULL: Crane's */
    const crane_proxy_t *proxy; /* NULL: system */
    bool accept_insecure_certs;
    crane_event_fn on_event;    /* NULL: no events */
    void *event_context;
    bool answers_dialogs;       /* the embedder answers every dialog
                                   (crane_tab_answer_dialog); false: the
                                   platform's dialog does */
    uint32_t focus_mode;        /* crane_focus_mode: which tabs have
                                   system focus (document.hasFocus(),
                                   :focus) */
    uint32_t color_scheme;      /* crane_color_scheme: the user's preferred
                                   color scheme (prefers-color-scheme);
                                   light by default, never the OS's */
    uint64_t js_memory_limit;   /* bytes each of the Browser's agents' script
                                   may hold; script past it crashes the
                                   Browser (CRANE_EVENT_CRASHED) or kills its
                                   worker, never the process. 0: the
                                   engine's own ceiling */
    bool disable_back_forward_cache; /* Chrome's --disable-back-forward-cache:
                                   no page is kept in the back/forward cache,
                                   a traversal back loads it again (its
                                   notRestoredReasons say "masked") */
    uint32_t back_forward_cache_size; /* pages the back/forward cache keeps;
                                   0: the default, 8 */
    uint32_t back_forward_cache_ttl_seconds; /* how long a page stays in it;
                                   0: the default, 600 */
    bool enable_test_utils;     /* the TestUtils Standard's testing API
                                   (TestUtils.gc()): false, the default,
                                   exposes none, as a shipping browser;
                                   true for an embedder running tests
                                   (web-platform-tests) */
} crane_browser_options_t;

typedef enum {
    CRANE_FOCUS_EVERY_TAB = 0,  /* every tab, as headless Chrome (default) */
    CRANE_FOCUS_ACTIVE_TAB = 1  /* only the tab crane_tab_activate names:
                                   an embedder showing one tab at a time */
} crane_focus_mode;

typedef enum {
    CRANE_COLOR_SCHEME_LIGHT = 0, /* the default */
    CRANE_COLOR_SCHEME_DARK = 1
} crane_color_scheme;

/* A Browser on a thread of its own, sharing nothing with any other. */
crane_status crane_browser_create(const crane_browser_options_t *options, crane_browser_t **out);
/* Every tab closed without prompting; the thread joined. */
void crane_browser_destroy(crane_browser_t *browser);

/* ---- Tabs ------------------------------------------------------------- */

typedef struct {
    crane_tab_id id;
    crane_tab_id opener;        /* 0: none */
    bool created_by_web_content;
    char *url;
    char *title;
} crane_tab_info_t;

typedef struct {
    char *url;                  /* the active document's URL then */
} crane_navigate_result_t;

#define CRANE_EVAL_AWAIT_PROMISE 1u
#define CRANE_EVAL_USER_ACTIVATION 2u

typedef struct {
    bool exception;             /* json is the exception's details */
    char *json;                 /* else a BiDi script.RemoteValue */
} crane_evaluate_result_t;

/* What crane_tab_evaluate_with_options takes besides the source. */
#define CRANE_EVAL_TIMEOUT_NONE 0xffffffffu  /* timeout_ms: wait for as long as it takes */
typedef struct {
    uint32_t struct_size;
    uint32_t flags;             /* CRANE_EVAL_* */
    uint32_t timeout_ms;        /* how long the call waits for the evaluation's
                                   answer - an awaited promise's settling
                                   included - before CRANE_ERR_TIMEOUT; the
                                   script itself is not stopped. 0: 30,000 ms,
                                   crane_tab_evaluate's (WebDriver's default
                                   script timeout) */
} crane_evaluate_options_t;

crane_status crane_tab_create(crane_browser_t *browser, const char *url /* NULL: about:blank */,
                              bool background, crane_tab_id *out);
crane_status crane_tab_list(crane_browser_t *browser, crane_tab_info_t **out, size_t *count);
void         crane_tab_info_free(crane_tab_info_t *infos, size_t count);
crane_status crane_tab_activate(crane_browser_t *browser, crane_tab_id tab);
crane_status crane_tab_navigate(crane_browser_t *browser, crane_tab_id tab, const char *url,
                                crane_readiness wait, crane_navigate_result_t *out /* may be NULL */);
crane_status crane_tab_reload(crane_browser_t *browser, crane_tab_id tab, crane_readiness wait,
                              crane_navigate_result_t *out /* may be NULL */);
void         crane_navigate_result_free(crane_navigate_result_t *result);
crane_status crane_tab_traverse_history(crane_browser_t *browser, crane_tab_id tab, int32_t delta);
/* Evaluate `len` bytes of UTF-8 `source` in a tab (BiDi script.evaluate),
 * waiting at most 30 s for its answer: crane_tab_evaluate_with_options with
 * these flags and timeout_ms 0. */
crane_status crane_tab_evaluate(crane_browser_t *browser, crane_tab_id tab, const char *source, size_t len,
                                uint32_t flags, crane_evaluate_result_t *out);
/* The same, with options (NULL: crane_tab_evaluate's, no flags): each call
 * says how long it waits, as CDP's Runtime.evaluate takes `timeout` and
 * WebDriver's session script timeout may change between commands. */
crane_status crane_tab_evaluate_with_options(crane_browser_t *browser, crane_tab_id tab, const char *source,
                                             size_t len, const crane_evaluate_options_t *options,
                                             crane_evaluate_result_t *out);
void         crane_evaluate_result_free(crane_evaluate_result_t *result);
/* prompt_unload: the page's beforeunload runs, and a prompt it asks for is
 * answered (answers_dialogs: by the embedder) before the call returns;
 * answered "stay", the tab stays open: CRANE_ERR_CLOSE_CANCELED. */
crane_status crane_tab_close(crane_browser_t *browser, crane_tab_id tab, bool prompt_unload);
/* Answer the dialog open in a tab: any thread, the event callback included.
 * text (NULL: none) is what an accepted prompt() returns. */
crane_status crane_tab_answer_dialog(crane_browser_t *browser, crane_tab_id tab, bool accept, const char *text);

/* ---- MCP server ------------------------------------------------------- */

typedef struct {
    uint32_t struct_size;
    const char *host;                    /* NULL or "": "127.0.0.1" (loopback);
                                            non-loopback requires TLS */
    uint16_t port;                       /* 0: any free port */
    bool tls;                            /* true: enable TLS on loopback too
                                            (non-loopback always enables TLS) */
    const char *cert_pem;                /* NULL: ephemeral self-signed cert */
    const char *key_pem;                 /* NULL unless cert_pem is set */
    bool memory_debugging;               /* enable heap snapshot analysis tools */
    const char *const *filesystem_roots; /* NULL: OS temp directory only */
    size_t filesystem_root_count;
    bool allow_unrestricted_paths;
    const char *const *allowed_origins;  /* NULL: reject all Origin headers */
    size_t allowed_origin_count;
} crane_mcp_options_t;

typedef struct {
    uint16_t port;                       /* bound TCP port */
    bool tls;                            /* true when TLS is active */
    char *bearer_token;                  /* 256-bit pre-shared bearer token (hex) */
    char *cert_fingerprint;              /* SHA-256 "AA:BB:..." when tls is true,
                                            else NULL */
} crane_mcp_info_t;

/* Start the Streamable HTTP MCP server on a Browser (options may be NULL for
 * loopback 127.0.0.1:0 defaults). Free `out` with crane_mcp_info_free. */
crane_status crane_browser_start_mcp(crane_browser_t *browser,
                                     const crane_mcp_options_t *options,
                                     crane_mcp_info_t *out);
/* Stop the Browser's MCP server (idempotent if not running).
 * crane_browser_destroy stops an active MCP server automatically. */
crane_status crane_browser_stop_mcp(crane_browser_t *browser);
void         crane_mcp_info_free(crane_mcp_info_t *info);

#ifdef __cplusplus
}
#endif

#endif /* CRANE_H */
