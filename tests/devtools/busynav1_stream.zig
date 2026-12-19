//! What one DevTools session hears, in the order the Browser's thread made
//! it, for the busynav1 tests (GH #220, #453): the busy pages' task starts
//! (their console logs, busynav1_site.zig `task_log`) among a navigation's
//! own events. One link per client, first in first out: a message's place
//! in the stream is its place in the Browser's order. Every claim the tests
//! make is a count of the page's tasks between two of these events; wall
//! time only bounds how long a wait goes on before it gives up
//! (`guard_ms`), never what a test asserts ([rulings flk453-1, tests-1]).

const std = @import("std");
const give_up = @import("give_up");
const BrowserHost = @import("browser").BrowserHost;
const Browser = @import("browser").Browser;
const cdp = @import("cdp_client.zig");
const site_mod = @import("busynav1_site.zig");

/// How long a wait goes on before it calls what it waits for a hang: a
/// give-up, far past any host's stall, never a claim about how long anything
/// takes.
pub const guard_ms: u64 = 30_000;

/// The busynav1 tests' host calls give up on a Browser that STOPPED, not on
/// one a starved host makes slow (GH #616): a call waits while the
/// Browser's thread is runnable or uses CPU, fails once it has done neither
/// for `guard_ms`, and fails at give_up.host_call_limit_ms in all. A busy
/// page's one rendering update can take most of a minute of wall time at
/// background QoS (lane flk613's census), so the call's own `timeout_ms`,
/// real time, is not this file's give-up. A fixture takes it in its options
/// (f3_worker_fixture.zig `Options.give_up`), so its own navigation waits
/// that way too.
pub const host_give_up: BrowserHost.TestGiveUp = .{ .read = readThread, .quiet_ms = guard_ms, .limit_ms = give_up.host_call_limit_ms, .note = noteToFile };

/// `host_give_up`, on a host a test made itself.
pub fn giveUpWhenStopped(host: *BrowserHost) void {
    host.test_give_up = host_give_up;
}

/// A starvation census's record (GH #616): with CRANE_GIVE_UP_LOG naming a
/// file, each host call that gave up, or that was answered after more than
/// the quiet limit, appends a line there - its outcome, how long it waited,
/// the longest stretch the Browser's thread was neither runnable nor using
/// CPU, and its last reading - which a passing run's own output (the
/// launcher keeps only a failure's) would not keep. Unset, nothing.
fn noteToFile(note: BrowserHost.TestGiveUpNote) void {
    var line: [256]u8 = undefined;
    const text = std.fmt.bufPrint(&line, "give-up note: outcome={s} waited_ms={d} longest_quiet_ms={d} runnable={?} cpu_ns={?d}\n", .{
        @tagName(note.outcome),
        note.waited_ms,
        note.longest_quiet_ms,
        if (note.state) |s| s.runnable else null,
        if (note.state) |s| s.cpu_ns else null,
    }) catch return;
    appendNote(text);
}

/// One line appended to the census's record (CRANE_GIVE_UP_LOG), if set.
fn appendNote(text: []const u8) void {
    const path = std.c.getenv("CRANE_GIVE_UP_LOG") orelse return;
    const fd = std.c.open(path, .{ .ACCMODE = .WRONLY, .CREAT = true, .APPEND = true }, @as(c_uint, 0o644));
    if (fd < 0) return;
    defer _ = std.c.close(fd);
    _ = std.c.write(fd, text.ptr, text.len);
}

fn readThread(tid: u64) ?BrowserHost.TestThreadState {
    const state = give_up.threadState(tid) orelse return null;
    return .{ .cpu_ns = state.cpu_ns, .runnable = state.runnable };
}

pub fn sleepMs(ms: u64) void {
    std.Io.sleep(std.testing.io, .fromMilliseconds(@intCast(ms)), .awake) catch {};
}

/// How long `untilWork` lets the Browser's thread run between two reads of
/// the page's count: the stretch in which the thread is looked at.
const probe_gap_ms: u64 = 20;

/// Wait until the page in `tab` has counted `work` units of its work
/// (`window.n`). How fast a page works is the host's speed (GH #605: a
/// starved host grew /feed.html to 38 of its 40 pages in the 30 s a give-up
/// on the whole wait allowed), and one unit of it can outlast any fixed
/// window: at background QoS one rendering update of /feed.html outlasted
/// the 30 s between two counts (GH #631). So the wait reads the Browser's
/// thread as a host call does (BrowserHost.TestWorkWatch, GH #616): the page
/// is still working while its count grows or the thread works, and it fails
/// as stopped once, over the last `watch_give_up.quiet_ms`, the count was
/// still and the thread used at most 1% CPU and was runnable in at most 1
/// look in 10 (error.PageStoppedWorking), or as too slow once
/// `watch_give_up.limit_ms` have passed in all (error.PageTooSlow), before
/// the launcher's per-test limit ends the test unnamed. The read of the
/// count is this wait's own work on the thread, so the time it takes is
/// judged neither work nor quiet (`TestWorkWatch.skip`): the thread is
/// looked at in the gap between two reads.
pub fn untilWork(allocator: std.mem.Allocator, host: *BrowserHost, tab: Browser.TabId, work: u32, watch_give_up: BrowserHost.TestGiveUp) !void {
    var watch: BrowserHost.TestWorkWatch = .start(host, watch_give_up);
    var counted: f64 = 0;
    while (true) {
        const r = try host.evaluate(allocator, tab, "window.n || 0", .{}, give_up.hostCall(guard_ms));
        defer r.deinit(allocator);
        const parsed = try std.json.parseFromSlice(std.json.Value, allocator, r.json, .{});
        defer parsed.deinit();
        const n: f64 = switch (cdp.at(parsed.value, "value") orelse .null) {
            .integer => |i| @floatFromInt(i),
            .float => |f| f,
            else => 0,
        };
        if (n >= @as(f64, @floatFromInt(work))) {
            // A wait that outlived a quiet limit without the count growing:
            // what reading the thread kept going (the census reads these).
            if (watch.longestQuietMs() >= watch_give_up.quiet_ms) {
                var line: [160]u8 = undefined;
                appendNote(std.fmt.bufPrint(&line, "progress-wait note: outcome=done waited_ms={d} longest_quiet_ms={d} work={d}\n", .{ watch.waitedMs(), watch.longestQuietMs(), work }) catch "");
            }
            return;
        }
        const grew = n > counted;
        if (grew) counted = n;
        watch.skip();
        sleepMs(probe_gap_ms);
        switch (watch.look(grew)) {
            .working, .quiet => {},
            .stopped => {
                var line: [160]u8 = undefined;
                appendNote(std.fmt.bufPrint(&line, "progress-wait note: outcome=stopped waited_ms={d} window_ms={d} work={d}\n", .{ watch.waitedMs(), watch.windowMs(), work }) catch "");
                std.debug.print("the page stopped at {d} of {d} units of work: no more, and over the last {d} ms the Browser's thread used at most 1% CPU and was runnable in at most 1 look in 10 (the give-up)\n", .{ n, work, watch.windowMs() });
                return error.PageStoppedWorking;
            },
            .limit => {
                var line: [160]u8 = undefined;
                appendNote(std.fmt.bufPrint(&line, "progress-wait note: outcome=limit waited_ms={d} longest_quiet_ms={d} work={d}\n", .{ watch.waitedMs(), watch.longestQuietMs(), work }) catch "");
                std.debug.print("the page was still working, at {d} of {d} units of work, when the wait's limit passed ({d} ms): the host is too slow for this test\n", .{ n, work, watch_give_up.limit_ms });
                return error.PageTooSlow;
            },
        }
    }
}

/// The messages of a DevTools client, in the order they came: the order the
/// Browser's thread sent them in (one link per client).
pub const Stream = struct {
    client: *cdp.Client,
    allocator: std.mem.Allocator,
    /// Past it, `next` gives up (tests/support/give_up.zig).
    deadline: give_up.Deadline,

    pub fn init(client: *cdp.Client, allocator: std.mem.Allocator) Stream {
        return .{ .client = client, .allocator = allocator, .deadline = .start(guard_ms) };
    }

    /// Give the next wait the whole give-up again.
    pub fn restart(self: *Stream) void {
        self.deadline = .start(guard_ms);
    }

    /// The next message, OWNED; error.GaveUp once the give-up passed with
    /// none. Each round of the wait is a devtools-thread round trip
    /// (Browser.getVersion): the client keeps whatever came before its
    /// answer, in order.
    pub fn next(self: *Stream) !std.json.Parsed(std.json.Value) {
        while (self.client.queued.items.len == 0) {
            if (self.deadline.expired()) return error.GaveUp;
            const r = try self.client.call("Browser.getVersion", "{}", "");
            r.deinit();
            if (self.client.queued.items.len == 0) sleepMs(5);
        }
        const text = self.client.queued.orderedRemove(0);
        defer self.allocator.free(text);
        return std.json.parseFromSlice(std.json.Value, self.allocator, text, .{});
    }

    /// Every message in hand now, dropped: what came before the test acts.
    pub fn dropInHand(self: *Stream) void {
        for (self.client.queued.items) |text| self.allocator.free(text);
        self.client.queued.clearRetainingCapacity();
    }

    /// Read until chain 0's task starts for the `round`th time. Every message
    /// in hand then came before what the test does next.
    pub fn untilChainZero(self: *Stream, round: u32) !void {
        var zeros: u32 = 0;
        while (zeros < round) {
            const message = try self.next();
            defer message.deinit();
            if (taskOf(message.value)) |chain| {
                if (chain == 0) zeros += 1;
            }
        }
        self.dropInHand();
    }
};

/// Page, Runtime and Network on `session`: the page's console, the
/// navigation's events and its document's response, in one stream.
pub fn observe(client: *cdp.Client, session: []const u8) !void {
    for ([_][]const u8{ "Page.enable", "Runtime.enable", "Network.enable" }) |method| {
        const r = try client.call(method, "{}", session);
        defer r.deinit();
        if (cdp.at(r.value, "result") == null) return error.EnableFailed;
    }
}

/// The chain of a busy page's task that has just started (its console log),
/// or null for any other message.
pub fn taskOf(value: std.json.Value) ?i64 {
    const method = cdp.stringAt(value, "method") orelse return null;
    if (!std.mem.eql(u8, method, "Runtime.consoleAPICalled")) return null;
    const args = switch (cdp.at(value, "params.args") orelse return null) {
        .array => |a| a.items,
        else => return null,
    };
    if (args.len < 2) return null;
    const tag = cdp.stringAt(args[0], "value") orelse return null;
    if (!std.mem.eql(u8, tag, site_mod.task_log)) return null;
    return switch (cdp.at(args[1], "value") orelse return null) {
        .integer => |i| i,
        .float => |f| @intFromFloat(f),
        else => null,
    };
}

pub fn isEvent(value: std.json.Value, method: []const u8) bool {
    const m = cdp.stringAt(value, "method") orelse return false;
    return std.mem.eql(u8, m, method);
}

pub fn endsWithAt(value: std.json.Value, path: []const u8, suffix: []const u8) bool {
    const s = cdp.stringAt(value, path) orelse return false;
    return std.mem.endsWith(u8, s, suffix);
}

/// The busy page's tasks that started in each leg of a navigation to
/// `to`, counted in the stream.
pub const Legs = struct {
    /// From the last task the test saw when it started the navigation
    /// until the navigation started (Page.frameStartedNavigating).
    command: u32 = 0,
    /// From there until its response was taken: the Page.navigate answer
    /// (`ready to commit`) or the document's Network.responseReceived.
    response: u32 = 0,
    /// From there until the commit (the main frame's Page.frameNavigated).
    commit: u32 = 0,
    /// After the commit, until the new page's load event.
    after_commit: u32 = 0,
};

/// What marks the response taken: the answer to the Page.navigate with this
/// id, or the main frame document's Network.responseReceived.
pub const ResponseMark = union(enum) {
    answer: i64,
    response_received,
};

/// Read the stream after the test started a navigation to `to` (a path):
/// each leg's count of the busy page's tasks, until the new page's load
/// event. error.OutOfOrder when the navigation's events come in another
/// order than start, response, commit, load.
pub fn readLegs(stream: *Stream, to: []const u8, mark: ResponseMark) !Legs {
    stream.restart();
    const Phase = enum { command, response, commit, after_commit };
    var phase: Phase = .command;
    var legs: Legs = .{};
    while (true) {
        const message = try stream.next();
        defer message.deinit();
        const v = message.value;
        if (taskOf(v) != null) {
            switch (phase) {
                .command => legs.command += 1,
                .response => legs.response += 1,
                .commit => legs.commit += 1,
                .after_commit => legs.after_commit += 1,
            }
            continue;
        }
        const step: ?Phase = step: {
            if (isEvent(v, "Page.frameStartedNavigating") and endsWithAt(v, "params.url", to)) break :step .command;
            switch (mark) {
                .answer => |id| if (cdp.at(v, "id")) |got| if (got == .integer and got.integer == id) {
                    if (cdp.at(v, "result.frameId") == null) {
                        std.debug.print("Page.navigate answered with no frameId: {s}\n", .{cdp.stringAt(v, "error.message") orelse "?"});
                        return error.NoFrameId;
                    }
                    break :step .response;
                },
                .response_received => if (isEvent(v, "Network.responseReceived") and endsWithAt(v, "params.response.url", to)) break :step .response,
            }
            if (isEvent(v, "Page.frameNavigated") and endsWithAt(v, "params.frame.url", to) and cdp.at(v, "params.frame.parentId") == null) break :step .commit;
            if (isEvent(v, "Page.loadEventFired") and phase == .after_commit) return legs;
            break :step null;
        };
        const at = step orelse continue;
        if (at != phase) {
            std.debug.print("the navigation to {s}: its {s} came in the {s} leg ({any})\n", .{ to, @tagName(at), @tagName(phase), legs });
            return error.OutOfOrder;
        }
        phase = @fromBackingInt(@intCast(@backingInt(phase) + 1));
    }
}
