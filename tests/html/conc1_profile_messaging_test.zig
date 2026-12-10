//! Messaging and permissions shared through a Profile (lane conc1 B4, GH
//! #208; tmp/plans/conc1-design.md section 11, ruling conc1-28).
//!
//! Two Browsers on one Profile - each its own thread, isolate and heap
//! (BrowserHost), as two renderers of one browser context - share what one
//! user agent's tabs share: BroadcastChannel (HTML 9.6: every
//! BroadcastChannel object of the same name and storage key, in any of the
//! user agent's windows), the Web Locks lock manager (Web Locks 3: one per
//! storage bucket - a Profile's), and the permission store (Permissions 3:
//! a permission's state is the user agent's). Nothing of a Browser stays in
//! the Profile's registries after that Browser ends. Browsers with no
//! Profile share none of it (tests/html/inst2_instances_registries_test.zig).
//!
//! tests/html is one executable: nothing here assumes it runs first.

const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const engine = @import("engine");
const permissions = @import("permissions");

const BrowserHost = browser_mod.BrowserHost;
const Browser = browser_mod.Browser;
const Profile = browser_mod.Profile;

/// A loopback page: potentially trustworthy (Web Locks and Permissions are
/// [SecureContext]).
const page_url = "http://127.0.0.1/page.html";

const Job = struct {
    source: []const u8 = "true",
    html: ?[]const u8 = null,
    result: bool = false,
    want_text: bool = false,
    text: ?[]u8 = null,
    failure: ?anyerror = null,

    fn run(ctx: ?*anyopaque, b: *Browser) void {
        const self: *Job = @ptrCast(@alignCast(ctx.?));
        self.steps(b) catch |err| {
            self.failure = err;
        };
    }

    fn steps(self: *Job, b: *Browser) !void {
        if (self.html) |html| {
            try b.navigateWithOptions(page_url, .window, .{ .skip_load = true });
            const page = b.current_context orelse return error.NoPage;
            try page.loadHTML(html, .{ .base_url = page_url });
        }
        const held = try b.evaluateScript(self.source);
        defer held.release();
        const realm = b.getRealm() orelse return error.NoRealm;
        if (self.want_text) {
            self.text = try engine.convertToDOMString(realm, held.borrow(), testing.allocator);
            return;
        }
        self.result = engine.toBoolean(realm, held.borrow());
    }
};

fn textOn(host: *BrowserHost, source: []const u8) ![]u8 {
    var job: Job = .{ .source = source, .want_text = true };
    try host.call(&job, Job.run);
    if (job.failure) |err| return err;
    return job.text.?;
}

fn openPage(host: *BrowserHost) !void {
    var job: Job = .{ .html = "<!doctype html><body></body>" };
    try host.call(&job, Job.run);
    if (job.failure) |err| return err;
    // The Browser's current realm is the new page's only from its loop's
    // next turn.
    var tries: usize = 0;
    while (tries < 250) : (tries += 1) {
        const href = try textOn(host, "location.href");
        defer testing.allocator.free(href);
        if (std.mem.eql(u8, href, page_url)) return;
        std.Io.sleep(testing.io, .fromMilliseconds(20), .awake) catch {};
    }
    return error.PageNotShown;
}

fn truthy(host: *BrowserHost, source: []const u8) !bool {
    var job: Job = .{ .source = source };
    try host.call(&job, Job.run);
    if (job.failure) |err| return err;
    return job.result;
}

fn expectOn(host: *BrowserHost, source: []const u8) !void {
    if (!try truthy(host, source)) {
        std.debug.print("false: {s}\n", .{source});
        return error.ScriptAnsweredFalse;
    }
}

/// Until `source` answers true on `host`'s page (its loop runs meanwhile).
fn waitOn(host: *BrowserHost, source: []const u8) !void {
    var tries: usize = 0;
    while (tries < 500) : (tries += 1) {
        if (try truthy(host, source)) return;
        std.Io.sleep(testing.io, .fromMilliseconds(20), .awake) catch {};
    }
    std.debug.print("timed out waiting for: {s}\n", .{source});
    return error.TimedOut;
}

fn start(allocator: std.mem.Allocator, profile: ?*Profile) !*BrowserHost {
    return BrowserHost.start(allocator, .{ .snapshot_path = "", .profile = profile });
}

const listen_channel =
    \\globalThis.heard = [];
    \\globalThis.mine = new BroadcastChannel('conc1');
    \\mine.onmessage = e => heard.push(JSON.stringify(e.data));
    \\true
;

test "a shared Profile: a BroadcastChannel message one Browser posts arrives in the other's channel, and in the sender's other channels, not its own" {
    const profile = try Profile.create(testing.allocator, .{});
    defer profile.release();
    const a = try start(testing.allocator, profile);
    defer a.stop();
    const b = try start(testing.allocator, profile);
    defer b.stop();
    try openPage(a);
    try openPage(b);
    try expectOn(a, listen_channel);
    try expectOn(b, listen_channel);
    try expectOn(a, "globalThis.other = []; globalThis.second = new BroadcastChannel('conc1'); second.onmessage = e => other.push(JSON.stringify(e.data)); true");
    try expectOn(a, "mine.postMessage('text'); mine.postMessage({ n: 1, list: [2, 3] }); true");
    try waitOn(b, "heard.length === 2");
    try expectOn(b, "heard.join(' ') === '\"text\" {\"n\":1,\"list\":[2,3]}'");
    try waitOn(a, "other.length === 2");
    try expectOn(a, "heard.length === 0");
    try expectOn(b, "mine.postMessage('back'); true");
    try waitOn(a, "heard.length === 1 && other.length === 3");
    try expectOn(a, "heard[0] === '\"back\"'");
}

test "a shared Profile: a Web Lock one Browser holds blocks the other's request until it is released, and query sees it" {
    const profile = try Profile.create(testing.allocator, .{});
    defer profile.release();
    const a = try start(testing.allocator, profile);
    defer a.stop();
    const b = try start(testing.allocator, profile);
    defer b.stop();
    try openPage(a);
    try openPage(b);
    try expectOn(a, "globalThis.heldL = false; navigator.locks.request('conc1-L', () => new Promise(r => { globalThis.releaseL = r; globalThis.heldL = true; })); true");
    try waitOn(a, "globalThis.heldL === true");
    try expectOn(b, "globalThis.gotL = false; navigator.locks.request('conc1-L', () => { globalThis.gotL = true; }); true");
    try expectOn(b, "globalThis.q = undefined; navigator.locks.query().then(s => { globalThis.q = s.held.map(l => l.name).join() + '|' + s.pending.map(l => l.name).join(); }); true");
    try waitOn(b, "globalThis.q !== undefined");
    try expectOn(b, "globalThis.q === 'conc1-L|conc1-L' && globalThis.gotL === false");
    try expectOn(a, "releaseL(); true");
    try waitOn(b, "globalThis.gotL === true");
}

test "a shared Profile: a Web Lock request with steal takes the lock another Browser holds, and its holder's request rejects" {
    const profile = try Profile.create(testing.allocator, .{});
    defer profile.release();
    const a = try start(testing.allocator, profile);
    defer a.stop();
    const b = try start(testing.allocator, profile);
    defer b.stop();
    try openPage(a);
    try openPage(b);
    try expectOn(a, "globalThis.outcome = undefined; globalThis.heldS = false; navigator.locks.request('conc1-S', () => { globalThis.heldS = true; return new Promise(() => {}); }).then(() => { globalThis.outcome = 'resolved'; }, e => { globalThis.outcome = e.name; }); true");
    try waitOn(a, "globalThis.heldS === true");
    try expectOn(b, "globalThis.stole = false; navigator.locks.request('conc1-S', { steal: true }, () => { globalThis.stole = true; }); true");
    try waitOn(b, "globalThis.stole === true");
    try waitOn(a, "globalThis.outcome === 'AbortError'");
}

test "a shared Profile: a permission set in the Profile's store fires change at both Browsers' PermissionStatus" {
    const profile = try Profile.create(testing.allocator, .{});
    defer profile.release();
    const a = try start(testing.allocator, profile);
    defer a.stop();
    const b = try start(testing.allocator, profile);
    defer b.stop();
    try openPage(a);
    try openPage(b);
    const watch =
        \\globalThis.states = [];
        \\navigator.permissions.query({ name: 'geolocation' }).then(s => { globalThis.status = s; states.push(s.state); s.onchange = () => states.push(s.state); });
        \\true
    ;
    try expectOn(a, watch);
    try expectOn(b, watch);
    try waitOn(a, "states.length === 1");
    try waitOn(b, "states.length === 1");
    // As test_driver.set_permission writes it (tests/wpt_runner/test_driver.zig
    // startSetPermission): the Profile's store, which every Browser of it reads.
    const store = try profile.scope.of(permissions.BrowserStore);
    const batch = try store.set("http://127.0.0.1", permissions.PermissionDescriptor.simple(.geolocation), .granted);
    batch.release();
    try waitOn(a, "states[states.length - 1] === 'granted'");
    try waitOn(b, "states[states.length - 1] === 'granted'");
}

test "a shared Profile: nothing of a Browser stays in the Profile's registries after it ends - its lock is released, the others still message, and every allocator is clean" {
    // Each its own leak-checking allocator: an entry of A's left in the
    // Profile's registries keeps A's task sink, which A's allocator reports.
    var gpa_profile: @import("root").poisoning.DebugAllocator(.{ .stack_trace_frames = 0 }) = .init;
    defer testing.expect(gpa_profile.deinit() == .ok) catch @panic("leak (profile)");
    var gpa_a: @import("root").poisoning.DebugAllocator(.{ .stack_trace_frames = 0 }) = .init;
    defer testing.expect(gpa_a.deinit() == .ok) catch @panic("leak (a)");
    var gpa_b: @import("root").poisoning.DebugAllocator(.{ .stack_trace_frames = 0 }) = .init;
    defer testing.expect(gpa_b.deinit() == .ok) catch @panic("leak (b)");
    var gpa_c: @import("root").poisoning.DebugAllocator(.{ .stack_trace_frames = 0 }) = .init;
    defer testing.expect(gpa_c.deinit() == .ok) catch @panic("leak (c)");
    const profile = try Profile.create(gpa_profile.allocator(), .{});
    defer profile.release();
    const b = try start(gpa_b.allocator(), profile);
    defer b.stop();
    const c = try start(gpa_c.allocator(), profile);
    defer c.stop();
    try openPage(b);
    try openPage(c);
    try expectOn(b, listen_channel);
    try expectOn(c, listen_channel);
    {
        const a = try start(gpa_a.allocator(), profile);
        defer a.stop();
        try openPage(a);
        try expectOn(a, listen_channel);
        try expectOn(a, "navigator.permissions.query({ name: 'geolocation' }).then(s => { globalThis.status = s; s.onchange = () => {}; }); globalThis.heldE = false; navigator.locks.request('conc1-E', () => { globalThis.heldE = true; return new Promise(() => {}); }); true");
        try waitOn(a, "globalThis.heldE === true && globalThis.status !== undefined");
        try expectOn(b, "globalThis.gotE = false; navigator.locks.request('conc1-E', () => { globalThis.gotE = true; }); true");
        try expectOn(a, "mine.postMessage('from a'); true");
        try waitOn(b, "heard.length === 1");
        try expectOn(b, "globalThis.gotE === false");
    }
    // A ended: its held lock went with it (Web Locks 4.2: a lock's agent's
    // end releases it), and B's request is granted.
    try waitOn(b, "globalThis.gotE === true");
    try expectOn(c, "mine.postMessage('from c'); true");
    try waitOn(b, "heard.length === 2");
    try expectOn(b, "heard[1] === '\"from c\"'");
    const store = try profile.scope.of(permissions.BrowserStore);
    const batch = try store.set("http://127.0.0.1", permissions.PermissionDescriptor.simple(.geolocation), .denied);
    batch.release();
}

test "a shared Profile: a Blob sent in a BroadcastChannel message to another Browser stays readable after its sender's Browser ends (B5)" {
    // [ruling conc1-28]: the Blob's BlobData is made with its sender's
    // allocator; it outlives the sender's Browser once BlobData is the
    // Profile's (tmp/plans/conc1-design.md section 9, batch B5). Written in
    // B4, run from B5 (which deletes the skip).
    _ = &blobOutlivesItsSender;
    return error.SkipZigTest;
}

fn blobOutlivesItsSender() !void {
    const profile = try Profile.create(testing.allocator, .{});
    defer profile.release();
    const b = try start(testing.allocator, profile);
    defer b.stop();
    try openPage(b);
    try expectOn(b, "globalThis.blob = undefined; globalThis.inbox = new BroadcastChannel('conc1-blob'); inbox.onmessage = e => { globalThis.blob = e.data; }; true");
    {
        const a = try start(testing.allocator, profile);
        defer a.stop();
        try openPage(a);
        try expectOn(a, "new BroadcastChannel('conc1-blob').postMessage(new Blob(['kept across Browsers'])); true");
        try waitOn(b, "globalThis.blob !== undefined");
    }
    try expectOn(b, "globalThis.text = undefined; blob.text().then(t => { globalThis.text = t; }); true");
    try waitOn(b, "globalThis.text !== undefined");
    try expectOn(b, "globalThis.text === 'kept across Browsers'");
}
