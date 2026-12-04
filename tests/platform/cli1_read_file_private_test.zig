//! Lane cli1 (GitHub #110): platform.readFilePrivate, how the MCP server's
//! `--mcp-token-file` reads a saved bearer token. A secret is read only from
//! a regular file this user owns whose permission bits grant no one else
//! anything (mode & 0o077 == 0: the mode rule OpenSSH applies to a private
//! key, authfile.c sshkey_perm_ok); otherwise it is refused, unread, with
//! the bits that made it so. A symbolic link is followed: the file it names
//! is the one checked, from the descriptor read (fstat), not by a second
//! lookup of the name.

const std = @import("std");
const testing = std.testing;
const platform = @import("platform");

/// A fresh directory under tmp/ for one test, removed by the caller.
fn scratch(allocator: std.mem.Allocator) ![]u8 {
    var nonce: [8]u8 = undefined;
    platform.fillRandom(&nonce);
    const root = try std.fmt.allocPrint(allocator, "tmp/cli1-private-{x}", .{std.mem.readInt(u64, &nonce, .little)});
    try platform.makeDirectoryPath(platform.Str.from(root));
    return root;
}

/// `bytes` at `path` with permission bits `mode` (chmod after the write, so
/// the umask does not narrow them).
fn writeWithMode(allocator: std.mem.Allocator, path: []const u8, bytes: []const u8, mode: std.c.mode_t) !void {
    try platform.writeFileAtomic(platform.Str.from(path), platform.Bytes.from(bytes));
    const z = try allocator.dupeSentinel(u8, path, 0);
    defer allocator.free(z);
    if (std.c.chmod(z, mode) != 0) return error.ChmodFailed;
}

fn read(path: []const u8) !platform.PrivateFileRead {
    return platform.readFilePrivate(testing.allocator, platform.Str.from(path), 4096);
}

test "readFilePrivate: an owner-only file is read; one its group or others may reach is refused, unread" {
    const allocator = testing.allocator;
    const root = try scratch(allocator);
    defer allocator.free(root);
    defer platform.deleteTree(platform.Str.from(root)) catch {};
    const path = try std.fs.path.join(allocator, &.{ root, "token" });
    defer allocator.free(path);

    for ([_]std.c.mode_t{ 0o600, 0o400, 0o700 }) |mode| {
        try writeWithMode(allocator, path, "secret-value\n", mode);
        const got = try read(path);
        switch (got) {
            .bytes => |b| {
                defer allocator.free(b);
                try testing.expectEqualStrings("secret-value\n", b);
            },
            .refused => return error.TestUnexpectedResult,
        }
    }
    for ([_]std.c.mode_t{ 0o644, 0o640, 0o604, 0o620, 0o602, 0o610, 0o666 }) |mode| {
        try writeWithMode(allocator, path, "secret-value\n", mode);
        const got = try read(path);
        switch (got) {
            .bytes => |b| {
                allocator.free(b);
                std.debug.print("mode {o} was read\n", .{mode});
                return error.TestUnexpectedResult;
            },
            .refused => |r| {
                try testing.expectEqual(@as(u32, @intCast(mode)), r.permissions);
                try testing.expect(!r.other_owner);
            },
        }
    }
}

test "readFilePrivate: a link is followed to the file it names, which is the one checked" {
    const allocator = testing.allocator;
    const root = try scratch(allocator);
    defer allocator.free(root);
    defer platform.deleteTree(platform.Str.from(root)) catch {};
    const target = try std.fs.path.join(allocator, &.{ root, "real" });
    defer allocator.free(target);
    const link = try std.fs.path.join(allocator, &.{ root, "link" });
    defer allocator.free(link);
    try writeWithMode(allocator, target, "abc", 0o600);
    const target_abs = try platform.realPath(allocator, platform.Str.from(target));
    defer allocator.free(target_abs);
    const t_z = try allocator.dupeSentinel(u8, target_abs, 0);
    defer allocator.free(t_z);
    const l_z = try allocator.dupeSentinel(u8, link, 0);
    defer allocator.free(l_z);
    if (std.c.symlink(t_z, l_z) != 0) return error.SymlinkFailed;

    const got = try read(link);
    try testing.expect(got == .bytes);
    defer allocator.free(got.bytes);
    try testing.expectEqualStrings("abc", got.bytes);

    if (std.c.chmod(t_z, 0o644) != 0) return error.ChmodFailed;
    try testing.expect((try read(link)) == .refused);
}

test "readFilePrivate: a missing file is NotFound, a directory or an oversized file an error" {
    const allocator = testing.allocator;
    const root = try scratch(allocator);
    defer allocator.free(root);
    defer platform.deleteTree(platform.Str.from(root)) catch {};
    const missing = try std.fs.path.join(allocator, &.{ root, "missing" });
    defer allocator.free(missing);
    try testing.expectError(error.NotFound, read(missing));

    const dir_z = try allocator.dupeSentinel(u8, root, 0);
    defer allocator.free(dir_z);
    if (std.c.chmod(dir_z, 0o700) != 0) return error.ChmodFailed;
    try testing.expectError(error.Io, read(root));

    const big = try std.fs.path.join(allocator, &.{ root, "big" });
    defer allocator.free(big);
    const bytes = try allocator.alloc(u8, 5000);
    defer allocator.free(bytes);
    @memset(bytes, 'a');
    try writeWithMode(allocator, big, bytes, 0o600);
    try testing.expectError(error.Io, read(big));
}
