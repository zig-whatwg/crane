/*
 * libcrane's C API, tested from C (GitHub #521): what the suite's C files
 * share. Each case is a C function `crane_c_case_<name>(why, why_len)`,
 * made by CRANE_C_CASE, that returns 0 when it passed and 1 when it did not,
 * with what failed - file, line, the check and the values - written into
 * `why`. A *_test.zig file of this directory declares each and runs it as a
 * Zig test, so the launcher batches, seeds and times out every case on its
 * own (tests/AGENTS.md).
 *
 * The executable links libcrane as an embedder does (build.zig: the bundled
 * archive and the libraries its crane-link.txt names) and calls it only
 * through include/crane.h. A case's Browsers, servers, recorders and
 * temporary directories belong to its `crane_c_test`, which the runner ends
 * after the case returns, whether it passed or not: Browsers first (their
 * callbacks may touch the rest), then servers, recorders and directories.
 *
 * Copyright (c) Crane contributors. MIT License.
 */
#ifndef CRANE_C_API_TEST_H
#define CRANE_C_API_TEST_H

/* POSIX and the BSD socket options beside C11, which a strict -std=c11
 * hides: first, before any system header (each .c includes this first). */
#ifndef _DEFAULT_SOURCE
#define _DEFAULT_SOURCE
#endif
#ifndef _DARWIN_C_SOURCE
#define _DARWIN_C_SOURCE
#endif

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#include "crane.h"

typedef struct crane_c_test crane_c_test;
typedef struct crane_c_events crane_c_events;
typedef struct crane_c_server crane_c_server;

/* ---- Cases ------------------------------------------------------------- */

typedef int (*crane_c_case_fn)(crane_c_test *t);

/* Run `fn` with a fresh crane_c_test, end what it made, and answer 0 (pass)
 * or 1 with the reason in `why`. The process is started first
 * (crane_process_init), as an embedder's main does. */
int crane_c_run(crane_c_case_fn fn, char *why, size_t why_len, bool start_process);

#define CRANE_C_CASE_WITH(name, start)                                    \
    static int case_##name(crane_c_test *t);                              \
    int crane_c_case_##name(char *why, size_t why_len);                   \
    int crane_c_case_##name(char *why, size_t why_len) {                  \
        return crane_c_run(case_##name, why, why_len, start);             \
    }                                                                     \
    static int case_##name(crane_c_test *t)

/* A case of a process crane_process_init has started. */
#define CRANE_C_CASE(name) CRANE_C_CASE_WITH(name, true)
/* A case that calls crane_process_init itself. */
#define CRANE_C_CASE_UNSTARTED(name) CRANE_C_CASE_WITH(name, false)

/* Record a failure (printf-style) and answer 1. */
int crane_c_fail(crane_c_test *t, const char *file, int line, const char *format, ...)
    __attribute__((format(printf, 4, 5)));

const char *crane_c_status_name(crane_status status);

#define CHECK(cond)                                                                       \
    do {                                                                                  \
        if (!(cond)) return crane_c_fail(t, __FILE__, __LINE__, "check failed: %s", #cond); \
    } while (0)

#define CHECK_MSG(cond, ...)                                       \
    do {                                                           \
        if (!(cond)) return crane_c_fail(t, __FILE__, __LINE__, __VA_ARGS__); \
    } while (0)

#define CHECK_STATUS(call, want)                                                          \
    do {                                                                                  \
        crane_status got_ = (call);                                                       \
        crane_status want_ = (want);                                                      \
        if (got_ != want_)                                                                \
            return crane_c_fail(t, __FILE__, __LINE__, "%s: %s, expected %s", #call,      \
                                crane_c_status_name(got_), crane_c_status_name(want_));   \
    } while (0)

#define CHECK_OK(call) CHECK_STATUS(call, CRANE_OK)

#define CHECK_STR(got, want)                                                              \
    do {                                                                                  \
        const char *got_s_ = (got);                                                       \
        const char *want_s_ = (want);                                                     \
        if (got_s_ == NULL || strcmp(got_s_, want_s_) != 0)                               \
            return crane_c_fail(t, __FILE__, __LINE__, "%s: \"%s\", expected \"%s\"", #got, \
                                got_s_ ? got_s_ : "(null)", want_s_);                     \
    } while (0)

#define CHECK_CONTAINS(got, part)                                                         \
    do {                                                                                  \
        const char *got_s_ = (got);                                                       \
        const char *part_s_ = (part);                                                     \
        if (got_s_ == NULL || strstr(got_s_, part_s_) == NULL)                            \
            return crane_c_fail(t, __FILE__, __LINE__, "%s: \"%s\" does not hold \"%s\"",  \
                                #got, got_s_ ? got_s_ : "(null)", part_s_);               \
    } while (0)

#define CHECK_U64(got, want)                                                              \
    do {                                                                                  \
        uint64_t got_u_ = (uint64_t)(got);                                                \
        uint64_t want_u_ = (uint64_t)(want);                                              \
        if (got_u_ != want_u_)                                                            \
            return crane_c_fail(t, __FILE__, __LINE__, "%s: %llu, expected %llu", #got,   \
                                (unsigned long long)got_u_, (unsigned long long)want_u_); \
    } while (0)

/* ---- Browsers ---------------------------------------------------------- */

/* crane_browser_create, its Browser ended with the case. */
crane_status crane_c_browser(crane_c_test *t, const crane_browser_options_t *options, crane_browser_t **out);
/* End a Browser of the case before the case ends (crane_browser_destroy). */
void crane_c_end_browser(crane_c_test *t, crane_browser_t *browser);
/* Options with struct_size set and the rest zero: an in-memory Browser,
 * Crane's user agent, the DIRECT proxy (a test's requests never meet the
 * host's http_proxy), no events. */
crane_browser_options_t crane_c_options(void);
extern const crane_proxy_t crane_c_direct;

/* `source` evaluated in `tab`: CRANE_OK and its RemoteValue JSON in `json`
 * (at most json_len bytes, NUL-terminated), or the call's status. A thrown
 * exception answers CRANE_ERR_INTERNAL with the exception's JSON in `json`. */
crane_status crane_c_eval(crane_browser_t *b, crane_tab_id tab, const char *source, uint32_t flags,
                          char *json, size_t json_len);

#define CHECK_EVAL(b, tab, source, want)                                                  \
    do {                                                                                  \
        char json_[1024];                                                                 \
        crane_status s_ = crane_c_eval((b), (tab), (source), 0, json_, sizeof json_);     \
        if (s_ != CRANE_OK || strcmp(json_, (want)) != 0)                                 \
            return crane_c_fail(t, __FILE__, __LINE__, "%s: %s %s, expected %s", (source), \
                                crane_c_status_name(s_), json_, (want));                  \
    } while (0)

/* A new tab at `url` (NULL: about:blank) that has loaded (CRANE_READY_COMPLETE). */
crane_status crane_c_open(crane_browser_t *b, const char *url, crane_tab_id *out);

/* ---- Events ------------------------------------------------------------ */

typedef struct {
    uint32_t struct_size;
    uint32_t kind;
    uint64_t tab;
    uint64_t related;
    bool created_by_web_content;
    uint64_t navigation_id;
    uint32_t detail;
    uint32_t http_status;
    bool flag;
    bool has_url, has_message, has_extra;
    char url[512];
    char message[256];
    char extra[256];
    void *context; /* the event_context the callback was given */
} crane_c_event;

/* What the recorder does inside the callback, beside recording. */
typedef enum {
    CRANE_C_ANSWER_NONE = 0,
    CRANE_C_ANSWER_ACCEPT, /* crane_tab_answer_dialog(accept, answer_text) */
    CRANE_C_ANSWER_DISMISS
} crane_c_answer;

/* A recorder, ended with the case after its Browsers: an embedder's
 * on_event (crane_c_on_event) with this as its event_context. */
crane_c_events *crane_c_recorder(crane_c_test *t);
void crane_c_on_event(void *context, const crane_event_t *event);
/* Its options: crane_c_options() with on_event and event_context set. */
crane_browser_options_t crane_c_recorded_options(crane_c_events *events);
/* The Browser the callback answers dialogs on and probes (set once it is
 * made; before, the callback only records). */
void crane_c_events_attach(crane_c_events *events, crane_browser_t *browser);
void crane_c_events_answer(crane_c_events *events, crane_c_answer answer, const char *text);
/* Inside the callback, at the first event of `kind`: every tab call and
 * the MCP calls on the Browser, each answer kept for crane_c_probed. */
void crane_c_events_probe_at(crane_c_events *events, uint32_t kind);
/* The probes' answers, in crane_c_probe_names' order; how many ran. */
size_t crane_c_probed(crane_c_events *events, crane_status *out, size_t max);
extern const char *const crane_c_probe_names[];

size_t crane_c_event_count(crane_c_events *events);
crane_c_event crane_c_event_at(crane_c_events *events, size_t index);
/* The index of the first event of `kind` about `tab` (0: any tab) at or
 * after `from`, or -1. */
long crane_c_find(crane_c_events *events, uint32_t kind, uint64_t tab, size_t from);
/* The same, waiting for it: -1 only when the give-up limit (60 s - never a
 * claim about time, tests/AGENTS.md) passes first. */
long crane_c_wait(crane_c_events *events, uint32_t kind, uint64_t tab, size_t from);
/* `kind`'s events about `tab` at or after `from`, by detail. */
long crane_c_find_detail(crane_c_events *events, uint32_t kind, uint64_t tab, uint32_t detail, size_t from);
long crane_c_wait_detail(crane_c_events *events, uint32_t kind, uint64_t tab, uint32_t detail, size_t from);
const char *crane_c_event_name(uint32_t kind);
/* What was heard from `from` on, one event per entry - kind, tab, detail,
 * URL - into `out`, for a failure's text. */
const char *crane_c_describe(crane_c_events *events, size_t from, char *out, size_t len);

/* ---- A local HTTP server the case owns -------------------------------- */

/* A server on 127.0.0.1 (an ephemeral port), answering on a thread of its
 * own until the case ends. Its paths:
 *   /page /a /b /c  an HTML page titled "page", "a", "b", "c"
 *   /204            204 No Content
 *   /download       an attachment (Content-Disposition: attachment)
 *   /hang           never answered while the server lives
 *   anything else   404
 * A request in a proxy's absolute form (GET http://host/path) is answered
 * by its path. Each request's line, Host and User-Agent are kept. */
crane_c_server *crane_c_serve(crane_c_test *t);
uint16_t crane_c_server_port(crane_c_server *server);
/* "http://127.0.0.1:<port><path>" into `out`. */
const char *crane_c_server_url(crane_c_server *server, const char *path, char *out, size_t len);
size_t crane_c_server_requests(crane_c_server *server);
/* Request `index` (0 the first): its request line, Host and User-Agent
 * headers; false past the last. */
bool crane_c_server_request(crane_c_server *server, size_t index, char *line, size_t line_len, char *host,
                            size_t host_len, char *user_agent, size_t ua_len);
/* A loopback port nothing listens on (bound, then closed). */
uint16_t crane_c_closed_port(void);

/* An HTTP request to 127.0.0.1:port; the whole response into `out`. */
bool crane_c_http(uint16_t port, const char *request, char *out, size_t out_len);

/* ---- Files ------------------------------------------------------------- */

/* A new directory, removed with everything in it when the case ends. */
const char *crane_c_temp_dir(crane_c_test *t);
bool crane_c_write_file(const char *dir, const char *name, const char *contents);

#endif /* CRANE_C_API_TEST_H */
