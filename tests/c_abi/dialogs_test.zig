//! The simple dialogs through include/crane.h, from C: the cases of
//! c_api_dialogs.c (GitHub #521), each run as a test of its own.

const run = @import("c_case.zig").run;

extern fn crane_c_case_dialogs_answered_from_another_thread(why: [*]u8, len: usize) c_int;
extern fn crane_c_case_dialogs_answered_inside_the_callback(why: [*]u8, len: usize) c_int;
extern fn crane_c_case_dialogs_left_to_the_platform(why: [*]u8, len: usize) c_int;
extern fn crane_c_case_dialogs_beforeunload_on_close(why: [*]u8, len: usize) c_int;

test "alert, confirm and prompt, answered from the embedder's thread: DIALOG_OPENING, the answer, DIALOG_CLOSED" {
    try run(&crane_c_case_dialogs_answered_from_another_thread);
}

test "a prompt answered from inside the event callback" {
    try run(&crane_c_case_dialogs_answered_inside_the_callback);
}

test "an embedder that does not answer dialogs hears them, and the platform's dialog answers" {
    try run(&crane_c_case_dialogs_left_to_the_platform);
}

test "crane_tab_close with prompt_unload asks beforeunload: stay keeps the tab (CRANE_ERR_CLOSE_CANCELED), leave closes it" {
    // GitHub #538: stay answered CRANE_ERR_INTERNAL.
    try run(&crane_c_case_dialogs_beforeunload_on_close);
}
