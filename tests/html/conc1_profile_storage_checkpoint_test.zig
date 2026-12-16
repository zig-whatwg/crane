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
const html_mod = @import("html");
const platform = @import("platform");
const runtime = @import("runtime");
const http = @import("hc1_http_server.zig");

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

/// Run `body` on a thread of its own: a test that makes a Browser on its
/// own thread (no BrowserHost) starts it there (AGENTS.md "A test directory
/// is one executable").
fn onFreshThread(comptime body: fn () anyerror!void) !void {
    const Run = struct {
        failure: ?anyerror = null,
        fn thread(self: *@This()) void {
            body() catch |err| {
                self.failure = err;
            };
        }
    };
    var run: Run = .{};
    const thread = try std.Thread.spawn(.{}, Run.thread, .{&run});
    thread.join();
    if (run.failure) |err| return err;
}

/// Another Browser of `profile`, started now on a thread of its own, reads
/// `check` from the shared area: what a Browser sees while the writer is
/// held mid-task.
const Reader = struct {
    profile: *Profile,
    check: []const u8,
    /// Wait for this first (a held request, a held dialog), up to 10 s.
    ready: *const fn (context: *anyopaque) bool,
    context: *anyopaque,
    /// Then let the writer go.
    release: *const fn (context: *anyopaque) void,
    /// The Profile's manual HTTP proxy, when its Browsers have one: every
    /// Browser of a Profile has its network settings.
    proxy: ?[]const u8 = null,
    seen: bool = false,
    failure: ?anyerror = null,

    fn run(self: *Reader) void {
        self.steps() catch |err| {
            self.failure = err;
        };
        self.release(self.context);
    }

    fn steps(self: *Reader) !void {
        var waited: usize = 0;
        while (!self.ready(self.context)) : (waited += 1) {
            if (waited == 2000) return error.WriterNeverHeld;
            std.Io.sleep(testing.io, .fromMilliseconds(5), .awake) catch {};
        }
        const reader = if (self.proxy) |proxy| try BrowserHost.start(testing.allocator, .{
            .snapshot_path = "",
            .profile = self.profile,
            .proxy = .{ .manual = .{ .http = proxy, .no_proxy = "" } },
        }) else try start(self.profile);
        defer reader.stop();
        try openPage(reader);
        self.seen = try truthy(reader, self.check);
    }
};

test "a synchronous XMLHttpRequest checkpoints first: while it waits, another Browser reads the writes made before it" {
    const routes = [_]http.Route{.{ .path = "/hold", .cache_control = "no-store", .body = "held", .hold = true }};
    const server = try http.Server.start(testing.allocator, &routes);
    defer server.stop();
    const profile = try Profile.create(testing.allocator, .{});
    defer profile.release();
    var proxy_buf: [64]u8 = undefined;
    const proxy = try server.proxyUrl(&proxy_buf);
    const writer = try BrowserHost.start(testing.allocator, .{
        .snapshot_path = "",
        .profile = profile,
        .proxy = .{ .manual = .{ .http = proxy, .no_proxy = "" } },
    });
    defer writer.stop();
    try openPage(writer);

    const Held = struct {
        fn ready(context: *anyopaque) bool {
            const held: *http.Server = @ptrCast(@alignCast(context));
            return held.count("/hold") == 1;
        }
        fn release(context: *anyopaque) void {
            const held: *http.Server = @ptrCast(@alignCast(context));
            held.release();
        }
    };
    var reader: Reader = .{ .profile = profile, .check = "localStorage.getItem('x') === 'before the request'", .ready = Held.ready, .release = Held.release, .context = server, .proxy = proxy };
    const thread = try std.Thread.spawn(.{}, Reader.run, .{&reader});
    const answered = truthy(writer,
        \\localStorage.setItem('x', 'before the request');
        \\const request = new XMLHttpRequest();
        \\request.open('GET', '/hold', false);
        \\request.send();
        \\request.responseText === 'held'
    );
    thread.join();
    if (reader.failure) |err| return err;
    try testing.expect(try answered);
    try testing.expect(reader.seen);
}

fn alertHeld() !void {
    const profile = try Profile.create(testing.allocator, .{});
    defer profile.release();
    const browser = try Browser.init(testing.allocator, .{ .snapshot_path = "", .profile = profile });
    defer browser.deinit();
    try browser.navigateWithOptions(page_url, .window, .{ .skip_load = true });
    const page = browser.current_context orelse return error.NoPage;
    try page.loadHTML("<!doctype html><body></body>", .{ .base_url = page_url });
    const realm = browser.getRealm() orelse return error.NoRealm;
    const bp = html_mod.platform_state.of(realm) orelse return error.NoBrowserPlatform;
    platform.adapter.setDialogMode(bp, .hold);
    const pending = html_mod.simple_dialogs.pendingOf(browser.scope) orelse return error.NoPendingPrompt;

    // The host's side, as WebDriver's Accept Alert: the embedder's dialog
    // (its Reply) taken, the open prompt answered; the Reply ends once the
    // page went on.
    const Dialog = struct {
        bp: *platform.BrowserPlatform,
        answer: html_mod.navigation.user_prompts.DialogAnswer,
        taken: ?platform.Reply(platform.DialogResult) = null,
        fn ready(context: *anyopaque) bool {
            const self: *@This() = @ptrCast(@alignCast(context));
            return platform.adapter.heldDialogCount(self.bp) == 1;
        }
        fn release(context: *anyopaque) void {
            const self: *@This() = @ptrCast(@alignCast(context));
            self.taken = platform.adapter.takeHeldDialogReply(self.bp);
            _ = self.answer.call(true, "");
        }
    };
    var dialog: Dialog = .{ .bp = bp, .answer = pending.dialogAnswer() };
    defer if (dialog.taken) |reply| reply.drop(reply.context);
    var reader: Reader = .{ .profile = profile, .check = "localStorage.getItem('d') === 'before the dialog' && localStorage.getItem('after') === null", .ready = Dialog.ready, .release = Dialog.release, .context = &dialog };
    const thread = try std.Thread.spawn(.{}, Reader.run, .{&reader});
    page.runScript("localStorage.setItem('d', 'before the dialog'); alert('held'); localStorage.setItem('after', 'it')") catch |err| {
        thread.join();
        return err;
    };
    thread.join();
    if (reader.failure) |err| return err;
    try testing.expect(reader.seen);
}

test "a simple dialog checkpoints before it pauses: while alert() waits for its answer, another Browser reads the writes made before it" {
    try onFreshThread(alertHeld);
}

test "a document's unload checkpoints: an iframe removed mid-task leaves its writes - and the task's before it - in the shared area for another Browser" {
    var attempt: usize = 0;
    while (attempt < 3) : (attempt += 1) {
        var mid = try MidTask.init("true");
        defer mid.deinit();
        const seen = try mid.run(busyTask(
            \\localStorage.setItem('top', 'written');
            \\const frame = document.createElement('iframe');
            \\document.body.appendChild(frame);
            \\frame.contentWindow.localStorage.setItem('frame', 'written');
            \\frame.remove();
        , "true"), "localStorage.getItem('top') === 'written' && localStorage.getItem('frame') === 'written'") orelse continue;
        try testing.expect(seen);
        return;
    }
    return error.InterleavingNeverArranged;
}

/// Another Browser of `profile` reading `check`, on a thread of its own,
/// started when `go` is set.
const Look = struct {
    profile: *Profile,
    check: []const u8,
    go: std.atomic.Value(bool) = .init(false),
    done: std.atomic.Value(bool) = .init(false),
    seen: bool = false,
    failure: ?anyerror = null,
    /// The loop of a Browser spinning until `done` (its sink), woken when
    /// the look ends: no task of that loop meets its goal, and an idle loop
    /// sleeps until something wakes it (GH #201).
    wake: ?*runtime.TaskSink = null,

    fn run(self: *Look) void {
        while (!self.go.load(.acquire)) std.Io.sleep(testing.io, .fromMilliseconds(2), .awake) catch {};
        self.steps() catch |err| {
            self.failure = err;
        };
        self.done.store(true, .release);
        if (self.wake) |sink| sink.notify();
    }

    fn steps(self: *Look) !void {
        const reader = try start(self.profile);
        defer reader.stop();
        try openPage(reader);
        self.seen = try truthy(reader, self.check);
    }
};

fn spinWithNoTask() !void {
    const profile = try Profile.create(testing.allocator, .{});
    defer profile.release();
    const browser = try Browser.init(testing.allocator, .{ .snapshot_path = "", .profile = profile });
    defer browser.deinit();
    try browser.navigateWithOptions(page_url, .window, .{ .skip_load = true });
    const page = browser.current_context orelse return error.NoPage;
    try page.loadHTML("<!doctype html><body></body>", .{ .base_url = page_url });
    // Script run outside any task - as the console runs its input - writes;
    // no task has ended since.
    try page.runScript("localStorage.setItem('s', 'before the spin')");

    // Until the loop turns, the write is this Browser's alone.
    var before: Look = .{ .profile = profile, .check = "localStorage.getItem('s') === null" };
    before.go.store(true, .release);
    const before_thread = try std.Thread.spawn(.{}, Look.run, .{&before});
    before_thread.join();
    if (before.failure) |err| return err;
    try testing.expect(before.seen);

    // A spin that waits on a condition no task meets: each turn's first
    // step is the end of a task (the microtasks pending from before it, then
    // the checkpoint), so the write reaches the shared area at the first
    // turn, with no task run.
    var during: Look = .{ .profile = profile, .check = "localStorage.getItem('s') === 'before the spin'", .wake = browser.event_loop.?.taskSink() };
    const during_thread = try std.Thread.spawn(.{}, Look.run, .{&during});
    const Goal = struct {
        fn met(context: *anyopaque) bool {
            const look: *Look = @ptrCast(@alignCast(context));
            look.go.store(true, .release);
            return look.done.load(.acquire);
        }
    };
    const outcome = browser.spinEventLoopUntil(.{ .context = &during, .met = Goal.met }, 20_000);
    during.go.store(true, .release);
    during_thread.join();
    if (during.failure) |err| return err;
    try testing.expectEqual(Browser.SpinOutcome.met, try outcome);
    try testing.expect(during.seen);
}

test "a spin that runs no task: another Browser reads nothing of the writes made outside a task until the loop turns, and reads them during the spin, whose first turn checkpoints" {
    try onFreshThread(spinWithNoTask);
}

const LeakChecked = @import("root").poisoning.DebugAllocator(.{ .stack_trace_frames = 0 });

/// One Browser's writes, run on its own thread while another's run.
const Writer = struct {
    host: *BrowserHost,
    source: []const u8,
    failure: ?anyerror = null,

    fn run(self: *Writer) void {
        self.failure = if (truthy(self.host, self.source)) |ok| (if (ok) null else error.ScriptAnsweredFalse) else |err| err;
    }
};

fn startWith(allocator: std.mem.Allocator, profile: *Profile) !*BrowserHost {
    return BrowserHost.start(allocator, .{ .snapshot_path = "", .profile = profile });
}

test "two Browsers writing one key from their own threads converge, and a third hears every change in the shared area's order, each with its old and new value" {
    // Each Browser its own leak-checking allocator: a shared one's lock
    // would make the threads take turns (tests/AGENTS.md).
    var gpa_profile: LeakChecked = .init;
    defer testing.expect(gpa_profile.deinit() == .ok) catch @panic("leak (profile)");
    var gpa_a: LeakChecked = .init;
    defer testing.expect(gpa_a.deinit() == .ok) catch @panic("leak (a)");
    var gpa_b: LeakChecked = .init;
    defer testing.expect(gpa_b.deinit() == .ok) catch @panic("leak (b)");
    var gpa_c: LeakChecked = .init;
    defer testing.expect(gpa_c.deinit() == .ok) catch @panic("leak (c)");
    const profile = try Profile.create(gpa_profile.allocator(), .{});
    defer profile.release();
    const a = try startWith(gpa_a.allocator(), profile);
    defer a.stop();
    const b = try startWith(gpa_b.allocator(), profile);
    defer b.stop();
    const c = try startWith(gpa_c.allocator(), profile);
    defer c.stop();
    try openPage(a);
    try openPage(b);
    try openPage(c);
    try expectOn(c,
        \\globalThis.heard = [];
        \\addEventListener('storage', e => { if (e.key === 'K') heard.push((e.oldValue ?? '-') + '>' + (e.newValue ?? '-')); });
        \\localStorage.getItem('K') === null
    );

    // Two other Browsers hear each writer: every op is kept, in order.
    var writer_a: Writer = .{ .host = a, .source = "for (let i = 0; i < 200; i++) localStorage.setItem('K', 'a' + i); localStorage.getItem('K') === 'a199'" };
    var writer_b: Writer = .{ .host = b, .source = "for (let i = 0; i < 200; i++) localStorage.setItem('K', 'b' + i); localStorage.getItem('K') === 'b199'" };
    const thread_a = try std.Thread.spawn(.{}, Writer.run, .{&writer_a});
    const thread_b = try std.Thread.spawn(.{}, Writer.run, .{&writer_b});
    thread_a.join();
    thread_b.join();
    if (writer_a.failure) |err| return err;
    if (writer_b.failure) |err| return err;

    // Every change, each old value the new value of the one before it: one
    // order, the shared area's, whichever writer's checkpoint came first.
    try waitOn(c, "heard.length === 400");
    try expectOn(c,
        \\heard[0].startsWith('->') && heard.every((change, i) => i === 0 || change.split('>')[0] === heard[i - 1].split('>')[1])
        \\  && heard[399].split('>')[1] === localStorage.getItem('K')
        \\  && (localStorage.getItem('K') === 'a199' || localStorage.getItem('K') === 'b199')
    );
    // Every copy converges on the shared area's last value.
    const final_on_c = if (try truthy(c, "localStorage.getItem('K') === 'a199'")) "'a199'" else "'b199'";
    var source: std.ArrayList(u8) = .empty;
    defer source.deinit(testing.allocator);
    try source.print(testing.allocator, "localStorage.getItem('K') === {s} && localStorage.length === 1", .{final_on_c});
    try waitOn(a, source.items);
    try waitOn(b, source.items);
}
