//! The edges and keeps whose failure is dropped, as a ratchet (lane
//! traceerr1; rulings traceerr1-1, -2 and -3): `zig build lint-traced-edges`
//! (and so `zig build test`) fails when src/ calls a void edge or keep helper
//! - one that drops the failure of its checked operation - at a site that
//! tools/traced_edges_baseline.txt does not record, or that does not say why
//! a dropped failure there is no use-after-free.
//!
//! engine.traceChild, engine.traceValue and engine.keepPlatformObjectAlive
//! were void, so an owner could not know that its child's edge or its keep
//! was never made: an eager child was left alive with nothing to free it, a
//! lazy child was handed to script with no edge and freed by the next
//! collection while its owner still pointed at it (queue 90). The checked
//! operations (`traceChildChecked`, `traceValueChecked`,
//! `keepPlatformObjectAliveChecked`) return the failure, and the void names
//! are helpers over them that drop it. Every call of a void helper left is
//! DEBT, and each must be one a dropped failure only LEAKS at: the ruling
//! lets leak-shape sites wait on this ratchet, never a use-after-free-shape
//! one (a child wrapped or reachable with no edge, a teardown inside a hold).
//!
//! What is counted, in src/**/*.zig through std.zig.Ast's tokens (tests left
//! out): a call `R.M(` whose receiver R and member M are one of `counted` -
//! the protocol's void helpers through `engine` (or `@import("engine")`),
//! and the adapter's own void paths that drop the same failure until their
//! files convert (wrapper_cache's keepOpaqueRoot and holdForPendingActivity,
//! worker_realm's keep).
//!
//! Each site carries its classification on a line in the comment block
//! directly above it:
//!     // traced-edges: leak-shape: <why a dropped failure here only leaks>
//! A site with no such line, or one classified anything but leak-shape,
//! fails: convert it to the checked operation instead.
//!
//! Key: `path Qualified.function op` - the enclosing function qualified by
//! its containers. The baseline is `key count | reasons`, the reasons copied
//! from the sites' lines by `--update` (never edited by hand), and only goes
//! down: `zig build lint-traced-edges -- --update` refuses to record an
//! increase. `-- --list` prints every site with its line and reason. When the
//! count reaches 0 the void helpers go, and the checked operations take their
//! names (ruling traceerr1-3).

const std = @import("std");
// stdout as a stream: Zig 0.17's positional File.writer overwrites a shared log.
const stdout_stream = @import("stdout_stream.zig");
const Ast = std.zig.Ast;

const baseline_path = "tools/traced_edges_baseline.txt";

/// The tree held to the rule.
const scanned_root = "src";

/// Not built: codegen's stubs for hand merging.
const exempt_prefixes = [_][]const u8{"src/webidl/impls_tmp/"};

pub fn isScanned(path: []const u8) bool {
    if (!std.mem.endsWith(u8, path, ".zig")) return false;
    if (!std.mem.startsWith(u8, path, scanned_root ++ "/")) return false;
    if (std.mem.indexOf(u8, path, ".zig-cache/") != null) return false;
    for (exempt_prefixes) |prefix| if (std.mem.startsWith(u8, path, prefix)) return false;
    return true;
}

/// A void path that drops an edge's or a keep's failure: `receiver.member(`.
const Counted = struct { receiver: []const u8, member: []const u8, op: []const u8 };

pub const counted = [_]Counted{
    // The protocol's void helpers (engine_protocol.zig, "DEBT (lane traceerr1)").
    .{ .receiver = "engine", .member = "traceChild", .op = "traceChild" },
    .{ .receiver = "engine", .member = "traceValue", .op = "traceValue" },
    .{ .receiver = "engine", .member = "keepPlatformObjectAlive", .op = "keepPlatformObjectAlive" },
    // Void as well: a member that is not a node is kept as traceChild keeps it.
    .{ .receiver = "engine", .member = "keepOpaqueRoot", .op = "keepOpaqueRoot" },
    // The V8 adapter's own void paths over the same failures.
    .{ .receiver = "tracing", .member = "traceChild", .op = "traceChild" },
    .{ .receiver = "protocol_tracing", .member = "traceChild", .op = "traceChild" },
    .{ .receiver = "node_wrappers", .member = "keep", .op = "keepPlatformObjectAlive" },
    .{ .receiver = "wrapper_cache", .member = "holdForPendingActivity", .op = "keepPlatformObjectAlive" },
    .{ .receiver = "worker_realm", .member = "keepPlatformObjectAlive", .op = "keepPlatformObjectAlive" },
};

fn countedOp(receiver: []const u8, member: []const u8) ?[]const u8 {
    for (counted) |c| {
        if (std.mem.eql(u8, c.receiver, receiver) and std.mem.eql(u8, c.member, member)) return c.op;
    }
    return null;
}

const marker = "// traced-edges:";
const leak_shape = "leak-shape:";

/// The classification of the comment block directly above `line` (1-based):
/// the text after a `// traced-edges:` line's marker, or null when the block
/// has none.
pub fn classificationAbove(source: []const u8, line: u32) ?[]const u8 {
    var line_start: usize = 0;
    var current: u32 = 1;
    while (current < line) : (current += 1) {
        const nl = std.mem.indexOfScalarPos(u8, source, line_start, '\n') orelse return null;
        line_start = nl + 1;
    }
    var end = line_start;
    while (end > 0) {
        const prev_end = end - 1; // the '\n' ending the previous line
        const prev_start = if (std.mem.lastIndexOfScalar(u8, source[0..prev_end], '\n')) |i| i + 1 else 0;
        const text = std.mem.trim(u8, source[prev_start..prev_end], " \t\r");
        if (!std.mem.startsWith(u8, text, "//")) return null;
        if (std.mem.startsWith(u8, text, marker)) return std.mem.trim(u8, text[marker.len..], " \t");
        end = prev_start;
    }
    return null;
}

/// The reason of a leak-shape classification, or null when `class` is not
/// one (no reason, or another shape).
pub fn leakReason(class: []const u8) ?[]const u8 {
    if (!std.mem.startsWith(u8, class, leak_shape)) return null;
    const why = std.mem.trim(u8, class[leak_shape.len..], " \t");
    return if (why.len > 0) why else null;
}

/// One call of a void helper.
pub const Finding = struct {
    line: u32,
    /// `Qualified.function op`, owned by the caller's allocator.
    name: []const u8,
    /// The site's classification line, borrowed from the source; null when
    /// it has none.
    class: ?[]const u8,
};

const Named = struct { first: u32, last: u32, name: []const u8 };

fn namedOuterFirst(_: void, a: Named, b: Named) bool {
    if (a.first != b.first) return a.first < b.first;
    return a.last > b.last;
}

fn inRanges(ranges: []const [2]u32, token: u32) bool {
    for (ranges) |r| if (token >= r[0] and token <= r[1]) return true;
    return false;
}

/// The function enclosing `token`, qualified by every named range around it,
/// outermost first; "(container)" at a file's top level.
fn enclosingName(gpa: std.mem.Allocator, named: []const Named, token: u32) ![]u8 {
    var enclosing: std.ArrayList(Named) = .empty;
    defer enclosing.deinit(gpa);
    for (named) |range| {
        if (range.first <= token and range.last >= token) try enclosing.append(gpa, range);
    }
    std.mem.sort(Named, enclosing.items, {}, namedOuterFirst);
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(gpa);
    for (enclosing.items, 0..) |range, i| {
        if (i > 0) try out.append(gpa, '.');
        try out.appendSlice(gpa, range.name);
    }
    if (out.items.len == 0) try out.appendSlice(gpa, "(container)");
    return out.toOwnedSlice(gpa);
}

/// Every call of a void helper in `source`, outside tests.
pub fn findings(gpa: std.mem.Allocator, source: [:0]const u8) !std.ArrayList(Finding) {
    var tree = try Ast.parse(gpa, source, .{ .mode = .zig });
    defer tree.deinit(gpa);
    if (tree.errors.len > 0) return error.ParseError;

    var named: std.ArrayList(Named) = .empty;
    defer named.deinit(gpa);
    var tests: std.ArrayList([2]u32) = .empty;
    defer tests.deinit(gpa);

    const node_count = tree.nodes.len;
    var i: u32 = 0;
    while (i < node_count) : (i += 1) {
        const node: Ast.Node.Index = @fromBackingInt(@intCast(i));
        switch (tree.nodeTag(node)) {
            .test_decl => try tests.append(gpa, .{ tree.firstToken(node), tree.lastToken(node) }),
            .fn_decl => {
                const fn_token = tree.nodeMainToken(node);
                if (tree.tokenTag(fn_token + 1) == .identifier)
                    try named.append(gpa, .{ .first = tree.firstToken(node), .last = tree.lastToken(node), .name = tree.tokenSlice(fn_token + 1) });
            },
            else => if (tree.fullVarDecl(node)) |vd| {
                if (vd.ast.init_node == .none) continue;
                try named.append(gpa, .{ .first = tree.firstToken(node), .last = tree.lastToken(node), .name = tree.tokenSlice(vd.ast.mut_token + 1) });
            },
        }
    }

    var out: std.ArrayList(Finding) = .empty;
    errdefer {
        for (out.items) |f| gpa.free(f.name);
        out.deinit(gpa);
    }
    const token_count: u32 = @intCast(tree.tokens.len);
    var t: u32 = 0;
    while (t + 3 < token_count) : (t += 1) {
        // `R . M (` or `@import ( "engine" ) . M (`.
        var receiver: []const u8 = undefined;
        var member_token: u32 = undefined;
        if (tree.tokenTag(t) == .identifier and tree.tokenTag(t + 1) == .period and
            tree.tokenTag(t + 2) == .identifier and tree.tokenTag(t + 3) == .l_paren)
        {
            // Not the tail of a longer chain (`a.engine.traceChild(`).
            if (t > 0 and tree.tokenTag(t - 1) == .period) continue;
            receiver = tree.tokenSlice(t);
            member_token = t + 2;
        } else if (tree.tokenTag(t) == .builtin and std.mem.eql(u8, tree.tokenSlice(t), "@import") and
            t + 6 < token_count and tree.tokenTag(t + 1) == .l_paren and tree.tokenTag(t + 2) == .string_literal and
            std.mem.eql(u8, tree.tokenSlice(t + 2), "\"engine\"") and tree.tokenTag(t + 3) == .r_paren and
            tree.tokenTag(t + 4) == .period and tree.tokenTag(t + 5) == .identifier and tree.tokenTag(t + 6) == .l_paren)
        {
            receiver = "engine";
            member_token = t + 5;
        } else continue;
        const op = countedOp(receiver, tree.tokenSlice(member_token)) orelse continue;
        if (inRanges(tests.items, t)) continue;
        const line: u32 = @intCast(tree.tokenLocation(0, t).line + 1);
        const function = try enclosingName(gpa, named.items, t);
        defer gpa.free(function);
        const name = try std.fmt.allocPrint(gpa, "{s} {s}", .{ function, op });
        errdefer gpa.free(name);
        try out.append(gpa, .{ .line = line, .name = name, .class = classificationAbove(source, line) });
    }
    return out;
}

// ============================================================================
// The baseline: `key count | reasons`
// ============================================================================

pub const Entry = struct { count: u32, reasons: []const u8 };
pub const Counts = std.StringHashMapUnmanaged(Entry);

pub const Violation = struct { key: []const u8, allowed: u32, found: u32 };

fn lessThan(_: void, a: []const u8, b: []const u8) bool {
    return std.mem.lessThan(u8, a, b);
}

fn violationLessThan(_: void, a: Violation, b: Violation) bool {
    return std.mem.lessThan(u8, a.key, b.key);
}

/// Every key in `current` above its baseline count - a key the baseline lacks
/// is allowed zero, which catches a swap - sorted by key.
pub fn violations(gpa: std.mem.Allocator, current: *const Counts, baseline: *const Counts) !std.ArrayList(Violation) {
    var out: std.ArrayList(Violation) = .empty;
    errdefer out.deinit(gpa);
    var it = current.iterator();
    while (it.next()) |entry| {
        const allowed = if (baseline.get(entry.key_ptr.*)) |b| b.count else 0;
        if (entry.value_ptr.count > allowed) {
            try out.append(gpa, .{ .key = entry.key_ptr.*, .allowed = allowed, .found = entry.value_ptr.count });
        }
    }
    std.mem.sort(Violation, out.items, {}, violationLessThan);
    return out;
}

/// Parse a baseline: `path Qualified.function op count | reasons` per line,
/// `#` comments. Every line names its reasons, each a leak-shape one.
pub fn parseBaseline(gpa: std.mem.Allocator, text: []const u8) !Counts {
    var counts: Counts = .empty;
    errdefer {
        var it = counts.iterator();
        while (it.next()) |entry| {
            gpa.free(entry.key_ptr.*);
            gpa.free(entry.value_ptr.reasons);
        }
        counts.deinit(gpa);
    }
    var lines = std.mem.splitScalar(u8, text, '\n');
    while (lines.next()) |raw| {
        const line = std.mem.trim(u8, raw, " \t\r");
        if (line.len == 0 or line[0] == '#') continue;
        const bar = std.mem.indexOf(u8, line, " | ") orelse return error.MalformedBaseline;
        const head = std.mem.trimEnd(u8, line[0..bar], " ");
        const reasons = std.mem.trim(u8, line[bar + 3 ..], " ");
        if (reasons.len == 0) return error.MalformedBaseline;
        const space = std.mem.lastIndexOfScalar(u8, head, ' ') orelse return error.MalformedBaseline;
        const count = std.fmt.parseInt(u32, head[space + 1 ..], 10) catch return error.MalformedBaseline;
        const key = try gpa.dupe(u8, std.mem.trimEnd(u8, head[0..space], " "));
        errdefer gpa.free(key);
        if (counts.contains(key)) return error.MalformedBaseline;
        const owned_reasons = try gpa.dupe(u8, reasons);
        errdefer gpa.free(owned_reasons);
        try counts.put(gpa, key, .{ .count = count, .reasons = owned_reasons });
    }
    return counts;
}

const header =
    \\# The void edge and keep helpers' call sites in src/ - each drops the failure of its
    \\# checked operation (engine.traceChildChecked, traceValueChecked,
    \\# keepPlatformObjectAliveChecked; lane traceerr1, rulings traceerr1-1, -2, -3):
    \\# path Qualified.function op count | reasons (tools/lint_traced_edges.zig). Only
    \\# leak-shape sites wait here - a dropped failure that at worst leaks, never a child
    \\# wrapped or reachable with no edge or a teardown inside a hold - each saying why on a
    \\# `// traced-edges: leak-shape: <why>` line above it; the reasons below are copied
    \\# from those lines. A ratchet - `zig build lint-traced-edges`, part of
    \\# `zig build test`, fails if a count rises or a new key appears. After converting some
    \\# to the checked operations, lower it with `zig build lint-traced-edges -- --update`.
    \\# Never edit it by hand. At 0 the void helpers go (ruling traceerr1-3).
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
        const entry = counts.get(key).?;
        const line = try std.fmt.allocPrint(gpa, "{s} {d} | {s}\n", .{ key, entry.count, entry.reasons });
        defer gpa.free(line);
        try out.appendSlice(gpa, line);
    }
    return out.toOwnedSlice(gpa);
}

/// Add one site's reason to `reasons` (`a; b`), once.
fn addReason(gpa: std.mem.Allocator, reasons: []const u8, reason: []const u8) ![]const u8 {
    if (reasons.len == 0) return gpa.dupe(u8, reason);
    var parts = std.mem.splitSequence(u8, reasons, "; ");
    while (parts.next()) |part| if (std.mem.eql(u8, part, reason)) return reasons;
    return std.fmt.allocPrint(gpa, "{s}; {s}", .{ reasons, reason });
}

// ============================================================================
// The tool
// ============================================================================

pub const Site = struct { path: []const u8, line: u32, key: []const u8, class: ?[]const u8 };

/// What the tool does with a scan: the rule, apart from its printing.
pub const Decision = struct {
    /// Sites not classified leak-shape - no line, or another shape. Any
    /// fails the check, and no baseline is written, --update or not.
    unclassified: usize = 0,
    /// Keys above their baseline count (a key the baseline lacks: above 0).
    /// Any fails the check, and --update records nothing: the baseline only
    /// goes down.
    above: usize = 0,
    /// Keys below their baseline count: paid down.
    lowered: usize = 0,
    /// Whether the baseline file is written now.
    write: bool = false,

    pub fn fails(self: Decision) bool {
        return self.unclassified > 0 or self.above > 0;
    }
};

/// The rule over `sites` (the scan) and its counts `current`, against
/// `baseline` (null: no file yet), with or without --update.
pub fn decide(gpa: std.mem.Allocator, sites: []const Site, current: *const Counts, baseline: ?*const Counts, update: bool) !Decision {
    var decision: Decision = .{};
    for (sites) |site| {
        if (site.class) |class| if (leakReason(class) != null) continue;
        decision.unclassified += 1;
    }
    if (decision.unclassified > 0) return decision;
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
        const now = if (current.get(entry.key_ptr.*)) |c| c.count else 0;
        if (now < entry.value_ptr.count) decision.lowered += 1;
    }
    decision.write = update;
    return decision;
}

fn scanDir(arena: std.mem.Allocator, io: std.Io, current: *Counts, sites: *std.ArrayList(Site)) !void {
    var dir = std.Io.Dir.cwd().openDir(io, scanned_root, .{ .iterate = true }) catch |err| switch (err) {
        error.FileNotFound => return,
        else => return err,
    };
    defer dir.close(io);
    var walker = try dir.walk(arena);
    defer walker.deinit();
    while (try walker.next(io)) |entry| {
        if (entry.kind != .file) continue;
        const path = try std.fmt.allocPrint(arena, "{s}/{s}", .{ scanned_root, entry.path });
        std.mem.replaceScalar(u8, path, '\\', '/');
        if (!isScanned(path)) continue;
        const text = try std.Io.Dir.cwd().readFileAllocOptions(io, path, arena, .limited(64 << 20), .of(u8), 0);
        const found = findings(arena, text) catch |err| switch (err) {
            error.ParseError => {
                std.debug.print("lint-traced-edges: {s} does not parse\n", .{path});
                return err;
            },
            else => return err,
        };
        for (found.items) |finding| {
            const key = try std.fmt.allocPrint(arena, "{s} {s}", .{ path, finding.name });
            const gop = try current.getOrPut(arena, key);
            if (!gop.found_existing) gop.value_ptr.* = .{ .count = 0, .reasons = "" };
            gop.value_ptr.count += 1;
            if (finding.class) |class| if (leakReason(class)) |why| {
                gop.value_ptr.reasons = try addReason(arena, gop.value_ptr.reasons, why);
            };
            try sites.append(arena, .{ .path = path, .line = finding.line, .key = key, .class = finding.class });
        }
    }
}

fn siteLessThan(_: void, a: Site, b: Site) bool {
    const order = std.mem.order(u8, a.path, b.path);
    if (order != .eq) return order == .lt;
    return a.line < b.line;
}

fn usage() noreturn {
    std.debug.print("usage: lint_traced_edges [--update | --list]\n", .{});
    std.process.exit(2);
}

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
    try scanDir(arena, io, &current, &sites);
    std.mem.sort(Site, sites.items, {}, siteLessThan);

    var stdout_buf: [4096]u8 = undefined;
    var stdout_writer = stdout_stream.writer(io, &stdout_buf);
    const out = &stdout_writer.interface;
    defer out.flush() catch {};

    if (list) {
        for (sites.items) |site| {
            const name = site.key[site.path.len + 1 ..];
            try out.print("{s}:{d} {s} | {s}\n", .{ site.path, site.line, name, site.class orelse "(unclassified)" });
        }
        try out.print("{d} void edge or keep call(s)\n", .{sites.items.len});
        return;
    }

    var total: usize = 0;
    var values = current.valueIterator();
    while (values.next()) |value| total += value.count;

    const text: ?[]u8 = std.Io.Dir.cwd().readFileAlloc(io, baseline_path, arena, .limited(64 << 20)) catch |err| switch (err) {
        error.FileNotFound => null,
        else => return err,
    };
    var baseline_storage: Counts = .empty;
    const baseline: ?*const Counts = if (text) |t| blk: {
        baseline_storage = parseBaseline(arena, t) catch |err| {
            try out.print("traced-edges: {s} is malformed ({s}): every line is `key count | reasons`.\n", .{ baseline_path, @errorName(err) });
            try out.flush();
            std.process.exit(1);
        };
        break :blk &baseline_storage;
    } else null;
    const decision = try decide(arena, sites.items, &current, baseline, update);

    // 1. Every site says why a dropped failure there only leaks.
    if (decision.unclassified > 0) {
        try out.print("traced-edges: a void edge or keep call that is not classified leak-shape:\n\n", .{});
        for (sites.items) |site| {
            if (site.class) |class| if (leakReason(class) != null) continue;
            try out.print("  {s}:{d} {s} - {s}\n", .{ site.path, site.line, site.key[site.path.len + 1 ..], site.class orelse "no `// traced-edges: leak-shape: <why>` line above it" });
        }
        try out.print(
            \\
            \\{d} site(s). A failure dropped there must at worst leak: say why on a
            \\`// traced-edges: leak-shape: <why>` line directly above the call. A site where
            \\it could free an object something still points at - a child wrapped or reachable
            \\with no edge, a teardown inside a hold - converts to the checked operation
            \\(engine.traceChildChecked, traceValueChecked, keepPlatformObjectAliveChecked).
            \\
        , .{decision.unclassified});
        try out.flush();
        std.process.exit(1);
    }

    // 2. The ratchet.
    if (baseline == null and !update) {
        try out.print("traced-edges: no {s}; record one with `zig build lint-traced-edges -- --update`.\n", .{baseline_path});
        try out.flush();
        std.process.exit(1);
    }
    if (decision.above > 0) {
        const found = try violations(arena, &current, baseline.?);
        try out.print("traced-edges: {d} key(s) above the baseline{s}.\n\n", .{ found.items.len, if (update) " - not recorded: the baseline only goes down" else "" });
        for (found.items) |v| {
            try out.print("  {s}: allowed {d}, found {d}\n", .{ v.key, v.allowed, v.found });
            for (sites.items) |site| {
                if (std.mem.eql(u8, site.key, v.key)) try out.print("      {s}:{d}\n", .{ site.path, site.line });
            }
        }
        try out.print(
            \\
            \\A new edge or keep is drawn with the checked operation, whose failure the caller
            \\handles: it frees what it made, releases nothing, and fails its step
            \\(docs/engine-protocol.md, "Edges and keeps that can fail").
            \\
        , .{});
        try out.flush();
        std.process.exit(1);
    }
    if (decision.write) {
        try std.Io.Dir.cwd().writeFile(io, .{ .sub_path = baseline_path, .data = try formatBaseline(arena, &current) });
        try out.print("traced-edges: baseline {s} - {d} void edge or keep call(s).\n", .{ if (baseline == null) "recorded" else "lowered", total });
    } else if (decision.lowered > 0) {
        try out.print("traced-edges: {d} key(s) paid down; record it with `zig build lint-traced-edges -- --update`.\n", .{decision.lowered});
    } else {
        try out.print("traced-edges: {d} void edge or keep call(s), every one leak-shape, none above the baseline.\n", .{total});
    }
}

// ============================================================================
// Tests - the rules
// ============================================================================

const testing = std.testing;

fn expectFindings(source: [:0]const u8, expected: []const []const u8) !void {
    var found = try findings(testing.allocator, source);
    defer {
        for (found.items) |f| testing.allocator.free(f.name);
        found.deinit(testing.allocator);
    }
    try testing.expectEqual(expected.len, found.items.len);
    for (expected, found.items) |e, f| try testing.expectEqualStrings(e, f.name);
}

test "a void helper's call is counted under its enclosing function, qualified by its containers" {
    try expectFindings(
        \\const engine = @import("engine");
        \\const Kept = struct {
        \\    fn hold(owner: *I, child: *I) void {
        \\        engine.traceChild(owner, child, .{ .name = "x" });
        \\    }
        \\};
        \\fn keep(i: *I) void {
        \\    engine.keepPlatformObjectAlive(i);
        \\    engine.traceValue(i, v, slot);
        \\}
    , &.{ "Kept.hold traceChild", "keep keepPlatformObjectAlive", "keep traceValue" });
}

test "the checked operations, other members, and longer chains are not counted" {
    try expectFindings(
        \\fn f() !void {
        \\    try engine.traceChildChecked(a, b, s);
        \\    try engine.keepPlatformObjectAliveChecked(a);
        \\    engine.forgetTracedChild(a, s);
        \\    self.engine.traceChild(a, b, s);
        \\    const g = engine.traceChild;
        \\    _ = g;
        \\}
    , &.{});
}

test "@import(\"engine\") as the receiver, and the adapter's own void paths" {
    try expectFindings(
        \\fn f() void {
        \\    @import("engine").traceChild(a, b, s);
        \\    tracing.traceChild(a, b, s);
        \\    return node_wrappers.keep(a);
        \\}
        \\pub fn g(i: *I) void {
        \\    wrapper_cache.holdForPendingActivity(i);
        \\    worker_realm.keepPlatformObjectAlive(i);
        \\}
    , &.{ "f traceChild", "f traceChild", "f keepPlatformObjectAlive", "g keepPlatformObjectAlive", "g keepPlatformObjectAlive" });
}

test "calls in tests and in comments or strings are not counted" {
    try expectFindings(
        \\// engine.traceChild(a, b, s);
        \\const text = "engine.traceChild(a, b, s)";
        \\test "x" {
        \\    engine.traceChild(a, b, s);
        \\}
    , &.{});
}

test "a site's classification is the traced-edges line in the comment block directly above it" {
    const source =
        \\fn f() void {
        \\    // traced-edges: leak-shape: the child is unwrapped, so nothing collects it
        \\    // and more words
        \\    engine.traceChild(a, b, s);
        \\
        \\    engine.traceValue(a, v, s);
        \\    // traced-edges: uaf-shape: a lazy child
        \\    engine.keepPlatformObjectAlive(a);
        \\}
    ;
    var found = try findings(testing.allocator, source);
    defer {
        for (found.items) |f| testing.allocator.free(f.name);
        found.deinit(testing.allocator);
    }
    try testing.expectEqual(@as(usize, 3), found.items.len);
    try testing.expectEqualStrings("the child is unwrapped, so nothing collects it", leakReason(found.items[0].class.?).?);
    try testing.expectEqual(@as(?[]const u8, null), found.items[1].class);
    try testing.expectEqual(@as(?[]const u8, null), leakReason(found.items[2].class.?));
}

test "leakReason: only leak-shape, and only with a why" {
    try testing.expectEqualStrings("why", leakReason("leak-shape: why").?);
    try testing.expectEqual(@as(?[]const u8, null), leakReason("leak-shape:"));
    try testing.expectEqual(@as(?[]const u8, null), leakReason("uaf-shape: why"));
    try testing.expectEqual(@as(?[]const u8, null), leakReason("why"));
}

test "a file that does not parse is an error, not a pass" {
    try testing.expectError(error.ParseError, findings(testing.allocator, "fn ("));
}

test "which files are scanned" {
    try testing.expect(isScanned("src/dom/same_object.zig"));
    try testing.expect(!isScanned("tests/v8/x_test.zig"));
    try testing.expect(!isScanned("src/webidl/impls_tmp/X.zig"));
    try testing.expect(!isScanned("src/a.txt"));
}

test "the baseline round-trips, sorted, with its reasons; a line with none is malformed" {
    var counts = try parseBaseline(testing.allocator,
        \\# comment
        \\src/b.zig g traceValue 1 | b's reason
        \\src/a.zig f traceChild 2 | one; two
        \\
    );
    defer {
        var it = counts.iterator();
        while (it.next()) |entry| {
            testing.allocator.free(entry.key_ptr.*);
            testing.allocator.free(entry.value_ptr.reasons);
        }
        counts.deinit(testing.allocator);
    }
    try testing.expectEqual(@as(u32, 2), counts.get("src/a.zig f traceChild").?.count);
    const text = try formatBaseline(testing.allocator, &counts);
    defer testing.allocator.free(text);
    try testing.expect(std.mem.endsWith(u8, text, "src/a.zig f traceChild 2 | one; two\nsrc/b.zig g traceValue 1 | b's reason\n"));
    try testing.expectError(error.MalformedBaseline, parseBaseline(testing.allocator, "src/a.zig f traceChild 2\n"));
    try testing.expectError(error.MalformedBaseline, parseBaseline(testing.allocator, "src/a.zig f traceChild 2 | \n"));
}

test "a violation is any key above its baseline, including a key the baseline lacks" {
    var current: Counts = .empty;
    defer current.deinit(testing.allocator);
    var baseline: Counts = .empty;
    defer baseline.deinit(testing.allocator);
    try current.put(testing.allocator, "src/a.zig f traceChild", .{ .count = 2, .reasons = "r" });
    try current.put(testing.allocator, "src/b.zig g traceChild", .{ .count = 1, .reasons = "r" });
    try current.put(testing.allocator, "src/c.zig h traceChild", .{ .count = 1, .reasons = "r" });
    try baseline.put(testing.allocator, "src/a.zig f traceChild", .{ .count = 1, .reasons = "r" });
    try baseline.put(testing.allocator, "src/c.zig h traceChild", .{ .count = 3, .reasons = "r" });
    var found = try violations(testing.allocator, &current, &baseline);
    defer found.deinit(testing.allocator);
    try testing.expectEqual(@as(usize, 2), found.items.len);
    try testing.expectEqualStrings("src/a.zig f traceChild", found.items[0].key);
    try testing.expectEqualStrings("src/b.zig g traceChild", found.items[1].key);
    try testing.expectEqual(@as(u32, 0), found.items[1].allowed);
}

test "a reason is added once" {
    var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var reasons: []const u8 = "";
    reasons = try addReason(arena, reasons, "a");
    reasons = try addReason(arena, reasons, "b");
    reasons = try addReason(arena, reasons, "a");
    try testing.expectEqualStrings("a; b", reasons);
}

fn testSite(key: []const u8, class: ?[]const u8) Site {
    return .{ .path = "src/a.zig", .line = 1, .key = key, .class = class };
}

test "an unmarked void call fails the check, and --update writes nothing" {
    var current: Counts = .empty;
    defer current.deinit(testing.allocator);
    try current.put(testing.allocator, "src/a.zig f traceChild", .{ .count = 1, .reasons = "" });
    const sites = [_]Site{testSite("src/a.zig f traceChild", null)};
    for ([_]bool{ false, true }) |update| {
        const decision = try decide(testing.allocator, &sites, &current, null, update);
        try testing.expect(decision.fails());
        try testing.expectEqual(@as(usize, 1), decision.unclassified);
        try testing.expect(!decision.write);
    }
}

test "a use-after-free-shape classification fails the check like an unmarked one" {
    var current: Counts = .empty;
    defer current.deinit(testing.allocator);
    try current.put(testing.allocator, "src/a.zig f traceChild", .{ .count = 1, .reasons = "" });
    var baseline: Counts = .empty;
    defer baseline.deinit(testing.allocator);
    try baseline.put(testing.allocator, "src/a.zig f traceChild", .{ .count = 1, .reasons = "r" });
    const sites = [_]Site{testSite("src/a.zig f traceChild", "uaf-shape: a lazy child handed out with no edge")};
    const decision = try decide(testing.allocator, &sites, &current, &baseline, true);
    try testing.expect(decision.fails());
    try testing.expectEqual(@as(usize, 1), decision.unclassified);
    try testing.expect(!decision.write);
    // A leak-shape line with no reason is no classification either.
    const bare = [_]Site{testSite("src/a.zig f traceChild", "leak-shape:")};
    try testing.expect((try decide(testing.allocator, &bare, &current, &baseline, false)).fails());
}

test "--update only ever lowers the baseline: an increase or a new key is refused, a decrease is written" {
    var baseline: Counts = .empty;
    defer baseline.deinit(testing.allocator);
    try baseline.put(testing.allocator, "src/a.zig f traceChild", .{ .count = 2, .reasons = "r" });

    // Up: refused, nothing written.
    var up: Counts = .empty;
    defer up.deinit(testing.allocator);
    try up.put(testing.allocator, "src/a.zig f traceChild", .{ .count = 3, .reasons = "r" });
    const up_sites = [_]Site{ testSite("src/a.zig f traceChild", "leak-shape: r"), testSite("src/a.zig f traceChild", "leak-shape: r"), testSite("src/a.zig f traceChild", "leak-shape: r") };
    const raised = try decide(testing.allocator, &up_sites, &up, &baseline, true);
    try testing.expect(raised.fails());
    try testing.expectEqual(@as(usize, 1), raised.above);
    try testing.expect(!raised.write);

    // A key the baseline lacks: refused too (a swap).
    var swapped: Counts = .empty;
    defer swapped.deinit(testing.allocator);
    try swapped.put(testing.allocator, "src/b.zig g traceChild", .{ .count = 1, .reasons = "r" });
    const swap_sites = [_]Site{testSite("src/b.zig g traceChild", "leak-shape: r")};
    const swap = try decide(testing.allocator, &swap_sites, &swapped, &baseline, true);
    try testing.expect(swap.fails());
    try testing.expect(!swap.write);

    // Down: written with --update, reported without it.
    var down: Counts = .empty;
    defer down.deinit(testing.allocator);
    try down.put(testing.allocator, "src/a.zig f traceChild", .{ .count = 1, .reasons = "r" });
    const down_sites = [_]Site{testSite("src/a.zig f traceChild", "leak-shape: r")};
    const lowered = try decide(testing.allocator, &down_sites, &down, &baseline, true);
    try testing.expect(!lowered.fails());
    try testing.expect(lowered.write);
    try testing.expectEqual(@as(usize, 1), lowered.lowered);
    const checked = try decide(testing.allocator, &down_sites, &down, &baseline, false);
    try testing.expect(!checked.fails());
    try testing.expect(!checked.write);
    try testing.expectEqual(@as(usize, 1), checked.lowered);
}

test {
    _ = stdout_stream;
}
