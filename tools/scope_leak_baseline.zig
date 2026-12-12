//! tools/scope_leak_baseline.txt: the tests still allowed to leave platform
//! objects in a scope that is no Browser's (GH #317, lane rfail1).
//!
//! A test build's BrowserScope that is no Browser's - the standalone
//! runtime's scope, or one a test made for itself - logs at its end what its
//! heap still holds (runtime.BrowserScope.standalone_end_leak_line). Its
//! State blocks and Instance slots were never reported before: a test that
//! made objects there and dropped them passed. The test runner
//! (tests/test_runner/runner.zig) reads the line by its words (`line_marker`)
//! and fails the test that logged it, unless this file lists the test - the
//! tests that leaked there when the line came. The list only goes down: it
//! is regenerated, never edited upward by hand.
//!
//! Regenerating it: run the tests with the list ignored, so that every test
//! that leaks fails and the launcher records its output
//! (`zig build test -Dscope-leak-baseline=ignore`), then
//! `zig build scope-leak-baseline -- --update tmp/test-launch/*.jsonl.log`.
//! The new list is the old one less every test the logs no longer show
//! leaking; a test the logs show leaking that the old list lacks is refused,
//! by name - free what it makes instead.
//!
//! This file is also the runner's reader: build.zig copies it, and the list,
//! beside the runner (useCraneTestRunner).

const std = @import("std");

/// The words of runtime.BrowserScope.standalone_end_leak_line the runner and
/// this tool find the line by (the runner checks, at compile time, that the
/// runtime's line ends with them).
pub const line_marker = "alive at a standalone scope's end";

/// Where the list lives, from the repository's root.
pub const baseline_path = "tools/scope_leak_baseline.txt";

/// Whether `baseline` (the list's text) names `test_name`: one test name per
/// line, as the runner names a test (`builtin.test_functions[i].name`);
/// blank lines and lines starting with '#' are not names.
pub fn listed(baseline: []const u8, test_name: []const u8) bool {
    var lines = std.mem.splitScalar(u8, baseline, '\n');
    while (lines.next()) |raw| {
        const line = std.mem.trimEnd(u8, raw, "\r");
        if (line.len == 0 or line[0] == '#') continue;
        if (std.mem.eql(u8, line, test_name)) return true;
    }
    return false;
}

/// The names `baseline` lists, in its order.
pub fn names(arena: std.mem.Allocator, baseline: []const u8) ![]const []const u8 {
    var out: std.ArrayList([]const u8) = .empty;
    var lines = std.mem.splitScalar(u8, baseline, '\n');
    while (lines.next()) |raw| {
        const line = std.mem.trimEnd(u8, raw, "\r");
        if (line.len == 0 or line[0] == '#') continue;
        try out.append(arena, line);
    }
    return out.items;
}

/// The tests a launcher's failure log (`--out=FILE.jsonl` writes FILE.jsonl.log)
/// shows leaking into a standalone scope: each block starts with
/// `=== <VERDICT> <test name> (batch N position P, seed S)`, and the test leaked
/// when a line of its block holds `line_marker`. Each name once, in order.
pub fn leakers(arena: std.mem.Allocator, log_text: []const u8) ![]const []const u8 {
    var out: std.ArrayList([]const u8) = .empty;
    var current: ?[]const u8 = null;
    var lines = std.mem.splitScalar(u8, log_text, '\n');
    while (lines.next()) |raw| {
        const line = std.mem.trimEnd(u8, raw, "\r");
        if (std.mem.startsWith(u8, line, "=== ")) {
            current = headerName(line);
            continue;
        }
        const name = current orelse continue;
        if (std.mem.indexOf(u8, line, line_marker) == null) continue;
        if (!contains(out.items, name)) try out.append(arena, name);
    }
    return out.items;
}

/// The test name of a block header `=== <VERDICT> <name> (batch ...)`, or null.
fn headerName(line: []const u8) ?[]const u8 {
    const rest = line["=== ".len..];
    const space = std.mem.indexOfScalar(u8, rest, ' ') orelse return null;
    const after_verdict = rest[space + 1 ..];
    // A test's name may hold " (" itself ("... (poisoning allocator)"): the
    // launcher's own part is the last one.
    const tail = std.mem.lastIndexOf(u8, after_verdict, " (batch ") orelse return null;
    if (tail == 0) return null;
    return after_verdict[0..tail];
}

fn contains(list: []const []const u8, name: []const u8) bool {
    for (list) |n| if (std.mem.eql(u8, n, name)) return true;
    return false;
}

/// What `--update` makes of the old list and the tests the logs show leaking.
pub const Update = struct {
    /// The new list: the old one's names the logs still show leaking.
    kept: []const []const u8,
    /// The old list's names the logs no longer show leaking.
    dropped: []const []const u8,
    /// Tests the logs show leaking that the old list lacks: refused.
    refused: []const []const u8,
};

/// `old` (the list's names) against `found` (every test the logs show
/// leaking). The list only goes down: a name of `found` that `old` lacks is
/// refused, never added - unless `first`, when there is no list yet and
/// `found` is it.
pub fn update(arena: std.mem.Allocator, old: []const []const u8, found: []const []const u8, first: bool) !Update {
    var kept: std.ArrayList([]const u8) = .empty;
    var dropped: std.ArrayList([]const u8) = .empty;
    var refused: std.ArrayList([]const u8) = .empty;
    if (first) {
        for (found) |n| if (!contains(kept.items, n)) try kept.append(arena, n);
    } else {
        for (old) |n| {
            if (contains(found, n)) try kept.append(arena, n) else try dropped.append(arena, n);
        }
        for (found) |n| if (!contains(old, n) and !contains(refused.items, n)) try refused.append(arena, n);
    }
    std.mem.sort([]const u8, kept.items, {}, lessThan);
    return .{ .kept = kept.items, .dropped = dropped.items, .refused = refused.items };
}

fn lessThan(_: void, a: []const u8, b: []const u8) bool {
    return std.mem.order(u8, a, b) == .lt;
}

/// The list's text: its header, then one name per line.
pub fn render(arena: std.mem.Allocator, kept: []const []const u8) ![]u8 {
    var out: std.Io.Writer.Allocating = .init(arena);
    const w = &out.writer;
    try w.writeAll(
        \\# The tests allowed to leave platform objects in a scope that is no
        \\# Browser's (GH #317; tools/scope_leak_baseline.zig says how). One test
        \\# name per line, as the test runner names it. It only goes down:
        \\# regenerate it (zig build scope-leak-baseline -- --update ...), never
        \\# add a name by hand - free what the test makes instead.
        \\
    );
    for (kept) |n| try w.print("{s}\n", .{n});
    return out.written();
}

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    var arena_state = std.heap.ArenaAllocator.init(init.gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var stdout_buf: [4096]u8 = undefined;
    var stdout_writer = std.Io.File.stdout().writerStreaming(io, &stdout_buf);
    const out = &stdout_writer.interface;
    defer out.flush() catch {};

    const argv = try init.minimal.args.toSlice(arena);
    var update_mode = false;
    var first = false;
    var logs: std.ArrayList([]const u8) = .empty;
    for (argv[1..]) |arg| {
        if (std.mem.eql(u8, arg, "--update")) {
            update_mode = true;
        } else if (std.mem.eql(u8, arg, "--first")) {
            first = true;
        } else if (std.mem.startsWith(u8, arg, "--")) {
            try out.print("scope-leak-baseline: unknown option {s}\n", .{arg});
            try out.flush();
            std.process.exit(2);
        } else try logs.append(arena, arg);
    }
    const cwd = std.Io.Dir.cwd();
    const old_text = cwd.readFileAlloc(io, baseline_path, arena, .limited(16 << 20)) catch |err| switch (err) {
        error.FileNotFound => "",
        else => return err,
    };
    const old = try names(arena, old_text);
    if (!update_mode) {
        try out.print("scope-leak-baseline: {s} lists {d} test(s); --update <launcher .jsonl.log files> regenerates it\n", .{ baseline_path, old.len });
        return;
    }
    if (logs.items.len == 0) {
        try out.print("scope-leak-baseline: --update needs the launcher's failure logs (tmp/test-launch/*.jsonl.log) of a run with -Dscope-leak-baseline=ignore\n", .{});
        try out.flush();
        std.process.exit(2);
    }
    if (first and old.len != 0) {
        try out.print("scope-leak-baseline: --first is for a list that does not exist yet; {s} lists {d} test(s)\n", .{ baseline_path, old.len });
        try out.flush();
        std.process.exit(2);
    }
    var found: std.ArrayList([]const u8) = .empty;
    for (logs.items) |path| {
        const text = try cwd.readFileAlloc(io, path, arena, .limited(1 << 30));
        for (try leakers(arena, text)) |n| if (!contains(found.items, n)) try found.append(arena, n);
    }
    const result = try update(arena, old, found.items, first);
    if (result.refused.len != 0) {
        for (result.refused) |n| try out.print("scope-leak-baseline: refused: {s} leaks into a standalone scope and {s} does not list it - free what the test makes; the list only goes down\n", .{ n, baseline_path });
        try out.print("scope-leak-baseline: --update refused {d} new test(s); {s} is unchanged\n", .{ result.refused.len, baseline_path });
        try out.flush();
        std.process.exit(1);
    }
    try cwd.writeFile(io, .{ .sub_path = baseline_path, .data = try render(arena, result.kept) });
    for (result.dropped) |n| try out.print("scope-leak-baseline: dropped: {s} leaks no more\n", .{n});
    try out.print("scope-leak-baseline: {s} lists {d} test(s) ({d} dropped)\n", .{ baseline_path, result.kept.len, result.dropped.len });
}

const testing = std.testing;

test "a listed name is listed; comments, blank lines and other names are not" {
    const text = "# a comment\n\nevent_dispatch_test.test.initEvent stores a type string the Event owns\r\nother.test.x\n";
    try testing.expect(listed(text, "event_dispatch_test.test.initEvent stores a type string the Event owns"));
    try testing.expect(listed(text, "other.test.x"));
    try testing.expect(!listed(text, "# a comment"));
    try testing.expect(!listed(text, ""));
    try testing.expect(!listed(text, "other.test"));
}

test "the leakers of a launcher log: each block's test once, only where its output holds the marker" {
    var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const log_text =
        \\=== FAIL a_test.test.leaks twice (batch 1 position 0, seed 0x1)
        \\[heap] (err): heap leak: 1 block(s) and 1 Instance slot(s) alive at a standalone scope's end
        \\[heap] (err): heap leak: 2 block(s) and 2 Instance slot(s) alive at a standalone scope's end
        \\=== FAIL b_test.test.fails for another reason (batch 2 position 0, seed 0x1)
        \\expected 1, found 2
        \\=== FLAKY c_test.test.a name (poisoning allocator) (batch 3 position 1, seed 0x1)
        \\[heap] (err): heap leak: 3 block(s) and 0 Instance slot(s) alive at a standalone scope's end
        \\
    ;
    const found = try leakers(arena, log_text);
    try testing.expectEqual(@as(usize, 2), found.len);
    try testing.expectEqualStrings("a_test.test.leaks twice", found[0]);
    try testing.expectEqualStrings("c_test.test.a name (poisoning allocator)", found[1]);
}

test "an update keeps what still leaks, drops what does not, and refuses a new name by name" {
    var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const old = [_][]const u8{ "b", "a", "c" };
    const found = [_][]const u8{ "c", "a", "new" };
    const r = try update(arena, &old, &found, false);
    try testing.expectEqual(@as(usize, 2), r.kept.len);
    try testing.expectEqualStrings("a", r.kept[0]);
    try testing.expectEqualStrings("c", r.kept[1]);
    try testing.expectEqual(@as(usize, 1), r.dropped.len);
    try testing.expectEqualStrings("b", r.dropped[0]);
    try testing.expectEqual(@as(usize, 1), r.refused.len);
    try testing.expectEqualStrings("new", r.refused[0]);
}

test "the first list is what the logs show, sorted, and renders back to the same names" {
    var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const found = [_][]const u8{ "z.test.two", "a.test.one", "z.test.two" };
    const r = try update(arena, &.{}, &found, true);
    try testing.expectEqual(@as(usize, 2), r.kept.len);
    try testing.expectEqual(@as(usize, 0), r.refused.len);
    const text = try render(arena, r.kept);
    const back = try names(arena, text);
    try testing.expectEqual(@as(usize, 2), back.len);
    try testing.expectEqualStrings("a.test.one", back[0]);
    try testing.expectEqualStrings("z.test.two", back[1]);
    try testing.expect(listed(text, "z.test.two"));
}
