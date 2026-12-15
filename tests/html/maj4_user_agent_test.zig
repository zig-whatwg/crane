//! The user agent's product token is Crane's: the default `User-Agent`
//! value Fetch sends (HTTP-network-or-cache fetch step 8.15, the environment
//! default) and navigator.userAgent, which returns the same value, both carry
//! "Crane/<major>.<minor>" of build.zig.zon's version on every platform - not
//! the old "WhatWG-Zig/1.0" (the user, 2026-11-20). navigator.vendor is "Crane" (the user's ruling of 2026-11-21
//! 7:32 PM ET, replacing the Chrome mode's "Google Inc." ruled 2026-11-20).
//!
//! tests/html is one executable: the engine may already be started.
const std = @import("std");
const fetch = @import("fetch");
const helpers = @import("edges_node_holders_helpers.zig");
const harness = @import("editing4_harness.zig");

/// Crane's product token (src/fetch/internal/user_agent.zig computes it from
/// build.zig.zon's version, and its own tests pin that).
const token = fetch.internal.user_agent.product_token;

test "the default User-Agent value ends with Crane's product token" {
    const value = fetch.internal.user_agent.default_user_agent;
    try std.testing.expect(std.mem.startsWith(u8, value, "Mozilla/5.0 "));
    try std.testing.expect(std.mem.endsWith(u8, value, " " ++ token));
    try std.testing.expect(std.mem.indexOf(u8, value, "WhatWG-Zig") == null);
    // The one HTTP-network-or-cache fetch sends when a request has none.
    try std.testing.expectEqualStrings(value, fetch.algorithms.http_fetch.default_user_agent);
}

fn navigatorUserAgent() !void {
    const page = try helpers.Page.open();
    defer page.close();
    try harness.expectEval(page, "navigator.userAgent.endsWith(' " ++ token ++ "') && !navigator.userAgent.includes('WhatWG-Zig')", "true");
}

test "navigator.userAgent carries Crane's product token" {
    try helpers.onFreshThread(navigatorUserAgent);
}

fn navigatorVendor() !void {
    const page = try helpers.Page.open();
    defer page.close();
    // navigator.vendor is "Crane" - a deliberate deviation from HTML's
    // "vendor" getter steps (Chrome mode "Google Inc.") by the user's ruling
    // of 2026-11-21 7:32 PM ET, which replaced the 2026-11-20 one.
    try harness.expectEval(page, "navigator.vendor", "Crane");
    try harness.expectEval(page, "navigator.vendorSub", "");
}

test "navigator.vendor is Crane (user ruling 2026-11-21)" {
    try helpers.onFreshThread(navigatorVendor);
}
