//! A crashed Browser ends on its own thread (GH #418), and whoever takes its
//! place waits for that end, whole - BrowserHost.waitEnded (GH #420): a
//! crashed tab's reload starts a new Browser for its context on the same
//! profile directory (the console's --user-data-dir with one renderer), which
//! the crashed one holds until the very end of its thread.

const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const Browser = browser_mod.Browser;
const BrowserHost = browser_mod.BrowserHost;

const mb = 1024 * 1024;

fn firstTab(host: *BrowserHost) !Browser.TabId {
    const tabs = try host.listTabs(testing.allocator);
    defer Browser.freeTabs(testing.allocator, tabs);
    return tabs[0].id;
}

test "waitEnded returns once a crashed Browser has ended whole: its profile directory opens at once for the Browser that takes its place" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const base = try tmp.dir.realPathFileAlloc(testing.io, ".", testing.allocator);
    defer testing.allocator.free(base);
    const profile = try std.fs.path.join(testing.allocator, &.{ base, "profile" });
    defer testing.allocator.free(profile);

    const host = try BrowserHost.start(testing.allocator, .{ .profile_dir = profile, .js_memory_limit = 48 * mb });
    defer host.stop();
    const tab = try firstTab(host);
    // The runaway page; its navigation never completes.
    if (host.navigate(testing.allocator, tab, "data:text/html,<script>function step() { return Promise.resolve().then(step) } step()</script>", .{ .wait = .none, .timeout_ms = 1_000 })) |url| testing.allocator.free(url) else |_| {}
    host.waitEnded();
    try testing.expectEqual(@as(?Browser.CrashReason, .out_of_memory), host.crashReason());
    // Its directory is free: no error.ProfileInUse.
    const next = try Browser.init(testing.allocator, .{ .snapshot_path = "", .profile_dir = profile });
    next.deinit();
}
