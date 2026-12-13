//! A Browser's localStorage writes reach its Profile's shared area at the
//! end of the task that made them (GH #413, lane conc1 #413-5b, [rulings
//! conc1-69, conc1-70, conc1-72]).
//!
//! Firefox's LSSnapshot records a task's writes and checkpoints them to the
//! parent's datastore once the task ends - nsContentUtils::RunInStableState
//! queues LSSnapshot::Run, which CycleCollectedJSContext::AfterProcessTask
//! runs after the task's microtask checkpoint - coalesced to the last value
//! per key while no other process observes the area (LSWriteOptimizer),
//! every write kept, in order, while one does (dom/localstorage/
//! LSSnapshot.cpp; design only, MPL). A Browser of a Profile does the same
//! with its cached copy of each shared area (storage.cached_area): its own
//! documents read a write at once; another Browser reads it, and hears its
//! storage event, once the writer's task has ended - or earlier, where
//! script stops mid-task (a synchronous XMLHttpRequest, a simple dialog, a
//! document's unload).
//!
//! tests/html is one executable: nothing here assumes it runs first.

const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const engine = @import("engine");

const BrowserHost = browser_mod.BrowserHost;
const Browser = browser_mod.Browser;
const Profile = browser_mod.Profile;

const page_url = "http://127.0.0.1/page.html";

/// Script run on a Browser's own thread (`BrowserHost.call`): its page made
/// first when `html` is given, then `source`'s completion value - a boolean,
/// and as a number when it is one.
const Job = struct {
    source: []const u8 = "true",
    html: ?[]const u8 = null,
    result: bool = false,
    number: f64 = std.math.nan(f64),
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
        self.result = engine.toBoolean(realm, held.borrow());
        if (engine.typeOf(realm, held.borrow()) == .number) self.number = try engine.convertToUnrestrictedDouble(realm, held.borrow());
    }
};

fn start(profile: ?*Profile) !*BrowserHost {
    return BrowserHost.start(testing.allocator, .{ .snapshot_path = "", .profile = profile });
}

fn truthy(host: *BrowserHost, source: []const u8) !bool {
    var job: Job = .{ .source = source };
    try host.call(&job, Job.run);
    if (job.failure) |err| return err;
    return job.result;
}

fn numberOn(host: *BrowserHost, source: []const u8) !f64 {
    var job: Job = .{ .source = source };
    try host.call(&job, Job.run);
    if (job.failure) |err| return err;
    return job.number;
}

fn expectOn(host: *BrowserHost, source: []const u8) !void {
    if (!try truthy(host, source)) {
        std.debug.print("false: {s}\n", .{source});
        return error.ScriptAnsweredFalse;
    }
}

/// `source` on `host` until it answers true, for up to 5 s.
fn waitOn(host: *BrowserHost, source: []const u8) !void {
    var tries: usize = 0;
    while (tries < 250) : (tries += 1) {
        if (try truthy(host, source)) return;
        std.Io.sleep(testing.io, .fromMilliseconds(20), .awake) catch {};
    }
    std.debug.print("never true: {s}\n", .{source});
    return error.ScriptNeverTrue;
}

fn openPage(host: *BrowserHost) !void {
    var job: Job = .{ .html = "<!doctype html><body></body>" };
    try host.call(&job, Job.run);
    if (job.failure) |err| return err;
    try waitOn(host, "location.href === '" ++ page_url ++ "'");
}

/// A script run on `host` from a thread of its own, so the test's thread can
/// act meanwhile.
const Call = struct {
    host: *BrowserHost,
    source: []const u8,
    result: bool = false,
    failure: ?anyerror = null,

    fn run(self: *Call) void {
        if (truthy(self.host, self.source)) |ok| {
            self.result = ok;
        } else |err| {
            self.failure = err;
        }
    }
};

/// One busy task on the writer: its writes, the moment they were made
/// (`wroteAt`), a second and a half of script, then the moment it ends
/// (`endedAt`). Another Browser acts in between; the times say afterwards
/// whether it did (`midTask`).
fn busyTask(comptime writes: []const u8, comptime answer: []const u8) []const u8 {
    return writes ++
        \\
        \\globalThis.wroteAt = Date.now();
        \\{ const end = Date.now() + 1500; while (Date.now() < end) {} }
        \\globalThis.endedAt = Date.now();
        \\
    ++ answer;
}

/// Whether `reader` read (its `readAt`) after `writer`'s busy task wrote and
/// before it ended: one Browser's wall clock, read by both.
fn midTask(writer: *BrowserHost, reader: *BrowserHost) !bool {
    const wrote_at = try numberOn(writer, "wroteAt");
    const ended_at = try numberOn(writer, "endedAt");
    const read_at = try numberOn(reader, "readAt");
    return wrote_at < read_at and read_at < ended_at;
}

/// A writer's busy task, and another Browser started while it runs: what
/// `check` - run on the other Browser, with `readAt` set first - answers
/// mid-task. Null when the interleaving did not happen (the other Browser
/// came too late), for the caller to try again.
const MidTask = struct {
    profile: *Profile,
    writer: *BrowserHost,
    reader: ?*BrowserHost = null,

    fn init(writes_first: []const u8) !MidTask {
        const profile = try Profile.create(testing.allocator, .{});
        errdefer profile.release();
        const writer = try start(profile);
        errdefer writer.stop();
        try openPage(writer);
        try expectOn(writer, writes_first);
        return .{ .profile = profile, .writer = writer };
    }

    fn deinit(self: *MidTask) void {
        if (self.reader) |reader| reader.stop();
        self.writer.stop();
        self.profile.release();
    }

    /// Runs `task` on the writer and, meanwhile, starts the reader, opens
    /// its page and runs `check` there; returns what `check` answered, or
    /// null when the reader's read was not mid-task.
    fn run(self: *MidTask, task: []const u8, check: []const u8) !?bool {
        var call: Call = .{ .host = self.writer, .source = task };
        const thread = try std.Thread.spawn(.{}, Call.run, .{&call});
        var joined = false;
        defer if (!joined) thread.join();
        std.Io.sleep(testing.io, .fromMilliseconds(150), .awake) catch {};
        const reader = try start(self.profile);
        self.reader = reader;
        try openPage(reader);
        var source: std.ArrayList(u8) = .empty;
        defer source.deinit(testing.allocator);
        try source.print(testing.allocator, "globalThis.readAt = Date.now(); {s}", .{check});
        const seen = try truthy(reader, source.items);
        thread.join();
        joined = true;
        if (call.failure) |err| return err;
        try testing.expect(call.result);
        if (!try midTask(self.writer, reader)) return null;
        return seen;
    }
};

test "one task's localStorage writes reach the shared area when the task ends: a Browser loading the area mid-task reads none of them, one started after reads them all, coalesced" {
    var attempt: usize = 0;
    while (attempt < 3) : (attempt += 1) {
        var mid = try MidTask.init("localStorage.setItem('h1', 'before'); localStorage.setItem('h2', 'before'); true");
        defer mid.deinit();
        const seen = try mid.run(busyTask(
            \\localStorage.setItem('h1', 'one');
            \\localStorage.setItem('h1', 'two');
            \\localStorage.removeItem('h2');
            \\localStorage.setItem('h3', 'three');
        , "localStorage.getItem('h1') === 'two' && localStorage.getItem('h2') === null && localStorage.length === 2"), "localStorage.getItem('h1') === 'before' && localStorage.getItem('h2') === 'before' && localStorage.getItem('h3') === null") orelse continue;
        try testing.expect(seen);
        const fresh = try start(mid.profile);
        defer fresh.stop();
        try openPage(fresh);
        try expectOn(fresh, "localStorage.getItem('h1') === 'two' && localStorage.getItem('h2') === null && localStorage.getItem('h3') === 'three' && localStorage.length === 2");
        return;
    }
    return error.InterleavingNeverArranged;
}

test "a Browser started during another's task, its copy loaded before that task ended, converges on the task's coalesced writes with no storage event" {
    var attempt: usize = 0;
    while (attempt < 3) : (attempt += 1) {
        var mid = try MidTask.init("true");
        defer mid.deinit();
        // The reader loads its copy mid-task and listens from then on.
        const seen = try mid.run(busyTask(
            \\localStorage.setItem('r1', 'one');
            \\localStorage.setItem('r1', 'two');
            \\localStorage.setItem('r2', 'x');
        , "true"),
            \\globalThis.events = [];
            \\addEventListener('storage', e => events.push(e.key));
            \\localStorage.getItem('r1') === null && localStorage.length === 0
        ) orelse continue;
        try testing.expect(seen);
        const reader = mid.reader.?;
        // The writer's checkpoint met a hearer that came after its writes:
        // the reader's copy reloads...
        try waitOn(reader, "localStorage.getItem('r1') === 'two' && localStorage.getItem('r2') === 'x' && localStorage.length === 2");
        // ...and no event fires for writes made before it heard (a storage
        // event a notice queued would have run by the second look).
        std.Io.sleep(testing.io, .fromMilliseconds(100), .awake) catch {};
        try expectOn(reader, "events.length === 0");
        try expectOn(reader, "events.length === 0");
        return;
    }
    return error.InterleavingNeverArranged;
}
