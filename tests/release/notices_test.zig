//! tools/release/notices.zig: every release archive carries LICENSE and
//! THIRD_PARTY_NOTICES.md, and THIRD_PARTY_NOTICES.md carries the notice and
//! the full license text of everything a release compiles in or links.

const std = @import("std");
const testing = std.testing;
const notices = @import("release_notices");
const package = @import("release_package");
const fixtures = @import("release_fixtures");
const Channel = @import("crane_channel").Channel;

fn readRepoFile(a: std.mem.Allocator, path: []const u8) ![]u8 {
    return std.Io.Dir.cwd().readFileAlloc(testing.io, path, a, .limited(16 << 20));
}

test "THIRD_PARTY_NOTICES.md covers every package build.zig.zon names and everything else a release links" {
    const a = testing.allocator;
    const zon = try readRepoFile(a, fixtures.zon);
    defer a.free(zon);
    const text = try readRepoFile(a, fixtures.notices);
    defer a.free(text);
    var out: std.Io.Writer.Allocating = .init(a);
    defer out.deinit();
    const problems = try notices.check(a, zon, text, &out.writer);
    if (problems != 0) std.debug.print("{s}", .{out.written()});
    try testing.expectEqual(@as(usize, 0), problems);
}

test "build.zig.zon's packages are the ones its .dependencies names, comments and nested fields aside" {
    const a = testing.allocator;
    const zon =
        \\.{
        \\    .name = .crane,
        \\    .dependencies = .{
        \\        // .commented = .{ not a package },
        \\        .alpha = .{
        \\            .url = "https://example.com/a.tar.gz",
        \\            .hash = "N-V-alpha",
        \\            .lazy = true,
        \\        },
        \\        .beta_2 = .{
        \\            .url = "git+https://example.com/b#0123",
        \\            .hash = "beta-1.0.0-x",
        \\        },
        \\    },
        \\    .paths = .{ "build.zig" },
        \\}
    ;
    var names = try notices.zonDependencies(a, zon);
    defer names.deinit(a);
    try testing.expectEqual(@as(usize, 2), names.items.len);
    try testing.expectEqualStrings("alpha", names.items[0]);
    try testing.expectEqualStrings("beta_2", names.items[1]);
}

test "the real build.zig.zon's packages are all listed" {
    const a = testing.allocator;
    const zon = try readRepoFile(a, fixtures.zon);
    defer a.free(zon);
    var names = try notices.zonDependencies(a, zon);
    defer names.deinit(a);
    try testing.expect(names.items.len >= 10);
    for (names.items) |name| {
        var listed = false;
        for (notices.linked) |d| if (d.zon) |z| {
            if (std.mem.eql(u8, z, name)) listed = true;
        };
        for (notices.not_linked) |n| if (std.mem.eql(u8, n.zon, name)) {
            listed = true;
        };
        if (!listed) std.debug.print("build.zig.zon package {s} is not listed\n", .{name});
        try testing.expect(listed);
    }
}

const fixture_license = notices.License{ .title = "Example License", .marker = "Example permission text" };
const fixture_deps = [_]notices.Dependency{
    .{ .name = "Alpha", .zon = "alpha", .licenses = &.{fixture_license} },
};
const fixture_zon =
    \\.{
    \\    .dependencies = .{
    \\        .alpha = .{ .url = "u", .hash = "h" },
    \\        .gamma = .{ .url = "u", .hash = "h" },
    \\    },
    \\}
;

fn problemsOf(zon: []const u8, text: []const u8, deps: []const notices.Dependency, not: []const notices.NotLinked, out: *std.Io.Writer.Allocating) !usize {
    return notices.checkWith(testing.allocator, zon, text, deps, not, &out.writer);
}

test "a package in neither list fails, and one listed as not linked with its reason passes" {
    const a = testing.allocator;
    const text =
        \\# Notices
        \\## Compiled into Crane
        \\### Alpha
        \\- License: Example License, text G below.
        \\## License texts
        \\### G. Example License
        \\```
        \\Example permission text.
        \\```
    ;
    var out: std.Io.Writer.Allocating = .init(a);
    defer out.deinit();
    try testing.expectEqual(@as(usize, 1), try problemsOf(fixture_zon, text, &fixture_deps, &.{}, &out));
    try testing.expect(std.mem.indexOf(u8, out.written(), "package `gamma` is in neither notices.linked nor notices.not_linked") != null);

    var out2: std.Io.Writer.Allocating = .init(a);
    defer out2.deinit();
    const not = [_]notices.NotLinked{.{ .zon = "gamma", .why = "build scripts only" }};
    try testing.expectEqual(@as(usize, 0), try problemsOf(fixture_zon, text, &fixture_deps, &not, &out2));
}

test "a missing entry, an entry that names no license, a missing text and a text without its words each fail" {
    const a = testing.allocator;
    const not = [_]notices.NotLinked{.{ .zon = "gamma", .why = "build scripts only" }};
    const cases = [_]struct { text: []const u8, says: []const u8 }{
        .{ .text = "## Compiled into Crane\n### Beta\n## License texts\n### G. Example License\nExample permission text\n", .says = "no \"### Alpha\" entry" },
        .{ .text = "## Compiled into Crane\n### Alpha\n- License: kept beside the source.\n## License texts\n### G. Example License\nExample permission text\n", .says = "the \"### Alpha\" entry names no \"Example License\"" },
        .{ .text = "## Compiled into Crane\n### Alpha\n- Example License, text G.\n## License texts\n### G. Another License\nExample permission text\n", .says = "no \"### <letter>. Example License\" text" },
        .{ .text = "## Compiled into Crane\n### Alpha\n- Example License, text G.\n## License texts\n### G. Example License\nSee src/x/LICENSE.\n### H. Other\nExample permission text\n", .says = "the \"Example License\" text lacks its own words" },
        .{ .text = "## Vendored and pinned dependencies\n### Alpha\n", .says = "no \"## Compiled into Crane\" section" },
    };
    for (cases) |c| {
        var out: std.Io.Writer.Allocating = .init(a);
        defer out.deinit();
        try testing.expect(try problemsOf(fixture_zon, c.text, &fixture_deps, &not, &out) > 0);
        if (std.mem.indexOf(u8, out.written(), c.says) == null) std.debug.print("expected \"{s}\" in:\n{s}", .{ c.says, out.written() });
        try testing.expect(std.mem.indexOf(u8, out.written(), c.says) != null);
    }
}

test "the program's and the library's assets ship LICENSE and THIRD_PARTY_NOTICES.md, on both channels" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const layout: package.Layout = .{ .zig_out = "/out", .repo = "/repo", .info_path = "/out/BUILD_INFO", .debug = .dsym };
    for ([_]Channel{ .release, .nightly }) |channel| {
        for ([_]package.Asset{ .cli, .lib }) |asset| {
            const entries = try package.assetEntries(a, asset, channel, layout);
            var license = false;
            var notice_file = false;
            for (entries) |e| {
                if (std.mem.eql(u8, e.to, "LICENSE") and std.mem.eql(u8, e.from, "/repo/LICENSE")) license = true;
                if (std.mem.eql(u8, e.to, "THIRD_PARTY_NOTICES.md") and std.mem.eql(u8, e.from, "/repo/THIRD_PARTY_NOTICES.md")) notice_file = true;
            }
            try testing.expect(license);
            try testing.expect(notice_file);
        }
    }
}

// ---- V8's license manifest (GitHub #493) ----
//
// THIRD_PARTY_NOTICES.md listed what V8's archives bundle by hand, read once
// from the archives and the V8 tree. scripts/build-v8-15.7.sh's `licenses`
// step now writes the list - each component, its version, its license and
// the full text of its license files - and Crane commits it as
// tools/release/engine_licenses.txt. These tests hold the notices to it, so a V8
// update that adds a component, or changes one's version or license, fails
// here instead of shipping stale notices.

test "THIRD_PARTY_NOTICES.md covers every component V8's license manifest lists, at its version, under its license" {
    const a = testing.allocator;
    const manifest = try readRepoFile(a, fixtures.engine_licenses);
    defer a.free(manifest);
    const text = try readRepoFile(a, fixtures.notices);
    defer a.free(text);
    var out: std.Io.Writer.Allocating = .init(a);
    defer out.deinit();
    const problems = try notices.checkV8(a, text, manifest, &out.writer);
    if (problems != 0) std.debug.print("{s}", .{out.written()});
    try testing.expectEqual(@as(usize, 0), problems);
}

const sha_a = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa";
const sha_b = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb";

const fixture_manifest = "# The manifest's own comment.\n" ++
    "v8 15.7.112.43 307108153d1e35e6e74528ee55f97b0cd59bf182\n" ++
    "graph 0237aa4f9b6e target_cpu = \"x64\"\n" ++
    "link 056aac9494de 1372 inputs\n\n" ++
    "component .\nname V8\nversion 15.7.112.43 307108153d1e35e6e74528ee55f97b0cd59bf182\nlicense BSD-3-Clause\nhow linked\n" ++
    "license-file LICENSE " ++ sha_a ++ "\n\n" ++
    "component third_party/alpha\nname Alpha\nversion 1.2.3\nlicense MIT\nhow gn-dep\n" ++
    "license-file third_party/alpha/LICENSE " ++ sha_b ++ "\n\n" ++
    "component third_party/beta\nname beta\nversion -\nlicense -\nhow gn-source\nlicense-file -\n\n" ++
    "text " ++ sha_a ++ " LICENSE\n| Example permission text.\n|\n| More of it.\nend\n\n" ++
    "text " ++ sha_b ++ " third_party/alpha/LICENSE\n| Permission is hereby granted, free of charge\nend\n";

test "V8's license manifest: the V8 it describes, each component with its license files, each text once" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const m = try notices.parseV8Manifest(arena.allocator(), fixture_manifest);
    try testing.expectEqualStrings("15.7.112.43", m.version);
    try testing.expectEqualStrings("307108153d1e35e6e74528ee55f97b0cd59bf182", m.commit);
    try testing.expectEqual(@as(usize, 3), m.components.len);
    try testing.expectEqualStrings(".", m.components[0].dir);
    try testing.expectEqualStrings("15.7.112.43 307108153d1e35e6e74528ee55f97b0cd59bf182", m.components[0].version);
    const alpha = m.components[1];
    try testing.expectEqualStrings("third_party/alpha", alpha.dir);
    try testing.expectEqualStrings("Alpha", alpha.name);
    try testing.expectEqualStrings("1.2.3", alpha.version);
    try testing.expectEqualStrings("MIT", alpha.license);
    try testing.expectEqual(@as(usize, 1), alpha.texts.len);
    try testing.expectEqualStrings(sha_b, alpha.texts[0]);
    try testing.expectEqual(@as(usize, 0), m.components[2].texts.len);
    try testing.expectEqualStrings("Example permission text.\n\nMore of it.\n", m.text(sha_a).?);
    try testing.expectEqualStrings("Permission is hereby granted, free of charge\n", m.text(sha_b).?);
    try testing.expectEqual(@as(?[]const u8, null), m.text(sha_b[0..63] ++ "c"));
    // A file that is not one: refused.
    try testing.expectError(error.V8Manifest, notices.parseV8Manifest(arena.allocator(), "component x\n"));
    try testing.expectError(error.V8Manifest, notices.parseV8Manifest(arena.allocator(), "v8 15.7.112.43 307108153d1e35e6e74528ee55f97b0cd59bf182\ncomponent x\nlicense-file a " ++ sha_a ++ "\n"));
    try testing.expectError(error.V8Manifest, notices.parseV8Manifest(arena.allocator(), "v8 15.7.112.43 307108153d1e35e6e74528ee55f97b0cd59bf182\ntext " ++ sha_a ++ " x\n| unended\n"));
}

const manifest_example = notices.License{ .title = "Example License", .marker = "Example permission text" };
const manifest_mit = notices.License{ .title = "Alpha's LICENSE", .marker = "Permission is hereby granted" };
const manifest_apache = notices.License{ .title = "Apache", .marker = "TERMS AND CONDITIONS" };
const manifest_notices =
    \\## Compiled into Crane
    \\### V8
    \\- V8 15.7.112.43, commit `307108153d1e35e6e74528ee55f97b0cd59bf182`, with beta's files.
    \\### Alpha
    \\- Alpha 1.2.3.
    \\## License texts
    \\
;

fn engineProblemsOf(text: []const u8, deps: []const notices.Dependency, out: *std.Io.Writer.Allocating) !usize {
    return notices.checkV8With(testing.allocator, text, fixture_manifest, deps, &out.writer);
}

test "V8's manifest against the notices: every component claimed once, at its version, under a license its texts carry" {
    const a = testing.allocator;
    const engine_entry = notices.Dependency{ .name = "V8", .licenses = &.{manifest_example}, .v8 = &.{ ".", "third_party/beta" } };
    const alpha_entry = notices.Dependency{ .name = "Alpha", .licenses = &.{manifest_mit}, .v8 = &.{"third_party/alpha"} };
    {
        var out: std.Io.Writer.Allocating = .init(a);
        defer out.deinit();
        const n = try engineProblemsOf(manifest_notices, &.{ engine_entry, alpha_entry }, &out);
        if (n != 0) std.debug.print("{s}", .{out.written()});
        try testing.expectEqual(@as(usize, 0), n);
    }
    const Case = struct { text: []const u8, deps: []const notices.Dependency, says: []const u8 };
    const no_version = try std.mem.replaceOwned(u8, a, manifest_notices, "Alpha 1.2.3.", "Alpha 1.2.4.");
    defer a.free(no_version);
    const other_commit = try std.mem.replaceOwned(u8, a, manifest_notices, "307108153d1e", "000000000000");
    defer a.free(other_commit);
    const cases = [_]Case{
        // A new component of V8's: nobody claims it.
        .{ .text = manifest_notices, .deps = &.{engine_entry}, .says = "V8 bundles third_party/alpha (Alpha 1.2.3, MIT), which no notices.linked entry claims" },
        // A component the manifest no longer lists: a stale claim.
        .{ .text = manifest_notices, .deps = &.{ engine_entry, .{ .name = "Alpha", .licenses = &.{manifest_mit}, .v8 = &.{ "third_party/alpha", "third_party/gamma" } } }, .says = "Alpha claims V8 component third_party/gamma, which tools/release/engine_licenses.txt does not list" },
        // Claimed twice.
        .{ .text = manifest_notices, .deps = &.{ engine_entry, alpha_entry, .{ .name = "V8", .licenses = &.{manifest_mit}, .v8 = &.{"third_party/alpha"} } }, .says = "third_party/alpha is claimed by both Alpha and V8" },
        // A new version the entry does not state.
        .{ .text = no_version, .deps = &.{ engine_entry, alpha_entry }, .says = "the \"### Alpha\" entry does not state third_party/alpha's version (1.2.3)" },
        // A license the entry does not name.
        .{ .text = manifest_notices, .deps = &.{ engine_entry, .{ .name = "Alpha", .licenses = &.{manifest_apache}, .v8 = &.{"third_party/alpha"} } }, .says = "third_party/alpha's license files (MIT) carry the words of none of the \"### Alpha\" entry's licenses" },
        // Another V8.
        .{ .text = other_commit, .deps = &.{ engine_entry, alpha_entry }, .says = "the \"### V8\" entry does not state V8's commit 307108153d1e35e6e74528ee55f97b0cd59bf182" },
    };
    for (cases) |c| {
        var out: std.Io.Writer.Allocating = .init(a);
        defer out.deinit();
        try testing.expect(try engineProblemsOf(c.text, c.deps, &out) > 0);
        if (std.mem.indexOf(u8, out.written(), c.says) == null) std.debug.print("expected \"{s}\" in:\n{s}", .{ c.says, out.written() });
        try testing.expect(std.mem.indexOf(u8, out.written(), c.says) != null);
    }
}
