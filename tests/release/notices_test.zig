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
