/*
 * The process and Browsers through crane.h, from C (GitHub #521): process
 * init and shutdown, crane_version, and crane_browser_create with each
 * field of crane_browser_options_t - profile_dir, user_agent, each proxy
 * kind, accept_insecure_certs, focus_mode, color_scheme, js_memory_limit,
 * the back/forward cache's switch, size and time to live (GitHub #591),
 * the TestUtils switch (GitHub #601) - and an older embedder's shorter
 * struct.
 *
 * Copyright (c) Crane contributors. MIT License.
 */
#include "c_api.h"

#include <stdio.h>
#include <string.h>
#include <unistd.h>

/* crane_version() for the Zig side, which holds it to build.zig.zon's. */
const char *crane_c_version(void);
const char *crane_c_version(void) { return crane_version(); }

CRANE_C_CASE_UNSTARTED(process_init_version_and_shutdown) {
    /* Callable before crane_process_init: a static X.Y.Z or X.Y.Z-dev. */
    const char *version = crane_version();
    CHECK(version != NULL);
    unsigned major = 0, minor = 0, patch = 0;
    CHECK_MSG(sscanf(version, "%u.%u.%u", &major, &minor, &patch) == 3, "crane_version(): \"%s\" is not X.Y.Z", version);
    CHECK(crane_version() == version);

    CHECK_OK(crane_process_init(NULL));
    /* Again, with options: the process is started once and stays so. */
    crane_process_options_t options = {.struct_size = sizeof options, .snapshot_path = NULL};
    CHECK_OK(crane_process_init(&options));

    /* NULL options: an in-memory Browser with every default. */
    crane_browser_t *b = NULL;
    CHECK_OK(crane_c_browser(t, NULL, &b));
    CHECK(b != NULL);
    crane_tab_info_t *infos = NULL;
    size_t count = 0;
    CHECK_OK(crane_tab_list(b, &infos, &count));
    crane_tab_id first = count > 0 ? infos[0].id : 0;
    crane_tab_info_free(infos, count);
    CHECK_U64(count, 1);
    CHECK_EVAL(b, first, "6 * 7", "{\"type\":\"number\",\"value\":42}");
    crane_c_end_browser(t, b);
    /* After the last Browser. The engine keeps its platform until exit (it
     * cannot start twice), so nothing here may be observed after it. */
    crane_process_shutdown();
    return 0;
}

CRANE_C_CASE(browser_defaults) {
    crane_browser_t *b = NULL;
    crane_browser_options_t options = crane_c_options();
    CHECK_OK(crane_c_browser(t, &options, &b));
    crane_tab_info_t *infos = NULL;
    size_t count = 0;
    CHECK_OK(crane_tab_list(b, &infos, &count));
    crane_tab_info_t first = count > 0 ? infos[0] : (crane_tab_info_t){0};
    char url[64] = "", title[64] = "";
    if (count > 0) {
        snprintf(url, sizeof url, "%s", infos[0].url);
        snprintf(title, sizeof title, "%s", infos[0].title);
    }
    crane_tab_info_free(infos, count);
    /* Its first page: about:blank, made by the host. */
    CHECK_U64(count, 1);
    CHECK(first.id != 0);
    CHECK_U64(first.opener, 0);
    CHECK(!first.created_by_web_content);
    CHECK_STR(url, "about:blank");
    CHECK_STR(title, "");
    /* Crane's user agent; light, never the OS's appearance; every tab focused. */
    CHECK_EVAL(b, first.id, "navigator.userAgent.length > 0", "{\"type\":\"boolean\",\"value\":true}");
    CHECK_EVAL(b, first.id, "matchMedia('(prefers-color-scheme: dark)').matches", "{\"type\":\"boolean\",\"value\":false}");
    CHECK_EVAL(b, first.id, "document.hasFocus()", "{\"type\":\"boolean\",\"value\":true}");
    return 0;
}

CRANE_C_CASE(browser_user_agent) {
    crane_c_server *server = crane_c_serve(t);
    CHECK(server != NULL);
    crane_browser_options_t options = crane_c_options();
    options.user_agent = "CraneCTest/1.0 (C ABI)";
    crane_browser_t *b = NULL;
    CHECK_OK(crane_c_browser(t, &options, &b));
    char url[128];
    crane_tab_id tab = 0;
    CHECK_OK(crane_c_open(b, crane_c_server_url(server, "/page", url, sizeof url), &tab));
    CHECK_EVAL(b, tab, "navigator.userAgent", "{\"type\":\"string\",\"value\":\"CraneCTest/1.0 (C ABI)\"}");
    CHECK_EVAL(b, tab, "document.title", "{\"type\":\"string\",\"value\":\"page\"}");
    /* And on the wire. */
    char line[512], ua[256];
    CHECK(crane_c_server_request(server, 0, line, sizeof line, NULL, 0, ua, sizeof ua));
    CHECK_STR(line, "GET /page HTTP/1.1");
    CHECK_STR(ua, "CraneCTest/1.0 (C ABI)");
    return 0;
}

CRANE_C_CASE(browser_profile_dir_persisted_and_reopened) {
    const char *dir = crane_c_temp_dir(t);
    CHECK(dir != NULL);
    CHECK(crane_c_write_file(dir, "page.html", "<!doctype html><title>profile</title>"));
    char profile[1100], page[1100], lock[1200];
    snprintf(profile, sizeof profile, "%s/profile", dir);
    snprintf(page, sizeof page, "file://%s/page.html", dir);
    snprintf(lock, sizeof lock, "%s/LOCK", profile);

    crane_browser_options_t options = crane_c_options();
    options.profile_dir = profile;
    crane_browser_t *first = NULL;
    CHECK_OK(crane_c_browser(t, &options, &first));
    /* Held while it lives: a second live Browser on it is refused. */
    CHECK_MSG(access(lock, F_OK) == 0, "%s does not exist while its Browser lives", lock);
    crane_browser_t *second = (crane_browser_t *)&options;
    CHECK_STATUS(crane_browser_create(&options, &second), CRANE_ERR_PROFILE_IN_USE);
    CHECK(second == NULL);

    crane_tab_id tab = 0;
    CHECK_OK(crane_c_open(first, page, &tab));
    CHECK_EVAL(first, tab, "localStorage.setItem('kept', 'across Browsers'); 'set'", "{\"type\":\"string\",\"value\":\"set\"}");
    crane_c_end_browser(t, first);

    /* Reopened: free again, and what the first stored is there. */
    crane_browser_t *next = NULL;
    CHECK_OK(crane_c_browser(t, &options, &next));
    CHECK_OK(crane_c_open(next, page, &tab));
    CHECK_EVAL(next, tab, "localStorage.getItem('kept')", "{\"type\":\"string\",\"value\":\"across Browsers\"}");
    return 0;
}

CRANE_C_CASE(browser_proxy_kinds) {
    crane_browser_options_t options = crane_c_options();
    crane_browser_t *b = (crane_browser_t *)&options;
    /* A PAC file and auto-detection: CRANE_ERR_UNSUPPORTED until 0.2, no Browser. */
    crane_proxy_t pac = {.kind = CRANE_PROXY_PAC, .pac_url = "http://127.0.0.1:1/proxy.pac"};
    options.proxy = &pac;
    CHECK_STATUS(crane_browser_create(&options, &b), CRANE_ERR_UNSUPPORTED);
    CHECK(b == NULL);
    crane_proxy_t autodetect = {.kind = CRANE_PROXY_AUTODETECT};
    options.proxy = &autodetect;
    b = (crane_browser_t *)&options;
    CHECK_STATUS(crane_browser_create(&options, &b), CRANE_ERR_UNSUPPORTED);
    CHECK(b == NULL);
    /* A kind crane.h does not list. */
    crane_proxy_t unknown = {.kind = 99};
    options.proxy = &unknown;
    CHECK_STATUS(crane_browser_create(&options, &b), CRANE_ERR_INVALID_ARGUMENT);
    CHECK(b == NULL);
    /* The system's settings, and none: Browsers that run. */
    crane_proxy_t system = {.kind = CRANE_PROXY_SYSTEM};
    options.proxy = &system;
    CHECK_OK(crane_c_browser(t, &options, &b));
    crane_tab_id tab = 0;
    CHECK_OK(crane_c_open(b, NULL, &tab));
    CHECK_EVAL(b, tab, "1 + 1", "{\"type\":\"number\",\"value\":2}");
    options.proxy = &crane_c_direct;
    CHECK_OK(crane_c_browser(t, &options, &b));
    CHECK_OK(crane_c_open(b, NULL, &tab));
    CHECK_EVAL(b, tab, "2 + 2", "{\"type\":\"number\",\"value\":4}");
    return 0;
}

CRANE_C_CASE(browser_manual_proxy) {
    crane_c_server *proxy = crane_c_serve(t);
    crane_c_server *origin = crane_c_serve(t);
    CHECK(proxy != NULL && origin != NULL);
    char proxy_url[128];
    snprintf(proxy_url, sizeof proxy_url, "http://127.0.0.1:%u", (unsigned)crane_c_server_port(proxy));

    /* Every http: request goes to the proxy, in its absolute form: the
     * host is never resolved here. */
    crane_proxy_t manual = {.kind = CRANE_PROXY_MANUAL, .http = proxy_url, .ssl = proxy_url};
    crane_browser_options_t options = crane_c_options();
    options.proxy = &manual;
    crane_browser_t *b = NULL;
    CHECK_OK(crane_c_browser(t, &options, &b));
    crane_tab_id tab = 0;
    CHECK_OK(crane_c_open(b, "http://crane-c-abi.test/page", &tab));
    CHECK_EVAL(b, tab, "document.title", "{\"type\":\"string\",\"value\":\"page\"}");
    char line[512], host[256];
    CHECK(crane_c_server_request(proxy, 0, line, sizeof line, host, sizeof host, NULL, 0));
    CHECK_STR(line, "GET http://crane-c-abi.test/page HTTP/1.1");
    CHECK_STR(host, "crane-c-abi.test");

    /* A host no_proxy names bypasses it. */
    crane_proxy_t bypass = {.kind = CRANE_PROXY_MANUAL, .http = proxy_url, .no_proxy = "127.0.0.1"};
    options.proxy = &bypass;
    crane_browser_t *direct = NULL;
    CHECK_OK(crane_c_browser(t, &options, &direct));
    char url[128];
    CHECK_OK(crane_c_open(direct, crane_c_server_url(origin, "/a", url, sizeof url), &tab));
    CHECK_EVAL(direct, tab, "document.title", "{\"type\":\"string\",\"value\":\"a\"}");
    CHECK(crane_c_server_request(origin, 0, line, sizeof line, NULL, 0, NULL, 0));
    CHECK_STR(line, "GET /a HTTP/1.1");
    /* The proxy saw no request for the origin (only the first Browser's,
     * whose page may still ask for more of crane-c-abi.test). */
    char origin_host[64];
    snprintf(origin_host, sizeof origin_host, "127.0.0.1:%u", (unsigned)crane_c_server_port(origin));
    for (size_t i = 0; crane_c_server_request(proxy, i, line, sizeof line, host, sizeof host, NULL, 0); i++)
        CHECK_MSG(strcmp(host, origin_host) != 0, "the proxy carried \"%s\" for a host no_proxy names", line);
    return 0;
}

/* Navigate `tab` to `url` and answer the NAVIGATION_READY it made. */
static long ready_of(crane_c_events *events, crane_browser_t *b, crane_tab_id tab, const char *url) {
    size_t from = crane_c_event_count(events);
    if (crane_tab_navigate(b, tab, url, CRANE_READY_COMPLETE, NULL) != CRANE_OK) return -1;
    return crane_c_wait(events, CRANE_EVENT_NAVIGATION_READY, tab, from);
}

CRANE_C_CASE(browser_accept_insecure_certs) {
    /* A local HTTPS server with a self-signed certificate: a Browser's own
     * MCP server, on TLS. */
    crane_browser_t *host = NULL;
    crane_browser_options_t options = crane_c_options();
    CHECK_OK(crane_c_browser(t, &options, &host));
    crane_mcp_options_t mcp = {.struct_size = sizeof mcp, .tls = true};
    crane_mcp_info_t info;
    memset(&info, 0, sizeof info);
    CHECK_OK(crane_browser_start_mcp(host, &mcp, &info));
    char url[128];
    snprintf(url, sizeof url, "https://127.0.0.1:%u/", (unsigned)info.port);
    crane_mcp_info_free(&info);

    /* Verifying (the default): the certificate fails, an error page commits. */
    crane_c_events *strict_events = crane_c_recorder(t);
    CHECK(strict_events != NULL);
    crane_browser_options_t strict_options = crane_c_recorded_options(strict_events);
    crane_browser_t *strict = NULL;
    CHECK_OK(crane_c_browser(t, &strict_options, &strict));
    crane_tab_id tab = 0;
    CHECK_OK(crane_tab_create(strict, NULL, false, &tab));
    long ready = ready_of(strict_events, strict, tab, url);
    CHECK(ready >= 0);
    crane_c_event e = crane_c_event_at(strict_events, (size_t)ready);
    CHECK_MSG(e.detail == CRANE_READY_NETWORK_ERROR, "a strict Browser's NAVIGATION_READY detail %u, message \"%s\"", e.detail, e.message);
    CHECK_MSG(e.has_message && e.message[0] != '\0', "a network error's NAVIGATION_READY has no message");

    /* accept_insecure_certs: the same server's page commits. */
    crane_c_events *lax_events = crane_c_recorder(t);
    CHECK(lax_events != NULL);
    crane_browser_options_t lax_options = crane_c_recorded_options(lax_events);
    lax_options.accept_insecure_certs = true;
    crane_browser_t *lax = NULL;
    CHECK_OK(crane_c_browser(t, &lax_options, &lax));
    CHECK_OK(crane_tab_create(lax, NULL, false, &tab));
    ready = ready_of(lax_events, lax, tab, url);
    CHECK(ready >= 0);
    e = crane_c_event_at(lax_events, (size_t)ready);
    CHECK_MSG(e.detail == CRANE_READY_DOCUMENT, "an accept_insecure_certs Browser's NAVIGATION_READY detail %u, message \"%s\"", e.detail, e.message);
    CHECK_MSG(e.http_status >= 100, "NAVIGATION_READY http_status %u", e.http_status);
    return 0;
}

CRANE_C_CASE(browser_focus_mode_active_tab) {
    crane_browser_options_t options = crane_c_options();
    options.focus_mode = CRANE_FOCUS_ACTIVE_TAB;
    crane_browser_t *b = NULL;
    CHECK_OK(crane_c_browser(t, &options, &b));
    crane_tab_info_t *infos = NULL;
    size_t count = 0;
    CHECK_OK(crane_tab_list(b, &infos, &count));
    crane_tab_id first = count > 0 ? infos[0].id : 0;
    crane_tab_info_free(infos, count);
    const char *focused = "{\"type\":\"boolean\",\"value\":true}";
    const char *unfocused = "{\"type\":\"boolean\",\"value\":false}";
    CHECK_EVAL(b, first, "document.hasFocus()", focused);
    crane_tab_id second = 0;
    CHECK_OK(crane_tab_create(b, NULL, false, &second));
    CHECK_EVAL(b, second, "document.hasFocus()", focused);
    CHECK_EVAL(b, first, "document.hasFocus()", unfocused);
    CHECK_OK(crane_tab_activate(b, first));
    CHECK_EVAL(b, first, "document.hasFocus()", focused);
    CHECK_EVAL(b, second, "document.hasFocus()", unfocused);
    /* A background tab takes no focus. */
    crane_tab_id third = 0;
    CHECK_OK(crane_tab_create(b, NULL, true, &third));
    CHECK_EVAL(b, third, "document.hasFocus()", unfocused);
    CHECK_EVAL(b, first, "document.hasFocus()", focused);
    /* A mode crane.h does not list. */
    options.focus_mode = 7;
    crane_browser_t *refused = (crane_browser_t *)&options;
    CHECK_STATUS(crane_browser_create(&options, &refused), CRANE_ERR_INVALID_ARGUMENT);
    CHECK(refused == NULL);
    return 0;
}

CRANE_C_CASE(browser_color_scheme) {
    const char *query = "matchMedia('(prefers-color-scheme: dark)').matches";
    crane_browser_options_t options = crane_c_options();
    options.color_scheme = CRANE_COLOR_SCHEME_DARK;
    crane_browser_t *dark = NULL;
    CHECK_OK(crane_c_browser(t, &options, &dark));
    crane_tab_id tab = 0;
    CHECK_OK(crane_c_open(dark, NULL, &tab));
    CHECK_EVAL(dark, tab, query, "{\"type\":\"boolean\",\"value\":true}");
    options.color_scheme = CRANE_COLOR_SCHEME_LIGHT;
    crane_browser_t *light = NULL;
    CHECK_OK(crane_c_browser(t, &options, &light));
    CHECK_OK(crane_c_open(light, NULL, &tab));
    CHECK_EVAL(light, tab, query, "{\"type\":\"boolean\",\"value\":false}");
    options.color_scheme = 7;
    crane_browser_t *refused = (crane_browser_t *)&options;
    CHECK_STATUS(crane_browser_create(&options, &refused), CRANE_ERR_INVALID_ARGUMENT);
    CHECK(refused == NULL);
    return 0;
}

CRANE_C_CASE(browser_older_options_struct) {
    /* An embedder built against crane.h before answers_dialogs: its struct
     * ends at event_context, and the fields after it keep their defaults
     * whatever the bytes there hold. */
    crane_browser_options_t options = crane_c_options();
    options.struct_size = (uint32_t)offsetof(crane_browser_options_t, answers_dialogs);
    options.color_scheme = CRANE_COLOR_SCHEME_DARK;
    options.focus_mode = 7; /* refused if it were read */
    crane_browser_t *b = NULL;
    CHECK_OK(crane_c_browser(t, &options, &b));
    crane_tab_id tab = 0;
    CHECK_OK(crane_c_open(b, NULL, &tab));
    CHECK_EVAL(b, tab, "matchMedia('(prefers-color-scheme: dark)').matches", "{\"type\":\"boolean\",\"value\":false}");
    /* The smallest struct: struct_size alone. */
    crane_browser_options_t smallest = crane_c_options();
    smallest.struct_size = sizeof smallest.struct_size;
    smallest.user_agent = "never read";
    CHECK_OK(crane_c_browser(t, &smallest, &b));
    CHECK_OK(crane_c_open(b, NULL, &tab));
    CHECK_EVAL(b, tab, "navigator.userAgent === 'never read'", "{\"type\":\"boolean\",\"value\":false}");
    return 0;
}

CRANE_C_CASE(browser_js_memory_limit_crashes) {
    /* GH #418: a Browser whose page exhausts its script's memory crashes -
     * every tab of it - the process lives on, and the embedder hears
     * CRANE_EVENT_CRASHED once, with its reason, before nothing more. */
    crane_c_events *events = crane_c_recorder(t);
    CHECK(events != NULL);
    crane_browser_options_t options = crane_c_recorded_options(events);
    options.js_memory_limit = 48u * 1024u * 1024u;
    crane_browser_t *b = NULL;
    CHECK_OK(crane_c_browser(t, &options, &b));
    crane_browser_options_t other_options = crane_c_options();
    crane_browser_t *bystander = NULL;
    CHECK_OK(crane_c_browser(t, &other_options, &bystander));

    crane_tab_id tab = 0;
    CHECK_OK(crane_tab_create(b, NULL, false, &tab));
    /* A clean-up checkpoint that runs away. */
    const char *runaway = "function step() { return Promise.resolve().then(step) } step(); 1";
    crane_evaluate_result_t result;
    memset(&result, 0, sizeof result);
    crane_tab_evaluate(b, tab, runaway, strlen(runaway), 0, &result);
    crane_evaluate_result_free(&result);
    long crashed = crane_c_wait(events, CRANE_EVENT_CRASHED, 0, 0);
    CHECK_MSG(crashed >= 0, "no CRANE_EVENT_CRASHED");
    crane_c_event e = crane_c_event_at(events, (size_t)crashed);
    CHECK_U64(e.detail, CRANE_CRASH_OUT_OF_MEMORY);
    CHECK(crane_c_find(events, CRANE_EVENT_CRASHED, 0, (size_t)crashed + 1) < 0);
    long created = crane_c_find(events, CRANE_EVENT_TAB_CREATED, tab, 0);
    CHECK(created >= 0 && created < crashed);
    /* The crashed Browser answers no more; the other runs on. */
    char json[256];
    CHECK(crane_c_eval(b, tab, "1 + 1", 0, json, sizeof json) != CRANE_OK);
    crane_tab_id other = 0;
    CHECK_OK(crane_c_open(bystander, "data:text/html,<title>b</title>", &other));
    CHECK_EVAL(bystander, other, "[1, 2, 3].map((x) => x * 2).join()", "{\"type\":\"string\",\"value\":\"2,4,6\"}");
    return 0;
}

/* ---- The back/forward cache (GitHub #591) ------------------------------ */

/* Navigate `tab` to the server's `path`, loaded. */
static crane_status go_to(crane_browser_t *b, crane_c_server *server, crane_tab_id tab, const char *path) {
    char url[128];
    return crane_tab_navigate(b, tab, crane_c_server_url(server, path, url, sizeof url), CRANE_READY_COMPLETE, NULL);
}

/* Traverse `tab` by `delta` to the server's `path`: its NAVIGATION_COMMITTED
 * says whether the page was shown again from the back/forward cache
 * (`*restored`), and the page has loaded (or was shown) before it answers. */
static int traverse_to(crane_c_test *t, crane_c_events *events, crane_browser_t *b, crane_tab_id tab, int32_t delta,
                       const char *path, bool *restored) {
    size_t from = crane_c_event_count(events);
    CHECK_OK(crane_tab_traverse_history(b, tab, delta));
    long committed = crane_c_wait(events, CRANE_EVENT_NAVIGATION_COMMITTED, tab, from);
    CHECK_MSG(committed >= 0, "no NAVIGATION_COMMITTED after traversing by %d", (int)delta);
    crane_c_event e = crane_c_event_at(events, (size_t)committed);
    size_t url_len = strlen(e.url), path_len = strlen(path);
    CHECK_MSG(url_len >= path_len && strcmp(e.url + url_len - path_len, path) == 0, "the traversal committed %s, not %s",
              e.url, path);
    *restored = (e.detail & CRANE_COMMITTED_RESTORED) != 0;
    /* A page loaded anew: its load has run before the case reads it. */
    if (!*restored) CHECK_MSG(crane_c_wait(events, CRANE_EVENT_LOAD, tab, (size_t)committed) >= 0, "no LOAD after %s", path);
    return 0;
}

/* A Browser made with `options` (a recorder's, crane_c_recorded_options),
 * and a tab of it on the server's /a then /b. */
static int a_then_b(crane_c_test *t, crane_browser_options_t *options, crane_c_server *server, crane_browser_t **b,
                    crane_tab_id *tab) {
    CHECK_OK(crane_c_browser(t, options, b));
    CHECK_OK(crane_tab_create(*b, NULL, false, tab));
    CHECK_OK(go_to(*b, server, *tab, "/a"));
    CHECK_OK(go_to(*b, server, *tab, "/b"));
    return 0;
}

CRANE_C_CASE(browser_disable_back_forward_cache) {
    /* Chrome's --disable-back-forward-cache, an embedder's option: no page
     * is kept, a traversal back loads it again, and its not restored
     * reasons say "masked", as Chrome reports a disabled cache. */
    crane_c_server *server = crane_c_serve(t);
    crane_c_events *events = crane_c_recorder(t);
    CHECK(server != NULL && events != NULL);
    crane_browser_options_t options = crane_c_recorded_options(events);
    options.disable_back_forward_cache = true;
    crane_browser_t *b = NULL;
    crane_tab_id tab = 0;
    if (a_then_b(t, &options, server, &b, &tab) != 0) return 1;
    bool restored = true;
    if (traverse_to(t, events, b, tab, -1, "/a", &restored) != 0) return 1;
    CHECK_MSG(!restored, "a Browser with its back/forward cache disabled restored /a from it");
    CHECK_EVAL(b, tab, "performance.getEntriesByType('navigation')[0].notRestoredReasons.reasons.map((r) => r.reason).join()",
               "{\"type\":\"string\",\"value\":\"masked\"}");
    return 0;
}

CRANE_C_CASE(browser_back_forward_cache_size) {
    /* back_forward_cache_size 1: the Browser keeps the newest page it left,
     * and only that one. */
    crane_c_server *server = crane_c_serve(t);
    crane_c_events *events = crane_c_recorder(t);
    CHECK(server != NULL && events != NULL);
    crane_browser_options_t options = crane_c_recorded_options(events);
    options.back_forward_cache_size = 1;
    crane_browser_t *b = NULL;
    crane_tab_id tab = 0;
    if (a_then_b(t, &options, server, &b, &tab) != 0) return 1;
    CHECK_OK(go_to(b, server, tab, "/c"));
    bool restored = false;
    if (traverse_to(t, events, b, tab, -1, "/b", &restored) != 0) return 1;
    CHECK_MSG(restored, "/b, the newest page left, was not restored from a cache of size 1");
    if (traverse_to(t, events, b, tab, -1, "/a", &restored) != 0) return 1;
    CHECK_MSG(!restored, "/a was restored from a cache of size 1 that had kept /b after it");
    return 0;
}

CRANE_C_CASE(browser_back_forward_cache_ttl) {
    /* back_forward_cache_ttl_seconds 1: a page left two seconds ago is gone
     * from the cache; with the default time to live (600 s) it stays. */
    crane_c_server *server = crane_c_serve(t);
    crane_c_events *events = crane_c_recorder(t);
    CHECK(server != NULL && events != NULL);
    crane_browser_options_t options = crane_c_recorded_options(events);
    options.back_forward_cache_ttl_seconds = 1;
    crane_browser_t *b = NULL;
    crane_tab_id tab = 0;
    if (a_then_b(t, &options, server, &b, &tab) != 0) return 1;
    crane_c_events *default_events = crane_c_recorder(t);
    CHECK(default_events != NULL);
    crane_browser_options_t default_options = crane_c_recorded_options(default_events);
    crane_browser_t *kept = NULL;
    crane_tab_id kept_tab = 0;
    if (a_then_b(t, &default_options, server, &kept, &kept_tab) != 0) return 1;
    sleep(2);
    bool restored = true;
    if (traverse_to(t, events, b, tab, -1, "/a", &restored) != 0) return 1;
    CHECK_MSG(!restored, "/a was restored two seconds after it was left, past a time to live of 1 s");
    if (traverse_to(t, default_events, kept, kept_tab, -1, "/a", &restored) != 0) return 1;
    CHECK_MSG(restored, "/a was not restored two seconds after it was left, with the default time to live");
    return 0;
}

CRANE_C_CASE(browser_back_forward_cache_older_options_struct) {
    /* An embedder built against crane.h before the back/forward cache's
     * fields: its struct ends at js_memory_limit, and the cache keeps its
     * defaults whatever the bytes past it hold. */
    crane_c_server *server = crane_c_serve(t);
    crane_c_events *events = crane_c_recorder(t);
    CHECK(server != NULL && events != NULL);
    crane_browser_options_t options = crane_c_recorded_options(events);
    options.struct_size = (uint32_t)offsetof(crane_browser_options_t, disable_back_forward_cache);
    options.disable_back_forward_cache = true;
    options.back_forward_cache_size = 7;
    crane_browser_t *b = NULL;
    crane_tab_id tab = 0;
    if (a_then_b(t, &options, server, &b, &tab) != 0) return 1;
    bool restored = false;
    if (traverse_to(t, events, b, tab, -1, "/a", &restored) != 0) return 1;
    CHECK_MSG(restored, "an older options struct turned the back/forward cache off");
    return 0;
}

CRANE_C_CASE(browser_enable_test_utils) {
    /* The TestUtils Standard's testing API (GitHub #601): not exposed in the
     * default configuration (section 3, "Availability"), exposed with the
     * embedder's switch - and an older embedder's struct, which ends before
     * the field, keeps the default whatever the byte past it holds. */
    crane_browser_options_t options = crane_c_options();
    crane_browser_t *b = NULL;
    crane_tab_id tab = 0;
    CHECK_OK(crane_c_browser(t, &options, &b));
    CHECK_OK(crane_c_open(b, NULL, &tab));
    CHECK_EVAL(b, tab, "typeof TestUtils", "{\"type\":\"string\",\"value\":\"undefined\"}");

    crane_browser_options_t on = crane_c_options();
    on.enable_test_utils = true;
    CHECK_OK(crane_c_browser(t, &on, &b));
    CHECK_OK(crane_c_open(b, NULL, &tab));
    CHECK_EVAL(b, tab, "typeof TestUtils.gc", "{\"type\":\"string\",\"value\":\"function\"}");

    crane_browser_options_t older = crane_c_options();
    older.struct_size = (uint32_t)offsetof(crane_browser_options_t, enable_test_utils);
    older.enable_test_utils = true;
    CHECK_OK(crane_c_browser(t, &older, &b));
    CHECK_OK(crane_c_open(b, NULL, &tab));
    CHECK_EVAL(b, tab, "typeof TestUtils", "{\"type\":\"string\",\"value\":\"undefined\"}");
    return 0;
}
