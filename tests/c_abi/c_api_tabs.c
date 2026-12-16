/*
 * Tabs through crane.h, from C (GitHub #521): create, list and its free,
 * activate, navigate at each readiness and its result's free, reload,
 * traverse history, evaluate with each flag and its result's free, close.
 *
 * Copyright (c) Crane contributors. MIT License.
 */
#include "c_api.h"

#include <stdio.h>
#include <string.h>

/* The tab `id` in a fresh crane_tab_list: its index, or -1. */
static long listed(crane_browser_t *b, crane_tab_id id, size_t *count_out, crane_tab_info_t *copy) {
    crane_tab_info_t *infos = NULL;
    size_t count = 0;
    if (crane_tab_list(b, &infos, &count) != CRANE_OK) return -2;
    long at = -1;
    for (size_t i = 0; i < count; i++) {
        if (infos[i].id != id) continue;
        at = (long)i;
        if (copy != NULL) *copy = infos[i];
    }
    if (count_out != NULL) *count_out = count;
    /* The strings go with the free: a copy keeps the numbers only. */
    if (copy != NULL) copy->url = copy->title = NULL;
    crane_tab_info_free(infos, count);
    return at;
}

CRANE_C_CASE(tabs_create_list_activate_close) {
    crane_browser_options_t options = crane_c_options();
    crane_browser_t *b = NULL;
    CHECK_OK(crane_c_browser(t, &options, &b));
    size_t count = 0;
    CHECK(listed(b, 0, &count, NULL) == -1);
    CHECK_U64(count, 1);

    crane_tab_id one = 0, two = 0;
    CHECK_OK(crane_tab_create(b, "data:text/html,<title>one</title>", false, &one));
    CHECK_OK(crane_tab_create(b, NULL, true, &two));
    CHECK(one != 0 && two != 0 && one != two);
    CHECK_OK(crane_tab_navigate(b, one, "data:text/html,<title>one</title>", CRANE_READY_COMPLETE, NULL));

    crane_tab_info_t *infos = NULL;
    CHECK_OK(crane_tab_list(b, &infos, &count));
    CHECK_U64(count, 3);
    bool saw_one = false, saw_two = false;
    for (size_t i = 0; i < count; i++) {
        CHECK_U64(infos[i].opener, 0);
        CHECK(!infos[i].created_by_web_content);
        CHECK(infos[i].url != NULL && infos[i].title != NULL);
        if (infos[i].id == one) {
            saw_one = true;
            CHECK_STR(infos[i].url, "data:text/html,<title>one</title>");
            CHECK_STR(infos[i].title, "one");
        }
        if (infos[i].id == two) {
            saw_two = true;
            CHECK_STR(infos[i].url, "about:blank");
        }
    }
    crane_tab_info_free(infos, count);
    CHECK(saw_one && saw_two);

    CHECK_OK(crane_tab_activate(b, two));
    CHECK_OK(crane_tab_activate(b, one));
    CHECK_OK(crane_tab_close(b, two, false));
    CHECK_STATUS(crane_tab_close(b, two, false), CRANE_ERR_NO_SUCH_TAB);
    CHECK_STATUS(crane_tab_activate(b, two), CRANE_ERR_NO_SUCH_TAB);
    CHECK(listed(b, two, &count, NULL) == -1);
    CHECK_U64(count, 2);
    /* An empty list frees as one. */
    crane_tab_info_free(NULL, 0);
    return 0;
}

CRANE_C_CASE(tabs_navigate_each_readiness) {
    crane_c_server *server = crane_c_serve(t);
    CHECK(server != NULL);
    crane_browser_options_t options = crane_c_options();
    crane_browser_t *b = NULL;
    CHECK_OK(crane_c_browser(t, &options, &b));
    crane_tab_id tab = 0;
    CHECK_OK(crane_tab_create(b, NULL, false, &tab));
    char url[128];
    crane_navigate_result_t result = {0};

    /* complete: the new document has loaded; its URL comes back. */
    CHECK_OK(crane_tab_navigate(b, tab, crane_c_server_url(server, "/a", url, sizeof url), CRANE_READY_COMPLETE, &result));
    CHECK_STR(result.url, url);
    crane_navigate_result_free(&result);
    CHECK(result.url == NULL);
    crane_navigate_result_free(&result); /* freed twice: nothing */
    CHECK_EVAL(b, tab, "document.readyState", "{\"type\":\"string\",\"value\":\"complete\"}");

    /* interactive: its DOMContentLoaded has fired. */
    CHECK_OK(crane_tab_navigate(b, tab, crane_c_server_url(server, "/b", url, sizeof url), CRANE_READY_INTERACTIVE, &result));
    CHECK_STR(result.url, url);
    crane_navigate_result_free(&result);
    CHECK_EVAL(b, tab, "document.title + ' ' + (document.readyState !== 'loading')", "{\"type\":\"string\",\"value\":\"b true\"}");

    /* none: once it has started; out may be NULL. */
    CHECK_OK(crane_tab_navigate(b, tab, crane_c_server_url(server, "/c", url, sizeof url), CRANE_READY_NONE, NULL));
    CHECK_OK(crane_tab_navigate(b, tab, crane_c_server_url(server, "/page", url, sizeof url), CRANE_READY_COMPLETE, NULL));
    CHECK_EVAL(b, tab, "document.title", "{\"type\":\"string\",\"value\":\"page\"}");

    /* No absolute URL: nothing navigates. */
    CHECK_STATUS(crane_tab_navigate(b, tab, "not a URL", CRANE_READY_COMPLETE, &result), CRANE_ERR_INVALID_ARGUMENT);
    CHECK_EVAL(b, tab, "document.title", "{\"type\":\"string\",\"value\":\"page\"}");
    return 0;
}

CRANE_C_CASE(tabs_reload) {
    crane_c_server *server = crane_c_serve(t);
    CHECK(server != NULL);
    crane_browser_options_t options = crane_c_options();
    crane_browser_t *b = NULL;
    CHECK_OK(crane_c_browser(t, &options, &b));
    char url[128];
    crane_tab_id tab = 0;
    CHECK_OK(crane_c_open(b, crane_c_server_url(server, "/page", url, sizeof url), &tab));
    CHECK_EVAL(b, tab, "globalThis.marker = 'before'; marker", "{\"type\":\"string\",\"value\":\"before\"}");
    size_t requests = crane_c_server_requests(server);
    crane_navigate_result_t result = {0};
    CHECK_OK(crane_tab_reload(b, tab, CRANE_READY_COMPLETE, &result));
    CHECK_STR(result.url, url);
    crane_navigate_result_free(&result);
    /* A new document, fetched again, its navigation a reload. */
    CHECK_EVAL(b, tab, "typeof globalThis.marker", "{\"type\":\"string\",\"value\":\"undefined\"}");
    CHECK_EVAL(b, tab, "performance.getEntriesByType('navigation')[0].type", "{\"type\":\"string\",\"value\":\"reload\"}");
    CHECK(crane_c_server_requests(server) > requests);
    CHECK_OK(crane_tab_reload(b, tab, CRANE_READY_NONE, NULL));
    return 0;
}

CRANE_C_CASE(tabs_traverse_history) {
    crane_c_server *server = crane_c_serve(t);
    CHECK(server != NULL);
    crane_c_events *events = crane_c_recorder(t);
    CHECK(events != NULL);
    crane_browser_options_t options = crane_c_recorded_options(events);
    crane_browser_t *b = NULL;
    CHECK_OK(crane_c_browser(t, &options, &b));
    char url[128];
    crane_tab_id tab = 0;
    CHECK_OK(crane_c_open(b, crane_c_server_url(server, "/a", url, sizeof url), &tab));
    CHECK_OK(crane_tab_navigate(b, tab, crane_c_server_url(server, "/b", url, sizeof url), CRANE_READY_COMPLETE, NULL));

    /* Back: queued, then the page it shows has loaded. */
    size_t from = crane_c_event_count(events);
    CHECK_OK(crane_tab_traverse_history(b, tab, -1));
    CHECK(crane_c_wait(events, CRANE_EVENT_NAVIGATION_COMMITTED, tab, from) >= 0);
    CHECK(crane_c_wait(events, CRANE_EVENT_STOPPED_LOADING, tab, from) >= 0);
    CHECK_EVAL(b, tab, "document.title", "{\"type\":\"string\",\"value\":\"a\"}");
    /* Forward. */
    from = crane_c_event_count(events);
    CHECK_OK(crane_tab_traverse_history(b, tab, 1));
    CHECK(crane_c_wait(events, CRANE_EVENT_NAVIGATION_COMMITTED, tab, from) >= 0);
    CHECK(crane_c_wait(events, CRANE_EVENT_STOPPED_LOADING, tab, from) >= 0);
    CHECK_EVAL(b, tab, "document.title", "{\"type\":\"string\",\"value\":\"b\"}");
    /* No entry that far: nothing is queued. */
    CHECK_STATUS(crane_tab_traverse_history(b, tab, 1), CRANE_ERR_INVALID_ARGUMENT);
    CHECK_STATUS(crane_tab_traverse_history(b, tab, -5), CRANE_ERR_INVALID_ARGUMENT);
    return 0;
}

CRANE_C_CASE(tabs_evaluate) {
    crane_browser_options_t options = crane_c_options();
    crane_browser_t *b = NULL;
    CHECK_OK(crane_c_browser(t, &options, &b));
    crane_tab_id tab = 0;
    CHECK_OK(crane_c_open(b, "data:text/html,<title>e</title>", &tab));

    CHECK_EVAL(b, tab, "document.title", "{\"type\":\"string\",\"value\":\"e\"}");
    CHECK_EVAL(b, tab, "null", "{\"type\":\"null\"}");
    CHECK_EVAL(b, tab, "undefined", "{\"type\":\"undefined\"}");
    /* `len` bytes of `source`, no NUL needed. */
    crane_evaluate_result_t result = {0};
    CHECK_OK(crane_tab_evaluate(b, tab, "40 + 2 is not read", 6, 0, &result));
    CHECK(!result.exception);
    CHECK_STR(result.json, "{\"type\":\"number\",\"value\":42}");
    crane_evaluate_result_free(&result);
    CHECK(result.json == NULL);
    crane_evaluate_result_free(&result);

    /* A throw: exception, with its details. */
    const char *thrower = "throw new Error('boom from C')";
    CHECK_OK(crane_tab_evaluate(b, tab, thrower, strlen(thrower), 0, &result));
    CHECK(result.exception);
    CHECK_CONTAINS(result.json, "boom from C");
    crane_evaluate_result_free(&result);

    /* CRANE_EVAL_AWAIT_PROMISE: its settled value, or its rejection. */
    char json[512];
    CHECK_OK(crane_c_eval(b, tab, "Promise.resolve(7)", CRANE_EVAL_AWAIT_PROMISE, json, sizeof json));
    CHECK_STR(json, "{\"type\":\"number\",\"value\":7}");
    /* Not awaited: the promise itself, not its value (its RemoteValue's
     * type: tabs_evaluate_unawaited_promise). */
    CHECK_OK(crane_c_eval(b, tab, "Promise.resolve(7)", 0, json, sizeof json));
    CHECK(strcmp(json, "{\"type\":\"number\",\"value\":7}") != 0);
    CHECK_OK(crane_c_eval(b, tab, "Promise.reject(new Error('rejected from C'))", CRANE_EVAL_AWAIT_PROMISE, json, sizeof json));
    CHECK_MSG(strncmp(json, "EXCEPTION ", 10) == 0, "an awaited rejection: %s", json);

    /* CRANE_EVAL_USER_ACTIVATION: the script runs with a user gesture. */
    CHECK_OK(crane_c_eval(b, tab, "navigator.userActivation.isActive", 0, json, sizeof json));
    CHECK_STR(json, "{\"type\":\"boolean\",\"value\":false}");
    CHECK_OK(crane_c_eval(b, tab, "navigator.userActivation.isActive", CRANE_EVAL_USER_ACTIVATION, json, sizeof json));
    CHECK_STR(json, "{\"type\":\"boolean\",\"value\":true}");
    return 0;
}

CRANE_C_CASE(tabs_evaluate_timeout) {
    crane_browser_options_t options = crane_c_options();
    crane_browser_t *b = NULL;
    CHECK_OK(crane_c_browser(t, &options, &b));
    crane_tab_id tab = 0;
    CHECK_OK(crane_c_open(b, NULL, &tab));
    /* A promise that never settles, awaited: the call's limit ends the wait
     * - the caller's, 100 ms (GitHub #545; crane_tab_evaluate's is 30 s). */
    crane_evaluate_result_t result = {0};
    const char *never = "new Promise(() => {})";
    crane_evaluate_options_t short_wait = {.struct_size = sizeof short_wait, .flags = CRANE_EVAL_AWAIT_PROMISE, .timeout_ms = 100};
    CHECK_STATUS(crane_tab_evaluate_with_options(b, tab, never, strlen(never), &short_wait, &result), CRANE_ERR_TIMEOUT);
    CHECK(result.json == NULL);
    /* The tab answers on. */
    CHECK_EVAL(b, tab, "'after'", "{\"type\":\"string\",\"value\":\"after\"}");
    return 0;
}

CRANE_C_CASE(tabs_evaluate_unawaited_promise) {
    /* A promise not awaited is a BiDi script.PromiseRemoteValue, an Error a
     * script.ErrorRemoteValue. */
    crane_browser_options_t options = crane_c_options();
    crane_browser_t *b = NULL;
    CHECK_OK(crane_c_browser(t, &options, &b));
    crane_tab_id tab = 0;
    CHECK_OK(crane_c_open(b, NULL, &tab));
    char json[512];
    CHECK_OK(crane_c_eval(b, tab, "Promise.resolve(7)", 0, json, sizeof json));
    CHECK_CONTAINS(json, "{\"type\":\"promise\"");
    /* And an awaited rejection's Error is a script.ErrorRemoteValue. */
    CHECK_OK(crane_c_eval(b, tab, "Promise.reject(new Error('rejected from C'))", CRANE_EVAL_AWAIT_PROMISE, json, sizeof json));
    CHECK_CONTAINS(json, "\"exception\":{\"type\":\"error\"");
    return 0;
}

/* `source` evaluated with `options`: CRANE_OK and its JSON in `json`. */
static crane_status eval_with(crane_browser_t *b, crane_tab_id tab, const char *source,
                              const crane_evaluate_options_t *options, char *json, size_t json_len) {
    crane_evaluate_result_t result;
    memset(&result, 0, sizeof result);
    json[0] = '\0';
    crane_status status = crane_tab_evaluate_with_options(b, tab, source, strlen(source), options, &result);
    if (status == CRANE_OK)
        snprintf(json, json_len, "%s%s", result.exception ? "EXCEPTION " : "", result.json ? result.json : "(null)");
    crane_evaluate_result_free(&result);
    return status;
}

CRANE_C_CASE(tabs_evaluate_with_options) {
    crane_browser_options_t options = crane_c_options();
    crane_browser_t *b = NULL;
    CHECK_OK(crane_c_browser(t, &options, &b));
    crane_tab_id tab = 0;
    CHECK_OK(crane_c_open(b, NULL, &tab));
    char json[512];
    /* NULL options: crane_tab_evaluate's - no flags. */
    CHECK_OK(eval_with(b, tab, "1 + 1", NULL, json, sizeof json));
    CHECK_STR(json, "{\"type\":\"number\",\"value\":2}");
    /* timeout_ms 0: the 30 s default; the flags are read. */
    crane_evaluate_options_t awaited = {.struct_size = sizeof awaited, .flags = CRANE_EVAL_AWAIT_PROMISE};
    CHECK_OK(eval_with(b, tab, "Promise.resolve(8)", &awaited, json, sizeof json));
    CHECK_STR(json, "{\"type\":\"number\",\"value\":8}");
    /* No limit: the call waits for a promise a page timer settles. */
    crane_evaluate_options_t unbounded = {.struct_size = sizeof unbounded, .flags = CRANE_EVAL_AWAIT_PROMISE,
                                          .timeout_ms = CRANE_EVAL_TIMEOUT_NONE};
    CHECK_OK(eval_with(b, tab, "new Promise((r) => setTimeout(() => r('settled'), 200))", &unbounded, json, sizeof json));
    CHECK_STR(json, "{\"type\":\"string\",\"value\":\"settled\"}");
    CHECK_OK(eval_with(b, tab, "navigator.userActivation.isActive", &(crane_evaluate_options_t){.struct_size = sizeof(crane_evaluate_options_t), .flags = CRANE_EVAL_USER_ACTIVATION}, json, sizeof json));
    CHECK_STR(json, "{\"type\":\"boolean\",\"value\":true}");
    /* An older embedder's struct, ending before timeout_ms: its 1 ms is
     * never read - the default waits for the timer's promise. */
    crane_evaluate_options_t older = {.struct_size = (uint32_t)offsetof(crane_evaluate_options_t, timeout_ms),
                                      .flags = CRANE_EVAL_AWAIT_PROMISE, .timeout_ms = 1};
    CHECK_OK(eval_with(b, tab, "new Promise((r) => setTimeout(() => r('default'), 50))", &older, json, sizeof json));
    CHECK_STR(json, "{\"type\":\"string\",\"value\":\"default\"}");
    /* Too small to hold struct_size: refused. */
    crane_evaluate_options_t unsized = {.struct_size = 3, .flags = 0};
    CHECK_STATUS(eval_with(b, tab, "1", &unsized, json, sizeof json), CRANE_ERR_INVALID_ARGUMENT);
    return 0;
}
