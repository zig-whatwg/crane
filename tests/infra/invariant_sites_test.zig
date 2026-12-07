//! Crane's checks name their own site (src/base/invariant.zig, queue 273).
//!
//! In ReleaseSafe, LLVM tail-merges the identical panic calls of a
//! function's failed checks: three std.debug.assert calls share one `bl`,
//! whose DWARF line is 0, so a crash's pc names no check (Sentry NATIVE-2;
//! codeberg.org/ziglang/zig/issues/37915). invariant.assert, fail and
//! unexpected call one function per site instead.
//!
//! tests/infra/invariant_sites_fixture.zig, built ReleaseSafe and
//! ReleaseFast, fails one check per run; its panic handler prints the
//! message, the panic's return address (an offset from main, the same in
//! every run) and the symbolized trace. Here:
//! - three std.debug.assert failures share one return address: the merge,
//!   kept as a tripwire for the day Zig stops merging (nomerge, #37915);
//! - three failures of each invariant kind have three return addresses,
//!   and each message names its site's line and column;
//! - fail's and unexpected's first trace frame is the site's own line
//!   (assert's is invariant.zig's: Zig's symbolizer drops inline callers,
//!   so its message names the site - the file's doc comment says why);
//! - in ReleaseFast the invariant.assert version of a function is the
//!   std.debug.assert version's machine code, folded to one address, and
//!   no site message is in the binary.

const std = @import("std");
const testing = std.testing;
const invariant = @import("invariant");
const fixtures = @import("invariant_fixtures");

const fixture_source = @embedFile("invariant_sites_fixture.zig");
const fixture_file = "invariant_sites_fixture.zig";

/// One check's line and the column of its `@src()` (1-based), from the
/// fixture's `// SITE <kind> <k>` marker.
const Site = struct { line: u32, column: u32 };

fn site(kind: []const u8, k: u32) !Site {
    var marker_buf: [64]u8 = undefined;
    const marker = try std.fmt.bufPrint(&marker_buf, "// SITE {s} {d}", .{ kind, k });
    var lines = std.mem.splitScalar(u8, fixture_source, '\n');
    var number: u32 = 0;
    while (lines.next()) |line| {
        number += 1;
        if (!std.mem.endsWith(u8, line, marker)) continue;
        const column: u32 = if (std.mem.indexOf(u8, line, "@src()")) |i| @intCast(i + 1) else 0;
        return .{ .line = number, .column = column };
    }
    return error.NoSuchSite;
}

/// What one failing run printed.
const Report = struct {
    stderr: []u8,
    message: []const u8,
    offset: i64,
    /// The trace's first frame: its file's base name and line.
    frame_file: []const u8,
    frame_line: u32,

    fn deinit(r: Report) void {
        testing.allocator.free(r.stderr);
    }
};

fn failRun(kind: []const u8, k: u32) !Report {
    var arg: [4]u8 = undefined;
    const res = try std.process.run(testing.allocator, testing.io, .{
        .argv = &.{ fixtures.release_safe, kind, try std.fmt.bufPrint(&arg, "{d}", .{k}) },
    });
    testing.allocator.free(res.stdout);
    errdefer testing.allocator.free(res.stderr);
    errdefer std.debug.print("\n{s} {d} stderr:\n{s}\n", .{ kind, k, res.stderr });
    try testing.expectEqual(std.process.Child.Term{ .exited = 3 }, res.term);
    const text = res.stderr;
    const message_start = (std.mem.indexOf(u8, text, "message: ") orelse return error.NoMessage) + "message: ".len;
    const message_end = std.mem.indexOfPos(u8, text, message_start, "\noffset: ") orelse return error.NoOffset;
    const offset_end = std.mem.indexOfScalarPos(u8, text, message_end + 1, '\n') orelse return error.NoOffset;
    const offset = try std.fmt.parseInt(i64, text[message_end + "\noffset: ".len .. offset_end], 10);
    const trace_start = (std.mem.indexOfPos(u8, text, offset_end, "trace:\n") orelse return error.NoTrace) + "trace:\n".len;
    // The first frame: "<path>:<line>:<column>: 0x... in <name> (<module>)".
    var frame_lines = std.mem.splitScalar(u8, text[trace_start..], '\n');
    const frame = while (frame_lines.next()) |line| {
        if (std.mem.indexOf(u8, line, ".zig:") != null) break line;
    } else return error.NoFrame;
    const path_end = std.mem.indexOf(u8, frame, ".zig:").? + ".zig".len;
    const base_start = if (std.mem.lastIndexOfAny(u8, frame[0..path_end], "/\\")) |i| i + 1 else 0;
    const line_end = std.mem.indexOfScalarPos(u8, frame, path_end + 1, ':') orelse return error.NoFrameLine;
    return .{
        .stderr = text,
        .message = text[message_start..message_end],
        .offset = offset,
        .frame_file = frame[base_start..path_end],
        .frame_line = try std.fmt.parseInt(u32, frame[path_end + 1 .. line_end], 10),
    };
}

fn expectThreeOffsets(reports: [3]Report) !void {
    try testing.expect(reports[0].offset != reports[1].offset);
    try testing.expect(reports[1].offset != reports[2].offset);
    try testing.expect(reports[0].offset != reports[2].offset);
}

test "three failing std.debug.assert calls in one function report one place (the merge, Zig #37915's tripwire)" {
    var reports: [3]Report = undefined;
    var made: usize = 0;
    defer {
        for (reports[0..made]) |r| r.deinit();
    }
    for (&reports, 1..) |*r, k| {
        r.* = try failRun("std", @intCast(k));
        made += 1;
    }
    for (reports) |r| try testing.expectEqualStrings("reached unreachable code", r.message);
    // One call for three checks. When this fails, Zig no longer merges its
    // safety panics (codeberg.org/ziglang/zig/issues/37915, `nomerge`):
    // revisit the patched-Zig plan (queue 273, layer 3) and this test.
    try testing.expectEqual(reports[0].offset, reports[1].offset);
    try testing.expectEqual(reports[0].offset, reports[2].offset);
}

test "three failing invariant.assert calls report three places, each message naming its site" {
    var reports: [3]Report = undefined;
    var made: usize = 0;
    defer {
        for (reports[0..made]) |r| r.deinit();
    }
    for (&reports, 1..) |*r, k| {
        r.* = try failRun("assert", @intCast(k));
        made += 1;
    }
    try expectThreeOffsets(reports);
    for (reports, 1..) |r, k| {
        const s = try site("assert", @intCast(k));
        var expected: [256]u8 = undefined;
        try testing.expectEqualStrings(try std.fmt.bufPrint(&expected, "{s} at root:{s}:{d}:{d} in invariant_fixture_assert", .{ invariant.assertion_kind, fixture_file, s.line, s.column }), r.message);
    }
}

test "three failing invariant.fail calls report three places; the message and the first frame name the site" {
    var reports: [3]Report = undefined;
    var made: usize = 0;
    defer {
        for (reports[0..made]) |r| r.deinit();
    }
    for (&reports, 1..) |*r, k| {
        r.* = try failRun("fail", @intCast(k));
        made += 1;
    }
    try expectThreeOffsets(reports);
    const words = [_][]const u8{ "a is never 0", "b is never 1", "c is never 2" };
    for (reports, 1..) |r, k| {
        const s = try site("fail", @intCast(k));
        var expected: [256]u8 = undefined;
        try testing.expectEqualStrings(try std.fmt.bufPrint(&expected, "{s} at root:{s}:{d}:{d} in invariant_fixture_fail\n{s}", .{ invariant.invariant_kind, fixture_file, s.line, s.column, words[k - 1] }), r.message);
        try testing.expectEqualStrings(fixture_file, r.frame_file);
        try testing.expectEqual(s.line, r.frame_line);
    }
}

test "three failing invariant.unexpected calls report three places; the message names the error and the site" {
    var reports: [3]Report = undefined;
    var made: usize = 0;
    defer {
        for (reports[0..made]) |r| r.deinit();
    }
    for (&reports, 1..) |*r, k| {
        r.* = try failRun("unexpected", @intCast(k));
        made += 1;
    }
    try expectThreeOffsets(reports);
    const names = [_][]const u8{ "First", "Second", "Third" };
    for (reports, 1..) |r, k| {
        const s = try site("unexpected", @intCast(k));
        var expected: [256]u8 = undefined;
        try testing.expectEqualStrings(try std.fmt.bufPrint(&expected, "{s}{s} at root:{s}:{d}:{d} in invariant_fixture_unexpected", .{ invariant.unexpected_prefix, names[k - 1], fixture_file, s.line, s.column }), r.message);
        try testing.expectEqualStrings(fixture_file, r.frame_file);
        try testing.expectEqual(s.line, r.frame_line);
    }
}

fn passRun(path: []const u8, kind: []const u8) ![]u8 {
    const res = try std.process.run(testing.allocator, testing.io, .{ .argv = &.{ path, kind, "0" } });
    testing.allocator.free(res.stderr);
    errdefer testing.allocator.free(res.stdout);
    try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, res.term);
    return res.stdout;
}

test "checks that hold change nothing, in ReleaseSafe and ReleaseFast" {
    for ([_][]const u8{ fixtures.release_safe, fixtures.release_fast }) |path| {
        for ([_][]const u8{ "std", "assert", "fail" }) |kind| {
            const out = try passRun(path, kind);
            defer testing.allocator.free(out);
            try testing.expectEqualStrings("returned: 15\n", out);
        }
        const out = try passRun(path, "unexpected");
        defer testing.allocator.free(out);
        try testing.expectEqualStrings("returned: 18\n", out);
    }
}

test "in ReleaseFast invariant.assert is std.debug.assert's machine code, and no site message is in the binary" {
    const res = try std.process.run(testing.allocator, testing.io, .{ .argv = &.{ fixtures.release_fast, "same" } });
    defer testing.allocator.free(res.stdout);
    defer testing.allocator.free(res.stderr);
    try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, res.term);
    // "std: <offset>\nassert: <offset>\n": one function, two names.
    var lines = std.mem.splitScalar(u8, res.stdout, '\n');
    const std_line = lines.next() orelse return error.NoOutput;
    const assert_line = lines.next() orelse return error.NoOutput;
    try testing.expect(std.mem.startsWith(u8, std_line, "std: "));
    try testing.expect(std.mem.startsWith(u8, assert_line, "assert: "));
    try testing.expectEqualStrings(std_line["std: ".len..], assert_line["assert: ".len..]);

    const binary = try std.Io.Dir.cwd().readFileAlloc(testing.io, fixtures.release_fast, testing.allocator, .limited(256 << 20));
    defer testing.allocator.free(binary);
    try testing.expect(std.mem.indexOf(u8, binary, " at root:" ++ fixture_file) == null);
    // The ReleaseSafe build has them (the search finds what it looks for).
    const safe_binary = try std.Io.Dir.cwd().readFileAlloc(testing.io, fixtures.release_safe, testing.allocator, .limited(256 << 20));
    defer testing.allocator.free(safe_binary);
    try testing.expect(std.mem.indexOf(u8, safe_binary, " at root:" ++ fixture_file) != null);
}

test "the kinds the crash reporter reads are the ones this module writes" {
    try testing.expectEqual(@as(usize, 2), invariant.kinds.len);
    try testing.expectEqualStrings("assertion failed", invariant.kinds[0]);
    try testing.expectEqualStrings("invariant failed", invariant.kinds[1]);
    try testing.expectEqualStrings("unexpected error ", invariant.unexpected_prefix);
}
