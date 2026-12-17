/*
 * Every error crane.h lets a C caller reach on purpose (GitHub #521): NULL
 * arguments, a tab that is not there, an options struct too small to hold
 * struct_size, a call from the Browser's own thread - an event callback -
 * and a Browser asked for before the process started (c_api_unstarted.c, a
 * program of its own: this executable's process is started by its other
 * cases).
 *
 * Copyright (c) Crane contributors. MIT License.
 */
#include "c_api.h"

#include <stdio.h>
#include <string.h>

CRANE_C_CASE(errors_null_arguments) {
    crane_browser_options_t options = crane_c_options();
    crane_browser_t *b = NULL;
    CHECK_STATUS(crane_browser_create(&options, NULL), CRANE_ERR_INVALID_ARGUMENT);
    CHECK_STATUS(crane_browser_create(NULL, NULL), CRANE_ERR_INVALID_ARGUMENT);
    CHECK_OK(crane_c_browser(t, &options, &b));
    crane_tab_id tab = 0;
    CHECK_OK(crane_tab_create(b, NULL, false, &tab));

    crane_tab_id id = 0;
    crane_tab_info_t *infos = NULL;
    size_t count = 0;
    crane_navigate_result_t navigated = {0};
    crane_evaluate_result_t result = {0};
    crane_mcp_info_t info = {0};
    /* No Browser. */
    CHECK_STATUS(crane_tab_create(NULL, NULL, false, &id), CRANE_ERR_INVALID_ARGUMENT);
    CHECK_STATUS(crane_tab_list(NULL, &infos, &count), CRANE_ERR_INVALID_ARGUMENT);
    CHECK_STATUS(crane_tab_activate(NULL, tab), CRANE_ERR_INVALID_ARGUMENT);
    CHECK_STATUS(crane_tab_navigate(NULL, tab, "about:blank", CRANE_READY_NONE, &navigated), CRANE_ERR_INVALID_ARGUMENT);
    CHECK_STATUS(crane_tab_reload(NULL, tab, CRANE_READY_NONE, &navigated), CRANE_ERR_INVALID_ARGUMENT);
    CHECK_STATUS(crane_tab_traverse_history(NULL, tab, -1), CRANE_ERR_INVALID_ARGUMENT);
    CHECK_STATUS(crane_tab_evaluate(NULL, tab, "1", 1, 0, &result), CRANE_ERR_INVALID_ARGUMENT);
    CHECK_STATUS(crane_tab_evaluate_with_options(NULL, tab, "1", 1, NULL, &result), CRANE_ERR_INVALID_ARGUMENT);
    CHECK_STATUS(crane_tab_close(NULL, tab, false), CRANE_ERR_INVALID_ARGUMENT);
    CHECK_STATUS(crane_tab_answer_dialog(NULL, tab, true, NULL), CRANE_ERR_INVALID_ARGUMENT);
    CHECK_STATUS(crane_browser_start_mcp(NULL, NULL, &info), CRANE_ERR_INVALID_ARGUMENT);
    CHECK_STATUS(crane_browser_stop_mcp(NULL), CRANE_ERR_INVALID_ARGUMENT);
    /* No out, no URL, no source. */
    CHECK_STATUS(crane_tab_create(b, NULL, false, NULL), CRANE_ERR_INVALID_ARGUMENT);
    CHECK_STATUS(crane_tab_list(b, NULL, &count), CRANE_ERR_INVALID_ARGUMENT);
    CHECK_STATUS(crane_tab_list(b, &infos, NULL), CRANE_ERR_INVALID_ARGUMENT);
    CHECK_STATUS(crane_tab_navigate(b, tab, NULL, CRANE_READY_NONE, &navigated), CRANE_ERR_INVALID_ARGUMENT);
    CHECK_STATUS(crane_tab_evaluate(b, tab, NULL, 1, 0, &result), CRANE_ERR_INVALID_ARGUMENT);
    CHECK_STATUS(crane_tab_evaluate(b, tab, "1", 1, 0, NULL), CRANE_ERR_INVALID_ARGUMENT);
    CHECK_STATUS(crane_tab_evaluate_with_options(b, tab, NULL, 1, NULL, &result), CRANE_ERR_INVALID_ARGUMENT);
    CHECK_STATUS(crane_tab_evaluate_with_options(b, tab, "1", 1, NULL, NULL), CRANE_ERR_INVALID_ARGUMENT);
    CHECK_STATUS(crane_browser_start_mcp(b, NULL, NULL), CRANE_ERR_INVALID_ARGUMENT);
    /* The frees and the destroy take NULL. */
    crane_browser_destroy(NULL);
    crane_tab_info_free(NULL, 0);
    crane_navigate_result_free(NULL);
    crane_evaluate_result_free(NULL);
    crane_mcp_info_free(NULL);
    /* None of it touched the Browser. */
    CHECK_EVAL(b, tab, "'alive'", "{\"type\":\"string\",\"value\":\"alive\"}");
    return 0;
}

CRANE_C_CASE(errors_no_such_tab) {
    crane_browser_options_t options = crane_c_options();
    crane_browser_t *b = NULL;
    CHECK_OK(crane_c_browser(t, &options, &b));
    crane_tab_id closed = 0;
    CHECK_OK(crane_tab_create(b, NULL, false, &closed));
    CHECK_OK(crane_tab_close(b, closed, false));
    const crane_tab_id missing[] = {0, closed, 0xffffffffffffull};
    for (size_t i = 0; i < sizeof missing / sizeof missing[0]; i++) {
        crane_tab_id tab = missing[i];
        crane_navigate_result_t navigated = {0};
        crane_evaluate_result_t result = {0};
        CHECK_STATUS(crane_tab_activate(b, tab), CRANE_ERR_NO_SUCH_TAB);
        CHECK_STATUS(crane_tab_navigate(b, tab, "about:blank", CRANE_READY_COMPLETE, &navigated), CRANE_ERR_NO_SUCH_TAB);
        CHECK(navigated.url == NULL);
        CHECK_STATUS(crane_tab_reload(b, tab, CRANE_READY_COMPLETE, &navigated), CRANE_ERR_NO_SUCH_TAB);
        CHECK_STATUS(crane_tab_traverse_history(b, tab, -1), CRANE_ERR_NO_SUCH_TAB);
        CHECK_STATUS(crane_tab_evaluate(b, tab, "1", 1, 0, &result), CRANE_ERR_NO_SUCH_TAB);
        CHECK(result.json == NULL);
        CHECK_STATUS(crane_tab_evaluate_with_options(b, tab, "1", 1, NULL, &result), CRANE_ERR_NO_SUCH_TAB);
        CHECK(result.json == NULL);
        CHECK_STATUS(crane_tab_close(b, tab, false), CRANE_ERR_NO_SUCH_TAB);
        /* No dialog is open in a tab that is not there. */
        CHECK_STATUS(crane_tab_answer_dialog(b, tab, true, NULL), CRANE_ERR_NO_SUCH_DIALOG);
    }
    return 0;
}

CRANE_C_CASE(errors_struct_size_too_small) {
    /* Too small to hold struct_size itself: refused, nothing made. */
    for (uint32_t size = 0; size < sizeof(uint32_t); size++) {
        crane_browser_options_t options = crane_c_options();
        options.struct_size = size;
        crane_browser_t *b = (crane_browser_t *)&options;
        CHECK_STATUS(crane_browser_create(&options, &b), CRANE_ERR_INVALID_ARGUMENT);
        CHECK(b == NULL);

        crane_process_options_t process = {.struct_size = size, .snapshot_path = NULL};
        CHECK_STATUS(crane_process_init(&process), CRANE_ERR_INVALID_ARGUMENT);
    }
    crane_browser_options_t options = crane_c_options();
    crane_browser_t *b = NULL;
    CHECK_OK(crane_c_browser(t, &options, &b));
    crane_mcp_info_t info = {0};
    for (uint32_t size = 0; size < sizeof(uint32_t); size++) {
        crane_mcp_options_t mcp = {.struct_size = size};
        CHECK_STATUS(crane_browser_start_mcp(b, &mcp, &info), CRANE_ERR_INVALID_ARGUMENT);
        CHECK(info.bearer_token == NULL);
    }
    /* struct_size alone: every field its default. */
    crane_process_options_t process = {.struct_size = sizeof process.struct_size, .snapshot_path = "never read"};
    CHECK_OK(crane_process_init(&process));
    crane_mcp_options_t mcp = {.struct_size = sizeof mcp.struct_size, .tls = true};
    CHECK_OK(crane_browser_start_mcp(b, &mcp, &info));
    CHECK(!info.tls);
    crane_mcp_info_free(&info);
    return 0;
}

CRANE_C_CASE(errors_wrong_thread) {
    /* Inside the callback - on the Browser's own thread - every call that
     * waits for that thread answers CRANE_ERR_WRONG_THREAD at once; answering
     * a dialog is allowed there, and crane_browser_destroy does nothing. */
    crane_c_events *events = crane_c_recorder(t);
    CHECK(events != NULL);
    crane_browser_options_t options = crane_c_recorded_options(events);
    crane_browser_t *b = NULL;
    CHECK_OK(crane_c_browser(t, &options, &b));
    crane_c_events_attach(events, b);
    crane_tab_id tab = 0;
    CHECK_OK(crane_tab_create(b, NULL, false, &tab));
    crane_c_events_probe_at(events, CRANE_EVENT_LOAD);
    CHECK_OK(crane_tab_navigate(b, tab, "data:text/html,<title>probed</title>", CRANE_READY_COMPLETE, NULL));
    crane_status probed[16];
    size_t n = crane_c_probed(events, probed, 16);
    CHECK_MSG(n > 0, "the probes did not run");
    for (size_t i = 0; i < n; i++) {
        const char *name = crane_c_probe_names[i];
        crane_status want = strcmp(name, "crane_tab_answer_dialog") == 0 ? CRANE_ERR_NO_SUCH_DIALOG : CRANE_ERR_WRONG_THREAD;
        CHECK_MSG(probed[i] == want, "%s from the event callback: %s, expected %s", name, crane_c_status_name(probed[i]),
                  crane_c_status_name(want));
    }
    /* The Browser lives on, its tab with it. */
    CHECK_EVAL(b, tab, "document.title", "{\"type\":\"string\",\"value\":\"probed\"}");
    return 0;
}
