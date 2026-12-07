//! lint-invariants: src/ moves off std.debug.assert and bare `unreachable`
//! to the checks that name their own site (src/base/invariant.zig; lane
//! assert1, queue 273, [ruling assert1-1]).
//!
//! In ReleaseSafe a failed std.debug.assert or `unreachable` calls the
//! panic handler with one message, and LLVM tail-merges a function's
//! identical noreturn calls: its checks share one call whose DWARF line is
//! 0, so a crash names no check (Sentry NATIVE-2; codeberg.org/ziglang/zig/
//! issues/37915). `invariant.assert(ok, @src())`, `invariant.fail(@src(),
//! "<what>")` and `invariant.unexpected(err, @src())` call one function per
//! site, and the panic message names it.
//!
//! What is counted, per file and kind, in src/**/*.zig through std.zig.Ast:
//! - `std.debug.assert`: every `debug.assert` reference - `std.debug.assert(`,
//!   `@import("std").debug.assert(`, `d.assert(` for a `const d = std.debug;`;
//! - `unreachable`: every `unreachable` keyword.
//! Not counted:
//! - outside every function body: a container-level const or var
//!   initializer, a field default, a container-level comptime block all run
//!   at compile time, so a failed check there is a compile error at its own
//!   line and no run-time code ([ruling assert1-3]); `@src()` does not even
//!   compile there - write `@compileError("<what>")`. A method of a
//!   `const T = struct { ... }` is a function body, and counted;
//! - inside a test declaration: not product code, and a failing test names
//!   itself;
//! - inside a `comptime` block or expression: no run-time code; a failed
//!   check there is a compile error at its own line. (`if (comptime c)
//!   unreachable` IS counted: only `c` is comptime.)
//! A switch prong over a comptime-known value (`builtin.os.tag`,
//! `@typeInfo(T)`) is counted: the prong chosen still compiles to a
//! run-time panic.
//!
//! Never allowed (no baseline): a reference to std.debug.assert that is not
//! a call - an alias (`const assert = std.debug.assert;`) would hide every
//! call through it from the count.
//!
//! Not scanned: src/webidl/codegen/ (the build-time WebIDL generator, in no
//! shipped binary), src/webidl/impls_tmp/ (codegen's stubs, not built),
//! the build files build.zig imports (`*_build.zig`, `*_build_protocol.zig`,
//! an engine's `build/`: configure-time code that cannot import the module)
//! and src/base/invariant.zig itself (its ReleaseFast path IS `unreachable`).
//!
//! A ratchet: tools/invariants_baseline.txt (`path kind count`) records what
//! is left; a count above it, or a key it lacks, fails. `zig build
//! lint-invariants -- --update` lowers it and refuses a rise; `-- --list`
//! prints every site. Never edit the baseline by hand.
//!
//!   zig build lint-invariants      (part of `zig build test`)

const std = @import("std");
const stdout_stream = @import("stdout_stream.zig");
const Ast = std.zig.Ast;

const baseline_path = "tools/invariants_baseline.txt";

/// The tree held to the rule.
const scanned_root = "src";

/// Directories of src/ that are not held to it, each with its reason above.
const exempt_prefixes = [_][]const u8{
    "src/webidl/codegen/",
    "src/webidl/impls_tmp/",
};

/// The helper's own file.
const exempt_files = [_][]const u8{"src/base/invariant.zig"};

/// Whether `path` is build-time code: a build file or protocol that build.zig
/// imports (an adapter's or the kit's `*_build.zig`, the `*_build_protocol.zig`
/// files, an engine's `build/` directory). It runs in the configure, ships in
/// no binary, and cannot import the invariant module.
pub fn isBuildFile(path: []const u8) bool {
    if (std.mem.endsWith(u8, path, "_build.zig") or std.mem.endsWith(u8, path, "_build_protocol.zig")) return true;
    return std.mem.startsWith(u8, path, "src/runtime/engines/") and std.mem.indexOf(u8, path, "/build/") != null;
}

/// Whether `path` (from the repo root, `/`-separated) is held to the rule.
pub fn isScanned(path: []const u8) bool {
    if (!std.mem.endsWith(u8, path, ".zig")) return false;
    if (!std.mem.startsWith(u8, path, scanned_root ++ "/")) return false;
    if (std.mem.indexOf(u8, path, ".zig-cache/") != null) return false;
    for (exempt_prefixes) |prefix| if (std.mem.startsWith(u8, path, prefix)) return false;
    for (exempt_files) |file| if (std.mem.eql(u8, path, file)) return false;
    if (isBuildFile(path)) return false;
    return true;
}

pub const Kind = enum {
    assert,
    @"unreachable",

    /// The kind's name in the baseline and the output.
    pub fn name(kind: Kind) []const u8 {
        return switch (kind) {
            .assert => "std.debug.assert",
            .@"unreachable" => "unreachable",
        };
    }

    fn parse(text: []const u8) ?Kind {
        inline for (@typeInfo(Kind).@"enum".field_names) |field| {
            const kind = @field(Kind, field);
            if (std.mem.eql(u8, text, kind.name())) return kind;
        }
        return null;
    }
};

/// One site in a file: 1-based line and column.
pub const Found = struct {
    line: u32,
    column: u32,
    kind: Kind,
};

/// What one file holds: its counted sites and its aliases of std.debug.assert.
pub const FileScan = struct {
    sites: std.ArrayList(Found) = .empty,
    aliases: std.ArrayList(Found) = .empty,

    pub fn deinit(self: *FileScan, gpa: std.mem.Allocator) void {
        self.sites.deinit(gpa);
        self.aliases.deinit(gpa);
    }
};

fn inRanges(ranges: []const [2]u32, token: u32) bool {
    for (ranges) |r| if (token >= r[0] and token <= r[1]) return true;
    return false;
}

/// Whether the tokens from `t` spell `std.debug` or `@import("std").debug`;
/// the index of `debug`'s token, or null.
fn stdDebugAt(tree: *const Ast, t: u32) ?u32 {
    const count: u32 = @intCast(tree.tokens.len);
    if (t + 2 < count and tree.tokenTag(t) == .identifier and std.mem.eql(u8, tree.tokenSlice(t), "std") and
        tree.tokenTag(t + 1) == .period and tree.tokenTag(t + 2) == .identifier and std.mem.eql(u8, tree.tokenSlice(t + 2), "debug"))
        return t + 2;
    if (t + 5 < count and tree.tokenTag(t) == .builtin and std.mem.eql(u8, tree.tokenSlice(t), "@import") and
        tree.tokenTag(t + 1) == .l_paren and tree.tokenTag(t + 2) == .string_literal and std.mem.eql(u8, tree.tokenSlice(t + 2), "\"std\"") and
        tree.tokenTag(t + 3) == .r_paren and tree.tokenTag(t + 4) == .period and tree.tokenTag(t + 5) == .identifier and
        std.mem.eql(u8, tree.tokenSlice(t + 5), "debug"))
        return t + 5;
    return null;
}

/// Every counted site and every alias in `source`, outside tests and
/// comptime code. error.ParseError for a file that does not parse.
pub fn scan(gpa: std.mem.Allocator, source: [:0]const u8) !FileScan {
    var tree = try Ast.parse(gpa, source, .{ .mode = .zig });
    defer tree.deinit(gpa);
    if (tree.errors.len > 0) return error.ParseError;

    var exempt: std.ArrayList([2]u32) = .empty;
    defer exempt.deinit(gpa);
    // Function declarations, bodies included: everything outside them runs at
    // compile time.
    var functions: std.ArrayList([2]u32) = .empty;
    defer functions.deinit(gpa);
    const node_count = tree.nodes.len;
    var i: u32 = 0;
    while (i < node_count) : (i += 1) {
        const node: Ast.Node.Index = @fromBackingInt(@intCast(i));
        switch (tree.nodeTag(node)) {
            .test_decl, .@"comptime" => try exempt.append(gpa, .{ tree.firstToken(node), tree.lastToken(node) }),
            .fn_decl => try functions.append(gpa, .{ tree.firstToken(node), tree.lastToken(node) }),
            else => {},
        }
    }

    // Names bound to std.debug: `const d = std.debug;`.
    var debug_names: std.ArrayList([]const u8) = .empty;
    defer debug_names.deinit(gpa);
    try debug_names.append(gpa, "debug");
    const token_count: u32 = @intCast(tree.tokens.len);
    var t: u32 = 0;
    while (t + 4 < token_count) : (t += 1) {
        if (tree.tokenTag(t) != .keyword_const or tree.tokenTag(t + 1) != .identifier or tree.tokenTag(t + 2) != .equal) continue;
        const debug_token = stdDebugAt(&tree, t + 3) orelse continue;
        if (debug_token + 1 < token_count and tree.tokenTag(debug_token + 1) == .semicolon) {
            const bound = tree.tokenSlice(t + 1);
            if (!std.mem.eql(u8, bound, "debug")) try debug_names.append(gpa, bound);
        }
    }

    var result: FileScan = .{};
    errdefer result.deinit(gpa);
    t = 0;
    while (t < token_count) : (t += 1) {
        const tag = tree.tokenTag(t);
        var kind: Kind = undefined;
        var alias = false;
        if (tag == .keyword_unreachable) {
            kind = .@"unreachable";
        } else if (tag == .identifier and t + 2 < token_count and tree.tokenTag(t + 1) == .period and
            tree.tokenTag(t + 2) == .identifier and std.mem.eql(u8, tree.tokenSlice(t + 2), "assert"))
        {
            const receiver = tree.tokenSlice(t);
            const is_debug = for (debug_names.items) |n| {
                if (std.mem.eql(u8, n, receiver)) break true;
            } else false;
            if (!is_debug) continue;
            // `x.debug.assert` where x is not std (a field chain) is not std's.
            if (std.mem.eql(u8, receiver, "debug") and t >= 2 and tree.tokenTag(t - 1) == .period) {
                const head = t - 2;
                const is_std = (tree.tokenTag(head) == .identifier and std.mem.eql(u8, tree.tokenSlice(head), "std")) or
                    tree.tokenTag(head) == .r_paren; // @import("std").debug
                if (!is_std) continue;
            }
            kind = .assert;
            alias = !(t + 3 < token_count and tree.tokenTag(t + 3) == .l_paren);
        } else continue;
        // Outside every function body a check runs at compile time (a
        // container-level initializer, a field default, a comptime block); an
        // alias is refused wherever it is.
        if (!alias and !inRanges(functions.items, t)) continue;
        if (inRanges(exempt.items, t)) continue;
        // A site is placed at its `unreachable` or its `assert`.
        const location = tree.tokenLocation(0, if (kind == .assert) t + 2 else t);
        const found: Found = .{ .line = @intCast(location.line + 1), .column = @intCast(location.column + 1), .kind = kind };
        if (alias) try result.aliases.append(gpa, found) else try result.sites.append(gpa, found);
    }
    return result;
}

// ============================================================================
// The baseline: `path kind count`
// ============================================================================

pub const Counts = std.StringHashMapUnmanaged(u32);

pub const Violation = struct { key: []const u8, allowed: u32, found: u32 };

fn lessThan(_: void, a: []const u8, b: []const u8) bool {
    return std.mem.lessThan(u8, a, b);
}

fn violationLessThan(_: void, a: Violation, b: Violation) bool {
    return std.mem.lessThan(u8, a.key, b.key);
}

/// Every key in `current` above its baseline count - a key the baseline
/// lacks is allowed zero, which catches a swap - sorted by key.
pub fn violations(gpa: std.mem.Allocator, current: *const Counts, baseline: *const Counts) !std.ArrayList(Violation) {
    var out: std.ArrayList(Violation) = .empty;
    errdefer out.deinit(gpa);
    var it = current.iterator();
    while (it.next()) |entry| {
        const allowed = baseline.get(entry.key_ptr.*) orelse 0;
        if (entry.value_ptr.* > allowed) try out.append(gpa, .{ .key = entry.key_ptr.*, .allowed = allowed, .found = entry.value_ptr.* });
    }
    std.mem.sort(Violation, out.items, {}, violationLessThan);
    return out;
}

/// Parse a baseline: `path kind count` per line, `#` comments. The key is
/// `path kind`.
pub fn parseBaseline(gpa: std.mem.Allocator, text: []const u8) !Counts {
    var counts: Counts = .empty;
    errdefer {
        var it = counts.keyIterator();
        while (it.next()) |key| gpa.free(key.*);
        counts.deinit(gpa);
    }
    var lines = std.mem.splitScalar(u8, text, '\n');
    while (lines.next()) |raw| {
        const line = std.mem.trim(u8, raw, " \t\r");
        if (line.len == 0 or line[0] == '#') continue;
        const count_space = std.mem.lastIndexOfScalar(u8, line, ' ') orelse return error.MalformedBaseline;
        const count = std.fmt.parseInt(u32, line[count_space + 1 ..], 10) catch return error.MalformedBaseline;
        const key_text = line[0..count_space];
        const kind_space = std.mem.lastIndexOfScalar(u8, key_text, ' ') orelse return error.MalformedBaseline;
        if (Kind.parse(key_text[kind_space + 1 ..]) == null) return error.MalformedBaseline;
        if (count == 0) return error.MalformedBaseline;
        const key = try gpa.dupe(u8, key_text);
        errdefer gpa.free(key);
        if (counts.contains(key)) return error.MalformedBaseline;
        try counts.put(gpa, key, count);
    }
    return counts;
}

const header =
    \\# std.debug.assert and bare `unreachable` left in src/, per file and kind:
    \\# `path kind count` (tools/lint_invariants.zig; lane assert1, queue 273). Each is a
    \\# check whose failure in ReleaseSafe shares one merged panic call with the others of
    \\# its function and names no site; convert it to invariant.assert(ok, @src()),
    \\# invariant.fail(@src(), "<what>") or invariant.unexpected(err, @src())
    \\# (src/base/invariant.zig). A ratchet - `zig build lint-invariants`, part of
    \\# `zig build test`, fails if a count rises or a new key appears. After converting
    \\# some, lower it with `zig build lint-invariants -- --update`. Never edit it by hand.
    \\
;

/// Format counts as a baseline file, keys sorted.
pub fn formatBaseline(gpa: std.mem.Allocator, counts: *const Counts) ![]u8 {
    var keys: std.ArrayList([]const u8) = .empty;
    defer keys.deinit(gpa);
    var it = counts.keyIterator();
    while (it.next()) |key| try keys.append(gpa, key.*);
    std.mem.sort([]const u8, keys.items, {}, lessThan);

    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(gpa);
    try out.appendSlice(gpa, header);
    for (keys.items) |key| {
        const line = try std.fmt.allocPrint(gpa, "{s} {d}\n", .{ key, counts.get(key).? });
        defer gpa.free(line);
        try out.appendSlice(gpa, line);
    }
    return out.toOwnedSlice(gpa);
}

// ============================================================================
// The rule
// ============================================================================

/// What the tool does with a scan, apart from its printing.
pub const Decision = struct {
    /// Aliases of std.debug.assert: any fails, and nothing is written.
    aliases: usize = 0,
    /// Keys above their baseline count (a key the baseline lacks: above 0).
    /// Any fails, and --update records nothing: the baseline only goes down.
    above: usize = 0,
    /// Keys below their baseline count: paid down.
    lowered: usize = 0,
    /// Whether the baseline file is written now.
    write: bool = false,

    pub fn fails(self: Decision) bool {
        return self.aliases > 0 or self.above > 0;
    }
};

/// The rule over the scan's `aliases` and counts `current`, against
/// `baseline` (null: no file yet), with or without --update.
pub fn decide(gpa: std.mem.Allocator, aliases: usize, current: *const Counts, baseline: ?*const Counts, update: bool) !Decision {
    var decision: Decision = .{ .aliases = aliases };
    if (aliases > 0) return decision;
    const base = baseline orelse {
        decision.write = update;
        return decision;
    };
    var found = try violations(gpa, current, base);
    defer found.deinit(gpa);
    decision.above = found.items.len;
    if (decision.above > 0) return decision;
    var it = base.iterator();
    while (it.next()) |entry| {
        const now = current.get(entry.key_ptr.*) orelse 0;
        if (now < entry.value_ptr.*) decision.lowered += 1;
    }
    decision.write = update and decision.lowered > 0;
    return decision;
}

// ============================================================================
// The tool
// ============================================================================

pub const Site = struct { path: []const u8, line: u32, column: u32, kind: Kind, alias: bool };

/// Scan every held file under `dir`'s src/ into `current` (key `path kind`)
/// and `sites`.
pub fn scanDir(arena: std.mem.Allocator, io: std.Io, dir: std.Io.Dir, current: *Counts, sites: *std.ArrayList(Site)) !void {
    var root = dir.openDir(io, scanned_root, .{ .iterate = true }) catch |err| switch (err) {
        error.FileNotFound => return,
        else => return err,
    };
    defer root.close(io);
    var walker = try root.walk(arena);
    defer walker.deinit();
    while (try walker.next(io)) |entry| {
        if (entry.kind != .file) continue;
        const path = try std.fmt.allocPrint(arena, "{s}/{s}", .{ scanned_root, entry.path });
        std.mem.replaceScalar(u8, path, '\\', '/');
        if (!isScanned(path)) continue;
        const text = try dir.readFileAllocOptions(io, path, arena, .limited(64 << 20), .of(u8), 0);
        const found = scan(arena, text) catch |err| switch (err) {
            error.ParseError => {
                std.debug.print("lint-invariants: {s} does not parse\n", .{path});
                return err;
            },
            else => return err,
        };
        for (found.sites.items) |s| {
            const key = try std.fmt.allocPrint(arena, "{s} {s}", .{ path, s.kind.name() });
            const gop = try current.getOrPut(arena, key);
            if (!gop.found_existing) gop.value_ptr.* = 0;
            gop.value_ptr.* += 1;
            try sites.append(arena, .{ .path = path, .line = s.line, .column = s.column, .kind = s.kind, .alias = false });
        }
        for (found.aliases.items) |s| try sites.append(arena, .{ .path = path, .line = s.line, .column = s.column, .kind = s.kind, .alias = true });
    }
}

fn siteLessThan(_: void, a: Site, b: Site) bool {
    const order = std.mem.order(u8, a.path, b.path);
    if (order != .eq) return order == .lt;
    if (a.line != b.line) return a.line < b.line;
    return a.column < b.column;
}

fn usage() noreturn {
    std.debug.print("usage: lint_invariants [--update | --list]\n", .{});
    std.process.exit(2);
}

const how =
    \\Convert it to the check that names its site (src/base/invariant.zig):
    \\  std.debug.assert(ok)            -> invariant.assert(ok, @src())
    \\  catch unreachable               -> catch |err| invariant.unexpected(err, @src())
    \\  orelse unreachable, a prong, a statement
    \\                                  -> invariant.fail(@src(), "<the invariant in words>")
    \\A check in a test or a comptime block is not counted.
    \\
;

pub fn main(init: std.process.Init) !void {
    var arena_state = std.heap.ArenaAllocator.init(init.gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const io = init.io;

    var update = false;
    var list = false;
    var args = try init.minimal.args.iterateAllocator(arena);
    defer args.deinit();
    _ = args.next();
    while (args.next()) |arg| {
        if (std.mem.eql(u8, arg, "--update")) {
            update = true;
        } else if (std.mem.eql(u8, arg, "--list")) {
            list = true;
        } else usage();
    }

    var current: Counts = .empty;
    var sites: std.ArrayList(Site) = .empty;
    try scanDir(arena, io, std.Io.Dir.cwd(), &current, &sites);
    std.mem.sort(Site, sites.items, {}, siteLessThan);

    var stdout_buf: [4096]u8 = undefined;
    var stdout_writer = stdout_stream.writer(io, &stdout_buf);
    const out = &stdout_writer.interface;
    defer out.flush() catch {};

    var totals = [_]usize{ 0, 0 };
    var aliases: usize = 0;
    for (sites.items) |site| {
        if (site.alias) aliases += 1 else totals[@backingInt(site.kind)] += 1;
    }

    if (list) {
        for (sites.items) |site| try out.print("{s}:{d}:{d} {s}{s}\n", .{ site.path, site.line, site.column, site.kind.name(), if (site.alias) " (alias, refused)" else "" });
        try out.print("{d} std.debug.assert + {d} unreachable left in src/\n", .{ totals[0], totals[1] });
        return;
    }

    const text: ?[]u8 = std.Io.Dir.cwd().readFileAlloc(io, baseline_path, arena, .limited(64 << 20)) catch |err| switch (err) {
        error.FileNotFound => null,
        else => return err,
    };
    var baseline_storage: Counts = .empty;
    const baseline: ?*const Counts = if (text) |t| blk: {
        baseline_storage = parseBaseline(arena, t) catch |err| {
            try out.print("lint-invariants: {s} is malformed ({s}): every line is `path kind count`, kind std.debug.assert or unreachable, count above 0.\n", .{ baseline_path, @errorName(err) });
            try out.flush();
            std.process.exit(1);
        };
        break :blk &baseline_storage;
    } else null;
    const decision = try decide(arena, aliases, &current, baseline, update);

    // 1. No alias of std.debug.assert.
    if (decision.aliases > 0) {
        try out.print("lint-invariants: a reference to std.debug.assert that is not a call - an alias hides every call through it:\n\n", .{});
        for (sites.items) |site| if (site.alias) try out.print("  {s}:{d}:{d}\n", .{ site.path, site.line, site.column });
        try out.print("\n" ++ how, .{});
        try out.flush();
        std.process.exit(1);
    }

    // 2. The ratchet.
    if (baseline == null and !update) {
        try out.print("lint-invariants: no {s}; record one with `zig build lint-invariants -- --update`.\n", .{baseline_path});
        try out.flush();
        std.process.exit(1);
    }
    if (decision.above > 0) {
        const found = try violations(arena, &current, baseline.?);
        try out.print("lint-invariants: {d} key(s) above the baseline{s}.\n\n", .{ found.items.len, if (update) " - not recorded: the baseline only goes down" else "" });
        for (found.items) |v| {
            try out.print("  {s}: allowed {d}, found {d}\n", .{ v.key, v.allowed, v.found });
            for (sites.items) |site| {
                if (site.alias) continue;
                if (v.key.len == site.path.len + 1 + site.kind.name().len and std.mem.startsWith(u8, v.key, site.path) and std.mem.endsWith(u8, v.key, site.kind.name()))
                    try out.print("      {s}:{d}:{d}\n", .{ site.path, site.line, site.column });
            }
        }
        try out.print("\n" ++ how, .{});
        try out.flush();
        std.process.exit(1);
    }
    if (decision.write or (baseline == null and update)) {
        try std.Io.Dir.cwd().writeFile(io, .{ .sub_path = baseline_path, .data = try formatBaseline(arena, &current) });
        try out.print("lint-invariants: baseline {s} - {d} std.debug.assert + {d} unreachable left in src/.\n", .{ if (baseline == null) "recorded" else "lowered", totals[0], totals[1] });
    } else if (decision.lowered > 0) {
        try out.print("lint-invariants: {d} key(s) paid down; record it with `zig build lint-invariants -- --update`.\n", .{decision.lowered});
    } else {
        try out.print("lint-invariants: {d} std.debug.assert + {d} unreachable left in src/, none above the baseline.\n", .{ totals[0], totals[1] });
    }
}

// ============================================================================
// Tests - the rules
// ============================================================================

const testing = std.testing;

fn expectScan(source: [:0]const u8, expected: []const Found, expected_aliases: usize) !void {
    var found = try scan(testing.allocator, source);
    defer found.deinit(testing.allocator);
    try testing.expectEqualSlices(Found, expected, found.sites.items);
    try testing.expectEqual(expected_aliases, found.aliases.items.len);
}

test "std.debug.assert calls and unreachable are found with their place; comments and strings are not" {
    try expectScan(
        \\const std = @import("std");
        \\// std.debug.assert(x) and unreachable in a comment
        \\const text = "std.debug.assert(x); unreachable";
        \\fn f(x: ?u32) u32 {
        \\    std.debug.assert(x != null);
        \\    const v = x orelse unreachable;
        \\    return switch (v) {
        \\        0 => 1,
        \\        else => unreachable,
        \\    };
        \\}
    , &.{
        .{ .line = 5, .column = 15, .kind = .assert },
        .{ .line = 6, .column = 24, .kind = .@"unreachable" },
        .{ .line = 9, .column = 17, .kind = .@"unreachable" },
    }, 0);
}

test "tests and comptime code are not counted; a comptime condition's unreachable is" {
    try expectScan(
        \\fn f(comptime c: bool) void {
        \\    comptime {
        \\        std.debug.assert(@sizeOf(u32) == 4);
        \\    }
        \\    const n = comptime blk: {
        \\        if (!c) unreachable;
        \\        break :blk 1;
        \\    };
        \\    _ = n;
        \\    if (comptime c) unreachable;
        \\}
        \\comptime {
        \\    std.debug.assert(true);
        \\}
        \\test "x" {
        \\    std.debug.assert(true);
        \\    unreachable;
        \\}
    , &.{.{ .line = 10, .column = 21, .kind = .@"unreachable" }}, 0);
}

test "outside every function body is compile time: a container const's catch unreachable is not counted, a struct method's is" {
    try expectScan(
        \\const seed = std.fmt.parseInt(usize, "157", 10) catch unreachable;
        \\var table: [4]u8 = blk: {
        \\    std.debug.assert(true);
        \\    break :blk .{ 0, 1, 2, 3 };
        \\};
        \\const Thing = struct {
        \\    width: u32 = if (false) unreachable else 1,
        \\    fn half(self: Thing) u32 {
        \\        std.debug.assert(self.width != 0);
        \\        return self.width / 2;
        \\    }
        \\};
        \\pub fn f(x: ?u8) u8 {
        \\    return x orelse unreachable;
        \\}
    , &.{
        .{ .line = 9, .column = 19, .kind = .assert },
        .{ .line = 14, .column = 21, .kind = .@"unreachable" },
    }, 0);
}

test "every spelling of std.debug.assert is counted, and an alias is refused" {
    try expectScan(
        \\const d = std.debug;
        \\const assert = std.debug.assert;
        \\fn f() void {
        \\    @import("std").debug.assert(true);
        \\    d.assert(true);
        \\    debug.assert(true);
        \\    self.debug.assert(true);
        \\    invariant.assert(true, @src());
        \\    other.assert(true);
        \\}
    , &.{
        .{ .line = 4, .column = 26, .kind = .assert },
        .{ .line = 5, .column = 7, .kind = .assert },
        .{ .line = 6, .column = 11, .kind = .assert },
    }, 1);
}

test "a file that does not parse is an error, not a pass" {
    try testing.expectError(error.ParseError, scan(testing.allocator, "fn f( {"));
}

test "src/ is scanned except the generator, codegen's stubs and the helper itself" {
    try testing.expect(isScanned("src/dom/node_base.zig"));
    try testing.expect(isScanned("src/runtime/engines/v8/wrapper_cache.zig"));
    try testing.expect(!isScanned("src/base/invariant.zig"));
    try testing.expect(!isScanned("src/webidl/codegen/writer.zig"));
    try testing.expect(!isScanned("src/webidl/impls_tmp/Node.zig"));
    try testing.expect(!isScanned("src/dom/notes.md"));
    try testing.expect(!isScanned("tools/lint_invariants.zig"));
    try testing.expect(!isScanned("tests/infra/invariant_sites_test.zig"));
    // Build-time files build.zig imports.
    try testing.expect(!isScanned("src/runtime/engines/v8/engine_build.zig"));
    try testing.expect(!isScanned("src/runtime/engines/v8/build/archives.zig"));
    try testing.expect(!isScanned("src/platform/kit/kit_build.zig"));
    try testing.expect(!isScanned("src/platform/platform_build_protocol.zig"));
    try testing.expect(!isScanned("src/runtime/engine_build_protocol.zig"));
    try testing.expect(isScanned("src/runtime/engines/v8/builder.zig"));
}

test "the baseline round-trips sorted; a bad kind, a zero or a repeated key is malformed" {
    var counts: Counts = .empty;
    defer counts.deinit(testing.allocator);
    try counts.put(testing.allocator, "src/b.zig unreachable", 2);
    try counts.put(testing.allocator, "src/a.zig std.debug.assert", 3);
    const text = try formatBaseline(testing.allocator, &counts);
    defer testing.allocator.free(text);
    try testing.expect(std.mem.indexOf(u8, text, "src/a.zig std.debug.assert 3\nsrc/b.zig unreachable 2\n") != null);
    var parsed = try parseBaseline(testing.allocator, text);
    defer {
        var it = parsed.keyIterator();
        while (it.next()) |key| testing.allocator.free(key.*);
        parsed.deinit(testing.allocator);
    }
    try testing.expectEqual(@as(?u32, 3), parsed.get("src/a.zig std.debug.assert"));
    try testing.expectEqual(@as(?u32, 2), parsed.get("src/b.zig unreachable"));
    try testing.expectError(error.MalformedBaseline, parseBaseline(testing.allocator, "src/a.zig assert 1\n"));
    try testing.expectError(error.MalformedBaseline, parseBaseline(testing.allocator, "src/a.zig unreachable 0\n"));
    try testing.expectError(error.MalformedBaseline, parseBaseline(testing.allocator, "src/a.zig unreachable 1\nsrc/a.zig unreachable 2\n"));
}

test "--update only lowers the baseline: a rise or a new key (a swap) is refused, a decrease is written" {
    var baseline: Counts = .empty;
    defer baseline.deinit(testing.allocator);
    try baseline.put(testing.allocator, "src/a.zig std.debug.assert", 2);
    try baseline.put(testing.allocator, "src/a.zig unreachable", 1);

    var up: Counts = .empty;
    defer up.deinit(testing.allocator);
    try up.put(testing.allocator, "src/a.zig std.debug.assert", 3);
    try up.put(testing.allocator, "src/a.zig unreachable", 1);
    const raised = try decide(testing.allocator, 0, &up, &baseline, true);
    try testing.expect(raised.fails());
    try testing.expect(!raised.write);

    // One assert converted, one unreachable added in its place: the key the
    // baseline holds at 1 rises - the swap fails.
    var swapped: Counts = .empty;
    defer swapped.deinit(testing.allocator);
    try swapped.put(testing.allocator, "src/a.zig std.debug.assert", 1);
    try swapped.put(testing.allocator, "src/a.zig unreachable", 2);
    try testing.expect((try decide(testing.allocator, 0, &swapped, &baseline, true)).fails());
    // A file the baseline lacks.
    var fresh: Counts = .empty;
    defer fresh.deinit(testing.allocator);
    try fresh.put(testing.allocator, "src/b.zig unreachable", 1);
    try testing.expect((try decide(testing.allocator, 0, &fresh, &baseline, true)).fails());

    var down: Counts = .empty;
    defer down.deinit(testing.allocator);
    try down.put(testing.allocator, "src/a.zig std.debug.assert", 1);
    const lowered = try decide(testing.allocator, 0, &down, &baseline, true);
    try testing.expect(!lowered.fails());
    try testing.expect(lowered.write);
    try testing.expectEqual(@as(usize, 2), lowered.lowered);
    const checked = try decide(testing.allocator, 0, &down, &baseline, false);
    try testing.expect(!checked.fails());
    try testing.expect(!checked.write);
}

test "an alias fails whatever the counts, and --update writes nothing" {
    var current: Counts = .empty;
    defer current.deinit(testing.allocator);
    for ([_]bool{ false, true }) |update| {
        const decision = try decide(testing.allocator, 1, &current, null, update);
        try testing.expect(decision.fails());
        try testing.expect(!decision.write);
    }
}

test "scanDir counts per file and kind, and skips what is not held" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const io = testing.io;
    try tmp.dir.createDirPath(io, "src/dom");
    try tmp.dir.createDirPath(io, "src/base");
    try tmp.dir.createDirPath(io, "src/webidl/codegen");
    try tmp.dir.writeFile(io, .{ .sub_path = "src/dom/walk.zig", .data = "fn f(x: ?u8) u8 {\n    std.debug.assert(x != null);\n    std.debug.assert(x.? > 0);\n    return x orelse unreachable;\n}\n" });
    try tmp.dir.writeFile(io, .{ .sub_path = "src/base/invariant.zig", .data = "fn f() void {\n    unreachable;\n}\n" });
    try tmp.dir.writeFile(io, .{ .sub_path = "src/webidl/codegen/writer.zig", .data = "fn f() void {\n    unreachable;\n}\n" });
    var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var current: Counts = .empty;
    var sites: std.ArrayList(Site) = .empty;
    try scanDir(arena, io, tmp.dir, &current, &sites);
    try testing.expectEqual(@as(u32, 2), current.get("src/dom/walk.zig std.debug.assert").?);
    try testing.expectEqual(@as(u32, 1), current.get("src/dom/walk.zig unreachable").?);
    try testing.expectEqual(@as(usize, 2), current.count());
    try testing.expectEqual(@as(usize, 3), sites.items.len);
}

test {
    _ = stdout_stream;
}
