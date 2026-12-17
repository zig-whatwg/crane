/*
 * Events through crane.h, from C (GitHub #521): every crane_event_kind a C
 * embedder's on_event hears, each made by a local page, with the fields
 * crane.h lists beside its kind - and the details' values (initiators,
 * ready outcomes, same-document kinds, abort reasons, committed bits).
 * Dialogs are c_api_dialogs.c's; CRANE_EVENT_CRASHED is c_api_browser.c's.
 *
 * Copyright (c) Crane contributors. MIT License.
 */
#include "c_api.h"

#include <stdio.h>
#include <string.h>

/* A Browser of the case whose events `events` records. */
static crane_status recorded_browser(crane_c_test *t, crane_c_events **events, crane_browser_t **b) {
    *events = crane_c_recorder(t);
    if (*events == NULL) return CRANE_ERR_OUT_OF_MEMORY;
    crane_browser_options_t options = crane_c_recorded_options(*events);
    crane_status status = crane_c_browser(t, &options, b);
    if (status == CRANE_OK) crane_c_events_attach(*events, *b);
    return status;
}

static bool ends_with(const char *text, const char *end) {
    size_t a = strlen(text), b = strlen(end);
    return a >= b && strcmp(text + a - b, end) == 0;
}

/* Wait for an event (crane_c_wait), failing the case without it; `into`
 * takes its index. */
#define WAIT_AT(into, events, kind, tab, from)                                                     \
    do {                                                                                           \
        long at_ = crane_c_wait((events), (kind), (tab), (from));                                  \
        char heard_[4096];                                                                         \
        if (at_ < 0)                                                                               \
            return crane_c_fail(t, __FILE__, __LINE__, "no %s for tab %llu after event %zu; heard: %s", \
                                crane_c_event_name(kind), (unsigned long long)(tab), (size_t)(from),  \
                                crane_c_describe((events), (from), heard_, sizeof heard_));          \
        (into) = (size_t)at_;                                                                      \
    } while (0)

#define WAIT_DETAIL_AT(into, events, kind, tab, detail, from)                                      \
    do {                                                                                           \
        long at_ = crane_c_wait_detail((events), (kind), (tab), (detail), (from));                 \
        char heard_[4096];                                                                         \
        if (at_ < 0)                                                                               \
            return crane_c_fail(t, __FILE__, __LINE__, "no %s with detail %u for tab %llu after event %zu; heard: %s", \
                                crane_c_event_name(kind), (unsigned)(detail), (unsigned long long)(tab),  \
                                (size_t)(from), crane_c_describe((events), (from), heard_, sizeof heard_)); \
        (into) = (size_t)at_;                                                                      \
    } while (0)

/* The same, the index not kept. */
#define WAIT_ANY(events, kind, tab, from)                    \
    do {                                                     \
        size_t any_;                                         \
        WAIT_AT(any_, events, kind, tab, from);              \
        (void)any_;                                          \
    } while (0)

#define WAIT_DETAIL_ANY(events, kind, tab, detail, from)     \
    do {                                                     \
        size_t any_;                                         \
        WAIT_DETAIL_AT(any_, events, kind, tab, detail, from); \
        (void)any_;                                          \
    } while (0)

CRANE_C_CASE(events_tab_created_and_destroyed) {
    crane_c_events *events = NULL;
    crane_browser_t *b = NULL;
    CHECK_OK(recorded_browser(t, &events, &b));
    crane_tab_id tab = 0;
    CHECK_OK(crane_tab_create(b, "data:text/html,<title>t</title>", false, &tab));
    size_t created = 0;
    WAIT_AT(created, events, CRANE_EVENT_TAB_CREATED, tab, 0);
    crane_c_event e = crane_c_event_at(events, created);
    CHECK_U64(e.struct_size, sizeof(crane_event_t));
    CHECK(e.context == events);
    CHECK_U64(e.related, 0);
    CHECK(!e.created_by_web_content);
    CHECK(e.has_url);
    CHECK_OK(crane_tab_close(b, tab, false));
    WAIT_ANY(events, CRANE_EVENT_TAB_DESTROYED, tab, created);
    return 0;
}

CRANE_C_CASE(events_tab_created_names_its_first_url) {
    /* crane_event_t.url for TAB_CREATED: where the tab's first navigation
     * goes (src/browser/capi_types.zig, host_events TabCreated.url). */
    crane_c_events *events = NULL;
    crane_browser_t *b = NULL;
    CHECK_OK(recorded_browser(t, &events, &b));
    crane_tab_id tab = 0;
    CHECK_OK(crane_tab_create(b, "data:text/html,<title>t</title>", false, &tab));
    size_t created = 0;
    WAIT_AT(created, events, CRANE_EVENT_TAB_CREATED, tab, 0);
    crane_c_event e = crane_c_event_at(events, created);
    CHECK_STR(e.url, "data:text/html,<title>t</title>");
    return 0;
}

CRANE_C_CASE(events_navigation_milestones_in_order) {
    crane_c_events *events = NULL;
    crane_browser_t *b = NULL;
    CHECK_OK(recorded_browser(t, &events, &b));
    crane_tab_id tab = 0;
    CHECK_OK(crane_tab_create(b, NULL, false, &tab));
    size_t from = crane_c_event_count(events);
    const char *url = "data:text/html,<title>n</title>";
    CHECK_OK(crane_tab_navigate(b, tab, url, CRANE_READY_COMPLETE, NULL));

    size_t started = 0;
    WAIT_AT(started, events, CRANE_EVENT_NAVIGATION_STARTED, tab, from);
    crane_c_event e = crane_c_event_at(events, started);
    CHECK_U64(e.detail, CRANE_INITIATOR_BROWSER_UI);
    CHECK_STR(e.url, url);
    uint64_t navigation = e.navigation_id;
    CHECK(navigation != 0);

    size_t ready = 0;
    WAIT_AT(ready, events, CRANE_EVENT_NAVIGATION_READY, tab, started);
    e = crane_c_event_at(events, ready);
    CHECK_U64(e.detail, CRANE_READY_DOCUMENT);
    CHECK_U64(e.http_status, 200);
    CHECK_STR(e.extra, "text/html");
    CHECK_U64(e.navigation_id, navigation);

    size_t committed = 0;
    WAIT_AT(committed, events, CRANE_EVENT_NAVIGATION_COMMITTED, tab, ready);
    e = crane_c_event_at(events, committed);
    CHECK_STR(e.url, url);
    CHECK_STR(e.extra, "text/html");
    CHECK_U64(e.detail, 0);
    CHECK_U64(e.navigation_id, navigation);

    size_t dcl = 0;
    WAIT_AT(dcl, events, CRANE_EVENT_DOM_CONTENT_LOADED, tab, committed);
    size_t load = 0;
    WAIT_AT(load, events, CRANE_EVENT_LOAD, tab, dcl);
    WAIT_ANY(events, CRANE_EVENT_STOPPED_LOADING, tab, load);
    /* Its network idleness (GitHub #529): almost idle, then idle, 500 ms
     * after its DOMContentLoaded - heard on the Browser's own thread, whose
     * loop wakes for the engine's check. */
    size_t almost_idle = 0;
    WAIT_AT(almost_idle, events, CRANE_EVENT_NETWORK_ALMOST_IDLE, tab, dcl);
    WAIT_ANY(events, CRANE_EVENT_NETWORK_IDLE, tab, almost_idle);
    /* The new document's start: after its commit, before its load. */
    size_t start = 0;
    WAIT_AT(start, events, CRANE_EVENT_DOCUMENT_START, tab, committed);
    CHECK(start < load);
    return 0;
}

CRANE_C_CASE(events_navigation_by_the_document) {
    crane_c_server *server = crane_c_serve(t);
    CHECK(server != NULL);
    crane_c_events *events = NULL;
    crane_browser_t *b = NULL;
    CHECK_OK(recorded_browser(t, &events, &b));
    char url[128];
    crane_tab_id tab = 0;
    CHECK_OK(crane_c_open(b, crane_c_server_url(server, "/a", url, sizeof url), &tab));
    size_t from = crane_c_event_count(events);
    char json[256];
    CHECK_OK(crane_c_eval(b, tab, "location.href = '/b'; 'went'", 0, json, sizeof json));
    size_t started = 0;
    WAIT_DETAIL_AT(started, events, CRANE_EVENT_NAVIGATION_STARTED, tab, CRANE_INITIATOR_DOCUMENT, from);
    crane_c_event e = crane_c_event_at(events, started);
    CHECK(ends_with(e.url, "/b"));
    WAIT_ANY(events, CRANE_EVENT_LOAD, tab, started);
    CHECK_EVAL(b, tab, "document.title", "{\"type\":\"string\",\"value\":\"b\"}");
    return 0;
}

CRANE_C_CASE(events_frame_created_and_destroyed) {
    crane_c_events *events = NULL;
    crane_browser_t *b = NULL;
    CHECK_OK(recorded_browser(t, &events, &b));
    crane_tab_id tab = 0;
    CHECK_OK(crane_tab_create(b, NULL, false, &tab));
    size_t from = crane_c_event_count(events);
    CHECK_OK(crane_tab_navigate(b, tab, "data:text/html,<iframe id=f></iframe>", CRANE_READY_COMPLETE, NULL));
    long at = -1;
    /* The frame's: its parent is the tab. */
    for (size_t i = from; i < crane_c_event_count(events); i++) {
        crane_c_event e = crane_c_event_at(events, i);
        if (e.kind == CRANE_EVENT_FRAME_CREATED && e.related == tab) {
            at = (long)i;
            break;
        }
    }
    CHECK_MSG(at >= 0, "no FRAME_CREATED with the tab as its parent");
    uint64_t frame = crane_c_event_at(events, (size_t)at).tab;
    CHECK(frame != 0 && frame != tab);
    char json[256];
    CHECK_OK(crane_c_eval(b, tab, "document.getElementById('f').remove(); 'removed'", 0, json, sizeof json));
    WAIT_ANY(events, CRANE_EVENT_FRAME_DESTROYED, frame, (size_t)at);
    return 0;
}

CRANE_C_CASE(events_same_document_navigations) {
    crane_c_server *server = crane_c_serve(t);
    CHECK(server != NULL);
    crane_c_events *events = NULL;
    crane_browser_t *b = NULL;
    CHECK_OK(recorded_browser(t, &events, &b));
    char url[128];
    crane_tab_id tab = 0;
    CHECK_OK(crane_c_open(b, crane_c_server_url(server, "/page", url, sizeof url), &tab));
    char json[256];
    size_t from = crane_c_event_count(events);
    CHECK_OK(crane_c_eval(b, tab, "location.hash = 'x'; 1", 0, json, sizeof json));
    size_t at = 0;
    WAIT_DETAIL_AT(at, events, CRANE_EVENT_NAVIGATION_SAME_DOCUMENT, tab, CRANE_SAME_DOCUMENT_FRAGMENT, from);
    CHECK(ends_with(crane_c_event_at(events, at).url, "/page#x"));

    from = crane_c_event_count(events);
    CHECK_OK(crane_c_eval(b, tab, "history.pushState(null, '', '/pushed'); 1", 0, json, sizeof json));
    WAIT_DETAIL_AT(at, events, CRANE_EVENT_NAVIGATION_SAME_DOCUMENT, tab, CRANE_SAME_DOCUMENT_PUSH, from);
    CHECK(ends_with(crane_c_event_at(events, at).url, "/pushed"));

    from = crane_c_event_count(events);
    CHECK_OK(crane_c_eval(b, tab, "history.replaceState(null, '', '/replaced'); 1", 0, json, sizeof json));
    WAIT_DETAIL_AT(at, events, CRANE_EVENT_NAVIGATION_SAME_DOCUMENT, tab, CRANE_SAME_DOCUMENT_REPLACE, from);
    CHECK(ends_with(crane_c_event_at(events, at).url, "/replaced"));

    from = crane_c_event_count(events);
    CHECK_OK(crane_c_eval(b, tab, "history.back(); 1", 0, json, sizeof json));
    WAIT_DETAIL_AT(at, events, CRANE_EVENT_NAVIGATION_SAME_DOCUMENT, tab, CRANE_SAME_DOCUMENT_TRAVERSE, from);
    CHECK(ends_with(crane_c_event_at(events, at).url, "/page#x"));

    /* No new document all along. */
    CHECK(crane_c_find(events, CRANE_EVENT_NAVIGATION_COMMITTED, tab, from) < 0);
    return 0;
}

CRANE_C_CASE(events_same_document_intercept) {
    /* The navigation API's intercept(): a same-document navigation of its
     * own kind. */
    crane_c_server *server = crane_c_serve(t);
    CHECK(server != NULL);
    crane_c_events *events = NULL;
    crane_browser_t *b = NULL;
    CHECK_OK(recorded_browser(t, &events, &b));
    char url[128];
    crane_tab_id tab = 0;
    CHECK_OK(crane_c_open(b, crane_c_server_url(server, "/page", url, sizeof url), &tab));
    char json[256];
    size_t from = crane_c_event_count(events);
    CHECK_OK(crane_c_eval(b, tab,
                          "navigation.addEventListener('navigate', (e) => e.intercept()); "
                          "navigation.navigate('/intercepted'); 1",
                          0, json, sizeof json));
    size_t at = 0;
    WAIT_DETAIL_AT(at, events, CRANE_EVENT_NAVIGATION_SAME_DOCUMENT, tab, CRANE_SAME_DOCUMENT_INTERCEPT, from);
    CHECK(ends_with(crane_c_event_at(events, at).url, "/intercepted"));
    return 0;
}

CRANE_C_CASE(events_ready_outcomes) {
    crane_c_server *server = crane_c_serve(t);
    CHECK(server != NULL);
    crane_c_events *events = NULL;
    crane_browser_t *b = NULL;
    CHECK_OK(recorded_browser(t, &events, &b));
    char url[128];
    crane_tab_id tab = 0;
    CHECK_OK(crane_c_open(b, crane_c_server_url(server, "/page", url, sizeof url), &tab));

    /* A 204: no document, the tab keeps its page. */
    size_t from = crane_c_event_count(events);
    CHECK_OK(crane_tab_navigate(b, tab, crane_c_server_url(server, "/204", url, sizeof url), CRANE_READY_COMPLETE, NULL));
    size_t at = 0;
    WAIT_AT(at, events, CRANE_EVENT_NAVIGATION_READY, tab, from);
    crane_c_event e = crane_c_event_at(events, at);
    CHECK_U64(e.detail, CRANE_READY_NO_DOCUMENT);
    CHECK_U64(e.http_status, 204);
    CHECK_EVAL(b, tab, "document.title", "{\"type\":\"string\",\"value\":\"page\"}");

    /* An attachment: a download, no document. */
    from = crane_c_event_count(events);
    CHECK_OK(crane_tab_navigate(b, tab, crane_c_server_url(server, "/download", url, sizeof url), CRANE_READY_COMPLETE, NULL));
    WAIT_AT(at, events, CRANE_EVENT_NAVIGATION_READY, tab, from);
    e = crane_c_event_at(events, at);
    CHECK_U64(e.detail, CRANE_READY_DOWNLOAD);
    CHECK_U64(e.http_status, 200);
    CHECK_STR(e.extra, "application/octet-stream");
    CHECK_EVAL(b, tab, "document.title", "{\"type\":\"string\",\"value\":\"page\"}");

    /* A port nothing listens on: a network error, and its error page commits. */
    snprintf(url, sizeof url, "http://127.0.0.1:%u/", (unsigned)crane_c_closed_port());
    from = crane_c_event_count(events);
    CHECK_OK(crane_tab_navigate(b, tab, url, CRANE_READY_COMPLETE, NULL));
    WAIT_AT(at, events, CRANE_EVENT_NAVIGATION_READY, tab, from);
    e = crane_c_event_at(events, at);
    CHECK_U64(e.detail, CRANE_READY_NETWORK_ERROR);
    CHECK_CONTAINS(e.message, "net::ERR_");
    WAIT_AT(at, events, CRANE_EVENT_NAVIGATION_COMMITTED, tab, at);
    e = crane_c_event_at(events, at);
    CHECK_MSG((e.detail & CRANE_COMMITTED_ERROR_PAGE) != 0, "the error page's NAVIGATION_COMMITTED detail is %u", e.detail);
    return 0;
}

/* A tab of a recorded Browser showing the server's /page. */
static crane_status page_tab(crane_c_test *t, crane_c_server **server, crane_c_events **events, crane_browser_t **b,
                             crane_tab_id *tab) {
    *server = crane_c_serve(t);
    if (*server == NULL) return CRANE_ERR_INTERNAL;
    crane_status status = recorded_browser(t, events, b);
    if (status != CRANE_OK) return status;
    char url[128];
    return crane_c_open(*b, crane_c_server_url(*server, "/page", url, sizeof url), tab);
}

/* A navigation of `tab` to the server's /hang - whose response never
 * comes - started and under way. */
static int start_hanging(crane_c_test *t, crane_c_server *server, crane_c_events *events, crane_browser_t *b,
                         crane_tab_id tab, size_t *from) {
    char url[128];
    *from = crane_c_event_count(events);
    CHECK_OK(crane_tab_navigate(b, tab, crane_c_server_url(server, "/hang", url, sizeof url), CRANE_READY_NONE, NULL));
    WAIT_ANY(events, CRANE_EVENT_NAVIGATION_STARTED, tab, *from);
    return 0;
}

CRANE_C_CASE(events_aborted_superseded_by_the_page) {
    crane_c_server *server = NULL;
    crane_c_events *events = NULL;
    crane_browser_t *b = NULL;
    crane_tab_id tab = 0;
    CHECK_OK(page_tab(t, &server, &events, &b, &tab));
    size_t from = 0;
    if (start_hanging(t, server, events, b, tab, &from)) return 1;
    char json[256];
    CHECK_OK(crane_c_eval(b, tab, "location.href = '/a'; 1", 0, json, sizeof json));
    WAIT_DETAIL_ANY(events, CRANE_EVENT_NAVIGATION_ABORTED, tab, CRANE_ABORT_SUPERSEDED, from);
    WAIT_ANY(events, CRANE_EVENT_LOAD, tab, from);
    CHECK_EVAL(b, tab, "document.title", "{\"type\":\"string\",\"value\":\"a\"}");
    return 0;
}

CRANE_C_CASE(events_aborted_superseded_by_the_embedder) {
    crane_c_server *server = NULL;
    crane_c_events *events = NULL;
    crane_browser_t *b = NULL;
    crane_tab_id tab = 0;
    CHECK_OK(page_tab(t, &server, &events, &b, &tab));
    size_t from = 0;
    if (start_hanging(t, server, events, b, tab, &from)) return 1;
    char url[128];
    CHECK_OK(crane_tab_navigate(b, tab, crane_c_server_url(server, "/a", url, sizeof url), CRANE_READY_COMPLETE, NULL));
    WAIT_DETAIL_ANY(events, CRANE_EVENT_NAVIGATION_ABORTED, tab, CRANE_ABORT_SUPERSEDED, from);
    CHECK_EVAL(b, tab, "document.title", "{\"type\":\"string\",\"value\":\"a\"}");
    return 0;
}

CRANE_C_CASE(events_aborted_superseded_by_a_traversal) {
    /* history.back() while /a's next navigation waits: the traversal to
     * /page replaces it (HTML "apply the history step" step 8.3.4 sets the
     * navigable's ongoing navigation to "traversal"). */
    crane_c_server *server = NULL;
    crane_c_events *events = NULL;
    crane_browser_t *b = NULL;
    crane_tab_id tab = 0;
    CHECK_OK(page_tab(t, &server, &events, &b, &tab));
    char url[128];
    CHECK_OK(crane_tab_navigate(b, tab, crane_c_server_url(server, "/a", url, sizeof url), CRANE_READY_COMPLETE, NULL));
    size_t from = 0;
    if (start_hanging(t, server, events, b, tab, &from)) return 1;
    char json[256];
    CHECK_OK(crane_c_eval(b, tab, "history.back(); 1", 0, json, sizeof json));
    WAIT_DETAIL_ANY(events, CRANE_EVENT_NAVIGATION_ABORTED, tab, CRANE_ABORT_SUPERSEDED, from);
    return 0;
}

CRANE_C_CASE(events_aborted_stopped) {
    crane_c_server *server = NULL;
    crane_c_events *events = NULL;
    crane_browser_t *b = NULL;
    crane_tab_id tab = 0;
    CHECK_OK(page_tab(t, &server, &events, &b, &tab));
    size_t from = 0;
    if (start_hanging(t, server, events, b, tab, &from)) return 1;
    char json[256];
    CHECK_OK(crane_c_eval(b, tab, "window.stop(); 'stopped'", 0, json, sizeof json));
    WAIT_DETAIL_ANY(events, CRANE_EVENT_NAVIGATION_ABORTED, tab, CRANE_ABORT_STOPPED, from);
    CHECK_EVAL(b, tab, "document.title", "{\"type\":\"string\",\"value\":\"page\"}");
    return 0;
}

CRANE_C_CASE(events_aborted_navigable_gone) {
    crane_c_server *server = NULL;
    crane_c_events *events = NULL;
    crane_browser_t *b = NULL;
    crane_tab_id tab = 0;
    CHECK_OK(page_tab(t, &server, &events, &b, &tab));
    size_t from = 0;
    if (start_hanging(t, server, events, b, tab, &from)) return 1;
    CHECK_OK(crane_tab_close(b, tab, false));
    WAIT_DETAIL_ANY(events, CRANE_EVENT_NAVIGATION_ABORTED, tab, CRANE_ABORT_NAVIGABLE_GONE, from);
    return 0;
}

CRANE_C_CASE(events_aborted_canceled_by_beforeunload) {
    crane_c_server *server = NULL;
    crane_c_events *events = NULL;
    crane_browser_t *b = NULL;
    crane_tab_id tab = 0;
    CHECK_OK(page_tab(t, &server, &events, &b, &tab));
    /* The page asks (with sticky activation), the embedder says stay. */
    crane_c_events_answer(events, CRANE_C_ANSWER_DISMISS, NULL);
    char json[256];
    CHECK_OK(crane_c_eval(b, tab,
                          "addEventListener('beforeunload', (e) => { e.preventDefault(); e.returnValue = 'stay'; }); 1",
                          CRANE_EVAL_USER_ACTIVATION, json, sizeof json));
    size_t from = crane_c_event_count(events);
    char url[128];
    crane_status went = crane_tab_navigate(b, tab, crane_c_server_url(server, "/b", url, sizeof url), CRANE_READY_COMPLETE, NULL);
    CHECK_MSG(went == CRANE_OK || went == CRANE_ERR_USER_PROMPT_OPEN, "crane_tab_navigate: %s", crane_c_status_name(went));
    WAIT_DETAIL_ANY(events, CRANE_EVENT_DIALOG_OPENING, tab, CRANE_DIALOG_BEFOREUNLOAD, from);
    WAIT_DETAIL_ANY(events, CRANE_EVENT_NAVIGATION_ABORTED, tab, CRANE_ABORT_CANCELED_BY_BEFOREUNLOAD, from);
    CHECK_EVAL(b, tab, "document.title", "{\"type\":\"string\",\"value\":\"page\"}");
    return 0;
}

/* ABORTED blocked (GitHub #532): the navigation `script` starts in a tab of
 * the server's /page is refused before its request, with no STARTED - its
 * navigable never started loading, so no STOPPED_LOADING either - and the
 * tab keeps its page. */
static int blocked_before_it_starts(crane_c_test *t, const char *script) {
    crane_c_server *server = NULL;
    crane_c_events *events = NULL;
    crane_browser_t *b = NULL;
    crane_tab_id tab = 0;
    CHECK_OK(page_tab(t, &server, &events, &b, &tab));
    size_t from = crane_c_event_count(events);
    char json[256];
    CHECK_OK(crane_c_eval(b, tab, script, 0, json, sizeof json));
    size_t at = 0;
    WAIT_DETAIL_AT(at, events, CRANE_EVENT_NAVIGATION_ABORTED, tab, CRANE_ABORT_BLOCKED, from);
    crane_c_event e = crane_c_event_at(events, at);
    CHECK(e.navigation_id != 0);
    CHECK_MSG(crane_c_find(events, CRANE_EVENT_NAVIGATION_STARTED, tab, from) < 0,
              "a navigation refused before it starts reported NAVIGATION_STARTED");
    CHECK_MSG(crane_c_find(events, CRANE_EVENT_STOPPED_LOADING, tab, at) < 0,
              "a navigation refused before it starts reported STOPPED_LOADING");
    CHECK_EVAL(b, tab, "document.title", "{\"type\":\"string\",\"value\":\"page\"}");
    return 0;
}

CRANE_C_CASE(events_aborted_blocked_by_the_navigation_rate_limit) {
    /* HTML navigate step 12: the navigable's "allowed to perform a
     * navigation or history update" returns blocked - every call counts,
     * and Crane allows 200 in its window - so the 201st, a navigation,
     * ends before it starts. */
    return blocked_before_it_starts(t, "for (let i = 0; i < 200; i++) {"
                                       " try { history.replaceState(null, '', '?' + i); } catch (e) {} }"
                                       " location.href = '/a'; 1");
}

CRANE_C_CASE(events_aborted_blocked_file_url_from_web_content) {
    /* A web page's navigation of its tab to a file: URL: refused, as every
     * browser refuses local resources to web content. */
    return blocked_before_it_starts(t, "location.href = 'file:///'; 1");
}

CRANE_C_CASE(events_aborted_blocked_self_referential_frame) {
    /* A frame's navigation to the URL two of its ancestors show is canceled
     * before its request (Chromium's self-reference bound): it started, so
     * its ABORTED follows its STARTED. */
    crane_c_server *server = NULL;
    crane_c_events *events = NULL;
    crane_browser_t *b = NULL;
    crane_tab_id tab = 0;
    CHECK_OK(page_tab(t, &server, &events, &b, &tab));
    size_t from = crane_c_event_count(events);
    char json[256];
    /* /page in a frame of /page is one level of self-reference, allowed;
     * /page in a frame of that frame is the second. */
    CHECK_OK(crane_c_eval(b, tab,
                          "new Promise((resolve) => {"
                          " const outer = document.createElement('iframe');"
                          " outer.onload = () => {"
                          "  if (outer.contentWindow.location.pathname !== '/page') return;"
                          "  const inner = outer.contentDocument.createElement('iframe');"
                          "  outer.contentDocument.body.append(inner);"
                          "  inner.contentWindow.location.href = '/page';"
                          "  resolve(1);"
                          " };"
                          " document.body.append(outer);"
                          " outer.contentWindow.location.href = '/page';"
                          "})",
                          CRANE_EVAL_AWAIT_PROMISE, json, sizeof json));
    size_t at = 0;
    WAIT_DETAIL_AT(at, events, CRANE_EVENT_NAVIGATION_ABORTED, 0, CRANE_ABORT_BLOCKED, from);
    crane_c_event aborted = crane_c_event_at(events, at);
    CHECK(aborted.tab != tab);
    long started = crane_c_find(events, CRANE_EVENT_NAVIGATION_STARTED, aborted.tab, from);
    CHECK_MSG(started >= 0 && (size_t)started < at, "the frame's blocked navigation reported no NAVIGATION_STARTED before it");
    CHECK_U64(crane_c_event_at(events, (size_t)started).navigation_id, aborted.navigation_id);
    return 0;
}

CRANE_C_CASE(events_document_opened) {
    crane_c_events *events = NULL;
    crane_browser_t *b = NULL;
    CHECK_OK(recorded_browser(t, &events, &b));
    crane_tab_id tab = 0;
    const char *url = "data:text/html,<title>before</title>";
    CHECK_OK(crane_c_open(b, url, &tab));
    size_t from = crane_c_event_count(events);
    CHECK_EVAL(b, tab, "document.open(); document.write('<title>written</title>'); document.close(); document.title",
               "{\"type\":\"string\",\"value\":\"written\"}");
    size_t at = 0;
    WAIT_AT(at, events, CRANE_EVENT_DOCUMENT_OPENED, tab, from);
    crane_c_event opened = crane_c_event_at(events, at);
    CHECK_STR(opened.url, url);
    return 0;
}

CRANE_C_CASE(events_window_open_then_popup_tab) {
    crane_c_events *events = NULL;
    crane_browser_t *b = NULL;
    CHECK_OK(recorded_browser(t, &events, &b));
    crane_tab_id tab = 0;
    CHECK_OK(crane_c_open(b, "data:text/html,<p>opener</p>", &tab));
    size_t from = crane_c_event_count(events);
    char json[256];
    CHECK_OK(crane_c_eval(b, tab, "void window.open('about:blank#popup', 'named', 'width=300,height=200')",
                          CRANE_EVAL_USER_ACTIVATION, json, sizeof json));
    size_t asked = 0;
    WAIT_AT(asked, events, CRANE_EVENT_WINDOW_OPEN, 0, from);
    crane_c_event e = crane_c_event_at(events, asked);
    CHECK_U64(e.tab, tab);
    CHECK(e.related != 0);
    CHECK_STR(e.url, "about:blank#popup");
    CHECK_STR(e.message, "named");
    CHECK_MSG(strncmp(e.extra, "width=300,height=200", 20) == 0, "WINDOW_OPEN features \"%s\"", e.extra);
    CHECK(e.flag);
    /* Then its tab: made by the page, the opener's. */
    size_t created = 0;
    WAIT_AT(created, events, CRANE_EVENT_TAB_CREATED, 0, asked);
    e = crane_c_event_at(events, created);
    CHECK(e.created_by_web_content);
    CHECK_U64(e.related, tab);
    crane_tab_id popup = e.tab;
    crane_tab_info_t *infos = NULL;
    size_t count = 0;
    CHECK_OK(crane_tab_list(b, &infos, &count));
    bool listed = false;
    for (size_t i = 0; i < count; i++) {
        if (infos[i].id != popup) continue;
        listed = infos[i].opener == tab && infos[i].created_by_web_content;
    }
    crane_tab_info_free(infos, count);
    CHECK_MSG(listed, "crane_tab_list does not list the popup %llu with its opener %llu", (unsigned long long)popup,
              (unsigned long long)tab);
    return 0;
}

/* The TAB_CREATED of the tab `script` (run with a user gesture in a tab of
 * the server's /page) makes: its url is where its first navigation goes,
 * the server's `path`. */
static int popup_names_its_url(crane_c_test *t, const char *script, const char *path) {
    crane_c_server *server = NULL;
    crane_c_events *events = NULL;
    crane_browser_t *b = NULL;
    crane_tab_id tab = 0;
    CHECK_OK(page_tab(t, &server, &events, &b, &tab));
    size_t from = crane_c_event_count(events);
    char json[256];
    CHECK_OK(crane_c_eval(b, tab, script, CRANE_EVAL_USER_ACTIVATION, json, sizeof json));
    size_t created = 0;
    WAIT_AT(created, events, CRANE_EVENT_TAB_CREATED, 0, from);
    crane_c_event e = crane_c_event_at(events, created);
    CHECK(e.created_by_web_content);
    char url[128];
    CHECK_STR(e.url, crane_c_server_url(server, path, url, sizeof url));
    return 0;
}

CRANE_C_CASE(events_tab_created_names_a_popups_url) {
    /* window.open(): the window open steps' urlRecord. */
    return popup_names_its_url(t, "void window.open('/a')", "/a");
}

CRANE_C_CASE(events_tab_created_names_a_links_url) {
    /* A hyperlink whose target names no navigable: "the rules for choosing
     * a navigable" make a new top-level traversable, which then navigates
     * to the link's URL. */
    return popup_names_its_url(t,
                               "const a = document.createElement('a'); a.href = '/b'; a.target = '_blank';"
                               " document.body.append(a); a.click(); 1",
                               "/b");
}

/* Navigate `tab` to the server's /a then /b, traverse back, and answer
 * the index of the traversal's NAVIGATION_COMMITTED. */
static int back_from_b(crane_c_test *t, crane_c_server *server, crane_c_events *events, crane_browser_t *b,
                       crane_tab_id tab, size_t *committed) {
    char url[128];
    CHECK_OK(crane_tab_navigate(b, tab, crane_c_server_url(server, "/a", url, sizeof url), CRANE_READY_COMPLETE, NULL));
    CHECK_OK(crane_tab_navigate(b, tab, crane_c_server_url(server, "/b", url, sizeof url), CRANE_READY_COMPLETE, NULL));
    size_t from = crane_c_event_count(events);
    CHECK_OK(crane_tab_traverse_history(b, tab, -1));
    WAIT_AT(*committed, events, CRANE_EVENT_NAVIGATION_COMMITTED, tab, from);
    crane_c_event e = crane_c_event_at(events, *committed);
    CHECK(ends_with(e.url, "/a"));
    if ((e.detail & CRANE_COMMITTED_RESTORED) == 0) {
        char reasons[1024];
        crane_c_eval(b, tab, "JSON.stringify(performance.getEntriesByType('navigation')[0].notRestoredReasons)", 0, reasons,
                     sizeof reasons);
        return crane_c_fail(t, __FILE__, __LINE__, "the traversal back committed with detail %u, not restored; notRestoredReasons %s",
                            e.detail, reasons);
    }
    CHECK_EVAL(b, tab, "document.title", "{\"type\":\"string\",\"value\":\"a\"}");
    return 0;
}

CRANE_C_CASE(events_restored_from_the_back_forward_cache) {
    /* A page's popup (no opener, so nothing holds it back): its pages are
     * the back/forward cache's. */
    crane_c_server *server = NULL;
    crane_c_events *events = NULL;
    crane_browser_t *b = NULL;
    crane_tab_id tab = 0;
    CHECK_OK(page_tab(t, &server, &events, &b, &tab));
    size_t from = crane_c_event_count(events);
    char json[256];
    CHECK_OK(crane_c_eval(b, tab, "void window.open('/c', '_blank', 'noopener')", CRANE_EVAL_USER_ACTIVATION, json, sizeof json));
    size_t created = 0;
    WAIT_AT(created, events, CRANE_EVENT_TAB_CREATED, 0, from);
    crane_tab_id popup = crane_c_event_at(events, created).tab;
    WAIT_ANY(events, CRANE_EVENT_LOAD, popup, created);
    size_t committed = 0;
    return back_from_b(t, server, events, b, popup, &committed);
}

CRANE_C_CASE(events_restored_in_an_embedder_tab) {
    /* The embedder's own tab: its pages are the back/forward cache's too. */
    crane_c_server *server = NULL;
    crane_c_events *events = NULL;
    crane_browser_t *b = NULL;
    crane_tab_id tab = 0;
    CHECK_OK(page_tab(t, &server, &events, &b, &tab));
    size_t committed = 0;
    return back_from_b(t, server, events, b, tab, &committed);
}
