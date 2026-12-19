//! The process and Browsers through include/crane.h, from C: the cases of
//! c_api_browser.c (GitHub #521), each run as a test of its own.

const std = @import("std");
const build_options = @import("build_options");
const run = @import("c_case.zig").run;

extern fn crane_c_case_process_init_version_and_shutdown(why: [*]u8, len: usize) c_int;
extern fn crane_c_case_browser_defaults(why: [*]u8, len: usize) c_int;
extern fn crane_c_case_browser_user_agent(why: [*]u8, len: usize) c_int;
extern fn crane_c_case_browser_profile_dir_persisted_and_reopened(why: [*]u8, len: usize) c_int;
extern fn crane_c_case_browser_proxy_kinds(why: [*]u8, len: usize) c_int;
extern fn crane_c_case_browser_manual_proxy(why: [*]u8, len: usize) c_int;
extern fn crane_c_case_browser_accept_insecure_certs(why: [*]u8, len: usize) c_int;
extern fn crane_c_case_browser_focus_mode_active_tab(why: [*]u8, len: usize) c_int;
extern fn crane_c_case_browser_color_scheme(why: [*]u8, len: usize) c_int;
extern fn crane_c_case_browser_older_options_struct(why: [*]u8, len: usize) c_int;
extern fn crane_c_case_browser_js_memory_limit_crashes(why: [*]u8, len: usize) c_int;
extern fn crane_c_case_browser_disable_back_forward_cache(why: [*]u8, len: usize) c_int;
extern fn crane_c_case_browser_back_forward_cache_size(why: [*]u8, len: usize) c_int;
extern fn crane_c_case_browser_back_forward_cache_ttl(why: [*]u8, len: usize) c_int;
extern fn crane_c_case_browser_back_forward_cache_older_options_struct(why: [*]u8, len: usize) c_int;
extern fn crane_c_case_browser_enable_test_utils(why: [*]u8, len: usize) c_int;
extern fn crane_c_version() [*:0]const u8;

test "crane_process_init, crane_version and crane_process_shutdown, from C" {
    try run(&crane_c_case_process_init_version_and_shutdown);
}

test "crane_version, called from C, is build.zig.zon's version" {
    try std.testing.expectEqualStrings(build_options.crane_version, std.mem.span(crane_c_version()));
}

test "a Browser made with every option at its default: one about:blank tab, Crane's user agent, light, focused" {
    try run(&crane_c_case_browser_defaults);
}

test "user_agent is navigator.userAgent and the User-Agent a local server receives" {
    try run(&crane_c_case_browser_user_agent);
}

test "profile_dir: held while its Browser lives, refused to a second, its localStorage kept for the next" {
    try run(&crane_c_case_browser_profile_dir_persisted_and_reopened);
}

test "proxy kinds: PAC and auto-detection are CRANE_ERR_UNSUPPORTED, an unknown kind invalid, system and direct run" {
    try run(&crane_c_case_browser_proxy_kinds);
}

test "a manual proxy carries every http: request in its absolute form, and no_proxy bypasses it" {
    try run(&crane_c_case_browser_manual_proxy);
}

test "accept_insecure_certs: a self-signed local server's page commits, and without it is a network error" {
    try run(&crane_c_case_browser_accept_insecure_certs);
}

test "focus_mode active_tab: the activated tab alone has focus; an unknown mode is refused" {
    try run(&crane_c_case_browser_focus_mode_active_tab);
}

test "color_scheme: dark and light answer prefers-color-scheme; an unknown scheme is refused" {
    try run(&crane_c_case_browser_color_scheme);
}

test "an older embedder's shorter options struct: the fields past struct_size keep their defaults" {
    try run(&crane_c_case_browser_older_options_struct);
}

test "js_memory_limit: a page past it crashes its Browser, heard once as CRANE_EVENT_CRASHED; another Browser runs on" {
    try run(&crane_c_case_browser_js_memory_limit_crashes);
}

test "disable_back_forward_cache: no page is kept, a traversal back loads it again, and says why: masked (GitHub #591)" {
    try run(&crane_c_case_browser_disable_back_forward_cache);
}

test "back_forward_cache_size 1: the newest page left is restored, the one before it is not (GitHub #591)" {
    try run(&crane_c_case_browser_back_forward_cache_size);
}

test "back_forward_cache_ttl_seconds 1: a page left two seconds ago loads again; with the default it is restored (GitHub #591)" {
    try run(&crane_c_case_browser_back_forward_cache_ttl);
}

test "an older options struct, before the back/forward cache's fields: the cache keeps its defaults (GitHub #591)" {
    try run(&crane_c_case_browser_back_forward_cache_older_options_struct);
}

test "enable_test_utils: TestUtils is exposed only with the switch, and an older options struct keeps it off (GitHub #601)" {
    try run(&crane_c_case_browser_enable_test_utils);
}
