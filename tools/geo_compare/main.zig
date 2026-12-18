//! geo_compare: the approximate-geometry measurement harness (GitHub #53;
//! design tmp/plans/geo-design.md). It scores any layout implementation
//! against a reference browser's boxes, reading both through what a page
//! can ask (getBoundingClientRect, getClientRects, elementFromPoint) over
//! CDP - so Crane's side is whatever its compiled-in platform's layout
//! answers (docs/platform-protocol.md 6.9), and the harness needs no change
//! when that implementation does.
//!
//!   geo_compare check --corpus=<zon> [--wpt-root=<dir>] [--fw-dir=<dir>]
//!       the corpus read strictly; with a root, every page under it exists
//!   geo_compare collect --engine=chrome|crane --binary=<path> --corpus=<zon>
//!                       [--wpt-root=<dir>] [--fw-dir=<dir>] --out=<file.jsonl>
//!                       [--probes=<reference.jsonl>] [--only=<case prefix>]
//!                       [--limit=<n>] [--case-timeout=<s>] [--host=<name>]
//!       every case laid out in the engine and read (collect.zig); --probes:
//!       also hit-test the reference's click points (for `score`'s agreement)
//!   geo_compare score --reference=<file.jsonl> --candidate=<file.jsonl> --out=<dir>
//!       <dir>/score.txt and <dir>/score.json (score.zig)
//!
//! The corpus is local pages only (corpus.zig): the WPT tree served from the
//! host's tests/wpt, the TodoMVC apps from `fw_matrix fetch --suite=todomvc`.

const std = @import("std");
const Allocator = std.mem.Allocator;
const Io = std.Io;
const corpus_mod = @import("corpus.zig");
const record = @import("record.zig");
const score_mod = @import("score.zig");
const collect = @import("collect.zig");
const page_script = @import("page_script.zig");

const usage =
    \\usage: geo_compare check --corpus=<zon> [--wpt-root=<dir>] [--fw-dir=<dir>]
    \\       geo_compare collect --engine=chrome|crane --binary=<path> --corpus=<zon>
    \\                           [--wpt-root=<dir>] [--fw-dir=<dir>] --out=<file.jsonl>
    \\                           [--probes=<reference.jsonl>] [--only=<case prefix>] [--limit=<n>]
    \\                           [--case-timeout=<s>] [--host=<name>]
    \\       geo_compare score --reference=<file.jsonl> --candidate=<file.jsonl> --out=<dir>
    \\
;

/// The value of `--name=<v>` in `args`, or null.
pub fn optionValue(args: []const []const u8, name: []const u8) ?[]const u8 {
    for (args) |a| {
        if (a.len > name.len and std.mem.startsWith(u8, a, name) and a[name.len] == '=') return a[name.len + 1 ..];
    }
    return null;
}

fn need(args: []const []const u8, name: []const u8) []const u8 {
    return optionValue(args, name) orelse {
        std.debug.print("geo_compare: {s}=<value> is required\n{s}", .{ name, usage });
        std.process.exit(2);
    };
}

fn readCorpus(gpa: Allocator, arena: Allocator, io: Io, path: []const u8) !corpus_mod.Corpus {
    const text = try Io.Dir.cwd().readFileAllocOptions(io, path, arena, .limited(16 << 20), .of(u8), 0);
    var failure: corpus_mod.Failure = .{};
    return corpus_mod.parse(gpa, arena, text, &failure) catch |err| {
        std.debug.print("geo_compare: {s}: {t}: {s}\n", .{ path, err, failure.what });
        std.process.exit(1);
    };
}

/// The cases whose page file is missing under its root (a root not given
/// is not checked).
pub fn missingPages(arena: Allocator, io: Io, dir: Io.Dir, cases: []const corpus_mod.Case, root: corpus_mod.Root) ![]const []const u8 {
    var missing: std.ArrayList([]const u8) = .empty;
    for (cases) |c| {
        if (c.root != root) continue;
        dir.access(io, c.path, .{}) catch try missing.append(arena, c.id);
    }
    return missing.items;
}

pub fn main(init: std.process.Init) !void {
    const arena = init.arena.allocator();
    const io = init.io;
    const gpa = init.gpa;
    const argv = try init.minimal.args.toSlice(arena);
    if (argv.len < 2) {
        std.debug.print("{s}", .{usage});
        std.process.exit(2);
    }
    const command = argv[1];
    const rest = argv[2..];
    if (std.mem.eql(u8, command, "check")) {
        const path = need(rest, "--corpus");
        const corpus = try readCorpus(gpa, arena, io, path);
        const cases = try corpus_mod.cases(arena, corpus);
        var missing_total: usize = 0;
        inline for (.{ .{ "--wpt-root", corpus_mod.Root.wpt }, .{ "--fw-dir", corpus_mod.Root.frameworks } }) |pair| {
            if (optionValue(rest, pair[0])) |root| {
                var dir = try Io.Dir.cwd().openDir(io, root, .{});
                defer dir.close(io);
                const missing = try missingPages(arena, io, dir, cases, pair[1]);
                for (missing) |id| std.debug.print("geo_compare: missing under {s}: {s}\n", .{ root, id });
                missing_total += missing.len;
            }
        }
        std.debug.print("geo_compare: {s}: {d} cases in {d} groups; {d} pages missing\n", .{ path, cases.len, corpus.groups.len, missing_total });
        if (missing_total != 0) std.process.exit(1);
        return;
    }
    if (std.mem.eql(u8, command, "collect")) {
        const engine_name = need(rest, "--engine");
        const engine = std.meta.stringToEnum(collect.Engine, engine_name) orelse {
            std.debug.print("geo_compare: --engine=chrome or --engine=crane, not {s}\n", .{engine_name});
            std.process.exit(2);
        };
        const limit: ?usize = if (optionValue(rest, "--limit")) |v| try std.fmt.parseInt(usize, v, 10) else null;
        const timeout: u32 = if (optionValue(rest, "--case-timeout")) |v| try std.fmt.parseInt(u32, v, 10) else 60;
        try collect.run(gpa, arena, io, .{
            .engine = engine,
            .binary = need(rest, "--binary"),
            .corpus_path = need(rest, "--corpus"),
            .wpt_root = optionValue(rest, "--wpt-root"),
            .frameworks_dir = optionValue(rest, "--fw-dir"),
            .out = need(rest, "--out"),
            .probes = optionValue(rest, "--probes"),
            .only = optionValue(rest, "--only"),
            .limit = limit,
            .case_timeout_s = timeout,
            .host = optionValue(rest, "--host") orelse "",
        });
        return;
    }
    if (std.mem.eql(u8, command, "score")) {
        const reference_text = try Io.Dir.cwd().readFileAlloc(io, need(rest, "--reference"), arena, .limited(2 << 30));
        const candidate_text = try Io.Dir.cwd().readFileAlloc(io, need(rest, "--candidate"), arena, .limited(2 << 30));
        const reference = try record.parse(arena, reference_text);
        const candidate = try record.parse(arena, candidate_text);
        const s = try score_mod.score(arena, reference, candidate);
        const out = need(rest, "--out");
        try Io.Dir.cwd().createDirPath(io, out);
        var text: std.Io.Writer.Allocating = .init(arena);
        try score_mod.writeText(&text.writer, s, reference.run, candidate.run);
        var json: std.Io.Writer.Allocating = .init(arena);
        try score_mod.writeJson(&json.writer, s, reference.run, candidate.run);
        try Io.Dir.cwd().writeFile(io, .{ .sub_path = try std.fmt.allocPrint(arena, "{s}/score.txt", .{out}), .data = text.written() });
        try Io.Dir.cwd().writeFile(io, .{ .sub_path = try std.fmt.allocPrint(arena, "{s}/score.json", .{out}), .data = json.written() });
        std.debug.print("{s}", .{text.written()});
        return;
    }
    std.debug.print("{s}", .{usage});
    std.process.exit(2);
}

const testing = std.testing;

test {
    _ = corpus_mod;
    _ = record;
    _ = score_mod;
    _ = collect;
    _ = page_script;
}

test "options: --name=value, never a longer name that starts the same" {
    const args = [_][]const u8{ "--corpus=c.zon", "--only-groups=x", "--only=flex/", "--limit" };
    try testing.expectEqualStrings("c.zon", optionValue(&args, "--corpus").?);
    try testing.expectEqualStrings("flex/", optionValue(&args, "--only").?);
    try testing.expectEqual(@as(?[]const u8, null), optionValue(&args, "--limit"));
    try testing.expectEqual(@as(?[]const u8, null), optionValue(&args, "--out"));
}

test "check: the cases whose page is missing under its root" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    try tmp.dir.createDirPath(testing.io, "css/a");
    try tmp.dir.writeFile(testing.io, .{ .sub_path = "css/a/x.html", .data = "<p>x" });
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var failure: corpus_mod.Failure = .{};
    const corpus = try corpus_mod.parse(testing.allocator, arena,
        \\.{ .groups = .{
        \\    .{ .id = "g", .root = .wpt, .pages = .{ "css/a/x.html", "css/a/y.html" } },
        \\    .{ .id = "t", .root = .frameworks, .pages = .{"z/index.html"} },
        \\} }
    , &failure);
    const cases = try corpus_mod.cases(arena, corpus);
    const missing = try missingPages(arena, testing.io, tmp.dir, cases, .wpt);
    try testing.expectEqual(@as(usize, 1), missing.len);
    try testing.expectEqualStrings("g/css/a/y.html#loaded", missing[0]);
}

test "the committed Chrome reference is the committed corpus's: its corpus hash, a record for every case, read with the paced steps" {
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const reference = try record.parse(arena, @embedFile("reference/chrome.jsonl"));
    try testing.expectEqualStrings("chrome", reference.run.engine);
    // A change to corpus.zon collects the reference again in the same commit.
    const corpus_text = @embedFile("corpus.zon");
    var digest: [32]u8 = undefined;
    std.crypto.hash.sha2.Sha256.hash(corpus_text, &digest, .{});
    try testing.expectEqualStrings(&std.fmt.bytesToHex(digest, .lower), reference.run.corpus_sha256);
    var failure: corpus_mod.Failure = .{};
    const corpus = try corpus_mod.parse(testing.allocator, arena, corpus_text, &failure);
    const cases = try corpus_mod.cases(arena, corpus);
    try testing.expectEqual(cases.len, reference.cases.len);
    for (cases, reference.cases) |c, r| try testing.expectEqualStrings(c.id, r.case);
    // Collected with the paced steps (GitHub #575): AngularDart's form, which
    // navigates on each Enter, reads with its three todos, not a failure.
    const angular_dart = for (reference.cases) |r| {
        if (std.mem.eql(u8, r.case, "todomvc/todomvc-ff43b02e59df/examples/angular-dart/web/index.html#three-todos")) break r;
    } else return error.TestUnexpectedResult;
    try testing.expectEqualStrings("ok", angular_dart.status);
}
