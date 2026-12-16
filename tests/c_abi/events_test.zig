//! Events through include/crane.h, from C: the cases of c_api_events.c
//! (GitHub #521), each run as a test of its own. With c_api_dialogs.c's
//! (DIALOG_OPENING, DIALOG_CLOSED) and c_api_browser.c's (CRASHED), every
//! crane_event_kind is heard.

const run = @import("c_case.zig").run;

extern fn crane_c_case_events_tab_created_and_destroyed(why: [*]u8, len: usize) c_int;
extern fn crane_c_case_events_tab_created_names_its_first_url(why: [*]u8, len: usize) c_int;
extern fn crane_c_case_events_tab_created_names_a_popups_url(why: [*]u8, len: usize) c_int;
extern fn crane_c_case_events_tab_created_names_a_links_url(why: [*]u8, len: usize) c_int;
extern fn crane_c_case_events_navigation_milestones_in_order(why: [*]u8, len: usize) c_int;
extern fn crane_c_case_events_navigation_by_the_document(why: [*]u8, len: usize) c_int;
extern fn crane_c_case_events_frame_created_and_destroyed(why: [*]u8, len: usize) c_int;
extern fn crane_c_case_events_same_document_navigations(why: [*]u8, len: usize) c_int;
extern fn crane_c_case_events_same_document_intercept(why: [*]u8, len: usize) c_int;
extern fn crane_c_case_events_ready_outcomes(why: [*]u8, len: usize) c_int;
extern fn crane_c_case_events_aborted_superseded_by_the_page(why: [*]u8, len: usize) c_int;
extern fn crane_c_case_events_aborted_superseded_by_the_embedder(why: [*]u8, len: usize) c_int;
extern fn crane_c_case_events_aborted_superseded_by_a_traversal(why: [*]u8, len: usize) c_int;
extern fn crane_c_case_events_aborted_stopped(why: [*]u8, len: usize) c_int;
extern fn crane_c_case_events_aborted_navigable_gone(why: [*]u8, len: usize) c_int;
extern fn crane_c_case_events_aborted_canceled_by_beforeunload(why: [*]u8, len: usize) c_int;
extern fn crane_c_case_events_aborted_blocked_by_the_navigation_rate_limit(why: [*]u8, len: usize) c_int;
extern fn crane_c_case_events_aborted_blocked_file_url_from_web_content(why: [*]u8, len: usize) c_int;
extern fn crane_c_case_events_aborted_blocked_self_referential_frame(why: [*]u8, len: usize) c_int;
extern fn crane_c_case_events_document_opened(why: [*]u8, len: usize) c_int;
extern fn crane_c_case_events_window_open_then_popup_tab(why: [*]u8, len: usize) c_int;
extern fn crane_c_case_events_restored_from_the_back_forward_cache(why: [*]u8, len: usize) c_int;
extern fn crane_c_case_events_restored_in_an_embedder_tab(why: [*]u8, len: usize) c_int;

test "TAB_CREATED and TAB_DESTROYED, with struct_size, the context and the opener" {
    try run(&crane_c_case_events_tab_created_and_destroyed);
}

test "TAB_CREATED names the URL the tab's first navigation goes to" {
    // GitHub #535: TAB_CREATED's url was always about:blank.
    try run(&crane_c_case_events_tab_created_names_its_first_url);
}

test "TAB_CREATED names a popup's URL: window.open()'s" {
    // GitHub #535.
    try run(&crane_c_case_events_tab_created_names_a_popups_url);
}

test "TAB_CREATED names a popup's URL: a hyperlink's whose target names no navigable" {
    // GitHub #535.
    try run(&crane_c_case_events_tab_created_names_a_links_url);
}

test "a navigation's milestones in the spec's order: started, ready, committed, document start, DOMContentLoaded, load, stopped loading" {
    try run(&crane_c_case_events_navigation_milestones_in_order);
}

test "a navigation the document starts is NAVIGATION_STARTED with the document initiator" {
    try run(&crane_c_case_events_navigation_by_the_document);
}

test "an iframe's navigable is FRAME_CREATED under its tab, and FRAME_DESTROYED when removed" {
    try run(&crane_c_case_events_frame_created_and_destroyed);
}

test "NAVIGATION_SAME_DOCUMENT for a fragment, pushState, replaceState and a traversal" {
    try run(&crane_c_case_events_same_document_navigations);
}

test "NAVIGATION_SAME_DOCUMENT for the navigation API's intercept()" {
    // Waits for GitHub #533: an intercepted navigation is reported as a push.
    // When it is fixed: try run(&crane_c_case_events_same_document_intercept);
    _ = &crane_c_case_events_same_document_intercept;
    return error.SkipZigTest;
}

test "NAVIGATION_READY's outcomes: no document for a 204, a download, a network error and its error page" {
    try run(&crane_c_case_events_ready_outcomes);
}

test "NAVIGATION_ABORTED superseded: the page navigates again while a navigation waits for its response" {
    // GitHub #531: a replaced navigation was reported stopped.
    try run(&crane_c_case_events_aborted_superseded_by_the_page);
}

test "NAVIGATION_ABORTED superseded: the embedder navigates again while a navigation waits for its response" {
    // GitHub #531: a replaced navigation was reported stopped.
    try run(&crane_c_case_events_aborted_superseded_by_the_embedder);
}

test "NAVIGATION_ABORTED superseded: the page traverses its history while a navigation waits for its response" {
    // GitHub #531: a navigation a traversal replaced was reported stopped.
    try run(&crane_c_case_events_aborted_superseded_by_a_traversal);
}

test "NAVIGATION_ABORTED stopped: window.stop() while a navigation waits for its response" {
    try run(&crane_c_case_events_aborted_stopped);
}

test "NAVIGATION_ABORTED navigable gone: the tab closed while a navigation waits for its response" {
    // GitHub #531: a navigation whose tab closed was reported stopped.
    try run(&crane_c_case_events_aborted_navigable_gone);
}

test "NAVIGATION_ABORTED canceled by beforeunload: the embedder answers the page's prompt with stay" {
    // GitHub #530: canceling beforeunload on an embedder's navigation read
    // the ended navigation's record after its free.
    try run(&crane_c_case_events_aborted_canceled_by_beforeunload);
}

test "NAVIGATION_ABORTED blocked, with no STARTED: the navigation rate limit refuses a page's navigation" {
    // GitHub #532: CRANE_ABORT_BLOCKED had no emitter.
    try run(&crane_c_case_events_aborted_blocked_by_the_navigation_rate_limit);
}

test "NAVIGATION_ABORTED blocked, with no STARTED: a web page's navigation to a file: URL" {
    // GitHub #532.
    try run(&crane_c_case_events_aborted_blocked_file_url_from_web_content);
}

test "NAVIGATION_ABORTED blocked, after its STARTED: a frame's self-referential navigation" {
    // GitHub #532: reported stopped before.
    try run(&crane_c_case_events_aborted_blocked_self_referential_frame);
}

test "DOCUMENT_OPENED when document.open() runs, with the document's URL" {
    try run(&crane_c_case_events_document_opened);
}

test "WINDOW_OPEN before the popup's TAB_CREATED, which a page made and its opener is the tab's" {
    try run(&crane_c_case_events_window_open_then_popup_tab);
}

test "a popup's page shown again from the back/forward cache commits with CRANE_COMMITTED_RESTORED" {
    try run(&crane_c_case_events_restored_from_the_back_forward_cache);
}

test "an embedder tab's page shown again from the back/forward cache commits with CRANE_COMMITTED_RESTORED" {
    // Waits for GitHub #534: an embedder tab's page is never restored from the back/forward cache.
    // When it is fixed: try run(&crane_c_case_events_restored_in_an_embedder_tab);
    _ = &crane_c_case_events_restored_in_an_embedder_tab;
    return error.SkipZigTest;
}
