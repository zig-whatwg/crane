//! Browser.init that fails leaves nothing behind (GH #310; lane conc1 B5c-0,
//! [rulings conc1-34, conc1-35]).
//!
//! Each acquisition of Browser.init has its errdefer: whatever step fails,
//! the Browser's allocator gets back every byte, and its Profile is as it
//! was - its reference count, and no hearer of the failed Browser left on
//! the Profile's local storage, cookie jar or Clear-Site-Data list, where
//! the Profile's next change would call into freed memory. The test makes
//! Browser.init fail at each of its own host allocations in turn and checks
//! all of it after each failure; the Profile's other Browser keeps working
//! throughout. Failures inside the engine itself cannot be made here: the
//! test covers Crane's side of Browser.init.
//!
//! Two modes ([ruling conc1-36]). `browser_init`, the test below: every host
//! allocation of Browser.init fails in turn, and the heap's growth probes
//! (a test build's heap asks the host allocator for a byte before it grows,
//! runtime.BrowserScope.probeAllocator) are let through. `with_heap_probes`
//! fails those too, so the first navigate's realm, Window and initial
//! about:blank document are made in part, and the failed Browser's heap
//! must hold nothing of them at its end (GH #313).
//!
//! tests/html is one executable: nothing here assumes it runs first.

const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const engine = @import("engine");
const dom = @import("dom");
const cookiestore = @import("cookiestore");

const BrowserHost = browser_mod.BrowserHost;
const Browser = browser_mod.Browser;
const Profile = browser_mod.Profile;
const LeakChecked = @import("root").poisoning.DebugAllocator(.{ .stack_trace_frames = 0 });

/// Which allocations a sweep fails (the header says why there are two).
const Mode = enum { browser_init, with_heap_probes };

/// An allocator that fails its `fail_index`-th allocation and every one
/// after it (std.testing.FailingAllocator's rule), under a lock: a Browser's
/// threads may allocate at once. In `browser_init` mode the heap's growth
/// probe - one byte, byte-aligned, freed at once - is neither counted nor
/// failed.
const FailAt = struct {
    backing: std.mem.Allocator,
    fail_index: usize,
    mode: Mode = .browser_init,
    mutex: std.Io.Mutex = .init,
    index: usize = 0,
    induced: bool = false,

    fn allocator(self: *FailAt) std.mem.Allocator {
        return .{ .ptr = self, .vtable = &.{ .alloc = alloc, .resize = resize, .remap = remap, .free = free } };
    }

    fn alloc(ctx: *anyopaque, len: usize, alignment: std.mem.Alignment, ra: usize) ?[*]u8 {
        const self: *FailAt = @ptrCast(@alignCast(ctx));
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
        defer std.Io.Threaded.mutexUnlock(&self.mutex);
        if (self.mode == .browser_init and len == 1 and alignment == .@"1") return self.backing.rawAlloc(len, alignment, ra);
        if (self.index == self.fail_index) {
            self.induced = true;
            return null;
        }
        const result = self.backing.rawAlloc(len, alignment, ra) orelse return null;
        self.index += 1;
        return result;
    }

    fn resize(ctx: *anyopaque, memory: []u8, alignment: std.mem.Alignment, new_len: usize, ra: usize) bool {
        const self: *FailAt = @ptrCast(@alignCast(ctx));
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
        defer std.Io.Threaded.mutexUnlock(&self.mutex);
        return self.backing.rawResize(memory, alignment, new_len, ra);
    }

    fn remap(ctx: *anyopaque, memory: []u8, alignment: std.mem.Alignment, new_len: usize, ra: usize) ?[*]u8 {
        const self: *FailAt = @ptrCast(@alignCast(ctx));
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
        defer std.Io.Threaded.mutexUnlock(&self.mutex);
        return self.backing.rawRemap(memory, alignment, new_len, ra);
    }

    fn free(ctx: *anyopaque, memory: []u8, alignment: std.mem.Alignment, ra: usize) void {
        const self: *FailAt = @ptrCast(@alignCast(ctx));
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
        defer std.Io.Threaded.mutexUnlock(&self.mutex);
        self.backing.rawFree(memory, alignment, ra);
    }
};

/// What of its Browsers a Profile holds.
const Registrations = struct {
    refs: u32,
    browsers: usize,
    storage_hearers: usize,
    jar_hearers: usize,

    fn of(profile: *Profile) Registrations {
        var storage_hearers: usize = 0;
        if (profile.scope.existing(dom.browser_state.UserAgentStorage)) |user_agent_storage| {
            var it = user_agent_storage.hearers;
            while (it) |hearer| : (it = hearer.next) storage_hearers += 1;
        }
        var jar_hearers: usize = 0;
        if (profile.scope.existing(cookiestore.CookieJar)) |jar| {
            var it = jar.hearers;
            while (it) |hearer| : (it = hearer.next) jar_hearers += 1;
        }
        return .{
            .refs = profile.refs.load(.acquire),
            .browsers = if (profile.scope.existing(browser_mod.clear_site_data.ProfileBrowsers)) |browsers| browsers.scopes.items.len else 0,
            .storage_hearers = storage_hearers,
            .jar_hearers = jar_hearers,
        };
    }
};

const Probe = struct {
    source: []const u8 = "localStorage.setItem('conc1-310', String(Date.now())); document.cookie = 'conc1-310=1'; 1 + 1 === 2",
    result: bool = false,
    failure: ?anyerror = null,

    fn run(ctx: ?*anyopaque, b: *Browser) void {
        const self: *Probe = @ptrCast(@alignCast(ctx.?));
        const held = b.evaluateScript(self.source) catch |err| {
            self.failure = err;
            return;
        };
        defer held.release();
        const realm = b.getRealm() orelse {
            self.failure = error.NoRealm;
            return;
        };
        self.result = engine.toBoolean(realm, held.borrow());
    }
};

/// The other Browser still runs script, and its localStorage and cookie
/// changes - which tell every hearer on the Profile - reach no freed one.
fn liveStillWorks(host: *BrowserHost) !void {
    var probe: Probe = .{};
    try host.call(&probe, Probe.run);
    if (probe.failure) |err| return err;
    try testing.expect(probe.result);
}

const LoadPage = struct {
    failure: ?anyerror = null,

    fn run(ctx: ?*anyopaque, b: *Browser) void {
        const self: *LoadPage = @ptrCast(@alignCast(ctx.?));
        self.load(b) catch |err| {
            self.failure = err;
        };
    }

    fn load(_: *LoadPage, b: *Browser) !void {
        try b.navigateWithOptions("http://127.0.0.1/page.html", .window, .{ .skip_load = true });
        const page = b.current_context orelse return error.NoPage;
        try page.loadHTML("<!doctype html><body></body>", .{ .base_url = "http://127.0.0.1/page.html" });
    }
};

/// Fail-at-each-step is bounded: Browser.init makes fewer host allocations
/// than this, so the loop ends on an init that hit no failure.
const max_steps = 20_000;

/// Browser.init on a Profile with another live Browser, failing at each
/// allocation `mode` fails in turn, until an init hits no failure.
fn sweep(mode: Mode) !void {
    const profile = try Profile.create(testing.allocator, .{});
    defer profile.release();
    const live = try BrowserHost.start(testing.allocator, .{ .snapshot_path = "", .profile = profile });
    defer live.stop();
    var load: LoadPage = .{};
    try live.call(&load, LoadPage.run);
    if (load.failure) |err| return err;
    // The Browser's current realm is the page's only from its loop's next
    // turn (about:blank's has an opaque origin: no localStorage).
    var tries: usize = 0;
    while (true) : (tries += 1) {
        if (tries == 250) return error.PageNotShown;
        var shown: Probe = .{ .source = "location.href === 'http://127.0.0.1/page.html'" };
        try live.call(&shown, Probe.run);
        if (shown.failure) |err| return err;
        if (shown.result) break;
        std.Io.sleep(testing.io, .fromMilliseconds(20), .awake) catch {};
    }
    try liveStillWorks(live);
    const before = Registrations.of(profile);

    var failures: usize = 0;
    var index: usize = 0;
    while (index < max_steps) : (index += 1) {
        var gpa: LeakChecked = .init;
        var fail: FailAt = .{ .backing = gpa.allocator(), .fail_index = index, .mode = mode };
        if (Browser.init(fail.allocator(), .{ .snapshot_path = "", .profile = profile })) |b| {
            b.deinit();
            if (gpa.deinit() != .ok) {
                std.debug.print("Browser.init succeeded past a failure at allocation {d} and leaked at its end\n", .{index});
                return error.Leaked;
            }
            // No allocation failed: every step was tried.
            if (!fail.induced) break;
        } else |err| {
            failures += 1;
            if (gpa.deinit() != .ok) {
                std.debug.print("Browser.init failed at allocation {d} ({s}) and leaked\n", .{ index, @errorName(err) });
                return error.Leaked;
            }
        }
        const after = Registrations.of(profile);
        if (!std.meta.eql(before, after)) {
            std.debug.print("after allocation {d}: the Profile holds {any}, not {any}\n", .{ index, after, before });
            return error.RegistrationLeft;
        }
        try liveStillWorks(live);
    }
    try testing.expect(index < max_steps);
    try testing.expect(failures > 0);
}

test "#310: Browser.init failing at any of its own allocations leaks nothing and leaves no registration in its Profile, whose other Browser keeps working" {
    try sweep(.browser_init);
}

test "#313: Browser.init failing inside its first navigate's realm and Window creation leaves nothing of them in its heap" {
    // The heap's growth probes fail too, so the first navigate's realm,
    // Window and initial about:blank document are made in part. Until GH
    // #313 eight steps left blocks (2026-12-10, Linux): the Window's
    // internal state when its top-level browsing context failed; the
    // Browser record's tab list when the page failed after announcing its
    // tab; the initial document, its origin and strings when its html
    // element failed. A general block alive at the failed Browser's end is
    // logged as an error, which fails this test. A typed State block (the
    // Window's internal state) is logged only at warn: its own test pins it
    // (tests/v8/rfail1_window_init_failure_test.zig; GH #317).
    try sweep(.with_heap_probes);
}
