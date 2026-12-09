//! The rows and passes a lane's cost pair needs (lane costfast1, [ruling
//! costfast1-1]; the user's decision of 2026-12-09 7:41 AM ET: targeted and
//! adaptive lane cost checks). merge_gate derives them from the lane's diff
//! and holds the window to them; perf_bench checks that the suite and the map
//! agree. std only.
//!
//! The ROW MAP (tools/merge_gate_cost_rows.txt, read at merge-base(tip,
//! main) as the hot-path list was): one line per path pattern,
//!
//!   <path pattern> TAB <workload globs, comma-separated, or *> TAB why
//!
//! `**` any run of characters with `/`, `*` any run without, every other
//! character itself (`globMatch`). For each changed path the FIRST line it
//! matches decides; a path matching no line needs no pair. The pair must
//! cover the union of the matched lines' globs and the `baseline`; a `*` line
//! means the whole suite (`Plan`).
//!
//! The MEMORY LIST (tools/merge_gate_memory_paths.txt): `<path pattern> TAB
//! why` lines - a changed path matching any needs the memory pass (and the
//! pressure pass on demand) - and `@<call> TAB why` lines: a changed file
//! under src/ whose ADDED code makes the call needs it too ([ruling
//! costfast1-3]: a removed call makes nothing; a bare name matches as a whole
//! word, a `@cpp:` call only in C and C++ source), the
//! construction-change rule made mechanical (`callInDiff`).

const std = @import("std");
const Allocator = std.mem.Allocator;
const mem = std.mem;

/// The rows every required pair covers, whatever its paths: the harness's
/// own floor, the idle page's footprint, the growth of a chain of pages and
/// the three real-world-shaped loads - about 7 s a launch, and between them
/// they reach the parser, the DOM, style, script and the network.
pub const baseline = [_][]const u8{ "overhead.empty", "memory.idle-page", "memory.page-growth", "load.*" };

/// `pattern` against `s`: `**` is any run of characters, `/` included; `*`
/// any run without `/`; every other character is itself.
pub fn globMatch(pattern: []const u8, s: []const u8) bool {
    if (pattern.len == 0) return s.len == 0;
    if (mem.startsWith(u8, pattern, "**")) {
        const rest = pattern[2..];
        // "**/" also matches no directory at all.
        if (mem.startsWith(u8, rest, "/") and globMatch(rest[1..], s)) return true;
        var i: usize = 0;
        while (i <= s.len) : (i += 1) if (globMatch(rest, s[i..])) return true;
        return false;
    }
    if (pattern[0] == '*') {
        var i: usize = 0;
        while (i <= s.len) : (i += 1) {
            if (globMatch(pattern[1..], s[i..])) return true;
            if (i < s.len and s[i] == '/') return false;
        }
        return false;
    }
    if (s.len == 0 or s[0] != pattern[0]) return false;
    return globMatch(pattern[1..], s[1..]);
}

/// One line of the row map.
pub const Line = struct {
    line_no: usize,
    pattern: []const u8,
    /// The workload globs; empty when `wide`.
    globs: []const []const u8,
    /// `*`: the whole suite.
    wide: bool,
    why: []const u8,
};

pub const Map = struct { lines: []const Line };

/// Where a file does not parse.
pub const Problem = struct { line_no: usize = 0, text: []const u8 = "" };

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
        const globs_text = mem.trim(u8, fields.next() orelse "", " ");
        const why = mem.trim(u8, fields.rest(), " ");
        if (pattern.len == 0 or globs_text.len == 0) {
            problem.* = .{ .line_no = n, .text = "not <path pattern> TAB <workload globs, or *> TAB why" };
            return error.BadLine;
        }
        var globs: std.ArrayList([]const u8) = .empty;
        const wide = mem.eql(u8, globs_text, "*");
        if (!wide) {
            var g = mem.splitScalar(u8, globs_text, ',');
            while (g.next()) |one| {
                const t = mem.trim(u8, one, " ");
                if (t.len == 0 or mem.eql(u8, t, "*")) {
                    problem.* = .{ .line_no = n, .text = "an empty workload glob, or * beside others (the whole suite is a line's only glob)" };
                    return error.BadLine;
                }
                try globs.append(arena, t);
            }
        }
        try lines.append(arena, .{ .line_no = n, .pattern = pattern, .globs = globs.items, .wide = wide, .why = why });
    }
    return .{ .lines = lines.items };
}

/// The first line of `map` that `path` matches.
pub fn firstMatch(map: Map, path: []const u8) ?*const Line {
    for (map.lines) |*l| if (globMatch(l.pattern, path)) return l;
    return null;
}

/// A changed path and the line that decided it.
pub const Hit = struct { path: []const u8, line: *const Line };

/// What a lane's paths need.
pub const Plan = struct {
    hits: []const Hit,
    /// A `*` line matched: the whole suite.
    whole: bool,
    /// When not `whole`: the globs to cover, the baseline's included.
    globs: []const []const u8,

    /// Whether any path needs a pair.
    pub fn required(p: Plan) bool {
        return p.hits.len > 0;
    }
};

pub fn plan(arena: Allocator, map: Map, paths: []const []const u8) Allocator.Error!Plan {
    var hits: std.ArrayList(Hit) = .empty;
    var globs: std.ArrayList([]const u8) = .empty;
    var whole = false;
    for (paths) |p| {
        const line = firstMatch(map, p) orelse continue;
        try hits.append(arena, .{ .path = p, .line = line });
        if (line.wide) whole = true;
        for (line.globs) |g| try appendNew(arena, &globs, g);
    }
    if (whole) globs.clearRetainingCapacity();
    if (hits.items.len > 0 and !whole) for (baseline) |g| try appendNew(arena, &globs, g);
    return .{ .hits = hits.items, .whole = whole, .globs = globs.items };
}

fn appendNew(arena: Allocator, list: *std.ArrayList([]const u8), item: []const u8) Allocator.Error!void {
    for (list.items) |x| if (mem.eql(u8, x, item)) return;
    try list.append(arena, item);
}

/// One entry of the memory list: a path pattern, or (`call`) a call a diff
/// line names.
pub const Entry = struct {
    line_no: usize,
    text: []const u8,
    why: []const u8,
    /// A call only C and C++ source makes (`@cpp:<call>`): C++'s `new`.
    cpp_only: bool = false,
};

pub const MemoryList = struct {
    patterns: []const Entry,
    calls: []const Entry,
};

pub fn parseMemory(arena: Allocator, text: []const u8, problem: *Problem) (Allocator.Error || error{BadLine})!MemoryList {
    var patterns: std.ArrayList(Entry) = .empty;
    var calls: std.ArrayList(Entry) = .empty;
    var it = mem.splitScalar(u8, text, '\n');
    var n: usize = 0;
    while (it.next()) |raw| {
        n += 1;
        const l = mem.trimEnd(u8, raw, " \r");
        if (l.len == 0 or l[0] == '#') continue;
        const tab = mem.indexOfScalar(u8, l, '\t');
        const head = mem.trim(u8, if (tab) |t| l[0..t] else l, " ");
        const why = if (tab) |t| mem.trim(u8, l[t + 1 ..], " ") else "";
        if (head.len > 0 and head[0] == '@') {
            if (head.len == 1) {
                problem.* = .{ .line_no = n, .text = "an empty call: @<text> TAB why" };
                return error.BadLine;
            }
            const cpp = std.mem.startsWith(u8, head[1..], "cpp:");
            const call = if (cpp) head["@cpp:".len..] else head[1..];
            if (call.len == 0) {
                problem.* = .{ .line_no = n, .text = "an empty call: @[cpp:]<text> TAB why" };
                return error.BadLine;
            }
            try calls.append(arena, .{ .line_no = n, .text = call, .why = why, .cpp_only = cpp });
        } else if (head.len > 0) {
            try patterns.append(arena, .{ .line_no = n, .text = head, .why = why });
        } else {
            problem.* = .{ .line_no = n, .text = "not <path pattern> TAB why, or @<call> TAB why" };
            return error.BadLine;
        }
    }
    return .{ .patterns = patterns.items, .calls = calls.items };
}

/// The memory list's first pattern `path` matches.
pub fn memoryPattern(list: MemoryList, path: []const u8) ?*const Entry {
    for (list.patterns) |*e| if (globMatch(e.text, path)) return e;
    return null;
}

/// Whether rule (b) reads `path`'s diff: a file of Crane's own source, not a
/// test.
pub fn callRuleReads(path: []const u8) bool {
    if (!mem.startsWith(u8, path, "src/")) return false;
    if (mem.endsWith(u8, path, "_test.zig")) return false;
    for ([_][]const u8{ ".zig", ".cpp", ".cc", ".c", ".h", ".hpp", ".mm" }) |ext| if (mem.endsWith(u8, path, ext)) return true;
    return false;
}

/// A line of code without its `//` comment (Zig's and C++'s line comments).
pub fn codeOf(line: []const u8) []const u8 {
    // A `//` inside a string literal cuts the line there too: such a line can
    // only lose a call after the string, never gain one.
    return if (mem.indexOf(u8, line, "//")) |at| line[0..at] else line;
}

/// The first ADDED line of a unified diff whose code makes one of
/// the list's calls, and that call.
pub const CallHit = struct { line: []const u8, entry: *const Entry };

pub fn callInDiff(list: MemoryList, path: []const u8, diff: []const u8) ?CallHit {
    const cpp = isCpp(path);
    var it = mem.splitScalar(u8, diff, '\n');
    while (it.next()) |raw| {
        const l = mem.trimEnd(u8, raw, "\r");
        // Added lines only ([ruling costfast1-3]): a removed call makes nothing.
        if (l.len == 0 or l[0] != '+' or mem.startsWith(u8, l, "+++")) continue;
        const code = codeOf(l[1..]);
        for (list.calls) |*e| {
            if (e.cpp_only and !cpp) continue;
            if (namesCall(code, e.text)) return .{ .line = l, .entry = e };
        }
    }
    return null;
}

/// A C or C++ source file (C++'s `new` is a call there only).
fn isCpp(path: []const u8) bool {
    for ([_][]const u8{ ".cpp", ".cc", ".c", ".h", ".hpp", ".mm" }) |ext| if (mem.endsWith(u8, path, ext)) return true;
    return false;
}

/// Whether `code` names `call`: a call that is a bare name (`node_holds`,
/// `new`) as a whole word, any other (`.alloc(`, `ArrayList(`) as written.
fn namesCall(code: []const u8, call: []const u8) bool {
    const word = for (call) |c| {
        if (!(std.ascii.isAlphanumeric(c) or c == '_')) break false;
    } else true;
    var from: usize = 0;
    while (mem.indexOfPos(u8, code, from, call)) |at| {
        from = at + 1;
        if (!word) return true;
        const before_ok = at == 0 or !(std.ascii.isAlphanumeric(code[at - 1]) or code[at - 1] == '_');
        const end = at + call.len;
        const after_ok = end == code.len or !(std.ascii.isAlphanumeric(code[end]) or code[end] == '_');
        if (before_ok and after_ok) return true;
    }
    return false;
}

/// A page of the suite and its workloads.
pub const Page = struct { page: []const u8, workloads: []const []const u8 };

/// suite.json's pages (crane-perf-suite/1; other fields ignored).
pub fn parseSuite(arena: Allocator, json: []const u8) ![]const Page {
    const Suite = struct { pages: []const Page };
    const s = try std.json.parseFromSliceLeaky(Suite, arena, json, .{ .ignore_unknown_fields = true });
    return s.pages;
}

/// Whether `workload` is one `p` needs.
pub fn needsWorkload(p: Plan, workload: []const u8) bool {
    if (!p.required()) return false;
    if (p.whole) return true;
    for (p.globs) |g| if (globMatch(g, workload)) return true;
    return false;
}

/// The suite's workloads `p` needs, in the suite's order.
pub fn requiredWorkloads(arena: Allocator, p: Plan, pages: []const Page) Allocator.Error![]const []const u8 {
    var out: std.ArrayList([]const u8) = .empty;
    for (pages) |page| for (page.workloads) |w| if (needsWorkload(p, w)) try out.append(arena, w);
    return out.items;
}

/// The pages that hold a workload `p` needs, in the suite's order: what the
/// window runs (`--only`, comma-separated; every page when `p.whole`).
pub fn pagesFor(arena: Allocator, p: Plan, pages: []const Page) Allocator.Error![]const []const u8 {
    var out: std.ArrayList([]const u8) = .empty;
    for (pages) |page| for (page.workloads) |w| if (needsWorkload(p, w)) {
        try out.append(arena, page.page);
        break;
    };
    return out.items;
}

/// Of `required`, the workloads `measured` lacks.
pub fn missing(arena: Allocator, required: []const []const u8, measured: []const []const u8) Allocator.Error![]const []const u8 {
    var out: std.ArrayList([]const u8) = .empty;
    outer: for (required) |w| {
        for (measured) |m| if (mem.eql(u8, m, w)) continue :outer;
        try out.append(arena, w);
    }
    return out.items;
}

/// The suite's workloads that no targeted line (one with globs) and no
/// baseline glob names: rows only a whole-suite pair would ever measure.
pub fn unreached(arena: Allocator, map: Map, pages: []const Page) Allocator.Error![]const []const u8 {
    var out: std.ArrayList([]const u8) = .empty;
    for (pages) |page| for (page.workloads) |w| if (!namedByTargeted(map, w)) try out.append(arena, w);
    return out.items;
}

/// Whether a targeted line's glob or the baseline's names `workload`.
fn namedByTargeted(map: Map, workload: []const u8) bool {
    for (map.lines) |l| {
        if (l.wide) continue;
        for (l.globs) |g| if (globMatch(g, workload)) return true;
    }
    for (baseline) |g| if (globMatch(g, workload)) return true;
    return false;
}

// ---------------------------------------------------------------------------
// Tests.

const testing = std.testing;

test "globs: ** crosses directories, * does not, and **/ matches no directory too" {
    try testing.expect(globMatch("src/dom/**", "src/dom/node.zig"));
    try testing.expect(globMatch("src/dom/**", "src/dom/style/engine.zig"));
    try testing.expect(!globMatch("src/dom/**", "src/domx/a.zig"));
    try testing.expect(globMatch("src/platform/*.zig", "src/platform/root.zig"));
    try testing.expect(!globMatch("src/platform/*.zig", "src/platform/kit/root.zig"));
    try testing.expect(globMatch("**/*_build.zig", "src/platform/kit/curl/curl_build.zig"));
    try testing.expect(globMatch("**/*_build.zig", "engine_build.zig"));
    try testing.expect(globMatch("fetch.*", "fetch.loopback-small"));
    try testing.expect(!globMatch("fetch.*", "xhr.loopback-small"));
    try testing.expect(globMatch("load.*", "load.news"));
    try testing.expect(!globMatch("load.*", "fetch.loopback-small"));
}

const sample_map = "# a comment\n" ++
    "\n" ++
    "tests/perf/**\t*\tthe instrument\n" ++
    "src/platform/kit/curl/**\tfetch.*,xhr.*\tthe network\n" ++
    "**/*_build.zig\t*\tbuild flags\n" ++
    "src/dom/style/**\tstyle.*, dom.*\tthe cascade\n" ++
    "src/dom/**\tdom.*,events.*\tnodes\n" ++
    "src/fetch/**\tfetch.*\tfetch\n";

test "the map: lines in order, * is the whole suite, globs trimmed" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var problem: Problem = .{};
    const map = try parseMap(arena.allocator(), sample_map, &problem);
    try testing.expectEqual(@as(usize, 6), map.lines.len);
    try testing.expect(map.lines[0].wide);
    try testing.expectEqual(@as(usize, 3), map.lines[0].line_no);
    try testing.expectEqualStrings("src/platform/kit/curl/**", map.lines[1].pattern);
    try testing.expectEqual(@as(usize, 2), map.lines[1].globs.len);
    try testing.expectEqualStrings("xhr.*", map.lines[1].globs[1]);
    try testing.expectEqualStrings("dom.*", map.lines[3].globs[1]);
    try testing.expectEqualStrings("the cascade", map.lines[3].why);
}

test "the map: a line with no globs is refused with its number" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var problem: Problem = .{};
    try testing.expectError(error.BadLine, parseMap(arena.allocator(), "src/a/**\t*\twhy\nsrc/b/**\n", &problem));
    try testing.expectEqual(@as(usize, 2), problem.line_no);
    try testing.expectError(error.BadLine, parseMap(arena.allocator(), "src/a/**\tfetch.*,,xhr.*\twhy\n", &problem));
    try testing.expectEqual(@as(usize, 1), problem.line_no);
}

test "first match wins: a specific line before a general one decides" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var problem: Problem = .{};
    const map = try parseMap(arena.allocator(), sample_map, &problem);
    // curl's build file: curl's line, not the build files' wide one.
    try testing.expectEqualStrings("src/platform/kit/curl/**", firstMatch(map, "src/platform/kit/curl/curl_build.zig").?.pattern);
    try testing.expect(firstMatch(map, "src/runtime/engines/v8/engine_build.zig").?.wide);
    try testing.expectEqualStrings("src/dom/style/**", firstMatch(map, "src/dom/style/invalidation.zig").?.pattern);
    try testing.expectEqualStrings("src/dom/**", firstMatch(map, "src/dom/node.zig").?.pattern);
    try testing.expect(firstMatch(map, "docs/performance.md") == null);
}

test "a plan: the union of the hits' globs and the baseline; a wide hit is the whole suite; no hit, no pair" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var problem: Problem = .{};
    const map = try parseMap(a, sample_map, &problem);

    const curl = try plan(a, map, &.{ "src/platform/kit/curl/options.zig", "src/platform/kit/curl/curl_build.zig", "tests/fetch/dns1_test.zig", "docs/x.md" });
    try testing.expect(curl.required());
    try testing.expect(!curl.whole);
    try testing.expectEqual(@as(usize, 2), curl.hits.len);
    // fetch.*, xhr.* once each, then the baseline.
    try testing.expectEqual(@as(usize, 2 + baseline.len), curl.globs.len);
    try testing.expectEqualStrings("fetch.*", curl.globs[0]);
    try testing.expectEqualStrings("xhr.*", curl.globs[1]);
    try testing.expectEqualStrings("overhead.empty", curl.globs[2]);

    const style = try plan(a, map, &.{ "src/dom/style/invalidation.zig", "tests/perf/suite.json" });
    try testing.expect(style.whole);

    const none = try plan(a, map, &.{ "docs/performance.md", "src/devtools/server.zig" });
    try testing.expect(!none.required());
    try testing.expect(!none.whole);
    try testing.expectEqual(@as(usize, 0), none.globs.len);
}

const sample_memory = "# memory-relevant\n" ++
    "src/runtime/**\twrappers and the heap\n" ++
    "**/*cache*.zig\tcaches\n" ++
    "@.alloc(\tan allocation\n" ++
    "@.create(\tan object made\n" ++
    "@ArrayList(\ta growing list made\n" ++
    "@node_holds\ta node held for script\n" ++
    "@cpp:new\ta C++ object made\n";

test "the memory list: patterns and calls" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var problem: Problem = .{};
    const list = try parseMemory(arena.allocator(), sample_memory, &problem);
    try testing.expectEqual(@as(usize, 2), list.patterns.len);
    try testing.expectEqual(@as(usize, 5), list.calls.len);
    try testing.expectEqualStrings(".create(", list.calls[1].text);
    try testing.expect(!list.calls[1].cpp_only);
    try testing.expectEqualStrings("new", list.calls[4].text);
    try testing.expect(list.calls[4].cpp_only);
    try testing.expectEqualStrings("src/runtime/**", memoryPattern(list, "src/runtime/heap/root.zig").?.text);
    try testing.expectEqualStrings("**/*cache*.zig", memoryPattern(list, "src/selector/cache.zig").?.text);
    try testing.expect(memoryPattern(list, "src/css/parser.zig") == null);
    try testing.expectError(error.BadLine, parseMemory(arena.allocator(), "@\twhy\n", &problem));
}

test "rule (b) ([ruling costfast1-3]): an ADDED line making an allocation or ownership call; removed lines, comments, parameters and file headers do not count" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    var problem: Problem = .{};
    const list = try parseMemory(arena.allocator(), sample_memory, &problem);
    try testing.expect(callRuleReads("src/css/values.zig"));
    try testing.expect(callRuleReads("src/runtime/engines/v8/v8_wrapper.cpp"));
    try testing.expect(!callRuleReads("tests/css/values_test.zig"));
    try testing.expect(!callRuleReads("src/css/README.md"));
    try testing.expect(!callRuleReads("docs/x.zig"));
    try testing.expectEqualStrings("const x = 1; ", codeOf("const x = 1; // alloc here"));
    const diff =
        \\diff --git a/src/css/values.zig b/src/css/values.zig
        \\--- a/src/css/values.zig
        \\+++ b/src/css/values.zig
        \\@@ -10,2 +10,2 @@ fn parse(alloc: Allocator) void {
        \\-    // the allocator is freed below
        \\-    var old: std.ArrayList(u8) = .empty;
        \\-    const o = try allocator.create(Node);
        \\+    // no ArrayList( here any more
        \\+    fn parse(allocator: Allocator, alloc_size: usize) void {
        \\+    const n = x + 1;
        \\+    const renewed = renew(x);
        \\
    ;
    // Removed calls, a comment, a parameter named alloc and `renew(` in a Zig file: nothing.
    try testing.expect(callInDiff(list, "src/css/values.zig", diff) == null);
    const added = diff ++ "@@ -40 +40 @@\n+    var list: std.ArrayList(u8) = .empty;\n";
    const hit = callInDiff(list, "src/css/values.zig", added).?;
    try testing.expectEqualStrings("ArrayList(", hit.entry.text);
    try testing.expectEqualStrings("+    var list: std.ArrayList(u8) = .empty;", hit.line);
    try testing.expectEqualStrings(".create(", callInDiff(list, "src/css/values.zig", "+    const n = try gpa.create(Node);\n").?.entry.text);
    // A whole word: node_holds, never a longer name.
    try testing.expect(callInDiff(list, "src/dom/a.zig", "+    try node_holds.hold(n);\n") != null);
    try testing.expect(callInDiff(list, "src/dom/a.zig", "+    const node_holds_count = 1;\n") == null);
    // C++'s new: in a C++ file only, as a word.
    try testing.expect(callInDiff(list, "src/runtime/engines/v8/v8_wrapper.cpp", "+  auto* s = new State();\n") != null);
    try testing.expect(callInDiff(list, "src/runtime/engines/v8/v8_wrapper.cpp", "+  renew(x);\n") == null);
    try testing.expect(callInDiff(list, "src/dom/a.zig", "+    return error.new_tab;\n") == null);
    try testing.expect(callInDiff(list, "src/dom/a.zig", "+    log(\"a new tab\");\n") == null);
}

const sample_suite =
    \\{
    \\  "format": "crane-perf-suite/1",
    \\  "pages": [
    \\    {"page": "memory/idle.html", "kind": "idle", "settle_ms": 3000, "timeout_s": 120, "workloads": ["memory.idle-page"]},
    \\    {"page": "workloads/overhead.html", "kind": "timed", "timeout_s": 120, "workloads": ["overhead.empty"]},
    \\    {"page": "workloads/fetch.html", "kind": "timed", "timeout_s": 600, "workloads": ["fetch.data-url-text", "fetch.loopback-small"]},
    \\    {"page": "workloads/xhr.html", "kind": "timed", "timeout_s": 600, "workloads": ["xhr.loopback-small"]},
    \\    {"page": "workloads/tree.html", "kind": "timed", "timeout_s": 600, "workloads": ["dom.build-tree"]},
    \\    {"page": "workloads/json.html", "kind": "timed", "timeout_s": 300, "workloads": ["json.parse"]},
    \\    {"page": "load/news.html", "kind": "chain", "steps": 10, "timeout_s": 300, "workloads": ["load.news"]},
    \\    {"page": "memory/growth.html", "kind": "chain", "steps": 30, "timeout_s": 300, "workloads": ["memory.page-growth"]}
    \\  ]
    \\}
;

test "the suite's pages, the workloads a plan needs and the pages that hold them" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var problem: Problem = .{};
    const map = try parseMap(a, sample_map, &problem);
    const pages = try parseSuite(a, sample_suite);
    try testing.expectEqual(@as(usize, 8), pages.len);
    try testing.expectEqualStrings("workloads/fetch.html", pages[2].page);
    try testing.expectEqualStrings("fetch.loopback-small", pages[2].workloads[1]);

    const curl = try plan(a, map, &.{"src/platform/kit/curl/options.zig"});
    try testing.expect(needsWorkload(curl, "fetch.loopback-small"));
    try testing.expect(needsWorkload(curl, "load.news"));
    try testing.expect(!needsWorkload(curl, "dom.build-tree"));
    const need = try requiredWorkloads(a, curl, pages);
    try testing.expectEqual(@as(usize, 7), need.len);
    for (need) |w| try testing.expect(!mem.eql(u8, w, "dom.build-tree") and !mem.eql(u8, w, "json.parse"));
    const on = try pagesFor(a, curl, pages);
    try testing.expectEqual(@as(usize, 6), on.len);
    try testing.expectEqualStrings("memory/idle.html", on[0]);
    try testing.expectEqualStrings("workloads/fetch.html", on[2]);

    const whole = try plan(a, map, &.{"tests/perf/workloads/tree.html"});
    try testing.expect(needsWorkload(whole, "json.parse"));
    try testing.expectEqual(@as(usize, 8), (try pagesFor(a, whole, pages)).len);
    try testing.expectEqual(@as(usize, 9), (try requiredWorkloads(a, whole, pages)).len);

    const none = try plan(a, map, &.{"docs/x.md"});
    try testing.expect(!needsWorkload(none, "overhead.empty"));
    try testing.expectEqual(@as(usize, 0), (try pagesFor(a, none, pages)).len);
}

test "coverage: what a window measured against what the plan needs" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const gone = try missing(a, &.{ "fetch.loopback-small", "xhr.loopback-small", "load.news" }, &.{ "load.news", "fetch.loopback-small", "dom.build-tree" });
    try testing.expectEqual(@as(usize, 1), gone.len);
    try testing.expectEqualStrings("xhr.loopback-small", gone[0]);
    try testing.expectEqual(@as(usize, 0), (try missing(a, &.{"load.news"}, &.{"load.news"})).len);
}

test "every workload is named by a targeted line or the baseline (json.parse is not, in the sample)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var problem: Problem = .{};
    const map = try parseMap(a, sample_map, &problem);
    const pages = try parseSuite(a, sample_suite);
    const left = try unreached(a, map, pages);
    try testing.expectEqual(@as(usize, 1), left.len);
    try testing.expectEqualStrings("json.parse", left[0]);
}
