//! Blob data shared through a Profile (lane conc1 B5a, GH #208;
//! tmp/plans/conc1-design.md section 12, rulings conc1-28 and conc1-31).
//!
//! Two Browsers on one Profile - each its own thread, isolate and heap
//! (BrowserHost), as two renderers of one browser context. What one of them
//! hands the other - a Blob in a BroadcastChannel message, a blob URL's
//! entry in the user agent's blob URL store (File API 8.1: one store for the
//! user agent) - outlives the Browser that made it: its data is the
//! Profile's, and a file a page chose is read through the Profile's store
//! platform (Chromium's model: a Blob's data lives in the browser context's
//! BlobStorageContext, registered by BlobRegistryImpl, never in the renderer
//! that made it).
//!
//! Each Browser and the Profile has its own leak-checking allocator: data of
//! a Browser's that the other still read would be read after that
//! allocator freed it (a poison read), and data the Profile kept past its
//! holders would be reported by the Profile's.
//!
//! tests/html is one executable: nothing here assumes it runs first.

const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const engine = @import("engine");
const html = @import("html");
const dom = @import("dom");

const BrowserHost = browser_mod.BrowserHost;
const Browser = browser_mod.Browser;
const Profile = browser_mod.Profile;
const LeakChecked = @import("root").poisoning.DebugAllocator(.{ .stack_trace_frames = 0 });

/// One storage key for every page here: the same origin and top-level site.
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
        if (self.html) |source| {
            try b.navigateWithOptions(page_url, .window, .{ .skip_load = true });
            const page = b.current_context orelse return error.NoPage;
            try page.loadHTML(source, .{ .base_url = page_url });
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

fn openPageWith(host: *BrowserHost, source: []const u8) !void {
    var job: Job = .{ .html = source };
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

fn openPage(host: *BrowserHost) !void {
    return openPageWith(host, "<!doctype html><body></body>");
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

/// The host's file at `path` chosen for the page's first <input type=file>,
/// as DOM.setFileInputFiles chooses it (html.file_selection: the platform's
/// userFile, a lazy file-backed File - nothing read at selection).
const Choose = struct {
    path: []const u8,
    browser: ?*Browser = null,
    failure: ?anyerror = null,

    fn run(ctx: ?*anyopaque, b: *Browser) void {
        const self: *Choose = @ptrCast(@alignCast(ctx.?));
        self.browser = b;
        const realm = b.getRealm() orelse {
            self.failure = error.NoRealm;
            return;
        };
        // In the page's realm, as a remote end's command runs: the
        // selection fires input and change at the input.
        engine.runTaskInRealm(realm, steps, self) catch |err| {
            self.failure = err;
        };
    }

    fn steps(data: ?*anyopaque) void {
        const self: *Choose = @ptrCast(@alignCast(data.?));
        self.choose() catch |err| {
            self.failure = err;
        };
    }

    fn choose(self: *Choose) !void {
        const page = self.browser.?.current_context orelse return error.NoPage;
        const document = page.document_instance orelse return error.NoDocument;
        const input = (try dom.selector_matching.querySelector(document, "input")) orelse return error.NoElement;
        try html.file_selection.setFilesFromPaths(input, &.{self.path});
    }
};

/// A gate on a Browser's thread: `hold` posts a task that waits there until
/// the test opens the gate, so what is queued to that Browser meanwhile -
/// a BroadcastChannel delivery - runs only after the test's steps.
const Gate = struct {
    entered: std.atomic.Value(u32) = .init(0),
    opened: std.atomic.Value(u32) = .init(0),
    dropped: bool = false,

    const tick: std.Io.Timeout = .{ .duration = .{ .raw = .fromMilliseconds(100), .clock = .awake } };

    fn run(ctx: ?*anyopaque, b: *Browser) void {
        _ = b;
        const self: *Gate = @ptrCast(@alignCast(ctx.?));
        self.enter();
        // At most 30 s: a test that fails before opening it still ends.
        var tries: u32 = 0;
        while (self.opened.load(.acquire) == 0 and tries < 300) : (tries += 1) {
            testing.io.futexWaitTimeout(u32, &self.opened.raw, 0, tick) catch {};
        }
    }

    fn drop(ctx: ?*anyopaque) void {
        const self: *Gate = @ptrCast(@alignCast(ctx.?));
        self.dropped = true;
        self.enter();
    }

    fn enter(self: *Gate) void {
        self.entered.store(1, .release);
        testing.io.futexWake(u32, &self.entered.raw, std.math.maxInt(u32));
    }

    /// Post the waiting task to `host` and return once its thread waits.
    fn hold(self: *Gate, host: *BrowserHost) !void {
        if (!host.post(self, run, drop)) return error.BrowserGone;
        var tries: u32 = 0;
        while (self.entered.load(.acquire) == 0) : (tries += 1) {
            if (tries == 100) return error.Timeout;
            testing.io.futexWaitTimeout(u32, &self.entered.raw, 0, tick) catch {};
        }
        if (self.dropped) return error.BrowserGone;
    }

    fn open(self: *Gate) void {
        self.opened.store(1, .release);
        testing.io.futexWake(u32, &self.opened.raw, std.math.maxInt(u32));
    }
};

/// A directory with the file a page chooses, and its absolute path.
const ChosenFile = struct {
    tmp: testing.TmpDir,
    buffer: [std.fs.max_path_bytes]u8 = undefined,
    path: []const u8 = "",

    fn init(self: *ChosenFile) !void {
        self.tmp = testing.tmpDir(.{});
        errdefer self.tmp.cleanup();
        try self.tmp.dir.writeFile(testing.io, .{ .sub_path = "chosen.txt", .data = "chosen bytes" });
        const len = try self.tmp.dir.realPathFile(testing.io, "chosen.txt", &self.buffer);
        self.path = self.buffer[0..len];
    }

    /// The file changed since it was chosen: other bytes, another size.
    fn change(self: *ChosenFile) !void {
        try self.tmp.dir.writeFile(testing.io, .{ .sub_path = "chosen.txt", .data = "changed since it was chosen" });
    }

    fn deinit(self: *ChosenFile) void {
        self.tmp.cleanup();
    }
};

fn choose(host: *BrowserHost, path: []const u8) !void {
    var job: Choose = .{ .path = path };
    try host.call(&job, Choose.run);
    if (job.failure) |err| return err;
}

test "a shared Profile: a chosen File and a composite Blob of it, sent to another Browser's channel, are read there after their sender's Browser ended before the delivery" {
    // [ruling conc1-28, conc1-31]: the B4 gap. A file-backed Blob is carried
    // by reference (its data in the message's attachments, not its bytes),
    // and that data - and the chosen file's token - were the sender's
    // Browser's. The receiver's thread waits at a gate while the sender
    // posts and ends, so the delivery runs after the sender's allocator
    // freed whatever of its memory the message still pointed to.
    var gpa_profile: LeakChecked = .init;
    defer testing.expect(gpa_profile.deinit() == .ok) catch @panic("leak (profile)");
    var gpa_a: LeakChecked = .init;
    defer testing.expect(gpa_a.deinit() == .ok) catch @panic("leak (a)");
    var gpa_b: LeakChecked = .init;
    defer testing.expect(gpa_b.deinit() == .ok) catch @panic("leak (b)");
    var chosen: ChosenFile = .{ .tmp = undefined };
    try chosen.init();
    defer chosen.deinit();

    const profile = try Profile.create(gpa_profile.allocator(), .{});
    defer profile.release();
    const b = try start(gpa_b.allocator(), profile);
    defer b.stop();
    try openPage(b);
    try expectOn(b, "globalThis.got = undefined; globalThis.inbox = new BroadcastChannel('conc1-blob'); inbox.onmessage = e => { globalThis.got = e.data; }; true");

    var gate: Gate = .{};
    defer gate.open();
    {
        const a = try start(gpa_a.allocator(), profile);
        var a_running = true;
        defer if (a_running) a.stop();
        try openPageWith(a, "<!doctype html><body><input type=file></body>");
        try choose(a, chosen.path);
        try expectOn(a, "document.querySelector('input').files.length === 1");
        try gate.hold(b);
        try expectOn(a, "const f = document.querySelector('input').files[0]; new BroadcastChannel('conc1-blob').postMessage({ file: f, composite: new Blob(['<', f, '>']) }); true");
        a_running = false;
        a.stop();
    }
    gate.open();
    try waitOn(b, "globalThis.got !== undefined");
    try expectOn(b, "got.file.name === 'chosen.txt' && got.file.size === 12 && got.composite.size === 14");
    try expectOn(b, "globalThis.texts = undefined; Promise.all([got.file.text(), got.composite.text()]).then(t => { globalThis.texts = t.join('|'); }, e => { globalThis.texts = 'failed: ' + e.name; }); true");
    try waitOn(b, "globalThis.texts !== undefined");
    try expectOn(b, "globalThis.texts === 'chosen bytes|<chosen bytes>'");
}

test "a shared Profile: a blob URL one Browser's page makes is fetched by another Browser's page of the same storage key, until its maker's page ends" {
    var gpa_profile: LeakChecked = .init;
    defer testing.expect(gpa_profile.deinit() == .ok) catch @panic("leak (profile)");
    var gpa_a: LeakChecked = .init;
    defer testing.expect(gpa_a.deinit() == .ok) catch @panic("leak (a)");
    var gpa_b: LeakChecked = .init;
    defer testing.expect(gpa_b.deinit() == .ok) catch @panic("leak (b)");

    const profile = try Profile.create(gpa_profile.allocator(), .{});
    defer profile.release();
    const b = try start(gpa_b.allocator(), profile);
    defer b.stop();
    try openPage(b);
    const fetch_url =
        \\globalThis.t = undefined;
        \\fetch(url).then(r => r.text()).then(t => { globalThis.t = t; }, e => { globalThis.t = 'failed: ' + e.name; });
        \\true
    ;
    {
        const a = try start(gpa_a.allocator(), profile);
        defer a.stop();
        try openPage(a);
        const url = try textOn(a, "URL.createObjectURL(new Blob(['made in a'], { type: 'text/plain' }))");
        defer testing.allocator.free(url);
        const set = try std.fmt.allocPrint(testing.allocator, "globalThis.url = '{s}'; true", .{url});
        defer testing.allocator.free(set);
        try expectOn(b, set);
        try expectOn(b, fetch_url);
        try waitOn(b, "globalThis.t !== undefined");
        try expectOn(b, "globalThis.t === 'made in a'");
    }
    // A ended, and its page's entry left the store with it (File API: the
    // unloading document cleanup step removes an environment's entries).
    try expectOn(b, fetch_url);
    try waitOn(b, "globalThis.t !== undefined");
    try expectOn(b, "globalThis.t === 'failed: TypeError'");
}

test "a shared Profile: a blob URL of a chosen File, fetched by another Browser, is read there after its maker's Browser ended" {
    var gpa_profile: LeakChecked = .init;
    defer testing.expect(gpa_profile.deinit() == .ok) catch @panic("leak (profile)");
    var gpa_a: LeakChecked = .init;
    defer testing.expect(gpa_a.deinit() == .ok) catch @panic("leak (a)");
    var gpa_b: LeakChecked = .init;
    defer testing.expect(gpa_b.deinit() == .ok) catch @panic("leak (b)");
    var chosen: ChosenFile = .{ .tmp = undefined };
    try chosen.init();
    defer chosen.deinit();

    const profile = try Profile.create(gpa_profile.allocator(), .{});
    defer profile.release();
    const b = try start(gpa_b.allocator(), profile);
    defer b.stop();
    try openPage(b);
    var gate: Gate = .{};
    defer gate.open();
    {
        const a = try start(gpa_a.allocator(), profile);
        var a_running = true;
        defer if (a_running) a.stop();
        try openPageWith(a, "<!doctype html><body><input type=file></body>");
        try choose(a, chosen.path);
        const url = try textOn(a, "URL.createObjectURL(document.querySelector('input').files[0])");
        defer testing.allocator.free(url);
        // B's fetch resolves the URL now (its request keeps the entry);
        // its body is read once A has ended.
        const fetch_it = try std.fmt.allocPrint(testing.allocator, "globalThis.t = undefined; globalThis.p = fetch('{s}'); true", .{url});
        defer testing.allocator.free(fetch_it);
        try expectOn(b, fetch_it);
        try gate.hold(b);
        a_running = false;
        a.stop();
    }
    gate.open();
    try expectOn(b, "p.then(r => r.text()).then(t => { globalThis.t = t; }, e => { globalThis.t = 'failed: ' + e.name; }); true");
    try waitOn(b, "globalThis.t !== undefined");
    try expectOn(b, "globalThis.t === 'chosen bytes'");
}

test "a shared Profile: a chosen File sent to another Browser keeps its snapshot there: once the file changed, its read fails with NotReadableError, after its sender's Browser ended" {
    // [ruling conc1-32]: the token is registered with the Profile when the
    // file is chosen, with the size and modification time it had then
    // (File API 7.1: a changed snapshot state is NotReadableError), so the
    // receiving Browser reads it against that snapshot, not the file's state
    // when it crossed.
    var gpa_profile: LeakChecked = .init;
    defer testing.expect(gpa_profile.deinit() == .ok) catch @panic("leak (profile)");
    var gpa_a: LeakChecked = .init;
    defer testing.expect(gpa_a.deinit() == .ok) catch @panic("leak (a)");
    var gpa_b: LeakChecked = .init;
    defer testing.expect(gpa_b.deinit() == .ok) catch @panic("leak (b)");
    var chosen: ChosenFile = .{ .tmp = undefined };
    try chosen.init();
    defer chosen.deinit();

    const profile = try Profile.create(gpa_profile.allocator(), .{});
    defer profile.release();
    const b = try start(gpa_b.allocator(), profile);
    defer b.stop();
    try openPage(b);
    try expectOn(b, "globalThis.got = undefined; globalThis.inbox = new BroadcastChannel('conc1-snapshot'); inbox.onmessage = e => { globalThis.got = e.data; }; true");
    {
        const a = try start(gpa_a.allocator(), profile);
        defer a.stop();
        try openPageWith(a, "<!doctype html><body><input type=file></body>");
        try choose(a, chosen.path);
        try expectOn(a, "new BroadcastChannel('conc1-snapshot').postMessage(document.querySelector('input').files[0]); true");
        try waitOn(b, "globalThis.got !== undefined");
    }
    try expectOn(b, "globalThis.before = undefined; got.text().then(t => { globalThis.before = t; }, e => { globalThis.before = 'failed: ' + e.name; }); true");
    try waitOn(b, "globalThis.before !== undefined");
    try expectOn(b, "globalThis.before === 'chosen bytes'");
    try chosen.change();
    try expectOn(b, "globalThis.after = undefined; got.text().then(t => { globalThis.after = t; }, e => { globalThis.after = 'failed: ' + e.name; }); true");
    try waitOn(b, "globalThis.after !== undefined");
    try expectOn(b, "globalThis.after === 'failed: NotReadableError'");
}
