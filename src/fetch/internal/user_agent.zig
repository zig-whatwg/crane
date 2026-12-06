//! The default `User-Agent` value.
//!
//! Fetch's HTTP-network-or-cache fetch sends the environment default
//! `User-Agent` value (step 8.15) when a request has no `User-Agent` of its
//! own, and HTML's navigator.userAgent - in a Window and in a worker -
//! returns it, so the two always agree. A Browser's is its network
//! context's (BrowserConfig.user_agent, fetch.network.NetworkContext); this
//! is the one a Browser that sets none gets.
//!
//! Spec: https://fetch.spec.whatwg.org/#default-user-agent-value

const std = @import("std");
const builtin = @import("builtin");

/// Crane's product token in the `User-Agent` value (the user, 2026-11-20).
pub const product_token = "Crane/0.1";

/// The default `User-Agent` value: implementation-defined, per platform -
/// the platform's part, then Crane's product token.
pub const default_user_agent = switch (builtin.os.tag) {
    .macos => "Mozilla/5.0 (Macintosh; Intel Mac OS X) " ++ product_token,
    .linux => "Mozilla/5.0 (X11; Linux x86_64) " ++ product_token,
    .windows => "Mozilla/5.0 (Windows NT 10.0; Win64; x64) " ++ product_token,
    else => "Mozilla/5.0 " ++ product_token,
};

/// HTML's navigator.appVersion in the Chrome/WebKit compatibility mode (the
/// mode productSub "20030107" names): the user agent string without its
/// leading "Mozilla/".
pub const app_version = default_user_agent["Mozilla/".len..];

/// HTML navigator.appVersion's getter steps for user agent string
/// `user_agent`, in the Chrome/WebKit navigator compatibility mode: "2. If
/// userAgent does not start with `Mozilla/5.0 (`, then return the empty
/// string. 3. Let trail be the substring of userAgent ... that follows the
/// "Mozilla/" prefix. 4. ... Return trail."
pub fn appVersionOf(user_agent: []const u8) []const u8 {
    if (!std.mem.startsWith(u8, user_agent, "Mozilla/5.0 (")) return "";
    return user_agent["Mozilla/".len..];
}

// ---- queue 247 ([ruling net2-7]): the red run's stubs, replaced below.
pub const BrandVersion = struct { brand: []const u8, version: []const u8 };
// Placeholders until the brand list exists (three entries, so the tests index them and fail).
pub const brands: []const BrandVersion = &.{ .{ .brand = "", .version = "" }, .{ .brand = "", .version = "" }, .{ .brand = "", .version = "" } };
pub const full_version_list: []const BrandVersion = brands;
pub const sec_ch_ua = "";
pub const platform_name = "";
pub const sec_ch_ua_platform = "";
pub const mobile = false;
pub const sec_ch_ua_mobile = "";

test "the default User-Agent: Chrome 157's reduced user agent with Crane's product token appended" {
    const expected = switch (builtin.os.tag) {
        .macos => "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/157.0.0.0 Safari/537.36 Crane/0.1",
        .linux => if (builtin.abi.isAndroid())
            "Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/157.0.0.0 Mobile Safari/537.36 Crane/0.1"
        else
            "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/157.0.0.0 Safari/537.36 Crane/0.1",
        .windows => "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/157.0.0.0 Safari/537.36 Crane/0.1",
        else => return error.SkipZigTest,
    };
    try std.testing.expectEqualStrings(expected, default_user_agent);
    try std.testing.expectEqualStrings(expected["Mozilla/".len..], app_version);
}

test "Sec-CH-UA: Chromium's GREASE brand list for major 157, with Crane in Google Chrome's place" {
    try std.testing.expectEqual(@as(usize, 3), brands.len);
    try std.testing.expectEqualStrings("Not-A.Brand", brands[0].brand);
    try std.testing.expectEqualStrings("99", brands[0].version);
    try std.testing.expectEqualStrings("Crane", brands[1].brand);
    try std.testing.expectEqualStrings("0", brands[1].version);
    try std.testing.expectEqualStrings("Chromium", brands[2].brand);
    try std.testing.expectEqualStrings("157", brands[2].version);
    try std.testing.expectEqualStrings("\"Not-A.Brand\";v=\"99\", \"Crane\";v=\"0\", \"Chromium\";v=\"157\"", sec_ch_ua);
    try std.testing.expectEqualStrings("99.0.0.0", full_version_list[0].version);
    try std.testing.expectEqualStrings("0.1", full_version_list[1].version);
    try std.testing.expectEqualStrings("157.0.0.0", full_version_list[2].version);
}

test "Sec-CH-UA-Platform and Sec-CH-UA-Mobile" {
    const name = switch (builtin.os.tag) {
        .macos => "macOS",
        .linux => if (builtin.abi.isAndroid()) "Android" else "Linux",
        .windows => "Windows",
        else => return error.SkipZigTest,
    };
    try std.testing.expectEqualStrings(name, platform_name);
    var quoted: [32]u8 = undefined;
    try std.testing.expectEqualStrings(try std.fmt.bufPrint(&quoted, "\"{s}\"", .{name}), sec_ch_ua_platform);
    try std.testing.expectEqualStrings(if (builtin.abi.isAndroid()) "?1" else "?0", sec_ch_ua_mobile);
}

test "appVersion of a user agent string: the trail after Mozilla/, or empty" {
    try std.testing.expectEqualStrings(app_version, appVersionOf(default_user_agent));
    try std.testing.expectEqualStrings("5.0 (X; Y) Z/1", appVersionOf("Mozilla/5.0 (X; Y) Z/1"));
    try std.testing.expectEqualStrings("", appVersionOf("CraneBot/1.0"));
    try std.testing.expectEqualStrings("", appVersionOf("Mozilla/4.0 (X)"));
}

test "appVersion is the user agent after Mozilla/" {
    try std.testing.expect(std.mem.startsWith(u8, default_user_agent, "Mozilla/"));
    try std.testing.expect(std.mem.endsWith(u8, default_user_agent, app_version));
    try std.testing.expect(std.mem.startsWith(u8, app_version, "5.0 "));
}
