//! navigator.userAgentData (WICG User-Agent Client Hints 4) agrees with the
//! Sec-CH-UA headers fetch sends: Chromium's GREASE brand list for major 157
//! with Crane in Google Chrome's place, the platform brand and mobileness,
//! and getHighEntropyValues' values (queue 247, [ruling net2-7] Q1, Q2).
//! An about:blank document is a secure context, so the [SecureContext]
//! attribute is there.
//!
//! tests/html is one executable: the engine may already be started.
const std = @import("std");
const builtin = @import("builtin");
const fetch = @import("fetch");
const helpers = @import("edges_node_holders_helpers.zig");
const harness = @import("editing4_harness.zig");

/// Crane's brand versions, which src/fetch/internal/user_agent.zig computes
/// from build.zig.zon's version (its own tests pin that): the major, and the
/// full major.minor.patch.
const crane_major = crane_brand: {
    for (fetch.internal.user_agent.brands) |entry| if (std.mem.eql(u8, entry.brand, "Crane")) break :crane_brand entry.version;
    unreachable;
};
const crane_full = fetch.internal.user_agent.full_version;
const brands_json = "[{\"brand\":\"Not-A.Brand\",\"version\":\"99\"},{\"brand\":\"Crane\",\"version\":\"" ++ crane_major ++ "\"},{\"brand\":\"Chromium\",\"version\":\"157\"}]";

fn platformName() []const u8 {
    return switch (builtin.os.tag) {
        .macos => "macOS",
        .linux => if (builtin.abi.isAndroid()) "Android" else "Linux",
        .windows => "Windows",
        else => "Unknown",
    };
}

fn lowEntropyValues() !void {
    const page = try helpers.Page.open();
    defer page.close();
    try harness.expectEval(page, "JSON.stringify(navigator.userAgentData.brands)", brands_json);
    // The relevant global's brands frozen array (4.1.1): one array, frozen.
    try harness.expectEval(page, "navigator.userAgentData.brands === navigator.userAgentData.brands && Object.isFrozen(navigator.userAgentData.brands)", "true");
    try harness.expectEval(page, "String(navigator.userAgentData.mobile)", "false");
    try harness.expectEval(page, "navigator.userAgentData.platform", platformName());
    var buffer: [512]u8 = undefined;
    const json = try std.fmt.bufPrint(&buffer, "{{\"brands\":{s},\"mobile\":false,\"platform\":\"{s}\"}}", .{ brands_json, platformName() });
    try harness.expectEval(page, "JSON.stringify(navigator.userAgentData)", json);
    // The same user agent navigator.userAgent reports.
    try harness.expectEval(page, "navigator.userAgent", fetch.internal.user_agent.default_user_agent);
}

test "navigator.userAgentData: brands, mobile, platform and toJSON, as Sec-CH-UA carries them" {
    if (builtin.os.tag != .macos and builtin.os.tag != .linux) return error.SkipZigTest;
    try helpers.onFreshThread(lowEntropyValues);
}

fn highEntropyValues() !void {
    const page = try helpers.Page.open();
    defer page.close();
    try page.run(
        \\globalThis.result = 'pending';
        \\globalThis.order = [];
        \\navigator.userAgentData.getHighEntropyValues(['architecture', 'bitness', 'fullVersionList', 'model', 'platformVersion', 'uaFullVersion', 'wow64', 'formFactors', 'unknown'])
        \\  .then(v => { order.push('values'); result = JSON.stringify(v); }, e => { result = 'rejected ' + e; });
        \\queueMicrotask(() => order.push('microtask'));
    );
    try page.settle();
    // 7.9: resolved from a queued task - after the microtask checkpoint.
    try harness.expectEval(page, "order.join()", "microtask,values");
    const arch = if (builtin.cpu.arch == .aarch64) "arm" else "x86";
    var buffer: [1024]u8 = undefined;
    const expected = try std.fmt.bufPrint(&buffer, "{{\"architecture\":\"{s}\",\"bitness\":\"64\",\"brands\":{s},\"formFactors\":[\"Desktop\"],\"fullVersionList\":[{{\"brand\":\"Not-A.Brand\",\"version\":\"99.0.0.0\"}},{{\"brand\":\"Crane\",\"version\":\"{s}\"}},{{\"brand\":\"Chromium\",\"version\":\"157.0.0.0\"}}],\"mobile\":false,\"model\":\"\",\"platform\":\"{s}\",\"platformVersion\":\"\",\"uaFullVersion\":\"{s}\",\"wow64\":false}}", .{ arch, brands_json, crane_full, platformName(), crane_full });
    try harness.expectEval(page, "result", expected);
    // Only the hints asked for, beside brands, mobile and platform.
    try page.run(
        \\globalThis.few = 'pending';
        \\navigator.userAgentData.getHighEntropyValues(['bitness']).then(v => { few = Object.keys(v).join(); });
    );
    try page.settle();
    try harness.expectEval(page, "few", "bitness,brands,mobile,platform");
}

test "navigator.userAgentData.getHighEntropyValues resolves in a task with the values asked for" {
    if (builtin.os.tag != .macos and builtin.os.tag != .linux) return error.SkipZigTest;
    if (builtin.abi.isAndroid()) return error.SkipZigTest;
    try helpers.onFreshThread(highEntropyValues);
}
