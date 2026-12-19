//! lint-test-clocks: no new test reads the host's wall clock (lane count1,
//! [ruling count1-1]; the user, 2026-12-14: "tests shouldn't be checking
//! time, they should be checking instruction count").
//!
//! A test's claim about WORK is a count of retired instructions
//! (tests/support/instruction_count.zig); a claim about ORDER is a count of
//! events (tasks, records, binding entries); a product's own deadline runs on
//! a controlled clock (the Browser's virtual clock, an injected one). Wall
//! time stays only as a GIVE-UP limit that turns a hang into a failure -
//! tests/support/give_up.zig, whose limits are never under 30 s - and as a
//! LOWER bound the product must honour (a timer never fires before its
//! delay), which load cannot break. An upper bound on elapsed time is what
//! a loaded pool host breaks: most of the 28 flaky-test issues of the week
//! before this lint were one (tests/AGENTS.md, "Tests come first").
//!
//! So the lint counts, per file, every read of the HOST clock in test code -
//! a test cannot bound what it never reads - against
//! tools/test_clocks_baseline.txt, which only goes down:
//! - `host-clock`: through std.zig's tokenizer (comments never count) - the
//!   calls `monotonicMillis`, `monotonicNanos`, `monotonicSeconds`,
//!   `realMonotonicNs`, `wallMillis`, `wallNanos`, `wallSeconds`,
//!   `nanoTimestamp`, `milliTimestamp`, `microTimestamp`, `untilNow`,
//!   `unsafeCurrentTime`, `clock_gettime`, `mach_absolute_time`,
//!   `getrusage` after a `.`; `platform.monotonicNow(` (the host's; a
//!   Browser clock's `.monotonicNow()` is controlled and not counted);
//!   `Timestamp.now(`, `Timestamp.fromNow(`, `Instant.now(`, `Timer.start(`,
//!   `time.timestamp(`, and std.Io.Clock's `.now(` on `Clock`, `awake`,
//!   `boot`, `real`, `cpu_process` and `cpu_thread` (CPU time is load's
//!   too);
//!   An alias counts where it is made: a reading function named without a
//!   call (`const now = clock.monotonicMillis;`), a clock type bound to a
//!   name (`const T = std.Io.Timestamp;`);
//! - `js-clock`: `performance.now()` and `Date.now()` inside a string
//!   literal - a script a test runs.
//! - `host-limit` (GH #625): a limit a test passes to a BrowserHost call -
//!   `evaluate`'s fifth argument, the `.timeout_ms` of the options literal of
//!   `navigate`, `reload` or `traverseHistoryAndWait`, and the `.timeout_ms`
//!   of any `NavigateOptions` value - that is not, directly,
//!   `give_up.hostCall(...)` or `give_up.assertedTimeout(...)`. The product
//!   applies that limit on the host's clock, so a test's give-up hides there
//!   from the reads above: a 5 s limit a stalled host reaches without a
//!   single read in the test. `hostCall` holds a give-up to the floor when
//!   the test compiles; `assertedTimeout` names a product timeout the test
//!   asserts, and says what. Its baseline is zero.
//!
//! Scanned: every .zig file under tests/, except tests/wpt/ (the WPT tree:
//! never scanned or baselined, upstream or Crane's) and
//! tests/support/give_up.zig (the give-up helper itself); in
//! tests/wpt_runner/ and tests/test_runner/ (the runners, whose own clocks
//! are product code) and in src/, only test blocks.
//!
//! Exempt: a read whose line is directly under a
//! `// wall-clock: lower bound: <why>` line (in a script, the same text after
//! `\\`): a lower bound the product must honour, said why.
//!
//! A ratchet: a file's count above its baseline - or a file the baseline
//! lacks - fails; `-- --update` records a lower count and refuses a rise;
//! `-- --list` prints every site.
//!
//!   zig build lint-test-clocks      (part of `zig build test`)

const std = @import("std");
const stdout_stream = @import("stdout_stream.zig");
const Ast = std.zig.Ast;

const baseline_path = "tools/test_clocks_baseline.txt";

/// The marker that exempts the reads on the line below it.
pub const marker = "// wall-clock: lower bound:";

/// The give-up helper: its reads are the give-up limits.
const give_up_file = "tests/support/give_up.zig";

/// How a file is held to the rule.
pub const Scope = enum {
    /// Not scanned.
    none,
    /// Every read in the file.
    whole,
    /// Only the reads inside test blocks: the file's own clock is product code.
    tests_only,
};

/// The scope of `path` (from the repo root, `/`-separated).
pub fn scopeOf(path: []const u8) Scope {
    if (!std.mem.endsWith(u8, path, ".zig")) return .none;
    if (std.mem.indexOf(u8, path, ".zig-cache/") != null) return .none;
    if (std.mem.startsWith(u8, path, "tests/")) {
        if (std.mem.startsWith(u8, path, "tests/wpt/")) return .none;
        if (std.mem.eql(u8, path, give_up_file)) return .none;
        if (std.mem.startsWith(u8, path, "tests/wpt_runner/") or std.mem.startsWith(u8, path, "tests/test_runner/")) return .tests_only;
        return .whole;
    }
    if (std.mem.startsWith(u8, path, "src/")) return .tests_only;
    return .none;
}

pub const Kind = enum {
    host_clock,
    js_clock,
    host_limit,

    /// The kind's name in the baseline and the output.
    pub fn name(kind: Kind) []const u8 {
        return switch (kind) {
            .host_clock => "host-clock",
            .js_clock => "js-clock",
            .host_limit => "host-limit",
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

/// One read: 1-based line and column.
pub const Found = struct {
    line: u32,
    column: u32,
    kind: Kind,
};

/// The calls that read the host clock wherever they are reached through a
/// `.`.
const host_reads = [_][]const u8{
    "monotonicMillis", "monotonicNanos",     "monotonicSeconds", "realMonotonicNs",
    "wallMillis",      "wallNanos",          "wallSeconds",      "nanoTimestamp",
    "milliTimestamp",  "microTimestamp",     "untilNow",         "unsafeCurrentTime",
    "clock_gettime",   "mach_absolute_time", "getrusage",
};

/// `<receiver>.<name>(` pairs that read the host clock.
const qualified_reads = [_][2][]const u8{
    .{ "platform", "monotonicNow" },
    .{ "Timestamp", "now" },
    .{ "Timestamp", "fromNow" },
    .{ "Instant", "now" },
    .{ "Timer", "start" },
    .{ "time", "timestamp" },
    // std.Io.Clock's own reads: `std.Io.Clock.awake.now(io)`, a thread's CPU
    // time (`cpu_thread`) - load moves CPU time too, through caches, the
    // core's frequency and an SMT sibling.
    .{ "Clock", "now" },
    .{ "awake", "now" },
    .{ "boot", "now" },
    .{ "real", "now" },
    .{ "cpu_process", "now" },
    .{ "cpu_thread", "now" },
};

/// The types whose `now`, `fromNow` or `start` reads the host clock: a name
/// bound to one is an alias of its reads.
const clock_types = [_][]const u8{ "Timestamp", "Instant", "Timer", "Clock" };

/// A script's reads of its clock.
const js_reads = [_][]const u8{ "performance.now()", "Date.now()" };

fn isOneOf(text: []const u8, names: []const []const u8) bool {
    for (names) |n| if (std.mem.eql(u8, text, n)) return true;
    return false;
}

fn inRanges(ranges: []const [2]u32, token: u32) bool {
    for (ranges) |r| if (token >= r[0] and token <= r[1]) return true;
    return false;
}

/// Whether the line before the one holding byte `at` is a marker with a
/// reason (a `\\` before it is a script's line in a Zig string).
fn markedAbove(source: []const u8, at: usize) bool {
    const line_start = if (std.mem.lastIndexOfScalar(u8, source[0..at], '\n')) |nl| nl + 1 else 0;
    if (line_start == 0) return false;
    const above_end = line_start - 1;
    const above_start = if (std.mem.lastIndexOfScalar(u8, source[0..above_end], '\n')) |nl| nl + 1 else 0;
    var above = std.mem.trim(u8, source[above_start..above_end], " \t\r");
    if (std.mem.startsWith(u8, above, "\\\\")) above = std.mem.trim(u8, above[2..], " \t");
    if (!std.mem.startsWith(u8, above, marker)) return false;
    return std.mem.trim(u8, above[marker.len..], " \t").len > 0;
}

/// Every counted read in `source`, held to `scope`. error.ParseError for a
/// file that does not parse.
pub fn scan(gpa: std.mem.Allocator, source: [:0]const u8, scope: Scope) !std.ArrayList(Found) {
    var found: std.ArrayList(Found) = .empty;
    errdefer found.deinit(gpa);
    if (scope == .none) return found;

    var tree = try Ast.parse(gpa, source, .{ .mode = .zig });
    defer tree.deinit(gpa);
    if (tree.errors.len > 0) return error.ParseError;

    var test_blocks: std.ArrayList([2]u32) = .empty;
    defer test_blocks.deinit(gpa);
    if (scope == .tests_only) {
        var i: u32 = 0;
        while (i < tree.nodes.len) : (i += 1) {
            const node: Ast.Node.Index = @fromBackingInt(@intCast(i));
            if (tree.nodeTag(node) == .test_decl) try test_blocks.append(gpa, .{ tree.firstToken(node), tree.lastToken(node) });
        }
    }

    const token_count: u32 = @intCast(tree.tokens.len);
    var t: u32 = 0;
    while (t < token_count) : (t += 1) {
        if (scope == .tests_only and !inRanges(test_blocks.items, t)) continue;
        const tag = tree.tokenTag(t);
        if (tag == .string_literal or tag == .multiline_string_literal_line) {
            const text = tree.tokenSlice(t);
            const start = tree.tokens.items(.start)[t];
            for (js_reads) |read| {
                var from: usize = 0;
                while (std.mem.indexOfPos(u8, text, from, read)) |at| : (from = at + read.len) {
                    if (markedAbove(source, start + at)) continue;
                    const location = tree.tokenLocation(0, t);
                    try found.append(gpa, .{ .line = @intCast(location.line + 1), .column = @intCast(location.column + 1 + at), .kind = .js_clock });
                }
            }
            continue;
        }
        if (tag != .identifier or t == 0 or tree.tokenTag(t - 1) != .period) continue;
        if (t + 1 >= token_count) continue;
        const name = tree.tokenSlice(t);
        const next = tree.tokenTag(t + 1);
        // An alias reads the clock wherever it is called, so the alias is
        // what counts: a reading function named without a call
        // (`const now = clock.monotonicMillis;`), or a clock type bound to a
        // name (`const T = std.Io.Timestamp;`) - never a field's or a
        // parameter's type, which a `,` or `)` follows.
        if (next != .l_paren) {
            const alias = isOneOf(name, &host_reads) or (next == .semicolon and isOneOf(name, &clock_types));
            if (!alias) continue;
        }
        const counted = next != .l_paren or isOneOf(name, &host_reads) or blk: {
            if (t < 2 or tree.tokenTag(t - 2) != .identifier) break :blk false;
            const receiver = tree.tokenSlice(t - 2);
            for (qualified_reads) |pair| {
                if (std.mem.eql(u8, receiver, pair[0]) and std.mem.eql(u8, name, pair[1])) break :blk true;
            }
            break :blk false;
        };
        if (!counted) continue;
        if (markedAbove(source, tree.tokens.items(.start)[t])) continue;
        const location = tree.tokenLocation(0, t);
        try found.append(gpa, .{ .line = @intCast(location.line + 1), .column = @intCast(location.column + 1), .kind = .host_clock });
    }
    try scanHostLimits(gpa, &tree, scope, test_blocks.items, &found);
    std.mem.sort(Found, found.items, {}, foundLessThan);
    return found;
}

fn foundLessThan(_: void, a: Found, b: Found) bool {
    if (a.line != b.line) return a.line < b.line;
    return a.column < b.column;
}

// ============================================================================
// host-limit: a BrowserHost call's limit in test code (GH #625)
// ============================================================================

/// A BrowserHost call a test gives a limit: its method, its parameter
/// count, and the parameter that is the limit (`evaluate`'s `timeout_ms`)
/// or the options whose `.timeout_ms` is (src/browser/BrowserHost.zig).
const HostCall = struct { name: []const u8, params: usize, at: usize, options: bool };

const host_calls = [_]HostCall{
    .{ .name = "evaluate", .params = 5, .at = 4, .options = false },
    .{ .name = "navigate", .params = 4, .at = 3, .options = true },
    .{ .name = "reload", .params = 3, .at = 2, .options = true },
    .{ .name = "traverseHistoryAndWait", .params = 3, .at = 2, .options = true },
};

/// The options type whose `.timeout_ms` is a host call's limit.
const options_type = "NavigateOptions";

/// The two ways a test states a host call's limit (tests/support/give_up.zig).
const give_up_call = "give_up.hostCall";
const asserted_call = "give_up.assertedTimeout";

/// Every host-call limit in `tree` that is neither a `give_up.hostCall(...)`
/// nor a `give_up.assertedTimeout(..., "<what the test asserts>")` written
/// as the limit itself. An options value the lint cannot see from the call
/// (a variable) is held where it is made: a value typed `NavigateOptions`.
fn scanHostLimits(gpa: std.mem.Allocator, tree: *const Ast, scope: Scope, test_blocks: []const [2]u32, found: *std.ArrayList(Found)) !void {
    var i: u32 = 1;
    while (i < tree.nodes.len) : (i += 1) {
        const node: Ast.Node.Index = @fromBackingInt(@intCast(i));
        if (scope == .tests_only and !inRanges(test_blocks, tree.firstToken(node))) continue;
        var call_buf: [1]Ast.Node.Index = undefined;
        if (tree.fullCall(&call_buf, node)) |call| {
            if (tree.nodeTag(call.ast.fn_expr) != .field_access) continue;
            const method = tree.tokenSlice(tree.nodeData(call.ast.fn_expr).node_and_token[1]);
            for (host_calls) |host_call| {
                if (!std.mem.eql(u8, method, host_call.name) or call.ast.params.len != host_call.params) continue;
                const argument = call.ast.params[host_call.at];
                if (host_call.options) {
                    // A typed literal is held by its type, below.
                    try checkOptions(gpa, tree, argument, false, found);
                } else try checkLimit(gpa, tree, argument, found);
            }
            continue;
        }
        if (tree.fullVarDecl(node)) |decl| {
            const type_node = decl.ast.type_node.unwrap() orelse continue;
            const init_node = decl.ast.init_node.unwrap() orelse continue;
            if (!std.mem.endsWith(u8, tree.getNodeSource(type_node), options_type)) continue;
            try checkOptions(gpa, tree, init_node, false, found);
            continue;
        }
        var init_buf: [2]Ast.Node.Index = undefined;
        if (tree.fullStructInit(&init_buf, node)) |init| {
            const type_expr = init.ast.type_expr.unwrap() orelse continue;
            if (!std.mem.endsWith(u8, tree.getNodeSource(type_expr), options_type)) continue;
            try checkOptions(gpa, tree, node, true, found);
        }
    }
}

/// The `.timeout_ms` of the struct literal `node`, if it is one - an
/// anonymous one, or (`typed`) one that names its type.
fn checkOptions(gpa: std.mem.Allocator, tree: *const Ast, node: Ast.Node.Index, typed: bool, found: *std.ArrayList(Found)) !void {
    var init_buf: [2]Ast.Node.Index = undefined;
    const init = tree.fullStructInit(&init_buf, node) orelse return;
    if ((init.ast.type_expr.unwrap() != null) != typed) return;
    for (init.ast.fields) |field| {
        // `.name = value`: the name is two tokens before the value.
        const name_token = tree.firstToken(field) - 2;
        if (!std.mem.eql(u8, tree.tokenSlice(name_token), "timeout_ms")) continue;
        try checkLimit(gpa, tree, field, found);
    }
}

/// Whether `node`, a host call's limit, says what it is: a give-up held to
/// the floor (`give_up.hostCall(ms)`), or a product timeout the test asserts,
/// with what it asserts (`give_up.assertedTimeout(ms, "...")`).
fn checkLimit(gpa: std.mem.Allocator, tree: *const Ast, node: Ast.Node.Index, found: *std.ArrayList(Found)) !void {
    var call_buf: [1]Ast.Node.Index = undefined;
    if (tree.fullCall(&call_buf, node)) |call| {
        const callee = tree.getNodeSource(call.ast.fn_expr);
        if (std.mem.eql(u8, callee, give_up_call) and call.ast.params.len == 1) return;
        if (std.mem.eql(u8, callee, asserted_call) and call.ast.params.len == 2) {
            const reason = call.ast.params[1];
            if (tree.nodeTag(reason) == .string_literal and tree.getNodeSource(reason).len > 2) return;
        }
    }
    const location = tree.tokenLocation(0, tree.firstToken(node));
    try found.append(gpa, .{ .line = @intCast(location.line + 1), .column = @intCast(location.column + 1), .kind = .host_limit });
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
/// lacks is allowed zero - sorted by key.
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
    \\# Reads of the host's wall clock left in test code, per file and kind:
    \\# `path kind count` (tools/lint_test_clocks.zig; lane count1, [ruling count1-1]).
    \\# A test asserts WORK as retired instructions (tests/support/instruction_count.zig),
    \\# ORDER as counted events, a product deadline on a controlled clock; wall time only
    \\# as a give-up limit (tests/support/give_up.zig) or a `// wall-clock: lower bound:`
    \\# (tests/AGENTS.md, "Tests come first"). A ratchet - `zig build lint-test-clocks`,
    \\# part of `zig build test`, fails if a count rises or a new key appears. After
    \\# converting some, lower it with `zig build lint-test-clocks -- --update`. Never
    \\# edit it by hand.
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
    /// Keys above their baseline count (a key the baseline lacks: above 0).
    /// Any fails, and --update records nothing: the baseline only goes down.
    above: usize = 0,
    /// Keys below their baseline count: paid down.
    lowered: usize = 0,
    /// Whether the baseline file is written now.
    write: bool = false,

    pub fn fails(self: Decision) bool {
        return self.above > 0;
    }
};

/// The rule over the counts `current`, against `baseline` (null: no file
/// yet), with or without --update.
pub fn decide(gpa: std.mem.Allocator, current: *const Counts, baseline: ?*const Counts, update: bool) !Decision {
    var decision: Decision = .{};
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

pub const Site = struct { path: []const u8, line: u32, column: u32, kind: Kind };

/// Scan every held file under `dir`'s tests/ and src/ into `current` (key
/// `path kind`) and `sites`.
pub fn scanDir(arena: std.mem.Allocator, io: std.Io, dir: std.Io.Dir, current: *Counts, sites: *std.ArrayList(Site)) !void {
    for ([_][]const u8{ "tests", "src" }) |root_name| {
        var root = dir.openDir(io, root_name, .{ .iterate = true }) catch |err| switch (err) {
            error.FileNotFound => continue,
            else => return err,
        };
        defer root.close(io);
        var walker = try root.walk(arena);
        defer walker.deinit();
        while (try walker.next(io)) |entry| {
            // The WPT tree is a submodule of thousands of files: never entered.
            if (entry.kind == .directory and std.mem.eql(u8, root_name, "tests") and std.mem.eql(u8, entry.path, "wpt")) {
                walker.leave(io);
                continue;
            }
            if (entry.kind != .file) continue;
            const path = try std.fmt.allocPrint(arena, "{s}/{s}", .{ root_name, entry.path });
            std.mem.replaceScalar(u8, path, '\\', '/');
            const scope = scopeOf(path);
            if (scope == .none) continue;
            const text = try dir.readFileAllocOptions(io, path, arena, .limited(64 << 20), .of(u8), 0);
            const found = scan(arena, text, scope) catch |err| switch (err) {
                error.ParseError => {
                    std.debug.print("lint-test-clocks: {s} does not parse\n", .{path});
                    return err;
                },
                else => return err,
            };
            for (found.items) |s| {
                const key = try std.fmt.allocPrint(arena, "{s} {s}", .{ path, s.kind.name() });
                const gop = try current.getOrPut(arena, key);
                if (!gop.found_existing) gop.value_ptr.* = 0;
                gop.value_ptr.* += 1;
                try sites.append(arena, .{ .path = path, .line = s.line, .column = s.column, .kind = s.kind });
            }
        }
    }
}

fn siteLessThan(_: void, a: Site, b: Site) bool {
    const order = std.mem.order(u8, a.path, b.path);
    if (order != .eq) return order == .lt;
    if (a.line != b.line) return a.line < b.line;
    return a.column < b.column;
}

fn usage() noreturn {
    std.debug.print("usage: lint_test_clocks [--update | --list]\n", .{});
    std.process.exit(2);
}

const how =
    \\A test does not read the host's wall clock (tests/AGENTS.md, "Tests come first"):
    \\  a claim about work      -> retired instructions (tests/support/instruction_count.zig)
    \\  a claim about order     -> count the events (tasks, records, binding entries), or wait for the event
    \\  a product's deadline    -> a controlled clock (the Browser's virtual clock, an injected one)
    \\  a hang to fail          -> tests/support/give_up.zig (Deadline: 30 s or more)
    \\  a BrowserHost call's limit (host-limit)
    \\                          -> give_up.hostCall(ms), 30 s or more: a give-up
    \\                             give_up.assertedTimeout(ms, "what the test asserts"):
    \\                             a product timeout the test asserts
    \\  a lower bound the product must honour
    \\                          -> give_up.Elapsed.expectAtLeast, or the read under
    \\                             `// wall-clock: lower bound: <why>`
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

    var totals = [_]usize{ 0, 0, 0 };
    for (sites.items) |site| totals[@backingInt(site.kind)] += 1;

    if (list) {
        for (sites.items) |site| try out.print("{s}:{d}:{d} {s}\n", .{ site.path, site.line, site.column, site.kind.name() });
        try out.print("{d} host-clock + {d} js-clock reads and {d} host-limit left in test code\n", .{ totals[0], totals[1], totals[2] });
        return;
    }

    const text: ?[]u8 = std.Io.Dir.cwd().readFileAlloc(io, baseline_path, arena, .limited(64 << 20)) catch |err| switch (err) {
        error.FileNotFound => null,
        else => return err,
    };
    var baseline_storage: Counts = .empty;
    const baseline: ?*const Counts = if (text) |t| blk: {
        baseline_storage = parseBaseline(arena, t) catch |err| {
            try out.print("lint-test-clocks: {s} is malformed ({s}): every line is `path kind count`, kind host-clock, js-clock or host-limit, count above 0.\n", .{ baseline_path, @errorName(err) });
            try out.flush();
            std.process.exit(1);
        };
        break :blk &baseline_storage;
    } else null;
    const decision = try decide(arena, &current, baseline, update);

    if (baseline == null and !update) {
        try out.print("lint-test-clocks: no {s}; record one with `zig build lint-test-clocks -- --update`.\n", .{baseline_path});
        try out.flush();
        std.process.exit(1);
    }
    if (decision.above > 0) {
        const found = try violations(arena, &current, baseline.?);
        try out.print("lint-test-clocks: {d} key(s) above the baseline{s}.\n\n", .{ found.items.len, if (update) " - not recorded: the baseline only goes down" else "" });
        for (found.items) |v| {
            try out.print("  {s}: allowed {d}, found {d}\n", .{ v.key, v.allowed, v.found });
            for (sites.items) |site| {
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
        try out.print("lint-test-clocks: baseline {s} - {d} host-clock + {d} js-clock reads and {d} host-limit left in test code.\n", .{ if (baseline == null) "recorded" else "lowered", totals[0], totals[1], totals[2] });
    } else if (decision.lowered > 0) {
        try out.print("lint-test-clocks: {d} key(s) paid down; record it with `zig build lint-test-clocks -- --update`.\n", .{decision.lowered});
    } else {
        try out.print("lint-test-clocks: {d} host-clock + {d} js-clock reads and {d} host-limit left in test code, none above the baseline.\n", .{ totals[0], totals[1], totals[2] });
    }
}

// ============================================================================
// Tests - the rules
// ============================================================================

const testing = std.testing;

fn expectScan(source: [:0]const u8, scope: Scope, expected: []const Found) !void {
    var found = try scan(testing.allocator, source, scope);
    defer found.deinit(testing.allocator);
    try testing.expectEqualSlices(Found, expected, found.items);
}

test "a host clock read is found with its place; comments are not, and a Browser clock's read is not" {
    try expectScan(
        \\const clock = @import("clock");
        \\// clock.monotonicMillis() in a comment
        \\test "x" {
        \\    const start = clock.monotonicMillis();
        \\    const b = platform.monotonicNow();
        \\    const v = browser_clock.monotonicNow();
        \\    try expect(clock.monotonicMillis() - start < 250);
        \\    _ = .{ b, v };
        \\}
        \\
    , .whole, &.{
        .{ .line = 4, .column = 25, .kind = .host_clock },
        .{ .line = 5, .column = 24, .kind = .host_clock },
        .{ .line = 7, .column = 22, .kind = .host_clock },
    });
}

test "every spelling of a host clock read counts: std.Io timestamps, timers, libc" {
    try expectScan(
        \\fn f() void {
        \\    _ = std.Io.Clock.Timestamp.now(io, .awake);
        \\    _ = std.Io.Timestamp.now(io, .awake);
        \\    _ = started.untilNow(io);
        \\    var t = clock.Timer.start();
        \\    _ = std.c.clock_gettime(.MONOTONIC, &ts);
        \\    _ = clock.wallMillis();
        \\    _ = clock.monotonicNanos();
        \\    _ = std.Io.Clock.cpu_thread.now(io);
        \\    _ = std.posix.getrusage(0);
        \\    _ = t;
        \\}
        \\
    , .whole, &.{
        .{ .line = 2, .column = 32, .kind = .host_clock },
        .{ .line = 3, .column = 26, .kind = .host_clock },
        .{ .line = 4, .column = 17, .kind = .host_clock },
        .{ .line = 5, .column = 25, .kind = .host_clock },
        .{ .line = 6, .column = 15, .kind = .host_clock },
        .{ .line = 7, .column = 15, .kind = .host_clock },
        .{ .line = 8, .column = 15, .kind = .host_clock },
        .{ .line = 9, .column = 33, .kind = .host_clock },
        .{ .line = 10, .column = 19, .kind = .host_clock },
    });
}

test "an alias of a reading function or a clock type counts: the alias is what reads" {
    try expectScan(
        \\const now = clock.monotonicMillis;
        \\const Stamp = std.Io.Timestamp;
        \\const started: std.Io.Timestamp = undefined;
        \\fn f(t: std.Io.Timestamp, s: Stamp) void {
        \\    _ = .{ t, s, now() };
        \\}
        \\
    , .whole, &.{
        .{ .line = 1, .column = 19, .kind = .host_clock },
        .{ .line = 2, .column = 22, .kind = .host_clock },
    });
}

test "a script's performance.now() and Date.now() count, in a string or a multiline string" {
    try expectScan(
        \\fn f() void {
        \\    run("const t0 = performance.now();");
        \\    run(
        \\        \\const a = Date.now();
        \\        \\if (performance.now() - t0 > 50) fail();
        \\    );
        \\}
        \\
    , .whole, &.{
        .{ .line = 2, .column = 21, .kind = .js_clock },
        .{ .line = 4, .column = 21, .kind = .js_clock },
        .{ .line = 5, .column = 15, .kind = .js_clock },
    });
}

test "a lower bound under its marker is exempt; a marker with no reason, or two lines up, is not" {
    try expectScan(
        \\fn f() void {
        \\    // wall-clock: lower bound: a 300 ms timer never fires before 300 ms
        \\    try expect(clock.monotonicMillis() - start >= 300);
        \\    // wall-clock: lower bound:
        \\    _ = clock.monotonicMillis();
        \\    // wall-clock: lower bound: two lines up
        \\
        \\    _ = clock.monotonicMillis();
        \\    run(
        \\        \\// wall-clock: lower bound: the timer's delay
        \\        \\if (performance.now() - t0 < 100) fail();
        \\    );
        \\}
        \\
    , .whole, &.{
        .{ .line = 5, .column = 15, .kind = .host_clock },
        .{ .line = 8, .column = 15, .kind = .host_clock },
    });
}

test "a runner's or src/'s file counts only its test blocks" {
    const source =
        \\fn watchdog() void {
        \\    _ = clock.monotonicMillis();
        \\}
        \\test "the watchdog" {
        \\    _ = clock.monotonicMillis();
        \\}
        \\
    ;
    try expectScan(source, .tests_only, &.{.{ .line = 5, .column = 15, .kind = .host_clock }});
    try expectScan(source, .whole, &.{
        .{ .line = 2, .column = 15, .kind = .host_clock },
        .{ .line = 5, .column = 15, .kind = .host_clock },
    });
}

test "host-limit: evaluate's fifth argument, a navigation's options literal and a NavigateOptions value are flagged at the limit (GH #625)" {
    try expectScan(
        \\fn f(host: *BrowserHost) !void {
        \\    _ = try host.evaluate(a, tab, "1", .{}, 5_000);
        \\    _ = try host.navigate(a, tab, url, .{ .wait = .complete, .timeout_ms = 10_000 });
        \\    _ = try host.reload(a, tab, .{ .timeout_ms = give_up.default_ms });
        \\    _ = try host.traverseHistoryAndWait(tab, -1, .{ .wait = .complete, .timeout_ms = limit });
        \\    const options: BrowserHost.NavigateOptions = .{ .wait = .complete, .timeout_ms = 1_000 };
        \\    const typed = BrowserHost.NavigateOptions{ .timeout_ms = 20_000 };
        \\    _ = .{ options, typed };
        \\}
        \\
    , .whole, &.{
        .{ .line = 2, .column = 45, .kind = .host_limit },
        .{ .line = 3, .column = 76, .kind = .host_limit },
        .{ .line = 4, .column = 50, .kind = .host_limit },
        .{ .line = 5, .column = 86, .kind = .host_limit },
        .{ .line = 6, .column = 86, .kind = .host_limit },
        .{ .line = 7, .column = 62, .kind = .host_limit },
    });
}

test "host-limit: give_up.hostCall and give_up.assertedTimeout with its reason pass as the argument itself; through a variable, or with no reason, they do not (GH #625)" {
    try expectScan(
        \\fn f(host: *BrowserHost) !void {
        \\    _ = try host.evaluate(a, tab, "1", .{}, give_up.hostCall(give_up.default_ms));
        \\    _ = try host.navigate(a, tab, url, .{ .wait = .complete, .timeout_ms = give_up.hostCall(30_000) });
        \\    _ = try host.navigate(a, tab, url, .{ .wait = .none });
        \\    try expectError(error.Timeout, host.evaluate(a, tab, "new Promise(() => {})", .{ .await_promise = true }, give_up.assertedTimeout(20, "a promise that never settles times out")));
        \\    const asserted = give_up.assertedTimeout(20, "the call times out");
        \\    _ = try host.evaluate(a, tab, "1", .{}, asserted);
        \\    _ = try host.evaluate(a, tab, "1", .{}, give_up.assertedTimeout(20, ""));
        \\    _ = page.evaluate("1");
        \\    _ = document.evaluate(a, b, c, d);
        \\    _ = fixture.navigate(a, host, url, site);
        \\}
        \\
    , .whole, &.{
        .{ .line = 7, .column = 45, .kind = .host_limit },
        .{ .line = 8, .column = 45, .kind = .host_limit },
    });
}

test "host-limit: in src/ only a test block's host call counts; the product's own calls set product timeouts (GH #625)" {
    const source =
        \\fn product(host: *BrowserHost) void {
        \\    _ = host.evaluate(a, t, s, .{}, 5_000);
        \\}
        \\test "t" {
        \\    _ = host.evaluate(a, t, s, .{}, 5_000);
        \\}
        \\
    ;
    try expectScan(source, .tests_only, &.{.{ .line = 5, .column = 37, .kind = .host_limit }});
}

test "a file that does not parse is an error, not a pass" {
    try testing.expectError(error.ParseError, scan(testing.allocator, "fn f( {", .whole));
}

test "tests/ is scanned except the WPT tree and the give-up helper; the runners and src/ by their test blocks" {
    try testing.expectEqual(Scope.whole, scopeOf("tests/html/clip1_async_clipboard_test.zig"));
    try testing.expectEqual(Scope.whole, scopeOf("tests/html/winslot_helpers.zig"));
    try testing.expectEqual(Scope.whole, scopeOf("tests/support/instruction_count.zig"));
    try testing.expectEqual(Scope.none, scopeOf("tests/support/give_up.zig"));
    try testing.expectEqual(Scope.none, scopeOf("tests/wpt/crane/a.zig"));
    try testing.expectEqual(Scope.none, scopeOf("tests/wpt/tools/x.zig"));
    try testing.expectEqual(Scope.tests_only, scopeOf("tests/wpt_runner/stall_watchdog.zig"));
    try testing.expectEqual(Scope.tests_only, scopeOf("tests/test_runner/runner.zig"));
    try testing.expectEqual(Scope.tests_only, scopeOf("src/xhr/algorithms/timeout.zig"));
    try testing.expectEqual(Scope.none, scopeOf("tools/test_launcher/main.zig"));
    try testing.expectEqual(Scope.none, scopeOf("tests/frameworks/todomvc/spec.js"));
}

test "the baseline round-trips sorted; a bad kind, a zero or a repeated key is malformed" {
    const gpa = testing.allocator;
    var counts = try parseBaseline(gpa, "# c\ntests/b.zig host-clock 2\ntests/a.zig js-clock 1\n");
    defer {
        var it = counts.keyIterator();
        while (it.next()) |key| gpa.free(key.*);
        counts.deinit(gpa);
    }
    try testing.expectEqual(@as(u32, 2), counts.get("tests/b.zig host-clock").?);
    const text = try formatBaseline(gpa, &counts);
    defer gpa.free(text);
    try testing.expect(std.mem.endsWith(u8, text, "tests/a.zig js-clock 1\ntests/b.zig host-clock 2\n"));
    try testing.expectError(error.MalformedBaseline, parseBaseline(gpa, "tests/a.zig wall 1\n"));
    var limits = try parseBaseline(gpa, "tests/a.zig host-limit 1\n");
    defer {
        var it = limits.keyIterator();
        while (it.next()) |key| gpa.free(key.*);
        limits.deinit(gpa);
    }
    try testing.expectEqual(@as(u32, 1), limits.get("tests/a.zig host-limit").?);
    try testing.expectError(error.MalformedBaseline, parseBaseline(gpa, "tests/a.zig host-clock 0\n"));
    try testing.expectError(error.MalformedBaseline, parseBaseline(gpa, "tests/a.zig host-clock 1\ntests/a.zig host-clock 2\n"));
}

test "--update only lowers the baseline: a rise or a new file is refused, a decrease is written" {
    const gpa = testing.allocator;
    var baseline: Counts = .empty;
    defer baseline.deinit(gpa);
    try baseline.put(gpa, "tests/a.zig host-clock", 3);
    {
        // A new clock read in a file the baseline holds: refused.
        var current: Counts = .empty;
        defer current.deinit(gpa);
        try current.put(gpa, "tests/a.zig host-clock", 4);
        const decision = try decide(gpa, &current, &baseline, true);
        try testing.expect(decision.fails());
        try testing.expect(!decision.write);
    }
    {
        // A new file reading the clock: refused, even with a read paid down
        // elsewhere (a swap).
        var current: Counts = .empty;
        defer current.deinit(gpa);
        try current.put(gpa, "tests/a.zig host-clock", 2);
        try current.put(gpa, "tests/b.zig host-clock", 1);
        const decision = try decide(gpa, &current, &baseline, true);
        try testing.expect(decision.fails());
    }
    {
        // Paid down: written only with --update.
        var current: Counts = .empty;
        defer current.deinit(gpa);
        try current.put(gpa, "tests/a.zig host-clock", 1);
        const plain = try decide(gpa, &current, &baseline, false);
        try testing.expect(!plain.fails());
        try testing.expect(!plain.write);
        try testing.expectEqual(@as(usize, 1), plain.lowered);
        const update = try decide(gpa, &current, &baseline, true);
        try testing.expect(update.write);
    }
}

test "scanDir counts per file and kind - host-limit too - and never enters the WPT tree" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const io = testing.io;
    try tmp.dir.createDirPath(io, "tests/html");
    try tmp.dir.createDirPath(io, "tests/support");
    try tmp.dir.createDirPath(io, "tests/wpt/crane");
    try tmp.dir.createDirPath(io, "src/xhr");
    try tmp.dir.writeFile(io, .{ .sub_path = "tests/html/a_test.zig", .data = "test \"a\" {\n    _ = clock.monotonicMillis();\n    run(\"performance.now()\");\n    _ = clock.monotonicNanos();\n    _ = host.evaluate(a, t, s, .{}, 5_000);\n}\n" });
    try tmp.dir.writeFile(io, .{ .sub_path = "tests/support/give_up.zig", .data = "fn f() void {\n    _ = clock.monotonicMillis();\n}\n" });
    try tmp.dir.writeFile(io, .{ .sub_path = "tests/wpt/crane/x.zig", .data = "fn f() void {\n    _ = clock.monotonicMillis();\n}\n" });
    try tmp.dir.writeFile(io, .{ .sub_path = "src/xhr/t.zig", .data = "fn f() void {\n    _ = clock.monotonicMillis();\n}\ntest \"t\" {\n    _ = clock.monotonicMillis();\n}\n" });
    var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var current: Counts = .empty;
    var sites: std.ArrayList(Site) = .empty;
    try scanDir(arena, io, tmp.dir, &current, &sites);
    try testing.expectEqual(@as(u32, 2), current.get("tests/html/a_test.zig host-clock").?);
    try testing.expectEqual(@as(u32, 1), current.get("tests/html/a_test.zig js-clock").?);
    try testing.expectEqual(@as(u32, 1), current.get("tests/html/a_test.zig host-limit").?);
    try testing.expectEqual(@as(u32, 1), current.get("src/xhr/t.zig host-clock").?);
    try testing.expectEqual(@as(usize, 4), current.count());
    try testing.expectEqual(@as(usize, 5), sites.items.len);
}

test {
    _ = stdout_stream;
}
