//! Lane cli3 (GitHub #129) with lane tls1 (#132): the host's own requests
//! (platform.hostRequestBlocking - the opt-in crash reports) trust what the
//! browser trusts. Their trust store reads platform.systemTrustAnchors for no
//! Browser (kit/curl host_request.zig `host_trust_source`), so on macOS a
//! crash report trusts the Keychain's roots and refuses a "Never Trust" one,
//! and behind a TLS-inspecting proxy it trusts the proxy's installed root, as
//! a page's fetch does. The testing platform answers no Browser with the
//! host's bundle file, as linux does.

const std = @import("std");
const testing = std.testing;
const platform = @import("platform");

test "hostRequestBlocking's trust anchors come from the platform's trust store (systemTrustAnchors for no Browser)" {
    if (comptime platform.capabilities.system_trust_store == .unsupported) return error.SkipZigTest;
    // What the platform hands for no Browser...
    const Count = struct {
        trusted: usize = 0,
        fn add(context: ?*anyopaque, kind: platform.TrustAnchorKind, der: platform.Bytes) callconv(.c) void {
            _ = der;
            const self: *@This() = @ptrCast(@alignCast(context.?));
            if (kind == .trusted) self.trusted += 1;
        }
    };
    var count: Count = .{};
    platform.systemTrustAnchors(testing.allocator, null, .{ .context = &count, .add = Count.add });
    if (count.trusted == 0) return error.SkipZigTest; // a host with no bundle
    // ...is exactly what the host's requests read.
    try testing.expectEqual(count.trusted, platform.adapter.hostTrustAnchorCount(testing.allocator));
}
