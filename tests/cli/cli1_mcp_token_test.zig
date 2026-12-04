//! Lane cli1 (GitHub #110): a stable bearer token for the HTTP MCP server
//! across restarts, for both front ends (tools/browser_cli.zig).
//!
//! - `--mcp-token-file=<path>`: the token is read from the file when it
//!   exists - a file only its owner may read or write (platform.
//!   readFilePrivate) - else a new 256-bit token is made and written there,
//!   owner-only (0600). VS Code's server takes `--connection-token-file` the
//!   same way; Jupyter a configured token.
//! - `CRANE_MCP_TOKEN`: the token itself, at least 32 characters of RFC 6750
//!   b64token. The flag and the variable together are an error.
//! - Neither: a fresh token per start, as before.
//! - The startup banner says where the token came from and prints only a
//!   per-start token; no error message ever holds one.

const std = @import("std");
const testing = std.testing;
const crane = @import("crane");
const cli = crane.browser_cli;
const browser_mod = @import("browser");
const devtools = @import("devtools");
const platform = @import("platform");

/// `n` copies of `c`, comptime (Zig 0.17 has no `**`).
fn rep(comptime c: u8, comptime n: usize) *const [n]u8 {
    const a: [n]u8 = comptime @splat(c);
    return &a;
}

const good_variable = "abcdefghijklmnopqrstuvwxyzABCDEF0123456789-._~+/==";

fn parse(mode: cli.Mode, args: []const []const u8) !cli.Options {
    var bad: []const u8 = "";
    return cli.parse(mode, args, &bad);
}

/// A scratch directory's absolute path, OWNED; `tmp` holds it.
fn scratchPath(tmp: *std.testing.TmpDir) ![:0]u8 {
    return tmp.dir.realPathFileAlloc(testing.io, ".", testing.allocator);
}

fn modeOf(path: []const u8) !u32 {
    const st = try std.Io.Dir.cwd().statFile(testing.io, path, .{});
    return @intCast(st.permissions.toMode() & 0o777);
}

fn resolve(options: cli.Options, variable: ?[]const u8, http: bool, problem: *cli.McpTokenProblem) cli.McpTokenError!cli.McpToken {
    return cli.resolveMcpToken(testing.allocator, options, variable, http, problem);
}

test "mcp token: both front ends take --mcp-token-file=<path> and --mcp-token-file <path>" {
    for ([_]cli.Mode{ .crane, .repl }) |mode| {
        try testing.expectEqualStrings("/a/token", (try parse(mode, &.{ "--mcp-port=0", "--mcp-token-file=/a/token" })).mcp_token_file.?);
        try testing.expectEqualStrings("/a/token", (try parse(mode, &.{ "--mcp-port=0", "--mcp-token-file", "/a/token" })).mcp_token_file.?);
        try testing.expectEqual(@as(?[]const u8, null), (try parse(mode, &.{"--mcp-port=0"})).mcp_token_file);
        var bad: []const u8 = "";
        try testing.expectError(error.MissingValue, cli.parse(mode, &.{"--mcp-token-file="}, &bad));
        try testing.expectError(error.MissingValue, cli.parse(mode, &.{"--mcp-token-file"}, &bad));
    }
}

test "mcp token: a token is 32 to 512 characters of RFC 6750 b64token" {
    try testing.expect(cli.isValidMcpToken(good_variable));
    try testing.expect(cli.isValidMcpToken(rep('a', 32)));
    try testing.expect(cli.isValidMcpToken(rep('a', 512)));
    try testing.expect(!cli.isValidMcpToken(rep('a', 31)));
    try testing.expect(!cli.isValidMcpToken(rep('a', 513)));
    try testing.expect(!cli.isValidMcpToken(""));
    // A space, a quote, a control character or a non-ASCII byte cannot
    // travel in the header unchanged; "=" is padding only, at the end.
    try testing.expect(!cli.isValidMcpToken(rep('a', 31) ++ " "));
    try testing.expect(!cli.isValidMcpToken(rep('a', 31) ++ "\""));
    try testing.expect(!cli.isValidMcpToken(rep('a', 31) ++ "\n"));
    try testing.expect(!cli.isValidMcpToken(rep('a', 31) ++ "\xc3"));
    try testing.expect(!cli.isValidMcpToken(rep('a', 16) ++ "=" ++ rep('a', 16)));
    try testing.expect(!cli.isValidMcpToken(rep('=', 32)));
}

test "mcp token: with neither the flag nor the variable, the server makes a fresh one each start" {
    var problem: cli.McpTokenProblem = .{};
    var token = try resolve(try parse(.crane, &.{}), null, true, &problem);
    defer token.deinit(testing.allocator);
    try testing.expectEqual(@as(?[]u8, null), token.token);
    try testing.expectEqual(cli.McpTokenSource.per_start, token.source);
}

test "mcp token: CRANE_MCP_TOKEN sets the token; a short or malformed one is refused" {
    var problem: cli.McpTokenProblem = .{};
    var token = try resolve(try parse(.crane, &.{}), good_variable, true, &problem);
    defer token.deinit(testing.allocator);
    try testing.expectEqualStrings(good_variable, token.token.?);
    try testing.expectEqual(cli.McpTokenSource.variable, token.source);

    try testing.expectError(error.InvalidMcpTokenVariable, resolve(try parse(.crane, &.{}), rep('a', 31), true, &problem));
    try testing.expectError(error.InvalidMcpTokenVariable, resolve(try parse(.crane, &.{}), rep('a', 40) ++ " ", true, &problem));
    try testing.expectEqual(@as(u8, 2), cli.mcpTokenExitCode(error.InvalidMcpTokenVariable));
}

test "mcp token: the flag and the variable together are an error, before any file is touched" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const dir = try scratchPath(&tmp);
    defer testing.allocator.free(dir);
    const path = try std.fs.path.join(testing.allocator, &.{ dir, "token" });
    defer testing.allocator.free(path);
    const flag = try std.fmt.allocPrint(testing.allocator, "--mcp-token-file={s}", .{path});
    defer testing.allocator.free(flag);

    var problem: cli.McpTokenProblem = .{};
    try testing.expectError(error.McpTokenTwice, resolve(try parse(.crane, &.{flag}), good_variable, true, &problem));
    try testing.expectEqual(@as(u8, 2), cli.mcpTokenExitCode(error.McpTokenTwice));
    try testing.expectError(error.FileNotFound, tmp.dir.access(testing.io, "token", .{}));
}

test "mcp token: the flag with no HTTP MCP server is an error; the variable is then ignored" {
    var problem: cli.McpTokenProblem = .{};
    try testing.expectError(error.McpTokenFileUnused, resolve(try parse(.crane, &.{ "--mcp", "--mcp-token-file=/x/token" }), null, false, &problem));
    var token = try resolve(try parse(.crane, &.{"--mcp"}), good_variable, false, &problem);
    defer token.deinit(testing.allocator);
    try testing.expectEqual(@as(?[]u8, null), token.token);
}

test "mcp token: a missing token file gets a new 256-bit token, owner-only; the next start reads the same token" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const dir = try scratchPath(&tmp);
    defer testing.allocator.free(dir);
    const path = try std.fs.path.join(testing.allocator, &.{ dir, "token" });
    defer testing.allocator.free(path);
    const flag = try std.fmt.allocPrint(testing.allocator, "--mcp-token-file={s}", .{path});
    defer testing.allocator.free(flag);
    const options = try parse(.crane, &.{flag});

    var problem: cli.McpTokenProblem = .{};
    var first = try resolve(options, null, true, &problem);
    defer first.deinit(testing.allocator);
    try testing.expectEqual(cli.McpTokenSource.file_created, first.source);
    try testing.expectEqualStrings(path, first.file.?);
    try testing.expectEqual(@as(usize, 64), first.token.?.len);
    for (first.token.?) |c| try testing.expect(std.ascii.isDigit(c) or (c >= 'a' and c <= 'f'));
    try testing.expectEqual(@as(u32, 0o600), try modeOf(path));
    const saved = try std.Io.Dir.cwd().readFileAlloc(testing.io, path, testing.allocator, .limited(4096));
    defer testing.allocator.free(saved);
    try testing.expectEqualStrings(first.token.?, std.mem.trimEnd(u8, saved, "\n"));

    // A restart: the same token, read from the file.
    var second = try resolve(options, null, true, &problem);
    defer second.deinit(testing.allocator);
    try testing.expectEqual(cli.McpTokenSource.file_read, second.source);
    try testing.expectEqualStrings(first.token.?, second.token.?);

    // The repl reads the same file the same way.
    const repl_options = try parse(.repl, &.{ "--mcp-port=0", flag });
    var third = try resolve(repl_options, null, true, &problem);
    defer third.deinit(testing.allocator);
    try testing.expectEqualStrings(first.token.?, third.token.?);
}

test "mcp token: a token file other users may read is refused, and its token never printed" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const dir = try scratchPath(&tmp);
    defer testing.allocator.free(dir);
    const path = try std.fs.path.join(testing.allocator, &.{ dir, "token" });
    defer testing.allocator.free(path);
    const flag = try std.fmt.allocPrint(testing.allocator, "--mcp-token-file={s}", .{path});
    defer testing.allocator.free(flag);
    const options = try parse(.crane, &.{flag});
    const secret = "s3cretTOKENs3cretTOKENs3cretTOKEN42";
    try tmp.dir.writeFile(testing.io, .{ .sub_path = "token", .data = secret ++ "\n" });
    const path_z = try testing.allocator.dupeSentinel(u8, path, 0);
    defer testing.allocator.free(path_z);
    try testing.expectEqual(@as(c_int, 0), std.c.chmod(path_z, 0o644));

    var problem: cli.McpTokenProblem = .{};
    try testing.expectError(error.McpTokenFileShared, resolve(options, null, true, &problem));
    try testing.expectEqual(@as(u32, 0o644), problem.refusal.?.permissions);
    try testing.expectEqual(@as(u8, 1), cli.mcpTokenExitCode(error.McpTokenFileShared));

    var out: std.Io.Writer.Allocating = .init(testing.allocator);
    defer out.deinit();
    try cli.writeMcpTokenError(&out.writer, "crane", error.McpTokenFileShared, options, problem);
    try testing.expect(std.mem.indexOf(u8, out.written(), "mode 0644") != null);
    try testing.expect(std.mem.indexOf(u8, out.written(), "chmod 600") != null);
    try testing.expect(std.mem.indexOf(u8, out.written(), secret) == null);

    // Made owner-only, the same file is read.
    try testing.expectEqual(@as(c_int, 0), std.c.chmod(path_z, 0o600));
    var token = try resolve(options, null, true, &problem);
    defer token.deinit(testing.allocator);
    try testing.expectEqualStrings(secret, token.token.?);
}

test "mcp token: a token file holding no usable token, or in no directory, is an error that prints no token" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const dir = try scratchPath(&tmp);
    defer testing.allocator.free(dir);
    const path = try std.fs.path.join(testing.allocator, &.{ dir, "token" });
    defer testing.allocator.free(path);
    const flag = try std.fmt.allocPrint(testing.allocator, "--mcp-token-file={s}", .{path});
    defer testing.allocator.free(flag);
    const options = try parse(.crane, &.{flag});
    try tmp.dir.writeFile(testing.io, .{ .sub_path = "token", .data = "shortTOKEN\n" });
    const path_z = try testing.allocator.dupeSentinel(u8, path, 0);
    defer testing.allocator.free(path_z);
    try testing.expectEqual(@as(c_int, 0), std.c.chmod(path_z, 0o600));

    var problem: cli.McpTokenProblem = .{};
    try testing.expectError(error.InvalidMcpTokenFile, resolve(options, null, true, &problem));
    var out: std.Io.Writer.Allocating = .init(testing.allocator);
    defer out.deinit();
    try cli.writeMcpTokenError(&out.writer, "crane", error.InvalidMcpTokenFile, options, problem);
    try testing.expect(std.mem.indexOf(u8, out.written(), "shortTOKEN") == null);

    // The variable's value is never echoed either.
    out.clearRetainingCapacity();
    try cli.writeMcpTokenError(&out.writer, "crane", error.InvalidMcpTokenVariable, options, problem);
    try testing.expect(std.mem.indexOf(u8, out.written(), "CRANE_MCP_TOKEN") != null);

    const nowhere = try std.fs.path.join(testing.allocator, &.{ dir, "no-such-dir", "token" });
    defer testing.allocator.free(nowhere);
    const nowhere_flag = try std.fmt.allocPrint(testing.allocator, "--mcp-token-file={s}", .{nowhere});
    defer testing.allocator.free(nowhere_flag);
    try testing.expectError(error.McpTokenFileFailed, resolve(try parse(.crane, &.{nowhere_flag}), null, true, &problem));
}

test "mcp token: the banner prints only a per-start token, and says where any other came from" {
    var out: std.Io.Writer.Allocating = .init(testing.allocator);
    defer out.deinit();
    const token = rep('f', 64);
    const base: crane.BannerInfo = .{ .version = "0.1.0", .git_sha = "abc", .mcp_port = 9223, .mcp_bearer_token = token };

    try crane.writeStartupBanner(&out.writer, base);
    try testing.expect(std.mem.indexOf(u8, out.written(), "MCP bearer token: " ++ token ++ "\n") != null);

    var info = base;
    info.mcp_token_source = .variable;
    out.clearRetainingCapacity();
    try crane.writeStartupBanner(&out.writer, info);
    try testing.expect(std.mem.indexOf(u8, out.written(), "MCP bearer token: from CRANE_MCP_TOKEN\n") != null);
    try testing.expect(std.mem.indexOf(u8, out.written(), token) == null);

    info.mcp_token_source = .file_read;
    info.mcp_token_file = "/a/token";
    out.clearRetainingCapacity();
    try crane.writeStartupBanner(&out.writer, info);
    try testing.expect(std.mem.indexOf(u8, out.written(), "MCP bearer token: read from /a/token\n") != null);
    try testing.expect(std.mem.indexOf(u8, out.written(), token) == null);

    info.mcp_token_source = .file_created;
    out.clearRetainingCapacity();
    try crane.writeStartupBanner(&out.writer, info);
    try testing.expect(std.mem.indexOf(u8, out.written(), "MCP bearer token: new, written to /a/token\n") != null);
    try testing.expect(std.mem.indexOf(u8, out.written(), token) == null);
}

fn connectV4(port: u16) !std.c.fd_t {
    const fd = std.c.socket(std.c.AF.INET, std.c.SOCK.STREAM, 0);
    if (fd < 0) return error.SocketFailed;
    errdefer _ = std.c.close(fd);
    var addr: std.c.sockaddr.in = .{
        .port = std.mem.nativeToBig(u16, port),
        .addr = std.mem.nativeToBig(u32, 0x7f000001),
    };
    if (std.c.connect(fd, @ptrCast(&addr), @sizeOf(std.c.sockaddr.in)) != 0) return error.ConnectFailed;
    return fd;
}

/// The HTTP status of a server/discover request carrying `token`.
fn statusWith(port: u16, token: []const u8) !u16 {
    const body = "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"server/discover\",\"params\":{\"_meta\":{\"io.modelcontextprotocol/protocolVersion\":\"2026-07-28\",\"io.modelcontextprotocol/clientCapabilities\":{}}}}";
    const req = try std.fmt.allocPrint(testing.allocator, "POST /mcp HTTP/1.1\r\nHost: 127.0.0.1:{d}\r\nAuthorization: Bearer {s}\r\nAccept: application/json, text/event-stream\r\nContent-Type: application/json\r\nMCP-Protocol-Version: 2026-07-28\r\nMcp-Method: server/discover\r\nContent-Length: {d}\r\nConnection: close\r\n\r\n{s}", .{ port, token, body.len, body });
    defer testing.allocator.free(req);
    const fd = try connectV4(port);
    defer _ = std.c.close(fd);
    var rest: []const u8 = req;
    while (rest.len > 0) {
        const n = std.c.send(fd, rest.ptr, rest.len, 0);
        if (n <= 0) return error.SendFailed;
        rest = rest[@intCast(n)..];
    }
    var buf: [256]u8 = undefined;
    var got: usize = 0;
    while (got < "HTTP/1.1 200".len) {
        const n = std.c.recv(fd, buf[got..].ptr, buf.len - got, 0);
        if (n <= 0) return error.ReadFailed;
        got += @intCast(n);
    }
    return std.fmt.parseUnsigned(u16, buf["HTTP/1.1 ".len.."HTTP/1.1 200".len], 10);
}

test "mcp token: the HTTP MCP server takes the host's token, accepts it and refuses any other" {
    if (!devtools.enabled) return error.SkipZigTest;
    const host = try browser_mod.BrowserHost.start(testing.allocator, .{});
    defer host.stop();
    const dt_server = try devtools.Server.start(testing.allocator, .{ .default_host = host });
    defer dt_server.stop();

    const given = good_variable;
    const http_srv = try devtools.mcp.http.HttpServer.start(testing.allocator, dt_server, .{
        .host = "127.0.0.1",
        .port = 0,
        .bearer_token = given,
    });
    defer http_srv.stop();
    try testing.expectEqualStrings(given, http_srv.bearerToken());
    // Copied: the caller's string need not outlive start.
    try testing.expect(http_srv.bearerToken().ptr != given.ptr);

    try testing.expectEqual(@as(u16, 200), try statusWith(http_srv.boundPort(), given));
    try testing.expectEqual(@as(u16, 401), try statusWith(http_srv.boundPort(), given[0 .. given.len - 1]));
    try testing.expectEqual(@as(u16, 401), try statusWith(http_srv.boundPort(), rep('f', 64)));
}
