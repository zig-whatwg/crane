//! Per-file V8 handle-count delta gate for `wpt_runner_bug_finding`
//! (queue-0.1-audit.md, "Bug-finding gate does not count V8 handles").
//!
//! In bug-finding mode, the WPT runner settles the Browser onto a clean
//! `about:blank` realm with forced GC before and after each file, samples the
//! engine adapter's live handle counters (`live_object_globals`,
//! `wrapper_cache_entries`, `global_handle_bytes`, `node_wrappers`), and checks
//! the net delta against `tools/wpt_handle_leaks_baseline.txt`.
//!
//! Gated counters:
//! - `live_object_globals`: exact live `Global<Object>` count in V8's wrapper
//!   ledger (catches leaked `Get` handles such as bind1 3a's `RouterRule` and
//!   retained cross-realm handles, without order-dependent noise from lazy
//!   per-isolate `FunctionTemplate` caching in `global_handle_bytes`).
//! - `wrapper_cache_entries`: live traced wrapper-cache entries across realms
//!   (catches retained contexts/wrappers after `about:blank` teardown + GC).
//!
//! `global_handle_bytes` and `node_wrappers` are still sampled and printed in
//! every diagnostic line for triage context.
//!
//! Any file whose net `live_object_globals` or `wrapper_cache_entries` delta
//! exceeds its recorded cap (0 / 0 for every unlisted file) emits a
//! `handle leak: <path>: ...` diagnostic line.
//!
//! Pure std (+ std-only `host`) so `zig build test` runs all unit tests.

const std = @import("std");
const host = @import("host");

const Allocator = std.mem.Allocator;

/// Default path of the checked-in per-file handle-leak baseline (a ratchet
/// whose entries only go down).
pub const default_baseline_path = "tools/wpt_handle_leaks_baseline.txt";

/// Live handle counters sampled from `engine.diagnosticCounters` at a clean
/// file boundary (after navigating to `about:blank` and forcing full GC).
pub const Snapshot = struct {
    live_object_globals: u64 = 0,
    wrapper_cache_entries: u64 = 0,
    global_handle_bytes: u64 = 0,
    node_wrappers: u64 = 0,
    /// Agents alive in the process (`live_agents`): the settle's target - a
    /// closed page's workers have ended when it is back to the clean reading's.
    live_agents: u64 = 0,

    pub fn diff(before: Snapshot, after: Snapshot) Delta {
        return .{
            .object_globals = signedDelta(before.live_object_globals, after.live_object_globals),
            .wrapper_cache_entries = signedDelta(before.wrapper_cache_entries, after.wrapper_cache_entries),
            .global_handle_bytes = signedDelta(before.global_handle_bytes, after.global_handle_bytes),
            .node_wrappers = signedDelta(before.node_wrappers, after.node_wrappers),
        };
    }
};

fn signedDelta(before: u64, after: u64) i64 {
    if (after >= before) {
        const d = after - before;
        return @intCast(@min(d, @as(u64, std.math.maxInt(i64))));
    }
    const d = before - after;
    const clamped: i64 = @intCast(@min(d, @as(u64, std.math.maxInt(i64))));
    return -clamped;
}

/// Net handle change across one test file (`after - before`). Negative values
/// mean earlier garbage settled out and never indicate a leak.
pub const Delta = struct {
    object_globals: i64 = 0,
    wrapper_cache_entries: i64 = 0,
    global_handle_bytes: i64 = 0,
    node_wrappers: i64 = 0,

    pub fn exceeds(self: Delta, max_object_globals: u64, max_wrapper_cache_entries: u64) bool {
        const obj_limit: i64 = @intCast(@min(max_object_globals, @as(u64, std.math.maxInt(i64))));
        const wc_limit: i64 = @intCast(@min(max_wrapper_cache_entries, @as(u64, std.math.maxInt(i64))));
        return self.object_globals > obj_limit or self.wrapper_cache_entries > wc_limit;
    }
};

fn counterToU64(v: anytype) u64 {
    return switch (@typeInfo(@TypeOf(v))) {
        .int => |info| if (info.signedness == .signed) (if (v < 0) 0 else @intCast(v)) else @intCast(v),
        else => @compileError("expected integer counter value"),
    };
}

/// Extract the handle counters from any slice of `{ name: []const u8, value: i64|u64 }`
/// (`engine.diagnosticCounters` in the runner, or synthetic counters in tests).
pub fn extractSnapshot(counters: anytype) Snapshot {
    var snap: Snapshot = .{};
    for (counters) |c| {
        if (std.mem.eql(u8, c.name, "live_object_globals")) {
            snap.live_object_globals = counterToU64(c.value);
        } else if (std.mem.eql(u8, c.name, "wrapper_cache_entries")) {
            snap.wrapper_cache_entries = counterToU64(c.value);
        } else if (std.mem.eql(u8, c.name, "global_handle_bytes")) {
            snap.global_handle_bytes = counterToU64(c.value);
        } else if (std.mem.eql(u8, c.name, "node_wrappers")) {
            snap.node_wrappers = counterToU64(c.value);
        } else if (std.mem.eql(u8, c.name, "live_agents")) {
            snap.live_agents = counterToU64(c.value);
        }
    }
    return snap;
}

/// One known per-file handle delta allowance in `tools/wpt_handle_leaks_baseline.txt`.
pub const Entry = struct {
    path: []const u8,
    max_object_globals: u64,
    max_wrapper_cache_entries: u64,
    owner: []const u8,
    reason: []const u8,
};

pub const Limits = struct {
    max_object_globals: u64 = 0,
    max_wrapper_cache_entries: u64 = 0,
};

pub const CheckResult = struct {
    leaked: bool,
    delta: Delta,
    limits: Limits,
};

pub const ParseError = error{ InvalidBaseline, OutOfMemory };

pub const ParseDiagnostic = struct {
    line: usize = 0,
    reason: []const u8 = "",
};

/// Parsed baseline of known per-file handle deltas. Unlisted files default to
/// `0` object globals and `0` wrapper cache entries.
pub const Baseline = struct {
    allocator: Allocator,
    entries: []Entry,
    /// Whether the caps came from a baseline (`parse`); false for `empty`,
    /// which holds every file to 0 / 0.
    found: bool = false,

    pub fn empty(allocator: Allocator) Baseline {
        return .{ .allocator = allocator, .entries = &.{} };
    }

    pub fn deinit(self: *Baseline) void {
        for (self.entries) |e| {
            self.allocator.free(e.path);
            self.allocator.free(e.owner);
            self.allocator.free(e.reason);
        }
        if (self.entries.len > 0) self.allocator.free(self.entries);
        self.entries = &.{};
    }

    /// Parse TAB-separated lines:
    /// `<path>\t<max_object_globals>\t<max_wrapper_cache_entries>\t<owner>\t<reason>`
    /// Blank lines and `#` comments are skipped. Every entry must name its
    /// owner and reason, and each path may appear at most once.
    pub fn parse(allocator: Allocator, text: []const u8, diag: *ParseDiagnostic) ParseError!Baseline {
        var list: std.ArrayList(Entry) = .empty;
        errdefer {
            for (list.items) |e| {
                allocator.free(e.path);
                allocator.free(e.owner);
                allocator.free(e.reason);
            }
            list.deinit(allocator);
        }

        var lines = std.mem.splitScalar(u8, text, '\n');
        var line_no: usize = 0;
        while (lines.next()) |raw| {
            line_no += 1;
            const line = std.mem.trimEnd(u8, raw, "\r");
            if (line.len == 0 or line[0] == '#') continue;

            var fields: [5][]const u8 = undefined;
            var count: usize = 0;
            var it = std.mem.splitScalar(u8, line, '\t');
            while (it.next()) |field| : (count += 1) {
                if (count == fields.len) return fail(diag, line_no, "more than five TAB-separated fields");
                fields[count] = field;
            }
            if (count != fields.len) {
                return fail(diag, line_no, "expected five TAB-separated fields: path, max_object_globals, max_wrapper_cache_entries, owner, reason");
            }

            const path = std.mem.trim(u8, fields[0], " ");
            const owner = std.mem.trim(u8, fields[3], " ");
            const reason = std.mem.trim(u8, fields[4], " ");
            if (path.len == 0) return fail(diag, line_no, "path is empty");
            if (owner.len == 0) return fail(diag, line_no, "owner is empty");
            if (reason.len == 0) return fail(diag, line_no, "reason is empty");

            const max_obj = std.fmt.parseInt(u64, std.mem.trim(u8, fields[1], " "), 10) catch {
                return fail(diag, line_no, "max_object_globals must be an unsigned integer");
            };
            const max_wc = std.fmt.parseInt(u64, std.mem.trim(u8, fields[2], " "), 10) catch {
                return fail(diag, line_no, "max_wrapper_cache_entries must be an unsigned integer");
            };

            for (list.items) |existing| {
                if (std.mem.eql(u8, existing.path, path)) {
                    return fail(diag, line_no, "duplicate path in handle baseline");
                }
            }

            const owned_path = try allocator.dupe(u8, path);
            errdefer allocator.free(owned_path);
            const owned_owner = try allocator.dupe(u8, owner);
            errdefer allocator.free(owned_owner);
            const owned_reason = try allocator.dupe(u8, reason);
            errdefer allocator.free(owned_reason);

            try list.append(allocator, .{
                .path = owned_path,
                .max_object_globals = max_obj,
                .max_wrapper_cache_entries = max_wc,
                .owner = owned_owner,
                .reason = owned_reason,
            });
        }

        return .{
            .allocator = allocator,
            .entries = try list.toOwnedSlice(allocator),
            .found = true,
        };
    }

    /// Load a baseline file from disk relative to cwd; one that does not
    /// exist is an error (a baseline named on the command line).
    pub fn load(allocator: Allocator, path: []const u8, diag: *ParseDiagnostic) !Baseline {
        const text = try host.cwd().readFileAlloc(host.io(), path, allocator, .limited(4 << 20));
        defer allocator.free(text);
        return parse(allocator, text, diag);
    }

    /// Load a baseline file from disk relative to cwd. Returns an empty
    /// baseline when the file does not exist (strict 0/0 limits).
    pub fn loadOptional(allocator: Allocator, path: []const u8, diag: *ParseDiagnostic) !Baseline {
        const text = host.cwd().readFileAlloc(host.io(), path, allocator, .limited(4 << 20)) catch |err| switch (err) {
            error.FileNotFound => return Baseline.empty(allocator),
            else => return err,
        };
        defer allocator.free(text);
        return parse(allocator, text, diag);
    }

    pub fn limitsFor(self: *const Baseline, path: []const u8) Limits {
        for (self.entries) |e| {
            if (std.mem.eql(u8, e.path, path)) {
                return .{
                    .max_object_globals = e.max_object_globals,
                    .max_wrapper_cache_entries = e.max_wrapper_cache_entries,
                };
            }
        }
        return .{};
    }

    pub fn check(self: *const Baseline, path: []const u8, before: Snapshot, after: Snapshot) CheckResult {
        const delta = Snapshot.diff(before, after);
        const limits = self.limitsFor(path);
        return .{
            .leaked = delta.exceeds(limits.max_object_globals, limits.max_wrapper_cache_entries),
            .delta = delta,
            .limits = limits,
        };
    }
};

fn fail(diag: *ParseDiagnostic, line: usize, reason: []const u8) ParseError {
    diag.* = .{ .line = line, .reason = reason };
    return error.InvalidBaseline;
}

/// Format a clear, machine-scannable diagnostic line for a file whose handle
/// delta exceeded its baseline. `kept_pages`: the pages the back/forward
/// cache kept at the reading (wpt_browser.zig Settle.kept_pages), last on
/// the line so the deltas parse as before.
pub fn writeDiagnostic(w: *std.Io.Writer, path: []const u8, result: CheckResult, kept_pages: usize) std.Io.Writer.Error!void {
    try w.print(
        "handle leak: {s}: live_object_globals {s}{d} (max {d}), wrapper_cache_entries {s}{d} (max {d}), global_handle_bytes {s}{d}, node_wrappers {s}{d}, bfcache pages {d}",
        .{
            path,
            signPrefix(result.delta.object_globals),
            result.delta.object_globals,
            result.limits.max_object_globals,
            signPrefix(result.delta.wrapper_cache_entries),
            result.delta.wrapper_cache_entries,
            result.limits.max_wrapper_cache_entries,
            signPrefix(result.delta.global_handle_bytes),
            result.delta.global_handle_bytes,
            signPrefix(result.delta.node_wrappers),
            result.delta.node_wrappers,
            kept_pages,
        },
    );
}

fn signPrefix(v: i64) []const u8 {
    return if (v > 0) "+" else "";
}

/// The most entries tools/wpt_handle_leaks_baseline.txt may hold: 0 since
/// 2026-11-29 - lane gate2's 77 settled holders (the integrator's ruling
/// 2026-11-27 10:31 PM ET, each with its owner queue item) less the 43 that
/// read 0 / 0 on main and on lane hsettle1's tip in six runs and in lane
/// hleakoac1's three, less the 10 lane hleakoac1's fix cleared (a discarded
/// global's rejected promises), plus the 3 COOP iframe-popup holders lane
/// webauthn1 measured on main and the base-side intermittent
/// coop-popup-opener-navigates, less the COOP family lane hleakoac1's batch
/// 2 cleared (pending body reads), less the last 20 lane hleakcss1's fix
/// cleared (an observable array's backing list held its values strongly);
/// the 5 cross-realm holders the gate was seeded with (522584dbe) were fixed
/// by lane rc10 (9bc5efd97). Every file is held to 0 / 0. The baseline is a
/// ratchet (tools/AGENTS.md "Known debt only goes down"): never raise this
/// without the integrator.
pub const max_baseline_entries = 0;

/// What marks a leak line (`writeDiagnostic`) in the bug-finding log.
pub const leak_line_marker = "handle leak: ";
/// What starts the run's summary line (`Tally.writeSummary`).
pub const summary_prefix = "handle gate: ";

/// Whether `line` is one file's leak line (`writeDiagnostic`'s text, after
/// whatever prefix the log puts before it).
pub fn isLeakLine(line: []const u8) bool {
    return leakPath(line) != null;
}

/// A leak line read back: its file and the deltas it printed.
pub const LeakLine = struct {
    path: []const u8,
    delta: Delta,
};

/// `writeDiagnostic`'s line read back (after whatever prefix the log puts
/// before it), or null when `line` is not one: wpt_build_compare re-applies
/// the tree's baseline to these deltas, whatever caps the runner had.
pub fn parseLeakLine(line: []const u8) ?LeakLine {
    const path = leakPath(line) orelse return null;
    return .{ .path = path, .delta = .{
        .object_globals = deltaAfter(line, ": live_object_globals ") orelse return null,
        .wrapper_cache_entries = deltaAfter(line, "wrapper_cache_entries ") orelse return null,
    } };
}

fn deltaAfter(line: []const u8, label: []const u8) ?i64 {
    const at = std.mem.indexOf(u8, line, label) orelse return null;
    var rest = line[at + label.len ..];
    if (rest.len > 0 and rest[0] == '+') rest = rest[1..];
    var end: usize = 0;
    if (end < rest.len and rest[end] == '-') end += 1;
    while (end < rest.len and std.ascii.isDigit(rest[end])) end += 1;
    return std.fmt.parseInt(i64, rest[0..end], 10) catch null;
}

/// The file a leak line names, or null when `line` is not one.
pub fn leakPath(line: []const u8) ?[]const u8 {
    const at = std.mem.indexOf(u8, line, leak_line_marker) orelse return null;
    const rest = line[at + leak_line_marker.len ..];
    const end = std.mem.indexOf(u8, rest, ": live_object_globals ") orelse return null;
    return rest[0..end];
}

/// Each OK file's check is a line of its own, printed as the file ends: a
/// leak line (`writeDiagnostic`), or one of these. wpt_build_compare holds
/// the run's OK files to them, so a runner process that dies mid-run - a
/// stall ends it, a crash kills it - loses no file it checked (its end
/// summary, `Tally.writeSummary`, it does lose).
pub const checked_line_marker = "handle checked: ";
/// An OK file whose handles could not be read (the engine gave no counters).
pub const unread_line_marker = "handle unread: ";
/// A file whose settle hit its bound before the closed page was gone (its
/// check line follows as usual): `handle unsettled: <path>: <why>`.
pub const unsettled_line_marker = "handle unsettled: ";

/// `kept_pages`: as for `writeDiagnostic`.
pub fn writeUnsettled(w: *std.Io.Writer, path: []const u8, pending_work: bool, extra_agents: u64, rounds: usize, kept_pages: usize) std.Io.Writer.Error!void {
    try w.print(unsettled_line_marker ++ "{s}: after {d} rounds the event loop {s} pending work and {d} agent(s) beyond the clean reading are alive; the back/forward cache keeps {d} page(s)", .{ path, rounds, if (pending_work) "has" else "has no", extra_agents, kept_pages });
}

/// The file an unsettled line names, or null.
pub fn unsettledPath(line: []const u8) ?[]const u8 {
    const at = std.mem.indexOf(u8, line, unsettled_line_marker) orelse return null;
    const rest = line[at + unsettled_line_marker.len ..];
    const end = std.mem.indexOf(u8, rest, ": after ") orelse return null;
    return rest[0..end];
}

pub fn writeChecked(w: *std.Io.Writer, path: []const u8) std.Io.Writer.Error!void {
    try w.print(checked_line_marker ++ "{s}", .{path});
}

pub fn writeUnread(w: *std.Io.Writer, path: []const u8) std.Io.Writer.Error!void {
    try w.print(unread_line_marker ++ "{s}", .{path});
}

fn pathAfter(line: []const u8, marker: []const u8) ?[]const u8 {
    const at = std.mem.indexOf(u8, line, marker) orelse return null;
    const path = std.mem.trim(u8, line[at + marker.len ..], " \t\r");
    return if (path.len == 0) null else path;
}

/// The file a clean check line names, or null.
pub fn checkedPath(line: []const u8) ?[]const u8 {
    return pathAfter(line, checked_line_marker);
}

/// The file an unread line names, or null.
pub fn unreadPath(line: []const u8) ?[]const u8 {
    return pathAfter(line, unread_line_marker);
}

/// One runner process's handle gate: what it checked, and the summary line it
/// prints when its files are done, for the log's reader (a check says how much
/// it compared: docs/lessons/testing-a-check-that-reads-a-list-filtered-for-
/// another-reader-cannot-see-what-the-filter-dropped.md). wpt_build_compare
/// reconciles the run's OK files with the per-file lines, which a process that
/// dies keeps; the summary is evidence beside them.
pub const Tally = struct {
    /// OK files whose handles were compared with the baseline.
    checked: usize = 0,
    /// Of those, the files over their cap (each has its leak line).
    leaks: usize = 0,
    /// OK files the gate could not read (the engine gave no counters).
    unread: usize = 0,
    /// The baseline the caps came from; empty when none was found, and every
    /// file is held to 0 / 0.
    baseline: []const u8 = "",
    baseline_entries: usize = 0,

    pub fn record(self: *Tally, result: CheckResult) void {
        self.checked += 1;
        if (result.leaked) self.leaks += 1;
    }

    pub fn writeSummary(self: Tally, w: *std.Io.Writer) std.Io.Writer.Error!void {
        try w.print(summary_prefix ++ "checked {d} file(s), {d} handle leak(s) over the baseline, {d} OK file(s) unread (no counters); ", .{ self.checked, self.leaks, self.unread });
        if (self.baseline.len == 0) {
            try w.writeAll("baseline none (every file held to 0 / 0)");
        } else try w.print("baseline {s} ({d} entries)", .{ self.baseline, self.baseline_entries });
    }

    /// The summary in `line` (after whatever prefix the log puts before it),
    /// or null when `line` is not one. Its `baseline` is `line`'s.
    pub fn parseSummary(line: []const u8) ?Tally {
        const at = std.mem.indexOf(u8, line, summary_prefix) orelse return null;
        var rest = line[at + summary_prefix.len ..];
        var t: Tally = .{};
        if (!literal(&rest, "checked ")) return null;
        t.checked = number(&rest) orelse return null;
        if (!literal(&rest, " file(s), ")) return null;
        t.leaks = number(&rest) orelse return null;
        if (!literal(&rest, " handle leak(s) over the baseline, ")) return null;
        t.unread = number(&rest) orelse return null;
        if (!literal(&rest, " OK file(s) unread (no counters); baseline ")) return null;
        if (std.mem.startsWith(u8, rest, "none")) return t;
        const open = std.mem.lastIndexOf(u8, rest, " (") orelse return null;
        t.baseline = rest[0..open];
        var tail = rest[open + 2 ..];
        t.baseline_entries = number(&tail) orelse return null;
        if (!literal(&tail, " entries)")) return null;
        return t;
    }

    fn literal(rest: *[]const u8, text: []const u8) bool {
        if (!std.mem.startsWith(u8, rest.*, text)) return false;
        rest.* = rest.*[text.len..];
        return true;
    }

    fn number(rest: *[]const u8) ?usize {
        const end = std.mem.indexOfNone(u8, rest.*, "0123456789") orelse rest.*.len;
        if (end == 0) return null;
        const n = std.fmt.parseInt(usize, rest.*[0..end], 10) catch return null;
        rest.* = rest.*[end..];
        return n;
    }
};

// ============================================================================
// Tests
// ============================================================================

const testing = std.testing;

test "extractSnapshot reads signed and unsigned V8 handle counters and ignores unrelated counters" {
    const Counter = struct { name: []const u8, value: i64 };
    const counters = [_]Counter{
        .{ .name = "full_gc_count", .value = 99 },
        .{ .name = "live_object_globals", .value = 12 },
        .{ .name = "wrapper_cache_entries", .value = 7 },
        .{ .name = "global_handle_bytes", .value = 1024 },
        .{ .name = "node_wrappers", .value = 3 },
    };
    const snap = extractSnapshot(&counters);
    try testing.expectEqual(@as(u64, 12), snap.live_object_globals);
    try testing.expectEqual(@as(u64, 7), snap.wrapper_cache_entries);
    try testing.expectEqual(@as(u64, 1024), snap.global_handle_bytes);
    try testing.expectEqual(@as(u64, 3), snap.node_wrappers);
}

test "Snapshot.diff computes positive, zero, and negative deltas" {
    const before: Snapshot = .{
        .live_object_globals = 20,
        .wrapper_cache_entries = 10,
        .global_handle_bytes = 2048,
        .node_wrappers = 5,
    };
    const after: Snapshot = .{
        .live_object_globals = 23,
        .wrapper_cache_entries = 10,
        .global_handle_bytes = 2000,
        .node_wrappers = 4,
    };
    const d = Snapshot.diff(before, after);
    try testing.expectEqual(@as(i64, 3), d.object_globals);
    try testing.expectEqual(@as(i64, 0), d.wrapper_cache_entries);
    try testing.expectEqual(@as(i64, -48), d.global_handle_bytes);
    try testing.expectEqual(@as(i64, -1), d.node_wrappers);
}

test "Baseline.check flags positive object_globals or wrapper_cache_entries and ignores template-only global_handle_bytes growth" {
    const text =
        "# comment line\n\n" ++
        "service-workers/router/rule.html\t2\t5\tlane-sw\tknown router condition holder\n";
    var diag: ParseDiagnostic = .{};
    var base = try Baseline.parse(testing.allocator, text, &diag);
    defer base.deinit();
    try testing.expectEqual(@as(usize, 1), base.entries.len);

    const before: Snapshot = .{ .live_object_globals = 10, .wrapper_cache_entries = 4, .global_handle_bytes = 512 };
    // Unlisted file with 0 object/wrapper delta even when lazy FunctionTemplate caching adds +64 global_handle_bytes -> clean
    try testing.expect(!base.check("dom/clean.html", before, .{ .live_object_globals = 10, .wrapper_cache_entries = 4, .global_handle_bytes = 576 }).leaked);
    // Unlisted file with negative delta -> clean
    try testing.expect(!base.check("dom/clean.html", before, .{ .live_object_globals = 8, .wrapper_cache_entries = 3, .global_handle_bytes = 480 }).leaked);
    // Unlisted file with +1 object global -> leaked
    try testing.expect(base.check("dom/leak.html", before, .{ .live_object_globals = 11, .wrapper_cache_entries = 4, .global_handle_bytes = 520 }).leaked);
    // Unlisted file with +1 wrapper cache entry -> leaked
    try testing.expect(base.check("dom/leak.html", before, .{ .live_object_globals = 10, .wrapper_cache_entries = 5, .global_handle_bytes = 520 }).leaked);

    // Baseline file within cap -> clean
    try testing.expect(!base.check("service-workers/router/rule.html", before, .{ .live_object_globals = 12, .wrapper_cache_entries = 9 }).leaked);
    // Baseline file exceeding object cap -> leaked
    try testing.expect(base.check("service-workers/router/rule.html", before, .{ .live_object_globals = 13, .wrapper_cache_entries = 9 }).leaked);
    // Baseline file exceeding wrapper cache cap -> leaked
    try testing.expect(base.check("service-workers/router/rule.html", before, .{ .live_object_globals = 12, .wrapper_cache_entries = 10 }).leaked);
}

test "Baseline.parse rejects malformed lines, missing owner/reason, bad integers, and duplicates" {
    var diag: ParseDiagnostic = .{};
    try testing.expectError(error.InvalidBaseline, Baseline.parse(testing.allocator, "only\tfour\tfields\there", &diag));
    try testing.expectEqual(@as(usize, 1), diag.line);

    try testing.expectError(error.InvalidBaseline, Baseline.parse(testing.allocator, "a.html\tnotnum\t0\towner\treason", &diag));
    try testing.expectError(error.InvalidBaseline, Baseline.parse(testing.allocator, "a.html\t0\t0\t\treason", &diag));
    try testing.expectError(error.InvalidBaseline, Baseline.parse(testing.allocator, "a.html\t0\t0\towner\t", &diag));
    try testing.expectError(error.InvalidBaseline, Baseline.parse(testing.allocator, "a.html\t0\t0\to1\tr1\na.html\t1\t8\to2\tr2", &diag));
    try testing.expectEqual(@as(usize, 2), diag.line);
}

test "writeDiagnostic emits a clear handle leak line" {
    var base = Baseline.empty(testing.allocator);
    defer base.deinit();
    const res = base.check(
        "service-workers/router.html",
        .{ .live_object_globals = 10, .wrapper_cache_entries = 4, .global_handle_bytes = 512, .node_wrappers = 2 },
        .{ .live_object_globals = 15, .wrapper_cache_entries = 6, .global_handle_bytes = 552, .node_wrappers = 2 },
    );
    try testing.expect(res.leaked);
    var buf: [512]u8 = undefined;
    var w: std.Io.Writer = .fixed(&buf);
    try writeDiagnostic(&w, "service-workers/router.html", res, 0);
    try testing.expectEqualStrings(
        "handle leak: service-workers/router.html: live_object_globals +5 (max 0), wrapper_cache_entries +2 (max 0), global_handle_bytes +40, node_wrappers 0, bfcache pages 0",
        w.buffered(),
    );
}

test "the settle's kept back/forward cache pages are on the leak and unsettled lines, and the lines still parse" {
    var base = Baseline.empty(testing.allocator);
    defer base.deinit();
    var buf: [512]u8 = undefined;
    var w: std.Io.Writer = .fixed(&buf);
    try writeDiagnostic(&w, "html/a.html", base.check("html/a.html", .{}, .{ .live_object_globals = 2, .wrapper_cache_entries = 9 }), 3);
    try testing.expect(std.mem.endsWith(u8, w.buffered(), ", bfcache pages 3"));
    const l = parseLeakLine(w.buffered()).?;
    try testing.expectEqualStrings("html/a.html", l.path);
    try testing.expectEqual(@as(i64, 2), l.delta.object_globals);
    try testing.expectEqual(@as(i64, 9), l.delta.wrapper_cache_entries);
    w = .fixed(&buf);
    try writeUnsettled(&w, "html/b.html", false, 1, 80, 2);
    try testing.expectEqualStrings(
        "handle unsettled: html/b.html: after 80 rounds the event loop has no pending work and 1 agent(s) beyond the clean reading are alive; the back/forward cache keeps 2 page(s)",
        w.buffered(),
    );
    try testing.expectEqualStrings("html/b.html", unsettledPath(w.buffered()).?);
}

test "checked-in tools/wpt_handle_leaks_baseline.txt exists and parses cleanly" {
    const text = try host.cwd().readFileAlloc(host.io(), default_baseline_path, testing.allocator, .limited(4 << 20));
    defer testing.allocator.free(text);
    var diag: ParseDiagnostic = .{};
    var base = try Baseline.parse(testing.allocator, text, &diag);
    defer base.deinit();
}

test "a run's summary line round-trips: what it checked, its leaks, the files it could not read, and the baseline it used" {
    var t: Tally = .{ .baseline = "tools/wpt_handle_leaks_baseline.txt", .baseline_entries = 5 };
    var base = Baseline.empty(testing.allocator);
    defer base.deinit();
    const before: Snapshot = .{ .live_object_globals = 10, .wrapper_cache_entries = 4 };
    t.record(base.check("dom/clean.html", before, before));
    t.record(base.check("dom/leak.html", before, .{ .live_object_globals = 11, .wrapper_cache_entries = 4 }));
    t.unread += 1;
    try testing.expectEqual(@as(usize, 2), t.checked);
    try testing.expectEqual(@as(usize, 1), t.leaks);

    var buf: [512]u8 = undefined;
    var w: std.Io.Writer = .fixed(&buf);
    try t.writeSummary(&w);
    try testing.expectEqualStrings(
        "handle gate: checked 2 file(s), 1 handle leak(s) over the baseline, 1 OK file(s) unread (no counters); baseline tools/wpt_handle_leaks_baseline.txt (5 entries)",
        w.buffered(),
    );
    const parsed = Tally.parseSummary("warning(handle): " ++ "handle gate: checked 2 file(s), 1 handle leak(s) over the baseline, 1 OK file(s) unread (no counters); baseline tools/wpt_handle_leaks_baseline.txt (5 entries)").?;
    try testing.expectEqual(@as(usize, 2), parsed.checked);
    try testing.expectEqual(@as(usize, 1), parsed.leaks);
    try testing.expectEqual(@as(usize, 1), parsed.unread);
    try testing.expectEqual(@as(usize, 5), parsed.baseline_entries);
    try testing.expectEqualStrings("tools/wpt_handle_leaks_baseline.txt", parsed.baseline);

    // A run that found no baseline says so: every file is held to 0 / 0.
    const none: Tally = .{};
    w = .fixed(&buf);
    try none.writeSummary(&w);
    try testing.expect(std.mem.endsWith(u8, w.buffered(), "; baseline none (every file held to 0 / 0)"));
    try testing.expectEqual(@as(usize, 0), Tally.parseSummary(w.buffered()).?.checked);

    // Lines that are not the summary are not read as one.
    try testing.expect(Tally.parseSummary("handle leak: dom/a.html: live_object_globals +1 (max 0)") == null);
    try testing.expect(Tally.parseSummary("handle gate: checked many file(s)") == null);
}

test "a leak line is one handle leak: the diagnostic's own text, never a heap leak or the summary" {
    try testing.expect(isLeakLine("warning(handle): handle leak: dom/a.html: live_object_globals +1 (max 0), wrapper_cache_entries 0 (max 0), global_handle_bytes +8, node_wrappers 0"));
    try testing.expect(!isLeakLine("warning(heap): heap leak: 3 State block(s) and 3 Instance slot(s) alive at the Browser's end"));
    try testing.expect(!isLeakLine("handle gate: checked 2 file(s), 1 handle leak(s) over the baseline, 0 OK file(s) unread (no counters); baseline none (every file held to 0 / 0)"));
}

test "the checked-in handle baseline only goes down: at most max_baseline_entries entries (none since 2026-11-29)" {
    // tools/wpt_handle_leaks_baseline.txt is a ratchet (tools/AGENTS.md "Known
    // debt only goes down"): a lane removes the entries it fixes, and this
    // cap follows them down. Raising it needs the integrator's OK.
    const text = try host.cwd().readFileAlloc(host.io(), default_baseline_path, testing.allocator, .limited(4 << 20));
    defer testing.allocator.free(text);
    var diag: ParseDiagnostic = .{};
    var base = try Baseline.parse(testing.allocator, text, &diag);
    defer base.deinit();
    try testing.expect(base.entries.len <= max_baseline_entries);
}

test "each OK file's check line round-trips its path: clean, unread, or a leak" {
    var buf: [256]u8 = undefined;
    var w: std.Io.Writer = .fixed(&buf);
    try writeChecked(&w, "dom/nodes/a.html");
    try testing.expectEqualStrings("dom/nodes/a.html", checkedPath(w.buffered()).?);
    try testing.expect(unreadPath(w.buffered()) == null);
    w = .fixed(&buf);
    try writeUnread(&w, "dom/nodes/b.html");
    try testing.expectEqualStrings("dom/nodes/b.html", unreadPath(w.buffered()).?);
    try testing.expect(checkedPath(w.buffered()) == null);
    var base = Baseline.empty(testing.allocator);
    defer base.deinit();
    w = .fixed(&buf);
    try writeDiagnostic(&w, "dom/nodes/c.html", base.check("dom/nodes/c.html", .{}, .{ .live_object_globals = 1 }), 0);
    try testing.expectEqualStrings("dom/nodes/c.html", leakPath(w.buffered()).?);
    w = .fixed(&buf);
    try writeUnsettled(&w, "dom/nodes/d.any.worker.html", true, 1, 80, 0);
    try testing.expectEqualStrings("dom/nodes/d.any.worker.html", unsettledPath(w.buffered()).?);
    try testing.expect(checkedPath(w.buffered()) == null);
    // The run's summary is none of them.
    try testing.expect(checkedPath("handle gate: checked 2 file(s), 0 handle leak(s) over the baseline, 0 OK file(s) unread (no counters); baseline none (every file held to 0 / 0)") == null);
    // The settle's target: live agents, read with the handle counters.
    const Counter = struct { name: []const u8, value: i64 };
    try testing.expectEqual(@as(u64, 2), extractSnapshot(&[_]Counter{.{ .name = "live_agents", .value = 2 }}).live_agents);
}

test "a leak line's path and deltas parse back from writeDiagnostic's text" {
    var base = Baseline.empty(testing.allocator);
    defer base.deinit();
    var buf: [512]u8 = undefined;
    var w: std.Io.Writer = .fixed(&buf);
    try writeDiagnostic(&w, "html/bfcache/a.html", base.check("html/bfcache/a.html", .{ .live_object_globals = 10, .wrapper_cache_entries = 100 }, .{ .live_object_globals = 12, .wrapper_cache_entries = 186 }), 0);
    const l = parseLeakLine(w.buffered()).?;
    try testing.expectEqualStrings("html/bfcache/a.html", l.path);
    try testing.expectEqual(@as(i64, 2), l.delta.object_globals);
    try testing.expectEqual(@as(i64, 86), l.delta.wrapper_cache_entries);
    w = .fixed(&buf);
    try writeDiagnostic(&w, "dom/b.html", base.check("dom/b.html", .{ .wrapper_cache_entries = 5 }, .{ .live_object_globals = 1 }), 0);
    const m = parseLeakLine(w.buffered()).?;
    try testing.expectEqual(@as(i64, 1), m.delta.object_globals);
    try testing.expectEqual(@as(i64, -5), m.delta.wrapper_cache_entries);
    try testing.expect(parseLeakLine("handle checked: dom/b.html") == null);
}
