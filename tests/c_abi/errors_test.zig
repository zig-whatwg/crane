//! Every error include/crane.h lets a C caller reach on purpose: the cases
//! of c_api_errors.c (GitHub #521), each run as a test of its own, and an
//! embedder program that asks for a Browser before it started the process
//! (c_api_unstarted.c).

const std = @import("std");
const programs = @import("c_api_programs");
const run = @import("c_case.zig").run;

extern fn crane_c_case_errors_null_arguments(why: [*]u8, len: usize) c_int;
extern fn crane_c_case_errors_no_such_tab(why: [*]u8, len: usize) c_int;
extern fn crane_c_case_errors_struct_size_too_small(why: [*]u8, len: usize) c_int;
extern fn crane_c_case_errors_wrong_thread(why: [*]u8, len: usize) c_int;

test "NULL arguments are CRANE_ERR_INVALID_ARGUMENT; the frees and the destroy take NULL" {
    try run(&crane_c_case_errors_null_arguments);
}

test "every tab call on a tab that is not there is CRANE_ERR_NO_SUCH_TAB" {
    try run(&crane_c_case_errors_no_such_tab);
}

test "an options struct too small to hold struct_size is CRANE_ERR_INVALID_ARGUMENT; struct_size alone takes every default" {
    // GitHub #537: crane_process_init read its options whatever struct_size said.
    try run(&crane_c_case_errors_struct_size_too_small);
}

test "from the event callback, every call that waits for the Browser's thread is CRANE_ERR_WRONG_THREAD" {
    // GitHub #540: crane_tab_evaluate waited 30 s for its own thread.
    try run(&crane_c_case_errors_wrong_thread);
}

test "a Browser asked for before crane_process_init is CRANE_ERR_PROCESS_NOT_STARTED, in a program of its own" {
    // GitHub #539: crane_browser_create started the process itself.
    const result = try std.process.run(std.testing.allocator, std.testing.io, .{ .argv = &.{programs.unstarted} });
    defer std.testing.allocator.free(result.stdout);
    defer std.testing.allocator.free(result.stderr);
    if (!result.term.success()) std.debug.print("c_api_unstarted: {any}\n{s}{s}\n", .{ result.term, result.stdout, result.stderr });
    try std.testing.expect(result.term.success());
    try std.testing.expectEqualStrings("ok\n", result.stdout);
}
