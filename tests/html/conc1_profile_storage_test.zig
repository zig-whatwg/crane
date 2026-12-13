//! Storage shared through a Profile (lane conc1 B3, GH #208;
//! tmp/plans/conc1-design.md section 10, rulings conc1-19 and conc1-20).
//!
//! Two Browsers on one Profile - each its own thread, isolate and heap
//! (BrowserHost), as two renderers of one browser context - share the
//! context's web storage as Chrome's renderer processes of one BrowserContext
//! do: localStorage (with its 5 MiB quota and its per-key semantics, whoever
//! writes), the storage event (HTML 12.2.1 "broadcast": every Storage object
//! of the type whose origin is the same - the user agent's, here the
//! Profile's), IndexedDB (its databases and their versionchange), and Cache
//! Storage. All of it outlives the Browser that ends first. sessionStorage is
//! a tab's (one traversable, one renderer) and is never shared. A Browser
//! with no Profile keeps storage of its own. In memory: a shared Profile has
//! no profile directory until batch B5.
//!
//! tests/html is one executable: nothing here assumes it runs first.

const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const engine = @import("engine");

const BrowserHost = browser_mod.BrowserHost;
const Browser = browser_mod.Browser;
const Profile = browser_mod.Profile;

/// A loopback page: potentially trustworthy, so caches is exposed.
const page_url = "http://127.0.0.1/page.html";

/// Script run on a Browser's own thread (`BrowserHost.call`): its page made
/// first when `html` is given, then `source`'s completion value.
const Job = struct {
    source: []const u8 = "true",
    url: []const u8 = page_url,
    html: ?[]const u8 = null,
    result: bool = false,
    /// With `want_text`: the completion value as a string (`allocator`).
    want_text: bool = false,
    text: ?[]u8 = null,
    allocator: std.mem.Allocator = testing.allocator,
    failure: ?anyerror = null,

    fn run(ctx: ?*anyopaque, b: *Browser) void {
        const self: *Job = @ptrCast(@alignCast(ctx.?));
        self.steps(b) catch |err| {
            self.failure = err;
        };
    }

    fn steps(self: *Job, b: *Browser) !void {
        if (self.html) |html| {
            try b.navigateWithOptions(self.url, .window, .{ .skip_load = true });
            const page = b.current_context orelse return error.NoPage;
            try page.loadHTML(html, .{ .base_url = self.url });
        }
        const held = try b.evaluateScript(self.source);
        defer held.release();
        const realm = b.getRealm() orelse return error.NoRealm;
        if (self.want_text) {
            self.text = try engine.convertToDOMString(realm, held.borrow(), self.allocator);
            return;
        }
        self.result = engine.toBoolean(realm, held.borrow());
    }
};

/// `source`'s completion value on `host`'s page, as a string (OWNED by
/// testing.allocator).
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
    // next turn: until then a script runs in the about:blank page it
    // replaced.
    var tries: usize = 0;
    while (tries < 250) : (tries += 1) {
        const href = try textOn(host, "location.href");
        defer testing.allocator.free(href);
        if (std.mem.eql(u8, href, page_url)) return;
        std.Io.sleep(testing.io, .fromMilliseconds(20), .awake) catch {};
    }
    return error.PageNotShown;
}

/// One more command on `host`, so its previous command's task has ended:
/// BrowserHost.call returns as its command returns, before the task's end -
/// its microtask checkpoint, then the localStorage checkpoint that hands its
/// writes to the Profile's shared areas and the other Browsers (GH #413,
/// lane conc1 #413-5b). Every later command, on any Browser, comes after
/// that end.
fn settle(host: *BrowserHost) !void {
    var job: Job = .{};
    try host.call(&job, Job.run);
    if (job.failure) |err| return err;
}

fn truthy(host: *BrowserHost, source: []const u8) !bool {
    var job: Job = .{ .source = source };
    try host.call(&job, Job.run);
    if (job.failure) |err| return err;
    try settle(host);
    return job.result;
}

fn expectOn(host: *BrowserHost, source: []const u8) !void {
    if (!try truthy(host, source)) {
        std.debug.print("false: {s}\n", .{source});
        return error.ScriptAnsweredFalse;
    }
}

/// Until `source` answers true on `host`'s page (its loop runs on its own
/// thread meanwhile, settling promises and running queued tasks).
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

/// A database `name` with store `s` holding {id: 1, v: value}, put by
/// `host`'s page; the connection stays open as `globalThis.db`, closing on a
/// versionchange (which it records in `globalThis.vc`).
fn putRecord(host: *BrowserHost) !void {
    try expectOn(host,
        \\globalThis.vc = false;
        \\globalThis.put = false;
        \\const req = indexedDB.open('conc1-db', 1);
        \\req.onupgradeneeded = () => req.result.createObjectStore('s', { keyPath: 'id' });
        \\req.onsuccess = () => {
        \\  globalThis.db = req.result;
        \\  db.onversionchange = () => { globalThis.vc = true; db.close(); };
        \\  const tx = db.transaction('s', 'readwrite');
        \\  tx.objectStore('s').put({ id: 1, v: 'from A' });
        \\  tx.oncomplete = () => { globalThis.put = true; };
        \\};
        \\true
    );
    try waitOn(host, "globalThis.put === true");
}

test "a shared Profile: localStorage one Browser sets reads in the other's, and outlives the first Browser" {
    const profile = try Profile.create(testing.allocator, .{});
    defer profile.release();
    const b = try start(testing.allocator, profile);
    defer b.stop();
    {
        const a = try start(testing.allocator, profile);
        defer a.stop();
        try openPage(a);
        try openPage(b);
        try expectOn(b, "localStorage.getItem('shared') === null && localStorage.length === 0");
        try expectOn(a, "localStorage.setItem('shared', 'from A'); localStorage.getItem('shared') === 'from A'");
        try expectOn(b, "localStorage.getItem('shared') === 'from A' && localStorage.length === 1 && localStorage.key(0) === 'shared'");
        try expectOn(b, "localStorage.setItem('back', 'from B'); true");
        try expectOn(a, "localStorage.getItem('back') === 'from B' && localStorage.length === 2");
        try expectOn(a, "localStorage.removeItem('back'); true");
        try expectOn(b, "localStorage.getItem('back') === null && localStorage.length === 1");
    }
    // A ended: the storage is the Profile's, not A's.
    try expectOn(b, "localStorage.getItem('shared') === 'from A'");
    try openPage(b);
    try expectOn(b, "localStorage.getItem('shared') === 'from A' && Object.keys(localStorage).join() === 'shared'");
}

test "a shared Profile: the other Browser's Window hears the storage event, the writer's does not" {
    const profile = try Profile.create(testing.allocator, .{});
    defer profile.release();
    const a = try start(testing.allocator, profile);
    defer a.stop();
    const b = try start(testing.allocator, profile);
    defer b.stop();
    try openPage(a);
    try openPage(b);
    const listen =
        \\globalThis.heard = [];
        \\addEventListener('storage', e => heard.push([e.key, e.oldValue, e.newValue, e.url, e.storageArea === localStorage, e.isTrusted].join('|')));
        \\true
    ;
    try expectOn(a, listen);
    try expectOn(b, listen);
    try expectOn(a, "localStorage.setItem('k', '1'); true");
    try waitOn(b, "heard.length === 1");
    try expectOn(b, "heard[0] === 'k||1|http://127.0.0.1/page.html|true|true'");
    try expectOn(a, "localStorage.setItem('k', '2'); localStorage.removeItem('k'); localStorage.setItem('z', 'zz'); localStorage.clear(); true");
    try waitOn(b, "heard.length === 5");
    try expectOn(b, "heard.slice(1).join(' ; ') === 'k|1|2|http://127.0.0.1/page.html|true|true ; k|2||http://127.0.0.1/page.html|true|true ; z||zz|http://127.0.0.1/page.html|true|true ; |||http://127.0.0.1/page.html|true|true'");
    // The writer's own Window hears none of its changes (HTML 12.2.1
    // broadcast step 3: excluding storage).
    try expectOn(a, "heard.length === 0");
}

test "a shared Profile: an IndexedDB record one Browser puts reads in the other's, and the other's upgrade fires versionchange at the first" {
    const profile = try Profile.create(testing.allocator, .{});
    defer profile.release();
    const a = try start(testing.allocator, profile);
    defer a.stop();
    const b = try start(testing.allocator, profile);
    defer b.stop();
    try openPage(a);
    try openPage(b);
    try putRecord(a);
    try expectOn(b,
        \\globalThis.got = undefined;
        \\const req = indexedDB.open('conc1-db');
        \\req.onsuccess = () => {
        \\  const db = req.result;
        \\  const get = db.transaction('s').objectStore('s').get(1);
        \\  get.onsuccess = () => { globalThis.got = get.result ? get.result.v : null; db.close(); };
        \\};
        \\req.onerror = () => { globalThis.got = 'error'; };
        \\true
    );
    try waitOn(b, "globalThis.got !== undefined");
    try expectOn(b, "globalThis.got === 'from A'");
    try expectOn(b,
        \\globalThis.upgraded = false;
        \\const up = indexedDB.open('conc1-db', 2);
        \\up.onsuccess = () => { globalThis.upgraded = true; up.result.close(); };
        \\true
    );
    try waitOn(a, "globalThis.vc === true");
    try waitOn(b, "globalThis.upgraded === true");
}

test "a shared Profile: a Cache Storage entry one Browser puts matches in the other's" {
    const profile = try Profile.create(testing.allocator, .{});
    defer profile.release();
    const a = try start(testing.allocator, profile);
    defer a.stop();
    const b = try start(testing.allocator, profile);
    defer b.stop();
    try openPage(a);
    try openPage(b);
    try expectOn(a,
        \\globalThis.cached = false;
        \\caches.open('conc1').then(c => c.put('/entry', new Response('hello'))).then(() => { globalThis.cached = true; });
        \\true
    );
    try waitOn(a, "globalThis.cached === true");
    try expectOn(b,
        \\globalThis.matched = undefined;
        \\caches.match('/entry').then(r => r ? r.text() : 'none').then(t => { globalThis.matched = t; }, e => { globalThis.matched = 'error ' + e.name; });
        \\true
    );
    try waitOn(b, "globalThis.matched !== undefined");
    try expectOn(b, "globalThis.matched === 'hello'");
}

test "a shared Profile: localStorage, IndexedDB and Cache Storage outlive the Browser that wrote them" {
    const profile = try Profile.create(testing.allocator, .{});
    defer profile.release();
    const b = try start(testing.allocator, profile);
    defer b.stop();
    {
        const a = try start(testing.allocator, profile);
        defer a.stop();
        try openPage(a);
        try expectOn(a, "localStorage.setItem('kept', 'yes'); true");
        try putRecord(a);
        try expectOn(a, "globalThis.db.close(); globalThis.cached = false; caches.open('kept').then(c => c.put('/kept', new Response('cached'))).then(() => { globalThis.cached = true; }); true");
        try waitOn(a, "globalThis.cached === true");
    }
    try openPage(b);
    try expectOn(b, "localStorage.getItem('kept') === 'yes'");
    try expectOn(b,
        \\globalThis.got = undefined;
        \\const req = indexedDB.open('conc1-db');
        \\req.onsuccess = () => {
        \\  const get = req.result.transaction('s').objectStore('s').get(1);
        \\  get.onsuccess = () => { globalThis.got = get.result ? get.result.v : null; req.result.close(); };
        \\};
        \\globalThis.matched = undefined;
        \\caches.match('/kept').then(r => r ? r.text() : 'none').then(t => { globalThis.matched = t; });
        \\true
    );
    try waitOn(b, "globalThis.got !== undefined && globalThis.matched !== undefined");
    try expectOn(b, "globalThis.got === 'from A' && globalThis.matched === 'cached'");
}

test "a shared Profile: localStorage keeps its 5 MiB quota across Browsers" {
    const profile = try Profile.create(testing.allocator, .{});
    defer profile.release();
    const a = try start(testing.allocator, profile);
    defer a.stop();
    const b = try start(testing.allocator, profile);
    defer b.stop();
    try openPage(a);
    try openPage(b);
    // Nearly the whole quota, written by A.
    try expectOn(a, "localStorage.setItem('big', 'x'.repeat(5 * 1024 * 1024 - 1024)); localStorage.getItem('big').length === 5 * 1024 * 1024 - 1024");
    const over =
        \\(() => { try { localStorage.setItem('more', 'y'.repeat(2048)); return 'set'; } catch (e) { return e.name; } })() === 'QuotaExceededError'
    ;
    try expectOn(b, over);
    try expectOn(b, "localStorage.getItem('more') === null && localStorage.length === 1");
    // Freed by B, the space is A's again.
    try expectOn(b, "localStorage.removeItem('big'); true");
    try expectOn(a, "localStorage.setItem('more', 'y'.repeat(2048)); localStorage.getItem('more').length === 2048");
}

/// One Browser's writes, run on its own thread while the other's run.
const Writer = struct {
    host: *BrowserHost,
    source: []const u8,
    failure: ?anyerror = null,

    fn run(self: *Writer) void {
        self.failure = if (truthy(self.host, self.source)) |ok| (if (ok) null else error.ScriptAnsweredFalse) else |err| err;
    }
};

test "a shared Profile: setItem racing from two Browsers leaves one consistent map" {
    // Each Browser its own leak-checking allocator: a shared one's lock
    // would make the two threads take turns (tests/AGENTS.md).
    var gpa_profile: @import("root").poisoning.DebugAllocator(.{ .stack_trace_frames = 0 }) = .init;
    defer testing.expect(gpa_profile.deinit() == .ok) catch @panic("leak (profile)");
    var gpa_a: @import("root").poisoning.DebugAllocator(.{ .stack_trace_frames = 0 }) = .init;
    defer testing.expect(gpa_a.deinit() == .ok) catch @panic("leak (a)");
    var gpa_b: @import("root").poisoning.DebugAllocator(.{ .stack_trace_frames = 0 }) = .init;
    defer testing.expect(gpa_b.deinit() == .ok) catch @panic("leak (b)");
    const profile = try Profile.create(gpa_profile.allocator(), .{});
    defer profile.release();
    const a = try start(gpa_a.allocator(), profile);
    defer a.stop();
    const b = try start(gpa_b.allocator(), profile);
    defer b.stop();
    try openPage(a);
    try openPage(b);

    var writer_a: Writer = .{ .host = a, .source = "for (let i = 0; i < 2000; i++) { localStorage.setItem('a' + i, 'A' + i); localStorage.setItem('both', 'A' + i); localStorage.getItem('b' + i); } true" };
    var writer_b: Writer = .{ .host = b, .source = "for (let i = 0; i < 2000; i++) { localStorage.setItem('b' + i, 'B' + i); localStorage.setItem('both', 'B' + i); localStorage.getItem('a' + i); } true" };
    const thread_a = try std.Thread.spawn(.{}, Writer.run, .{&writer_a});
    const thread_b = try std.Thread.spawn(.{}, Writer.run, .{&writer_b});
    thread_a.join();
    thread_b.join();
    if (writer_a.failure) |err| return err;
    if (writer_b.failure) |err| return err;

    const consistent =
        \\(() => {
        \\  if (localStorage.length !== 4001) return false;
        \\  for (let i = 0; i < 2000; i++) {
        \\    if (localStorage.getItem('a' + i) !== 'A' + i || localStorage.getItem('b' + i) !== 'B' + i) return false;
        \\  }
        \\  const both = localStorage.getItem('both');
        \\  return both === 'A1999' || both === 'B1999';
        \\})()
    ;
    try expectOn(a, consistent);
    try expectOn(b, consistent);
    try expectOn(a, "localStorage.getItem('both') === localStorage.getItem('both')");
}

test "a shared Profile: sessionStorage stays its tab's" {
    const profile = try Profile.create(testing.allocator, .{});
    defer profile.release();
    const a = try start(testing.allocator, profile);
    defer a.stop();
    const b = try start(testing.allocator, profile);
    defer b.stop();
    try openPage(a);
    try openPage(b);
    try expectOn(a, "sessionStorage.setItem('mine', 'A'); sessionStorage.getItem('mine') === 'A'");
    try expectOn(b, "sessionStorage.getItem('mine') === null && sessionStorage.length === 0");
}

test "Browsers made with no Profile keep localStorage of their own" {
    const a = try start(testing.allocator, null);
    defer a.stop();
    const b = try start(testing.allocator, null);
    defer b.stop();
    try openPage(a);
    try openPage(b);
    try expectOn(a, "localStorage.setItem('alone', 'A'); true");
    try expectOn(b, "localStorage.getItem('alone') === null");
}
