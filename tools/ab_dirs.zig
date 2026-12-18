//! The WPT files a lane's A/B must cover (lane abfast1, [ruling abfast1-3];
//! the user's decision of 2026-12-09 8:42 AM ET, "go 1+2": target a lane's
//! A/B by the paths it changes, the full worklist only for wide changes).
//! merge_gate derives them from the lane's diff and holds the A/B's list to
//! them; std only, beside the cost-row map it mirrors (tools/cost_rows.zig).
//!
//! The DIRECTORY MAP (tools/merge_gate_ab_dirs.txt, read at merge-base(tip,
//! main) as the cost-row map is): one line per path pattern,
//!
//!   <path pattern> TAB <worklist prefixes, comma-separated | * | - | none> TAB why
//!
//! with cost_rows.zig's `globMatch` for the pattern. For each changed path the
//! FIRST line it matches decides (`firstMatch`): `*` is the whole worklist
//! (wpt_ab --full), `-` the sample alone, `none` no A/B, and prefixes those
//! directories. A path no line matches needs no A/B.
//!
//! A targeted A/B's list (`requiredList`) is the union of the matched
//! prefixes' worklist files, the fixed 1-in-4 sample of the worklist
//! (`sample`: `awk 'NR%4==1'` over its non-comment lines) and the Crane
//! tests the lane's tests/wpt gitlink changes (`Plan.crane`). The gitlink is
//! read through the submodule when merge_gate can (`plan`'s `wpt`): a changed
//! Crane test is listed itself, a changed Crane support file lists every
//! Crane test, and any other changed WPT file - an update of the upstream
//! tree - is the whole worklist; a gitlink merge_gate cannot read falls to
//! the map's own `tests/wpt` line.

const std = @import("std");
const cost_rows = @import("cost_rows.zig");
const Allocator = std.mem.Allocator;
const mem = std.mem;

pub const globMatch = cost_rows.globMatch;
pub const Problem = cost_rows.Problem;

/// The tests/wpt gitlink, as `git diff --name-only` names it.
pub const gitlink = "tests/wpt";
/// Crane's own tests in the WPT tree (lane cwl1: they join the worklist).
pub const crane_dir = "crane";
/// How the 1-in-4 sample takes the worklist: every `sample_every`th line,
/// from the first.
pub const sample_every = 4;

/// What a line asks of the A/B.
pub const Reach = union(enum) {
    /// `*`: the whole worklist.
    wide,
    /// `-`: the runner links it and no directory is its own: the sample.
    sample,
    /// `none`: no runner on the A/B hosts links it.
    none,
    /// The worklist files under these prefixes, and the sample.
    dirs: []const []const u8,
};

/// One line of the map.
pub const Line = struct {
    line_no: usize,
    pattern: []const u8,
    reach: Reach,
    why: []const u8,
};

pub const Map = struct { lines: []const Line };

pub fn parseMap(arena: Allocator, text: []const u8, problem: *Problem) (Allocator.Error || error{BadLine})!Map {
    var lines: std.ArrayList(Line) = .empty;
    var it = mem.splitScalar(u8, text, '\n');
    var n: usize = 0;
    while (it.next()) |raw| {
        n += 1;
        const l = mem.trimEnd(u8, raw, " \r");
        if (l.len == 0 or l[0] == '#') continue;
        var fields = mem.splitScalar(u8, l, '\t');
        const pattern = mem.trim(u8, fields.next().?, " ");
        const reach_text = mem.trim(u8, fields.next() orelse "", " ");
        const why = mem.trim(u8, fields.rest(), " ");
        if (pattern.len == 0 or reach_text.len == 0) {
            problem.* = .{ .line_no = n, .text = "not <path pattern> TAB <worklist prefixes, or * - none> TAB why" };
            return error.BadLine;
        }
        const reach: Reach = if (mem.eql(u8, reach_text, "*"))
            .wide
        else if (mem.eql(u8, reach_text, "-"))
            .sample
        else if (mem.eql(u8, reach_text, "none"))
            .none
        else blk: {
            var dirs: std.ArrayList([]const u8) = .empty;
            var d = mem.splitScalar(u8, reach_text, ',');
            while (d.next()) |one| {
                const t = mem.trim(u8, one, " ");
                if (badPrefix(t)) {
                    problem.* = .{ .line_no = n, .text = "an empty prefix, a pattern, an absolute path, or * - none beside prefixes (a special value is a line's only reach)" };
                    return error.BadLine;
                }
                try dirs.append(arena, mem.trimEnd(u8, t, "/"));
            }
            break :blk .{ .dirs = dirs.items };
        };
        try lines.append(arena, .{ .line_no = n, .pattern = pattern, .reach = reach, .why = why });
    }
    return .{ .lines = lines.items };
}

/// A prefix names a worklist directory by its relative path: not empty, not
/// absolute, no pattern characters, not a special value.
fn badPrefix(t: []const u8) bool {
    if (t.len == 0 or t[0] == '/') return true;
    if (mem.eql(u8, t, "-") or mem.eql(u8, t, "none")) return true;
    return mem.indexOfAny(u8, t, "*?[]{} \t") != null;
}

/// The first line of `map` that `path` matches.
pub fn firstMatch(map: Map, path: []const u8) ?*const Line {
    for (map.lines) |*l| if (globMatch(l.pattern, path)) return l;
    return null;
}

/// A changed path and what decided it: a line of the map, or (line 0) the
/// submodule's own change.
pub const Hit = struct {
    path: []const u8,
    line_no: usize,
    pattern: []const u8,
    reach: Reach,
};

/// What a lane's paths need.
pub const Plan = struct {
    hits: []const Hit,
    /// A WIDE hit: the whole worklist.
    wide: bool,
    /// When not `wide`: the prefixes, sorted, each once.
    dirs: []const []const u8,
    /// The changed WPT files under crane/ (paths in the WPT tree).
    crane: []const []const u8,

    /// Whether the lane needs an A/B at all: a hit that is not `none`, or a
    /// changed Crane test.
    pub fn required(p: Plan) bool {
        if (p.crane.len > 0) return true;
        for (p.hits) |h| if (h.reach != .none) return true;
        return false;
    }
};

/// The plan for the lane's changed `paths`. `wpt`: the paths the tests/wpt
/// gitlink's move changes inside the submodule, when it moved and merge_gate
/// could read both ends; null when it could not (or did not move).
pub fn plan(arena: Allocator, map: Map, paths: []const []const u8, wpt: ?[]const []const u8) Allocator.Error!Plan {
    var hits: std.ArrayList(Hit) = .empty;
    var dirs: std.ArrayList([]const u8) = .empty;
    var crane: std.ArrayList([]const u8) = .empty;
    var wide = false;
    for (paths) |p| {
        // A gitlink merge_gate could read is its files, below.
        if (wpt != null and mem.eql(u8, p, gitlink)) continue;
        const line = firstMatch(map, p) orelse continue;
        try hits.append(arena, .{ .path = p, .line_no = line.line_no, .pattern = line.pattern, .reach = line.reach });
        switch (line.reach) {
            .wide => wide = true,
            .sample, .none => {},
            .dirs => |ds| for (ds) |d| try dirs.append(arena, d),
        }
    }
    if (wpt) |changed| for (changed) |p| {
        if (under(p, crane_dir)) {
            try crane.append(arena, p);
            continue;
        }
        // An upstream file: the tree every test is served from moved.
        try hits.append(arena, .{ .path = p, .line_no = 0, .pattern = gitlink ++ " (an upstream WPT file)", .reach = .wide });
        wide = true;
    };
    const sorted: []const []const u8 = if (wide) &.{} else try sortUnique(arena, dirs.items);
    return .{ .hits = hits.items, .wide = wide, .dirs = sorted, .crane = crane.items };
}

/// `paths` sorted, each once.
pub fn sortUnique(arena: Allocator, paths: []const []const u8) Allocator.Error![]const []const u8 {
    const out = try arena.dupe([]const u8, paths);
    mem.sort([]const u8, out, {}, struct {
        fn lt(_: void, a: []const u8, b: []const u8) bool {
            return mem.order(u8, a, b) == .lt;
        }
    }.lt);
    var n: usize = 0;
    for (out) |p| {
        if (n > 0 and mem.eql(u8, out[n - 1], p)) continue;
        out[n] = p;
        n += 1;
    }
    return out[0..n];
}

/// Whether `path` is under the directory `prefix` ("url" does not take
/// "urlpattern/"; tests/wpt_runner/ab.zig `under`).
pub fn under(path: []const u8, prefix: []const u8) bool {
    const p = mem.trimEnd(u8, mem.trimStart(u8, prefix, "/"), "/");
    if (p.len == 0) return false;
    return mem.startsWith(u8, path, p) and path.len > p.len and path[p.len] == '/';
}

/// The worklist's paths: every line that is not empty or a comment, trimmed
/// (tests/wpt_runner/ab.zig `worklistPaths`).
pub fn worklistPaths(arena: Allocator, text: []const u8) Allocator.Error![]const []const u8 {
    var out: std.ArrayList([]const u8) = .empty;
    var lines = mem.splitScalar(u8, text, '\n');
    while (lines.next()) |raw| {
        const line = mem.trim(u8, raw, " \t\r");
        if (line.len == 0 or line[0] == '#') continue;
        try out.append(arena, line);
    }
    return out.items;
}

/// The 1-in-4 sample: every `sample_every`th path of the worklist, from the
/// first (the lanes' `awk 'NR%4==1'`).
pub fn sample(arena: Allocator, worklist: []const []const u8) Allocator.Error![]const []const u8 {
    var out: std.ArrayList([]const u8) = .empty;
    var i: usize = 0;
    while (i < worklist.len) : (i += sample_every) try out.append(arena, worklist[i]);
    return out.items;
}

/// The worklist files the plan requires, sorted, each once: the whole
/// worklist for a wide plan; otherwise the files under its prefixes, the
/// sample, and its Crane changes (a listed test itself; any other Crane file,
/// every Crane test). Empty when no A/B is required.
pub fn requiredList(arena: Allocator, p: Plan, worklist: []const []const u8) Allocator.Error![]const []const u8 {
    if (!p.required()) return &.{};
    if (p.wide) return sortUnique(arena, worklist);
    var out: std.ArrayList([]const u8) = .empty;
    try out.appendSlice(arena, try reachedFiles(arena, p.dirs, p.crane, worklist));
    try out.appendSlice(arena, try sample(arena, worklist));
    return sortUnique(arena, out.items);
}

/// The worklist files a lane's own areas reach, sorted, each once: the
/// files under `dirs`, and its Crane changes `crane` (a listed test itself;
/// any other Crane file, every Crane test) - a targeted list without the
/// sample. merge_gate holds an A/B to these at the lane's tip and to the
/// sample at the A/B's own tip (lane mgpair1, GitHub #600).
pub fn reachedFiles(arena: Allocator, dirs: []const []const u8, crane: []const []const u8, worklist: []const []const u8) Allocator.Error![]const []const u8 {
    var listed: std.StringHashMapUnmanaged(void) = .empty;
    for (worklist) |w| try listed.put(arena, w, {});
    var all_dirs: std.ArrayList([]const u8) = .empty;
    try all_dirs.appendSlice(arena, dirs);
    var out: std.ArrayList([]const u8) = .empty;
    for (crane) |c| {
        // A listed Crane test is run itself; any other Crane file (a helper
        // page, a support script) may be any Crane test's: all of them.
        if (listed.contains(c)) try out.append(arena, c) else try all_dirs.append(arena, crane_dir);
    }
    for (worklist) |w| for (all_dirs.items) |d| if (under(w, d)) {
        try out.append(arena, w);
        break;
    };
    return sortUnique(arena, out.items);
}

/// The worklist's directories no targeted line reaches - its top level, and
/// the second level of each of `deep` (a file directly in one of those is
/// its top level's) - sorted: files only a WIDE A/B or the sample would ever
/// run. A line reaches a directory when one of its prefixes is that
/// directory, an ancestor of it or a directory under it. crane/ is not
/// asked: a lane's own Crane tests reach the list through the gitlink.
pub const deep = [_][]const u8{ "html", "css", "dom" };

pub fn unreached(arena: Allocator, map: Map, worklist: []const []const u8) Allocator.Error![]const []const u8 {
    var out: std.ArrayList([]const u8) = .empty;
    for (worklist) |w| {
        const d = directoryOf(w) orelse continue;
        if (mem.eql(u8, d, crane_dir) or reached(map, d)) continue;
        try out.append(arena, d);
    }
    return sortUnique(arena, out.items);
}

/// The directory `unreached` asks about for a worklist path: its top level,
/// or its second level under one of `deep`; null for a file at the top.
fn directoryOf(path: []const u8) ?[]const u8 {
    const first = mem.indexOfScalar(u8, path, '/') orelse return null;
    const top = path[0..first];
    for (deep) |d| if (mem.eql(u8, top, d)) {
        const second = mem.indexOfScalarPos(u8, path, first + 1, '/') orelse return top;
        return path[0..second];
    };
    return top;
}

/// Whether a targeted line's prefix is `dir`, an ancestor of it or under it.
fn reached(map: Map, dir: []const u8) bool {
    for (map.lines) |l| switch (l.reach) {
        .dirs => |ds| for (ds) |p| {
            if (mem.eql(u8, p, dir) or under(dir, p) or under(p, dir)) return true;
        },
        else => {},
    };
    return false;
}

/// A prefix a line names that holds no worklist file: a typo, or a suite
/// that left the worklist.
pub const DeadPrefix = struct { line_no: usize, prefix: []const u8 };

pub fn deadPrefixes(arena: Allocator, map: Map, worklist: []const []const u8) Allocator.Error![]const DeadPrefix {
    var out: std.ArrayList(DeadPrefix) = .empty;
    for (map.lines) |l| switch (l.reach) {
        .dirs => |ds| for (ds) |p| {
            const holds = for (worklist) |w| {
                if (under(w, p)) break true;
            } else false;
            if (!holds) try out.append(arena, .{ .line_no = l.line_no, .prefix = p });
        },
        else => {},
    };
    return out.items;
}

// ---------------------------------------------------------------------------
// Tests.

const testing = std.testing;

const sample_map = "# a comment\n" ++
    "\n" ++
    "tests/wpt_runner/**/*_test.zig\tnone\tthe runner's unit tests\n" ++
    "tests/wpt_runner/**\t*\tthe runner\n" ++
    "src/platform/adapters/darwin/**\tnone\tnever built on the A/B hosts\n" ++
    "src/dom/node_*.zig\t*\tnodes\n" ++
    "src/dom/xpath/**\tdomxpath\tXPath\n" ++
    "src/dom/style/**\tcss, dom/nodes ,html/semantics/selectors\tthe cascade\n" ++
    "src/devtools/**\t-\tno directory of its own\n" ++
    "src/fetch/**\tfetch,xhr\trequests\n" ++
    "src/xhr/**\txhr,cors\tXHR\n" ++
    "tests/wpt\t*\tthe served tree\n" ++
    "src/**\t*\tunknown reach\n";

const sample_worklist =
    \\# the 0.1 worklist
    \\cors/a.htm
    \\crane/x1-a.html
    \\crane/x1-b.any.js
    \\css/css-color/a.html
    \\css/selectors/b.html
    \\dom/nodes/c.html
    \\domxpath/d.html
    \\fetch/api/e.any.js
    \\html/semantics/forms/f.html
    \\html/semantics/selectors/g.html
    \\html/syntax/h.html
    \\xhr/i.htm
    \\
;

test "the map: lines in order, the four reaches, prefixes trimmed" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var problem: Problem = .{};
    const map = try parseMap(arena.allocator(), sample_map, &problem);
    try testing.expectEqual(@as(usize, 11), map.lines.len);
    try testing.expect(map.lines[0].reach == .none);
    try testing.expectEqual(@as(usize, 3), map.lines[0].line_no);
    try testing.expect(map.lines[1].reach == .wide);
    try testing.expect(map.lines[6].reach == .sample);
    const style = map.lines[5].reach.dirs;
    try testing.expectEqual(@as(usize, 3), style.len);
    try testing.expectEqualStrings("dom/nodes", style[1]);
    try testing.expectEqualStrings("html/semantics/selectors", style[2]);
    try testing.expectEqualStrings("the cascade", map.lines[5].why);
}

test "the map: a line with no reach, an empty prefix or a special value beside prefixes is refused with its number" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var problem: Problem = .{};
    try testing.expectError(error.BadLine, parseMap(a, "src/a/**\t*\twhy\nsrc/b/**\n", &problem));
    try testing.expectEqual(@as(usize, 2), problem.line_no);
    try testing.expectError(error.BadLine, parseMap(a, "src/a/**\tfetch,,xhr\twhy\n", &problem));
    try testing.expectEqual(@as(usize, 1), problem.line_no);
    try testing.expectError(error.BadLine, parseMap(a, "# c\nsrc/a/**\tfetch,*\twhy\n", &problem));
    try testing.expectEqual(@as(usize, 2), problem.line_no);
    try testing.expectError(error.BadLine, parseMap(a, "src/a/**\tnone,xhr\twhy\n", &problem));
    // A prefix names a directory: not a pattern, not absolute.
    try testing.expectError(error.BadLine, parseMap(a, "src/a/**\tcss/*\twhy\n", &problem));
    try testing.expectError(error.BadLine, parseMap(a, "src/a/**\t/css\twhy\n", &problem));
}

test "first match wins: a specific line before a general one decides" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var problem: Problem = .{};
    const map = try parseMap(arena.allocator(), sample_map, &problem);
    // The runner's unit test: none, before the runner's WIDE line.
    try testing.expect(firstMatch(map, "tests/wpt_runner/ar3_command_lifetime_test.zig").?.reach == .none);
    try testing.expect(firstMatch(map, "tests/wpt_runner/main.zig").?.reach == .wide);
    try testing.expectEqualStrings("src/dom/xpath/**", firstMatch(map, "src/dom/xpath/evaluate.zig").?.pattern);
    try testing.expect(firstMatch(map, "src/platform/adapters/darwin/fonts.zig").?.reach == .none);
    // A source file no line names: the catch-all's WIDE.
    try testing.expect(firstMatch(map, "src/newthing/root.zig").?.reach == .wide);
    try testing.expect(firstMatch(map, "docs/lessons/x.md") == null);
    try testing.expect(firstMatch(map, "tests/dom/node_test.zig") == null);
}

test "a plan: the union of the hits' prefixes, sorted and once; a wide hit is the whole worklist; none and no hit need no A/B" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var problem: Problem = .{};
    const map = try parseMap(a, sample_map, &problem);

    const fetch = try plan(a, map, &.{ "src/xhr/send.zig", "src/fetch/main.zig", "docs/x.md", "tests/fetch/a_test.zig" }, null);
    try testing.expect(fetch.required());
    try testing.expect(!fetch.wide);
    try testing.expectEqual(@as(usize, 2), fetch.hits.len);
    try testing.expectEqual(@as(usize, 3), fetch.dirs.len);
    try testing.expectEqualStrings("cors", fetch.dirs[0]);
    try testing.expectEqualStrings("fetch", fetch.dirs[1]);
    try testing.expectEqualStrings("xhr", fetch.dirs[2]);

    const wide = try plan(a, map, &.{ "src/xhr/send.zig", "src/dom/node_base.zig" }, null);
    try testing.expect(wide.required());
    try testing.expect(wide.wide);
    try testing.expectEqual(@as(usize, 0), wide.dirs.len);

    // The sample alone.
    const devtools = try plan(a, map, &.{"src/devtools/server.zig"}, null);
    try testing.expect(devtools.required());
    try testing.expect(!devtools.wide);
    try testing.expectEqual(@as(usize, 0), devtools.dirs.len);

    // Nothing a runner on the A/B hosts reads.
    const none = try plan(a, map, &.{ "src/platform/adapters/darwin/fonts.zig", "tests/wpt_runner/ar3_command_lifetime_test.zig", "docs/x.md" }, null);
    try testing.expect(!none.required());
    try testing.expectEqual(@as(usize, 2), none.hits.len);
    try testing.expect(!(try plan(a, map, &.{"docs/x.md"}, null)).required());
}

test "the gitlink: unread is the map's tests/wpt line; read, a Crane test is listed itself and an upstream file is the whole worklist" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var problem: Problem = .{};
    const map = try parseMap(a, sample_map, &problem);

    const unread = try plan(a, map, &.{ "tests/wpt", "src/xhr/send.zig" }, null);
    try testing.expect(unread.wide);

    const crane = try plan(a, map, &.{ "tests/wpt", "src/xhr/send.zig" }, &.{ "crane/x1-a.html", "crane/resources/x1-helper.js" });
    try testing.expect(!crane.wide);
    try testing.expect(crane.required());
    try testing.expectEqual(@as(usize, 2), crane.crane.len);
    try testing.expectEqualStrings("crane/x1-a.html", crane.crane[0]);

    // A Crane test alone needs an A/B.
    const only = try plan(a, map, &.{"tests/wpt"}, &.{"crane/x1-b.any.js"});
    try testing.expect(only.required());
    try testing.expect(!only.wide);

    const upstream = try plan(a, map, &.{"tests/wpt"}, &.{ "crane/x1-a.html", "dom/nodes/c.html" });
    try testing.expect(upstream.wide);
    // The submodule's own hit names the file.
    var named = false;
    for (upstream.hits) |h| if (mem.eql(u8, h.path, "dom/nodes/c.html") and h.reach == .wide) {
        named = true;
    };
    try testing.expect(named);
}

test "the sample is the lanes' awk 'NR%4==1': every fourth worklist path from the first" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const wl = try worklistPaths(a, sample_worklist);
    try testing.expectEqual(@as(usize, 12), wl.len);
    const s = try sample(a, wl);
    try testing.expectEqual(@as(usize, 3), s.len);
    try testing.expectEqualStrings("cors/a.htm", s[0]);
    try testing.expectEqualStrings("css/selectors/b.html", s[1]);
    try testing.expectEqualStrings("html/semantics/forms/f.html", s[2]);
    try testing.expectEqual(@as(usize, 0), (try sample(a, &.{})).len);
}

test "the required list: the whole worklist when wide; else the prefixes' files, the sample and the Crane changes, sorted and once" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var problem: Problem = .{};
    const map = try parseMap(a, sample_map, &problem);
    const wl = try worklistPaths(a, sample_worklist);

    const wide = try requiredList(a, try plan(a, map, &.{"src/dom/node_base.zig"}, null), wl);
    try testing.expectEqual(wl.len, wide.len);

    // xhr: xhr/ and cors/, the sample (cors/a.htm, css/selectors/b.html,
    // html/semantics/forms/f.html), and the changed Crane test.
    const xhr = try requiredList(a, try plan(a, map, &.{ "src/xhr/send.zig", "tests/wpt" }, &.{"crane/x1-b.any.js"}), wl);
    const want = [_][]const u8{ "cors/a.htm", "crane/x1-b.any.js", "css/selectors/b.html", "html/semantics/forms/f.html", "xhr/i.htm" };
    try testing.expectEqual(want.len, xhr.len);
    for (want, xhr) |w, got| try testing.expectEqualStrings(w, got);

    // A changed Crane support file: every Crane test.
    const support = try requiredList(a, try plan(a, map, &.{"tests/wpt"}, &.{"crane/resources/x1-helper.js"}), wl);
    var cranes: usize = 0;
    for (support) |p| if (under(p, crane_dir)) {
        cranes += 1;
    };
    try testing.expectEqual(@as(usize, 2), cranes);

    // The sample alone, and nothing for a plan that needs no A/B.
    try testing.expectEqual(@as(usize, 3), (try requiredList(a, try plan(a, map, &.{"src/devtools/server.zig"}, null), wl)).len);
    try testing.expectEqual(@as(usize, 0), (try requiredList(a, try plan(a, map, &.{"docs/x.md"}, null), wl)).len);
}

test "coverage: a worklist directory no targeted line reaches, and a prefix that holds no worklist file" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var problem: Problem = .{};
    const map = try parseMap(a, sample_map ++ "src/zzz/**\tdom/ranges\ta typo's directory\n", &problem);
    const wl = try worklistPaths(a, sample_worklist);
    // Reached: cors, xhr, fetch, domxpath; css/css-color and css/selectors
    // through css's line (an ancestor); dom/nodes; html/semantics through
    // html/semantics/selectors (a directory under it). crane/ is reached
    // through the gitlink, not the map. Not reached: html/syntax.
    const left = try unreached(a, map, wl);
    const want = [_][]const u8{"html/syntax"};
    try testing.expectEqual(want.len, left.len);
    for (want, left) |w, got| try testing.expectEqualStrings(w, got);
    const dead = try deadPrefixes(a, map, wl);
    try testing.expectEqual(@as(usize, 1), dead.len);
    try testing.expectEqualStrings("dom/ranges", dead[0].prefix);
    try testing.expectEqual(@as(usize, 14), dead[0].line_no);
}

test "the committed map: it parses, every worklist directory is reached, every prefix holds a file, and an unnamed source file is WIDE" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const io = testing.io;
    // zig build test runs this suite in the repository's root, with both
    // files as inputs (build.zig addSuiteRuntimeInputs).
    const map_text = try std.Io.Dir.cwd().readFileAlloc(io, "tools/merge_gate_ab_dirs.txt", a, .limited(1 << 20));
    const wl_text = try std.Io.Dir.cwd().readFileAlloc(io, "tests/wpt_0_1_worklist.txt", a, .limited(16 << 20));
    var problem: Problem = .{};
    const map = parseMap(a, map_text, &problem) catch |err| {
        std.debug.print("tools/merge_gate_ab_dirs.txt:{d}: {s}\n", .{ problem.line_no, problem.text });
        return err;
    };
    const wl = try worklistPaths(a, wl_text);
    try testing.expect(wl.len > 0);
    const left = try unreached(a, map, wl);
    for (left) |d| std.debug.print("worklist directory no targeted line of tools/merge_gate_ab_dirs.txt reaches: {s}\n", .{d});
    try testing.expectEqual(@as(usize, 0), left.len);
    const dead = try deadPrefixes(a, map, wl);
    for (dead) |d| std.debug.print("tools/merge_gate_ab_dirs.txt:{d}: {s} holds no worklist file\n", .{ d.line_no, d.prefix });
    try testing.expectEqual(@as(usize, 0), dead.len);
    try testing.expect(firstMatch(map, "src/a_source_file_no_line_names.zig").?.reach == .wide);
    try testing.expect(firstMatch(map, "src/runtime/engines/v8/ffi.zig").?.reach == .wide);
    try testing.expect(firstMatch(map, "tests/wpt_runner/main.zig").?.reach == .wide);
    try testing.expect(firstMatch(map, "build.zig").?.reach == .wide);
    try testing.expect(firstMatch(map, gitlink).?.reach == .wide);
    try testing.expect(firstMatch(map, "docs/performance.md") == null);
    // Canvas ([ruling abfast1-11]): the canvas mixins' impls and the DOM's
    // canvas and Path2D files are the embedded-content area, not WIDE.
    for ([_][]const u8{ "src/webidl/impls/CanvasDrawImage.zig", "src/webidl/interfaces/CanvasImageData.zig", "src/dom/canvas_path.zig", "src/dom/canvas_2d.zig", "src/dom/path2d.zig" }) |p| {
        const reach = firstMatch(map, p).?.reach;
        try testing.expect(reach == .dirs);
        try testing.expectEqualStrings("html/semantics/embedded-content", reach.dirs[0]);
        try testing.expectEqualStrings("html/dom", reach.dirs[1]);
    }
}

test "the required list is the files the plan reaches and the sample, on the committed worklist and map (lane mgpair1: merge_gate takes the two apart)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const io = testing.io;
    // As the committed-map test: zig build test runs this suite in the
    // repository's root, with both files as inputs.
    const map_text = try std.Io.Dir.cwd().readFileAlloc(io, "tools/merge_gate_ab_dirs.txt", a, .limited(1 << 20));
    const wl_text = try std.Io.Dir.cwd().readFileAlloc(io, "tests/wpt_0_1_worklist.txt", a, .limited(16 << 20));
    var problem: Problem = .{};
    const map = try parseMap(a, map_text, &problem);
    const wl = try worklistPaths(a, wl_text);
    // A targeted path, two areas at once, a sample-only path, a changed
    // Crane test and a changed Crane support file.
    const crane_test = for (wl) |w| {
        if (under(w, crane_dir)) break w;
    } else return error.NoCraneTestInTheWorklist;
    const cases = [_]struct { paths: []const []const u8, wpt: ?[]const []const u8 }{
        .{ .paths = &.{"src/webidl/impls/CanvasDrawImage.zig"}, .wpt = null },
        .{ .paths = &.{ "src/webidl/impls/CanvasDrawImage.zig", "src/dom/xpath/evaluate.zig" }, .wpt = null },
        .{ .paths = &.{gitlink}, .wpt = &.{crane_test} },
        .{ .paths = &.{gitlink}, .wpt = &.{"crane/resources/mgpair1-helper.js"} },
    };
    for (cases) |c| {
        const p = try plan(a, map, c.paths, c.wpt);
        try testing.expect(!p.wide);
        const whole = try requiredList(a, p, wl);
        var parts: std.ArrayList([]const u8) = .empty;
        try parts.appendSlice(a, try reachedFiles(a, p.dirs, p.crane, wl));
        try parts.appendSlice(a, try sample(a, wl));
        const joined = try sortUnique(a, parts.items);
        try testing.expectEqual(whole.len, joined.len);
        for (whole, joined) |x, y| try testing.expectEqualStrings(x, y);
    }
}
