//! Whose the service worker manager is (lane conc1 B6a-2, GH #208,
//! [ruling conc1-51]): a Browser with no Profile keeps its own - its scope
//! the Browser's, as before, byte for byte - and the Browsers of a Profile
//! share the Profile's, its scope the Profile's: the WorkerRegistry, heap and
//! DevTools door its job thread and service workers run in.
//!
//! Each Browser and the Profile has its own leak-checking allocator.

const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const sw = @import("service_worker");

const LeakChecked = @import("root").poisoning.DebugAllocator(.{ .stack_trace_frames = 0 });
const page_url = "https://conc1.test/page.html";

/// The manager `browser`'s page reaches, made on first use.
fn managerOf(browser: *browser_mod.Browser) !*sw.Manager {
    try browser.navigateWithOptions(page_url, .window, .{ .skip_load = true });
    const context = browser.current_context orelse return error.NoPage;
    try context.loadHTML("<!doctype html><body></body>", .{ .base_url = page_url });
    const realm = browser.getRealm() orelse return error.NoRealm;
    return sw.Manager.of(realm) orelse error.NoManager;
}

test "a Browser with no Profile keeps its own service worker manager, its scope the Browser's" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const browser = try browser_mod.Browser.init(gpa.allocator(), .{ .snapshot_path = "" });
    defer browser.deinit();
    const manager = try managerOf(browser);
    try testing.expect(manager.scope.? == browser.scope);
    try testing.expect(browser.scope.existing(sw.Manager).? == manager);
}

/// `managerOf` on a Browser's own thread (each Browser of the Profile runs on
/// a thread of its own, as a renderer does).
const ManagerJob = struct {
    manager: ?*sw.Manager = null,
    failure: ?anyerror = null,

    fn run(ctx: ?*anyopaque, b: *browser_mod.Browser) void {
        const self: *ManagerJob = @ptrCast(@alignCast(ctx.?));
        self.manager = managerOf(b) catch |err| {
            self.failure = err;
            return;
        };
    }

    fn on(host: *browser_mod.BrowserHost) !*sw.Manager {
        var job: ManagerJob = .{};
        try host.call(&job, run);
        if (job.failure) |err| return err;
        return job.manager.?;
    }
};

test "the Browsers of a Profile share its service worker manager, its scope the Profile's" {
    var gpa_profile: LeakChecked = .init;
    defer testing.expect(gpa_profile.deinit() == .ok) catch @panic("leak (profile)");
    var gpa_a: LeakChecked = .init;
    defer testing.expect(gpa_a.deinit() == .ok) catch @panic("leak (a)");
    var gpa_b: LeakChecked = .init;
    defer testing.expect(gpa_b.deinit() == .ok) catch @panic("leak (b)");
    const profile = try browser_mod.Profile.create(gpa_profile.allocator(), .{});
    defer profile.release();
    const a = try browser_mod.BrowserHost.start(gpa_a.allocator(), .{ .snapshot_path = "", .profile = profile });
    defer a.stop();
    const b = try browser_mod.BrowserHost.start(gpa_b.allocator(), .{ .snapshot_path = "", .profile = profile });
    defer b.stop();
    const from_a = try ManagerJob.on(a);
    const from_b = try ManagerJob.on(b);
    try testing.expect(from_a == from_b);
    try testing.expect(from_a.scope.? == profile.scope);
}
