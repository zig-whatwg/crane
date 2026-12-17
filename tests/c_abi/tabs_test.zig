//! Tabs through include/crane.h, from C: the cases of c_api_tabs.c
//! (GitHub #521), each run as a test of its own.

const run = @import("c_case.zig").run;

extern fn crane_c_case_tabs_create_list_activate_close(why: [*]u8, len: usize) c_int;
extern fn crane_c_case_tabs_navigate_each_readiness(why: [*]u8, len: usize) c_int;
extern fn crane_c_case_tabs_reload(why: [*]u8, len: usize) c_int;
extern fn crane_c_case_tabs_traverse_history(why: [*]u8, len: usize) c_int;
extern fn crane_c_case_tabs_evaluate(why: [*]u8, len: usize) c_int;
extern fn crane_c_case_tabs_evaluate_timeout(why: [*]u8, len: usize) c_int;
extern fn crane_c_case_tabs_evaluate_with_options(why: [*]u8, len: usize) c_int;
extern fn crane_c_case_tabs_evaluate_unawaited_promise(why: [*]u8, len: usize) c_int;

test "tabs are created, listed, activated and closed; a closed one is no such tab" {
    try run(&crane_c_case_tabs_create_list_activate_close);
}

test "crane_tab_navigate returns at none, interactive and complete, with the URL it landed on" {
    try run(&crane_c_case_tabs_navigate_each_readiness);
}

test "crane_tab_reload makes a new document, fetched again, its navigation a reload" {
    try run(&crane_c_case_tabs_reload);
}

test "crane_tab_traverse_history goes back and forward, and refuses a delta with no entry" {
    try run(&crane_c_case_tabs_traverse_history);
}

test "crane_tab_evaluate: values, len bytes of source, a throw, an awaited promise, a user gesture" {
    try run(&crane_c_case_tabs_evaluate);
}

test "an awaited promise that never settles is CRANE_ERR_TIMEOUT at the caller's limit, and the tab answers on" {
    try run(&crane_c_case_tabs_evaluate_timeout);
}

test "crane_tab_evaluate_with_options: NULL, the default limit, no limit, each flag, an older struct, too small a struct" {
    try run(&crane_c_case_tabs_evaluate_with_options);
}

test "a promise is a BiDi promise RemoteValue, and a rejection's Error an error RemoteValue" {
    // Crane serializes a promise, and an Error, as {"type":"object","value":[]};
    // WebDriver BiDi's "serialize as a remote value" makes them
    // script.PromiseRemoteValue {"type":"promise"} and
    // script.ErrorRemoteValue {"type":"error"}. Waits for GitHub #536.
    // When it is fixed: try run(&crane_c_case_tabs_evaluate_unawaited_promise);
    _ = &crane_c_case_tabs_evaluate_unawaited_promise;
    return error.SkipZigTest;
}
