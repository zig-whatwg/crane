//! `perf_bench daily-report`: the daily full cost run of main (lane
//! costfast1, [ruling costfast1-1]; the user's decision of 2026-12-09: lane
//! cost checks are targeted and adaptive, and one full Mac run of main a day
//! is the net under them). Once a day a window on a Mac times main against
//! the main of the run before, the whole suite, every pass, at the full
//! launch counts; this reads its `perf_bench cost` output and the merges
//! between the two mains (`git log --first-parent --reverse --format='%h %s'
//! <previous>..<today>`) and writes the report: the verdict, every row over
//! the bar, and the merges to bisect when there is one. Its last line, the
//! summary, is what the pool's keeper relays into held-files.md - a note, or
//! an ALERT when a row is over. Engine-free and file-free: text in, text out.

const std = @import("std");
const Allocator = std.mem.Allocator;
const Io = std.Io;
const window = @import("window.zig");

pub const Outcome = enum {
    within,
    over,
    /// The cost output has no VERDICT line: the window did not finish.
    no_verdict,

    pub fn exitCode(o: Outcome) u8 {
        return switch (o) {
            .within => 0,
            .over => 1,
            .no_verdict => 4,
        };
    }
};

pub const Report = struct {
    outcome: Outcome,
    /// The rows over the bar and not cleared ("<workload> <measure>").
    over: []const []const u8,
    /// One line for held-files.md.
    summary: []const u8,
};

/// The report of one daily run, written to `w`.
pub fn write(arena: Allocator, w: *Io.Writer, cost_text: []const u8, merges_text: []const u8, today: []const u8, previous: []const u8, host: []const u8) !Report {
    // The pair's verdict: its last top-level VERDICT line.
    var verdict: ?[]const u8 = null;
    var lines = std.mem.splitScalar(u8, cost_text, '\n');
    while (lines.next()) |raw| {
        const l = std.mem.trimEnd(u8, raw, "\r");
        if (std.mem.startsWith(u8, l, "VERDICT: ")) verdict = l;
    }
    const over = try window.overRows(arena, cost_text);
    const outcome: Outcome = if (verdict) |v| (if (std.mem.eql(u8, v, "VERDICT: within the bar") and over.len == 0) .within else .over) else .no_verdict;
    var merges: std.ArrayList([]const u8) = .empty;
    var it = std.mem.splitScalar(u8, merges_text, '\n');
    while (it.next()) |raw| {
        const l = std.mem.trim(u8, raw, " \r");
        if (l.len > 0) try merges.append(arena, l);
    }
    try w.print("DAILY COST RUN: main {s} against the previous run's main {s}, timed on {s}\n", .{ today, previous, host });
    switch (outcome) {
        .within => try w.writeAll("VERDICT: within the bar\n"),
        .over => {
            try w.print("VERDICT: OVER THE BAR - {d} row(s) over and not cleared\n", .{over.len});
            for (over) |row| try w.print("  {s}\n", .{row});
        },
        .no_verdict => try w.writeAll("NO VERDICT: the window did not finish (its window.log says why)\n"),
    }
    try w.print("MERGES BETWEEN THE TWO MAINS (first parent, oldest first): {d}\n", .{merges.items.len});
    for (merges.items) |m| try w.print("  {s}\n", .{m[0..@min(m.len, 200)]});
    // The summary: one line, the merges by their commits.
    var shas: std.ArrayList(u8) = .empty;
    for (merges.items, 0..) |m, i| {
        if (i > 0) try shas.append(arena, ' ');
        try shas.appendSlice(arena, if (std.mem.indexOfScalar(u8, m, ' ')) |sp| m[0..sp] else m);
    }
    const summary = switch (outcome) {
        .within => try std.fmt.allocPrint(arena, "daily cost run: main {s} against {s}: within the bar ({d} merge(s) between them)", .{ today, previous, merges.items.len }),
        .over => try std.fmt.allocPrint(arena, "daily cost run: main {s} against {s}: {d} row(s) over the bar ({s}) - bisect the {d} merge(s) between them: {s}", .{ today, previous, over.len, try std.mem.join(arena, ", ", over), merges.items.len, shas.items }),
        .no_verdict => try std.fmt.allocPrint(arena, "daily cost run: main {s} against {s}: NO VERDICT (the window did not finish)", .{ today, previous }),
    };
    return .{ .outcome = outcome, .over = over, .summary = summary };
}

const testing = std.testing;

const over_cost =
    \\perf_bench cost: tip 1889f5b9b against base 5a4bfd4a7; the bar is 1.03 (tip / base)
    \\TIME AND INSTRUCTIONS OVER THE BAR (default pass; ...)
    \\  dom.setter-loop  time: 1.068 (tip 23.500 ms | base 22.000 ms)
    \\      launches, ms   tip:  23.000 23.000 23.000 23.500 23.625 23.750 23.938
    \\TIME AND INSTRUCTIONS ABOVE THE BAR, CLEARED BY (a) LEVEL AGAINST LEVEL
    \\  none
    \\MEMORY ABOVE THE BAR ON STEADY OR PEAK (the memory pass: the medians of all its launches), AND THE RULE'S VERDICT
    \\  page.frames  memory pass, steady: 1.062 (tip 18.9 MB | base 17.8 MB)
    \\      VERDICT: OVER THE BAR - neither (a) nor (b) clears it
    \\  frames.srcdoc-load  memory pass, steady: 1.033 (tip 31.0 MB | base 30.1 MB)
    \\      VERDICT: CLEARED (b) - the collected figure reads within the bar (1.002)
    \\VERDICT: OVER THE BAR
    \\
;

const merges_log =
    \\fcb38cc8a Merge lane/dns1 fcb38cc8a (Fixes #231): macOS builds resolve host names on curl's threaded resolver
    \\1889f5b9b Merge lane/cookie1 d54b92e07 (Fixes #229): the DevTools protocol's cookie commands
    \\
;

test "a daily run over the bar: each row, and the merges between the two mains to bisect" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var out: Io.Writer.Allocating = .init(a);
    const r = try write(a, &out.writer, over_cost, merges_log, "1889f5b9b", "5a4bfd4a7", "chat3");
    try testing.expectEqual(Outcome.over, r.outcome);
    try testing.expectEqual(@as(u8, 1), r.outcome.exitCode());
    try testing.expectEqual(@as(usize, 2), r.over.len);
    try testing.expectEqualStrings("dom.setter-loop time", r.over[0]);
    try testing.expectEqualStrings("page.frames steady", r.over[1]);
    const text = out.written();
    try testing.expect(std.mem.indexOf(u8, text, "DAILY COST RUN: main 1889f5b9b against the previous run's main 5a4bfd4a7, timed on chat3\n") != null);
    try testing.expect(std.mem.indexOf(u8, text, "VERDICT: OVER THE BAR - 2 row(s) over and not cleared\n  dom.setter-loop time\n  page.frames steady\n") != null);
    try testing.expect(std.mem.indexOf(u8, text, "MERGES BETWEEN THE TWO MAINS (first parent, oldest first): 2\n  fcb38cc8a Merge lane/dns1") != null);
    try testing.expectEqualStrings("daily cost run: main 1889f5b9b against 5a4bfd4a7: 2 row(s) over the bar (dom.setter-loop time, page.frames steady) - bisect the 2 merge(s) between them: fcb38cc8a 1889f5b9b", r.summary);
}

test "a daily run within the bar, and one with no verdict" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var out: Io.Writer.Allocating = .init(a);
    const within = try write(a, &out.writer, "TIME AND INSTRUCTIONS OVER THE BAR (x)\n  none\nVERDICT: within the bar\n", merges_log, "1889f5b9b", "5a4bfd4a7", "chat3");
    try testing.expectEqual(Outcome.within, within.outcome);
    try testing.expectEqualStrings("daily cost run: main 1889f5b9b against 5a4bfd4a7: within the bar (2 merge(s) between them)", within.summary);
    var out2: Io.Writer.Allocating = .init(a);
    const none = try write(a, &out2.writer, "perf_bench cost: tip x against base y\n", "", "1889f5b9b", "5a4bfd4a7", "chat3");
    try testing.expectEqual(Outcome.no_verdict, none.outcome);
    try testing.expectEqual(@as(u8, 4), none.outcome.exitCode());
    try testing.expect(std.mem.indexOf(u8, out2.written(), "NO VERDICT") != null);
}
