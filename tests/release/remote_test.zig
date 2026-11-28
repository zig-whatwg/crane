//! tools/release/remote.zig: a script the nightly runs on its other build
//! host goes over ssh, which hands it to that host's LOGIN shell - zsh on
//! the macOS hosts. zsh's NOMATCH aborts a command whose glob matches
//! nothing: `rm -f dist/crane-*` on an empty dist stopped the nightly's
//! macos-x86_64 target (lane rel2's dry run, 12:45 PM ET 2026-11-28). The
//! script runs under bash, named, whatever the login shell is.

const std = @import("std");
const testing = std.testing;
const remote = @import("release_remote");

test "a single-quoted word survives any POSIX shell: quotes inside it included" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    try testing.expectEqualStrings("'abc'", try remote.shellQuote(a, "abc"));
    try testing.expectEqualStrings("''", try remote.shellQuote(a, ""));
    try testing.expectEqualStrings("'it'\\''s'", try remote.shellQuote(a, "it's"));
    try testing.expectEqualStrings("'bash -c '\\''x'\\'''", try remote.shellQuote(a, "bash -c 'x'"));
}

fn runUnder(shell: []const u8, command: []const u8, dir: []const u8) !struct { code: u8, out: []const u8 } {
    var env: std.process.Environ.Map = .init(testing.allocator);
    defer env.deinit();
    try env.put("D", dir);
    try env.put("PATH", "/usr/bin:/bin:/usr/local/bin");
    const result = try std.process.run(testing.allocator, testing.io, .{ .argv = &.{ shell, "-c", command }, .environ_map = &env });
    defer testing.allocator.free(result.stderr);
    const code: u8 = switch (result.term) {
        .exited => |c| c,
        else => 255,
    };
    return .{ .code = code, .out = result.stdout };
}

fn exists(path: []const u8) bool {
    std.Io.Dir.cwd().access(testing.io, path, .{}) catch return false;
    return true;
}

test "the other host's script runs under bash: an empty glob does not stop it, whatever the login shell" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    // A path with a single quote and a space, in the script's text itself.
    try tmp.dir.createDirPath(testing.io, "it's a dist");
    const base = try tmp.dir.realPathFileAlloc(testing.io, ".", a);
    const dir = try std.fs.path.join(a, &.{ base, "it's a dist" });
    // The nightly's own line, on an empty dist, then an argument with a
    // single quote and a space.
    const script = try std.fmt.allocPrint(a,
        \\set -e
        \\rm -f "$D/"crane-*
        \\test -d "{s}"
        \\printf '%s\n' "it's ran" 'and a space'
    , .{dir});
    const command = try remote.bashCommand(a, script);
    for ([_][]const u8{ "/bin/sh", "/bin/bash", "/bin/zsh" }) |login| {
        if (!exists(login)) continue;
        const r = try runUnder(login, command, dir);
        defer testing.allocator.free(r.out);
        testing.expectEqual(@as(u8, 0), r.code) catch |err| {
            std.debug.print("under {s}: exit {d}\n", .{ login, r.code });
            return err;
        };
        try testing.expectEqualStrings("it's ran\nand a space\n", r.out);
    }
    // What it guards against: zsh running the script itself.
    if (exists("/bin/zsh")) {
        const r = try runUnder("/bin/zsh", script, dir);
        defer testing.allocator.free(r.out);
        try testing.expect(r.code != 0);
    }
}
