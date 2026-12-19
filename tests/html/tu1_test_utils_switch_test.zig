//! TestUtils is a testing API, off unless the Browser was launched with it
//! (GitHub #601, lane tu1).
//!
//! The TestUtils Standard, section 3 "Availability": its interfaces "must not
//! be enabled in the default shipping configuration of user agents. They must
//! only be enabled in testing configurations for example with special build
//! flags, or when a specific non-default preference is set." A page that can
//! force a full collection at will reaches collection-timing bugs from the
//! web.
//!
//! WPT runs Crane only in its production configuration, so the switch is a
//! run-time launch option of the Browser (BrowserConfig.enable_test_utils;
//! crane's --enable-test-utils; the C API's enable_test_utils), never a build
//! option - as Gecko's pref dom.testing.testutils.enabled (default false,
//! StaticPrefList.yaml; true in testing/profiles/web-platform/user.js) and
//! Chrome's --js-flags=--expose-gc (V8's expose_gc, default false; passed by
//! Chromium's run_wpt_tests) turn their hooks on in the shipped binary.
//!
//! Every realm of the Browser follows it, as V8's flag reaches every context
//! and Gecko's pref every global: its Window, a frame's, a dedicated worker's
//! and a shared worker's (Service workers: the Crane tests
//! tu1-testutils-*.html under the WPT runner.)
//!
//! tests/html is one executable: nothing here assumes it runs first.

const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const engine = @import("engine");
const give_up = @import("give_up");
const h = @import("tl1_pending_timer_helpers.zig");

const BrowserHost = browser_mod.BrowserHost;
const Profile = browser_mod.Profile;

const base_url = "http://127.0.0.1:65533/tu1";

/// A Browser showing an empty page, launched with the switch on or off.
const Page = struct {
    browser: *browser_mod.Browser,

    fn open(test_utils: bool) !Page {
        const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "", .enable_test_utils = test_utils });
        errdefer browser.deinit();
        try browser.navigateWithOptions(base_url, .window, .{ .skip_load = true });
        const page = browser.current_context orelse return error.NoPage;
        try page.loadHTML("<!doctype html><body></body>", .{ .base_url = base_url });
        return .{ .browser = browser };
    }

    fn close(self: Page) void {
        self.browser.deinit();
    }

    /// `source`'s completion value, as a string.
    fn eval(self: Page, source: []const u8) ![]u8 {
        const page = self.browser.current_context orelse return error.NoPage;
        return page.evaluateScriptToString(source, testing.allocator);
    }

    fn expectEval(self: Page, source: []const u8, want: []const u8) !void {
        const got = try self.eval(source);
        defer testing.allocator.free(got);
        testing.expectEqualStrings(want, got) catch |err| {
            std.debug.print("{s}\n", .{source});
            return err;
        };
    }

    fn run(self: Page, source: []const u8) !void {
        const page = self.browser.current_context orelse return error.NoPage;
        page.runScript(source) catch |err| {
            std.debug.print("script failed: {s}\n", .{source});
            return err;
        };
    }

    /// Turn the event loop until the page's `state` is no longer 'pending' -
    /// the worker's answer, an event - and expect `want`. The deadline only
    /// turns a hang into a failure (give_up).
    fn waitForState(self: Page, want: []const u8) !void {
        const deadline = give_up.Deadline.default();
        while (true) {
            _ = try self.browser.runEventLoopBlocking(10);
            const state = try self.eval("String(globalThis.state)");
            defer testing.allocator.free(state);
            if (std.mem.eql(u8, state, "pending")) {
                try deadline.check("the page's state to leave 'pending'");
                continue;
            }
            try testing.expectEqualStrings(want, state);
            return;
        }
    }
};

/// What the worker answers its creator: whether its global has TestUtils
/// and, when it has, what TestUtils.gc()'s promise resolves with.
const worker_probe = "typeof TestUtils === 'undefined' ? 'undefined' : TestUtils.gc().then((v) => 'gc ' + String(v), (e) => 'gc rejected ' + e)";

/// A dedicated worker that posts what `worker_probe` says.
const dedicated_script =
    "globalThis.state = 'pending';\n" ++
    "globalThis.worker = new Worker(URL.createObjectURL(new Blob([`Promise.resolve(" ++ worker_probe ++ ").then((s) => postMessage(s))`], { type: 'text/javascript' })));\n" ++
    \\worker.onmessage = (e) => { state = e.data; };
    \\worker.onerror = (e) => { state = 'worker error: ' + e.message; };
    ;

/// A shared worker that answers its first port with what `worker_probe`
/// says.
const shared_script =
    "globalThis.state = 'pending';\n" ++
    "globalThis.shared = new SharedWorker('data:text/javascript,' + encodeURIComponent(`onconnect = (e) => { const port = e.ports[0]; Promise.resolve(" ++ worker_probe ++ ").then((s) => port.postMessage(s)); };`));\n" ++
    \\shared.port.onmessage = (e) => { state = e.data; };
    \\shared.onerror = () => { state = 'shared worker error'; };
    ;

fn defaultBrowserHasNone() !void {
    const page = try Page.open(false);
    defer page.close();
    // Its Window.
    try page.expectEval("typeof TestUtils", "undefined");
    try page.expectEval("String('TestUtils' in self)", "false");
    // A frame's Window.
    try page.expectEval("document.body.appendChild(document.createElement('iframe')).contentWindow.eval('typeof TestUtils')", "undefined");
    // A dedicated worker's global.
    try page.run(dedicated_script);
    try page.waitForState("undefined");
    // A shared worker's global.
    try page.run(shared_script);
    try page.waitForState("undefined");
}

test "a Browser launched without the switch exposes no TestUtils: not in its Window, a frame, a dedicated or a shared worker" {
    try h.onFreshThread(defaultBrowserHasNone);
}

fn switchedOnBrowserHasIt() !void {
    const page = try Page.open(true);
    defer page.close();
    // Its Window: the namespace object, and gc()'s promise resolves with
    // undefined (TestUtils Standard section 4, steps 1-3).
    try page.expectEval("typeof TestUtils", "object");
    try page.expectEval("typeof TestUtils.gc", "function");
    try page.run("globalThis.state = 'pending'; TestUtils.gc().then((v) => { state = 'gc ' + String(v); }, (e) => { state = 'gc rejected ' + e; });");
    try page.waitForState("gc undefined");
    // A frame's Window.
    try page.expectEval("document.body.appendChild(document.createElement('iframe')).contentWindow.eval('typeof TestUtils')", "object");
    // A dedicated worker's global.
    try page.run(dedicated_script);
    try page.waitForState("gc undefined");
    // A shared worker's global.
    try page.run(shared_script);
    try page.waitForState("gc undefined");
}

test "a Browser launched with the switch exposes TestUtils in its Window, a frame, a dedicated and a shared worker, and gc() resolves" {
    try h.onFreshThread(switchedOnBrowserHasIt);
}

test "the switch is off by default: a BrowserConfig nobody set has enable_test_utils false" {
    const defaults: browser_mod.BrowserConfig = .{};
    try testing.expect(!defaults.enable_test_utils);
}

// ============================================================================
// A Profile's Browsers share one setting
// ============================================================================

/// Script run on a Browser's own thread (BrowserHost.call): its page made
/// first when `open`, then `source`'s completion value as a string.
const Job = struct {
    source: []const u8 = "true",
    open: bool = false,
    text: ?[]u8 = null,
    failure: ?anyerror = null,

    fn run(ctx: ?*anyopaque, b: *browser_mod.Browser) void {
        const self: *Job = @ptrCast(@alignCast(ctx.?));
        self.steps(b) catch |err| {
            self.failure = err;
        };
    }

    fn steps(self: *Job, b: *browser_mod.Browser) !void {
        if (self.open) {
            try b.navigateWithOptions(base_url, .window, .{ .skip_load = true });
            const page = b.current_context orelse return error.NoPage;
            try page.loadHTML("<!doctype html><body></body>", .{ .base_url = base_url });
        }
        const held = try b.evaluateScript(self.source);
        defer held.release();
        const realm = b.getRealm() orelse return error.NoRealm;
        self.text = try engine.convertToDOMString(realm, held.borrow(), testing.allocator);
    }
};

fn textOn(host: *BrowserHost, source: []const u8, open: bool) ![]u8 {
    var job: Job = .{ .source = source, .open = open };
    try host.call(&job, Job.run);
    if (job.failure) |err| return err;
    return job.text.?;
}

/// The Browser's page, once it shows: the host's navigation commits on the
/// Browser's thread after the job that started it, and script run before
/// then would run in the realm it replaces (as conc1's openPage waits).
fn openPage(host: *BrowserHost) !void {
    testing.allocator.free(try textOn(host, "''", true));
    const deadline = give_up.Deadline.default();
    while (true) {
        const href = try textOn(host, "location.href", false);
        defer testing.allocator.free(href);
        if (std.mem.eql(u8, href, base_url)) return;
        try deadline.check("the page to show");
        std.Io.sleep(testing.io, .fromMilliseconds(20), .awake) catch {};
    }
}

/// The Browser's page's `state` once it is no longer 'pending'.
fn stateOn(host: *BrowserHost) ![]u8 {
    const deadline = give_up.Deadline.default();
    while (true) {
        const state = try textOn(host, "String(globalThis.state)", false);
        if (!std.mem.eql(u8, state, "pending")) return state;
        testing.allocator.free(state);
        try deadline.check("the page's state to leave 'pending'");
        std.Io.sleep(testing.io, .fromMilliseconds(20), .awake) catch {};
    }
}

/// A Browser on `profile`'s shared worker - the Profile hosts it (lane conc1
/// B6a-1) - answers what `worker_probe` says in its global.
fn sharedWorkerOn(profile: *Profile, test_utils: bool) ![]u8 {
    const host = try BrowserHost.start(testing.allocator, .{ .snapshot_path = "", .profile = profile, .enable_test_utils = test_utils });
    defer host.stop();
    try openPage(host);
    const window = try textOn(host, "typeof TestUtils", false);
    defer testing.allocator.free(window);
    try testing.expectEqualStrings(if (test_utils) "object" else "undefined", window);
    testing.allocator.free(try textOn(host, shared_script ++ "\n''", false));
    return stateOn(host);
}

test "a Profile made with the switch: its Browser's Window and the shared worker the Profile hosts have TestUtils" {
    const profile = try Profile.create(testing.allocator, .{ .enable_test_utils = true });
    defer profile.release();
    const state = try sharedWorkerOn(profile, true);
    defer testing.allocator.free(state);
    try testing.expectEqualStrings("gc undefined", state);
}

test "a Profile made without the switch: the shared worker it hosts has no TestUtils" {
    const profile = try Profile.create(testing.allocator, .{});
    defer profile.release();
    const state = try sharedWorkerOn(profile, false);
    defer testing.allocator.free(state);
    try testing.expectEqualStrings("undefined", state);
}

test "a Browser whose switch differs from its Profile's is refused: the Profile's workers serve every Browser of it" {
    const on = try Profile.create(testing.allocator, .{ .enable_test_utils = true });
    defer on.release();
    try testing.expectError(error.ProfileTestUtilsDiffers, BrowserHost.start(testing.allocator, .{ .snapshot_path = "", .profile = on }));
    const off = try Profile.create(testing.allocator, .{});
    defer off.release();
    try testing.expectError(error.ProfileTestUtilsDiffers, BrowserHost.start(testing.allocator, .{ .snapshot_path = "", .profile = off, .enable_test_utils = true }));
}
