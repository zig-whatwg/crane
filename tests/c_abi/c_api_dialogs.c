/*
 * The simple dialogs through crane.h, from C (GitHub #521): an embedder
 * that answers dialogs (answers_dialogs) hears CRANE_EVENT_DIALOG_OPENING
 * for alert, confirm, prompt and beforeunload, answers each with
 * crane_tab_answer_dialog - from its own thread or from inside the callback
 * - and hears CRANE_EVENT_DIALOG_CLOSED; one that does not leaves them to
 * the platform's dialog.
 *
 * Copyright (c) Crane contributors. MIT License.
 */
#include "c_api.h"

#include <stdio.h>
#include <string.h>

static crane_status answering_browser(crane_c_test *t, bool answers, crane_c_events **events, crane_browser_t **b) {
    *events = crane_c_recorder(t);
    if (*events == NULL) return CRANE_ERR_OUT_OF_MEMORY;
    crane_browser_options_t options = crane_c_recorded_options(*events);
    options.answers_dialogs = answers;
    crane_status status = crane_c_browser(t, &options, b);
    if (status == CRANE_OK) crane_c_events_attach(*events, *b);
    return status;
}

/* `source` opens a dialog of `kind` with `message`: the evaluation returns
 * with it open, the embedder answers it from this thread, and its close is
 * heard with `accepted`. */
static int answer_one(crane_c_test *t, crane_c_events *events, crane_browser_t *b, crane_tab_id tab,
                      const char *source, uint32_t kind, const char *message, const char *default_text,
                      bool accept, const char *text) {
    size_t from = crane_c_event_count(events);
    char json[512];
    CHECK_STATUS(crane_c_eval(b, tab, source, 0, json, sizeof json), CRANE_ERR_USER_PROMPT_OPEN);
    long opening = crane_c_wait(events, CRANE_EVENT_DIALOG_OPENING, tab, from);
    CHECK_MSG(opening >= 0, "no DIALOG_OPENING for %s", source);
    crane_c_event e = crane_c_event_at(events, (size_t)opening);
    CHECK_U64(e.detail, kind);
    CHECK(e.related != 0);
    CHECK_STR(e.message, message);
    if (default_text != NULL) CHECK_STR(e.extra, default_text);
    CHECK_STR(e.url, "about:blank");

    CHECK_OK(crane_tab_answer_dialog(b, tab, accept, text));
    /* Answered once: a second answer finds none. */
    CHECK_STATUS(crane_tab_answer_dialog(b, tab, accept, text), CRANE_ERR_NO_SUCH_DIALOG);
    long closed = crane_c_wait(events, CRANE_EVENT_DIALOG_CLOSED, tab, (size_t)opening);
    CHECK_MSG(closed >= 0, "no DIALOG_CLOSED for %s", source);
    e = crane_c_event_at(events, (size_t)closed);
    CHECK(e.flag == accept);
    if (kind == CRANE_DIALOG_PROMPT && accept) CHECK_STR(e.message, text ? text : "");
    return 0;
}

CRANE_C_CASE(dialogs_answered_from_another_thread) {
    crane_c_events *events = NULL;
    crane_browser_t *b = NULL;
    CHECK_OK(answering_browser(t, true, &events, &b));
    /* The tab stays on its initial about:blank: no load races the scripts. */
    crane_tab_id tab = 0;
    CHECK_OK(crane_tab_create(b, NULL, false, &tab));

    if (answer_one(t, events, b, tab, "globalThis.r = alert('Hello from C')", CRANE_DIALOG_ALERT, "Hello from C", NULL, true, NULL))
        return 1;
    CHECK_EVAL(b, tab, "typeof r", "{\"type\":\"string\",\"value\":\"undefined\"}");

    if (answer_one(t, events, b, tab, "globalThis.r = confirm('Sure?')", CRANE_DIALOG_CONFIRM, "Sure?", NULL, true, NULL))
        return 1;
    CHECK_EVAL(b, tab, "r", "{\"type\":\"boolean\",\"value\":true}");
    if (answer_one(t, events, b, tab, "globalThis.r = confirm('Sure?')", CRANE_DIALOG_CONFIRM, "Sure?", NULL, false, NULL))
        return 1;
    CHECK_EVAL(b, tab, "r", "{\"type\":\"boolean\",\"value\":false}");

    if (answer_one(t, events, b, tab, "globalThis.r = prompt('Name?', 'nobody')", CRANE_DIALOG_PROMPT, "Name?", "nobody", true, "Crane"))
        return 1;
    CHECK_EVAL(b, tab, "r", "{\"type\":\"string\",\"value\":\"Crane\"}");
    if (answer_one(t, events, b, tab, "globalThis.r = prompt('Name?', 'nobody')", CRANE_DIALOG_PROMPT, "Name?", "nobody", false, "ignored"))
        return 1;
    CHECK_EVAL(b, tab, "r", "{\"type\":\"null\"}");
    return 0;
}

CRANE_C_CASE(dialogs_answered_inside_the_callback) {
    crane_c_events *events = NULL;
    crane_browser_t *b = NULL;
    CHECK_OK(answering_browser(t, true, &events, &b));
    crane_c_events_answer(events, CRANE_C_ANSWER_ACCEPT, "inside");
    crane_tab_id tab = 0;
    CHECK_OK(crane_tab_create(b, NULL, false, &tab));
    char json[256];
    crane_status opened = crane_c_eval(b, tab, "globalThis.r = prompt('Name?')", 0, json, sizeof json);
    /* Answered before the call could see it open, or after. */
    CHECK_MSG(opened == CRANE_ERR_USER_PROMPT_OPEN || opened == CRANE_OK, "crane_tab_evaluate: %s", crane_c_status_name(opened));
    CHECK_EVAL(b, tab, "r", "{\"type\":\"string\",\"value\":\"inside\"}");
    long closed = crane_c_wait(events, CRANE_EVENT_DIALOG_CLOSED, tab, 0);
    CHECK(closed >= 0);
    crane_c_event e = crane_c_event_at(events, (size_t)closed);
    CHECK(e.flag);
    CHECK_STR(e.message, "inside");
    return 0;
}

CRANE_C_CASE(dialogs_left_to_the_platform) {
    /* answers_dialogs false: the embedder hears the dialog, and the
     * platform's dialog answers it (headless: prompt() is null). */
    crane_c_events *events = NULL;
    crane_browser_t *b = NULL;
    CHECK_OK(answering_browser(t, false, &events, &b));
    crane_tab_id tab = 0;
    CHECK_OK(crane_tab_create(b, NULL, false, &tab));
    char json[256];
    crane_status opened = crane_c_eval(b, tab, "globalThis.r = String(prompt('x'))", 0, json, sizeof json);
    CHECK_MSG(opened == CRANE_ERR_USER_PROMPT_OPEN || opened == CRANE_OK, "crane_tab_evaluate: %s", crane_c_status_name(opened));
    CHECK_EVAL(b, tab, "r", "{\"type\":\"string\",\"value\":\"null\"}");
    CHECK(crane_c_find_detail(events, CRANE_EVENT_DIALOG_OPENING, tab, CRANE_DIALOG_PROMPT, 0) >= 0);
    CHECK_STATUS(crane_tab_answer_dialog(b, tab, true, NULL), CRANE_ERR_NO_SUCH_DIALOG);
    return 0;
}

CRANE_C_CASE(dialogs_beforeunload_on_close) {
    crane_c_events *events = NULL;
    crane_browser_t *b = NULL;
    CHECK_OK(answering_browser(t, true, &events, &b));
    const char *asks = "addEventListener('beforeunload', (e) => { e.preventDefault(); e.returnValue = 'stay'; }); 1";
    char json[256];
    crane_tab_id tab = 0;
    CHECK_OK(crane_c_open(b, "data:text/html,<title>leaving</title>", &tab));
    /* Sticky activation: a page without it is never asked (HTML 7.4.2.3). */
    CHECK_OK(crane_c_eval(b, tab, asks, CRANE_EVAL_USER_ACTIVATION, json, sizeof json));

    /* Not asked: prompt_unload false closes at once. */
    crane_tab_id quiet = 0;
    CHECK_OK(crane_c_open(b, "data:text/html,<title>quiet</title>", &quiet));
    CHECK_OK(crane_c_eval(b, quiet, asks, CRANE_EVAL_USER_ACTIVATION, json, sizeof json));
    size_t from = crane_c_event_count(events);
    CHECK_OK(crane_tab_close(b, quiet, false));
    CHECK(crane_c_find(events, CRANE_EVENT_DIALOG_OPENING, quiet, from) < 0);

    /* Asked, and the embedder says stay: the tab is not closed. */
    crane_c_events_answer(events, CRANE_C_ANSWER_DISMISS, NULL);
    from = crane_c_event_count(events);
    crane_status kept = crane_tab_close(b, tab, true);
    CHECK_MSG(kept != CRANE_OK, "crane_tab_close answered stay: %s", crane_c_status_name(kept));
    CHECK(crane_c_find_detail(events, CRANE_EVENT_DIALOG_OPENING, tab, CRANE_DIALOG_BEFOREUNLOAD, from) >= 0);
    CHECK_EVAL(b, tab, "document.title", "{\"type\":\"string\",\"value\":\"leaving\"}");

    /* Asked again, and the embedder says leave. */
    crane_c_events_answer(events, CRANE_C_ANSWER_ACCEPT, NULL);
    from = crane_c_event_count(events);
    CHECK_OK(crane_tab_close(b, tab, true));
    CHECK(crane_c_find_detail(events, CRANE_EVENT_DIALOG_OPENING, tab, CRANE_DIALOG_BEFOREUNLOAD, from) >= 0);
    CHECK(crane_c_wait(events, CRANE_EVENT_TAB_DESTROYED, tab, from) >= 0);
    CHECK_STATUS(crane_tab_activate(b, tab), CRANE_ERR_NO_SUCH_TAB);
    return 0;
}
