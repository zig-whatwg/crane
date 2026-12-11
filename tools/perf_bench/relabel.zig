//! `perf_bench relabel`: a journal made into a published round's, by a
//! committed rule instead of a hand edit (docs/performance.md, "The Linux
//! series"). The first Linux round, 14L, is a window that measured main
//! 9e612343f as `crane_base` beside a lane's tip as `crane` and a byte copy
//! of the base as `crane_control`, all as round 0; the round publishes the
//! base as Crane, at round 14, without the lane's tip:
//!
//!   perf_bench relabel --round=14 --drop=crane --rename=crane_base:crane \
//!       --build=crane:<text> --build=crane_control:<text> --out=<journal> <journal>...
//!
//! What it changes, and nothing else: every record's round; the engines
//! dropped; an engine's name (`--rename=<from>:<to>`, applied after the
//! drops); an engine's build text (`--build=<engine>:<text>`, the engine's
//! name after the renames) - the window's pins named the host and the lane
//! that built the consoles, which a published page does not. Every record is
//! validated again (journal.validate) and written in its order.

const std = @import("std");
const Allocator = std.mem.Allocator;
const journal = @import("journal.zig");
const EngineName = journal.EngineName;

pub const Rename = struct { from: EngineName, to: EngineName };
pub const Build = struct { engine: EngineName, text: []const u8 };

pub const Options = struct {
    round: ?u32 = null,
    drop: []const EngineName = &.{},
    renames: []const Rename = &.{},
    builds: []const Build = &.{},
};

pub const Error = error{
    /// A rename onto an engine the journal still has: two engines' rows would
    /// become one.
    RenameMerges,
    /// A rename's engine, or a build's, is not in the journal (after the
    /// drops): a mistyped rule changes nothing silently otherwise.
    NoSuchEngine,
} || journal.ValidationError || Allocator.Error;

fn has(records: []const journal.Record, name: EngineName, drop: []const EngineName) bool {
    if (std.mem.indexOfScalar(EngineName, drop, name) != null) return false;
    for (records) |r| if (r.engine.name == name) return true;
    return false;
}

/// The records `opts` makes of `records`.
pub fn apply(arena: Allocator, records: []const journal.Record, opts: Options) Error![]journal.Record {
    for (opts.renames) |rn| {
        if (!has(records, rn.from, opts.drop)) return error.NoSuchEngine;
        const renamed_away = for (opts.renames) |o| {
            if (o.from == rn.to) break true;
        } else false;
        if (has(records, rn.to, opts.drop) and !renamed_away) return error.RenameMerges;
    }
    var out: std.ArrayList(journal.Record) = .empty;
    for (records) |r| {
        if (std.mem.indexOfScalar(EngineName, opts.drop, r.engine.name) != null) continue;
        var copy = r;
        if (opts.round) |n| copy.round = n;
        for (opts.renames) |rn| if (r.engine.name == rn.from) {
            copy.engine.name = rn.to;
            break;
        };
        try out.append(arena, copy);
    }
    for (opts.builds) |b| {
        const found = for (out.items) |r| {
            if (r.engine.name == b.engine) break true;
        } else false;
        if (!found) return error.NoSuchEngine;
        for (out.items) |*r| if (r.engine.name == b.engine) {
            r.engine.build = b.text;
        };
    }
    for (out.items) |r| try journal.validate(r);
    return out.items;
}

/// `<from>:<to>` (`--rename`).
pub fn parseRename(text: []const u8) ?Rename {
    const colon = std.mem.indexOfScalar(u8, text, ':') orelse return null;
    return .{
        .from = std.meta.stringToEnum(EngineName, text[0..colon]) orelse return null,
        .to = std.meta.stringToEnum(EngineName, text[colon + 1 ..]) orelse return null,
    };
}

/// `<engine>:<text>` (`--build`); the text may hold colons.
pub fn parseBuild(text: []const u8) ?Build {
    const colon = std.mem.indexOfScalar(u8, text, ':') orelse return null;
    if (colon + 1 >= text.len) return null;
    return .{
        .engine = std.meta.stringToEnum(EngineName, text[0..colon]) orelse return null,
        .text = text[colon + 1 ..],
    };
}

/// `a,b,c` (`--drop`).
pub fn parseEngines(arena: Allocator, text: []const u8) !?[]const EngineName {
    var out: std.ArrayList(EngineName) = .empty;
    var it = std.mem.tokenizeScalar(u8, text, ',');
    while (it.next()) |name| try out.append(arena, std.meta.stringToEnum(EngineName, name) orelse return null);
    return out.items;
}

// ---------------------------------------------------------------------------

const testing = std.testing;

const sha = "c42e5e45c071969c5a92040aa3e15f7d225e04b8660510b575e2a3937fbf5c3e";
const host: journal.Host = .{ .name = "h", .os = "Ubuntu 26.04.1 LTS (Linux 7.0.0-44-generic)", .arch = "x86_64", .cpu = "AMD", .cores = 32, .memory_bytes = 1 << 37 };

fn record(name: EngineName, version: []const u8, build: []const u8, run: u32) journal.Record {
    const crane = name.isCrane();
    return .{
        .format = "crane-perf/1",
        .round = 0,
        .time = "2026-12-10T18:31:41Z",
        .host = host,
        .engine = .{
            .name = name,
            .version = version,
            .build = build,
            .commit = if (crane) version else null,
            .optimize = if (crane) "root ReleaseSafe" else null,
            .target_cpu = if (crane) "x86_64" else null,
            .v8 = if (crane) "15.7.112.43 static" else null,
            .binary = "/b/x",
            .binary_sha256 = sha,
            .flags = &.{},
        },
        .page = "workloads/attributes.html",
        .workload = "dom.getter-loop",
        .kind = .timed,
        .run = run,
        .status = .ok,
        .ops = 1000,
        .wall_ms = &.{ 1.0, 1.5 },
        .cpu_ms = 3,
        .instructions = 1_000_000,
        .memory = .{ .footprint_start = 1, .footprint_end = 2, .footprint_peak = 3, .resident_end = 4, .processes = 1 },
    };
}

test "relabel: the round 14L rule - the lane's tip dropped, the base published as Crane at round 14 with a public build text, the browsers untouched" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const in = [_]journal.Record{
        record(.crane, "30b3ed8e2bc", "built on a host (a lane)", 0),
        record(.crane_base, "9e612343f15", "built on a host (a lane)", 0),
        record(.crane_control, "9e612343f15", "built on a host (a lane)", 0),
        record(.chrome, "160.0.8195.19", "Chrome for Testing stable (linux64)", 0),
        record(.crane_base, "9e612343f15", "built on a host (a lane)", 1),
    };
    const out = try apply(a, &in, .{
        .round = 14,
        .drop = &.{.crane},
        .renames = &.{.{ .from = .crane_base, .to = .crane }},
        .builds = &.{ .{ .engine = .crane, .text = "release -Dcpu=baseline" }, .{ .engine = .crane_control, .text = "a byte copy" } },
    });
    try testing.expectEqual(@as(usize, 4), out.len);
    try testing.expectEqual(EngineName.crane, out[0].engine.name);
    try testing.expectEqualStrings("9e612343f15", out[0].engine.version);
    try testing.expectEqualStrings("release -Dcpu=baseline", out[0].engine.build);
    try testing.expectEqual(EngineName.crane_control, out[1].engine.name);
    try testing.expectEqualStrings("a byte copy", out[1].engine.build);
    try testing.expectEqual(EngineName.chrome, out[2].engine.name);
    try testing.expectEqualStrings("Chrome for Testing stable (linux64)", out[2].engine.build);
    try testing.expectEqual(@as(u32, 1), out[3].run);
    for (out) |r| try testing.expectEqual(@as(u32, 14), r.round);
    // The input is not changed.
    try testing.expectEqual(EngineName.crane_base, in[1].engine.name);
    try testing.expectEqual(@as(u32, 0), in[1].round);
}

test "relabel: a rename onto an engine still in the journal, or of an engine not in it, is refused" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const in = [_]journal.Record{ record(.crane, "a", "b", 0), record(.crane_base, "c", "b", 0) };
    try testing.expectError(error.RenameMerges, apply(a, &in, .{ .renames = &.{.{ .from = .crane_base, .to = .crane }} }));
    try testing.expectError(error.NoSuchEngine, apply(a, &in, .{ .renames = &.{.{ .from = .crane_fast, .to = .crane_control }} }));
    try testing.expectError(error.NoSuchEngine, apply(a, &in, .{ .drop = &.{.crane}, .builds = &.{.{ .engine = .crane, .text = "x" }} }));
    // A swap is no merge: each side is renamed away.
    const swapped = try apply(a, &in, .{ .renames = &.{ .{ .from = .crane_base, .to = .crane }, .{ .from = .crane, .to = .crane_base } } });
    try testing.expectEqual(EngineName.crane_base, swapped[0].engine.name);
    try testing.expectEqual(EngineName.crane, swapped[1].engine.name);
}

test "relabel: the options' words" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const rn = parseRename("crane_base:crane").?;
    try testing.expectEqual(EngineName.crane_base, rn.from);
    try testing.expectEqual(EngineName.crane, rn.to);
    try testing.expect(parseRename("crane_base") == null);
    try testing.expect(parseRename("crane_base:nobody") == null);
    const b = parseBuild("crane:release: ReleaseSafe everywhere").?;
    try testing.expectEqual(EngineName.crane, b.engine);
    try testing.expectEqualStrings("release: ReleaseSafe everywhere", b.text);
    try testing.expect(parseBuild("crane:") == null);
    const d = (try parseEngines(arena.allocator(), "crane,crane_control")).?;
    try testing.expectEqual(@as(usize, 2), d.len);
    try testing.expect((try parseEngines(arena.allocator(), "crane,safar")) == null);
}
