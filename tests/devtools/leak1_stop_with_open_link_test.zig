//! Stopping the DevTools server while an in-process link is still open
//! (GitHub #202, lane leak1).
//!
//! Crane's MCP server speaks CDP to the DevTools server through an
//! in-process link (devtools.Server.openLocal, devtools.LocalLink), whose
//! `send` and `close` read the server. So the MCP server - the link - must
//! go first: the console's shutdown and the MCP harnesses stop them in that
//! order. Nothing enforced it, and an embedder that stopped the DevTools
//! server first read freed memory at the link's next send or close. Now
//! Server.stop fails first, with a named invariant failure that says which
//! link is open.
//!
//! That failure ends its process, so it runs in a child: this test
//! executable itself, as gtest's "threadsafe" death tests re-run the test
//! binary - started in the test runner's own server mode (`--listen=-`,
//! the protocol tools/test_launcher speaks), asked to run only the FIXTURE
//! test below, which does the wrong order when the environment asks for it
//! (`fixture_env`) and skips otherwise. No second engine-linked executable
//! is built for it.

const std = @import("std");
const builtin = @import("builtin");
const testing = std.testing;
const browser_mod = @import("browser");
const devtools = @import("devtools");

const LeakChecked = @import("root").poisoning.DebugAllocator(.{ .thread_safe = true });

/// Set in the child's environment: the fixture test runs its wrong order.
const fixture_env = "CRANE_LEAK1_STOP_WITH_OPEN_LINK";

/// The fixture test's name, as the test runner lists it (the end of it).
const fixture_name = "leak1 FIXTURE (#202): the DevTools server stopped while an in-process link is open";

test "leak1 FIXTURE (#202): the DevTools server stopped while an in-process link is open" {
    // Only in the child the test below starts.
    if (testing.environ.getPosix(fixture_env) == null) return error.SkipZigTest;
    var gpa: LeakChecked = .init;
    const allocator = gpa.allocator();
    const host = try browser_mod.BrowserHost.start(allocator, .{});
    const server = try devtools.Server.start(allocator, .{ .default_host = host });
    const link = try server.openLocal();
    try link.send("{\"id\":1,\"method\":\"Browser.getVersion\"}");
    // The wrong order: the server first. Its stop must fail here, naming
    // the open link. Before the check it freed the server, and the link's
    // close below read it (a use-after-free; the poisoning allocator makes
    // it a fault).
    server.stop();
    link.close();
    host.stop();
    return error.StopDidNotRefuse;
}

/// The child's run of the fixture test: how it ended, and its stderr
/// (OWNED by `allocator`).
const ChildRun = struct {
    term: std.process.Child.Term,
    stderr: []u8,
};

/// Run the fixture test alone in a child of this executable.
fn runFixture(allocator: std.mem.Allocator) !ChildRun {
    const io = testing.io;
    // Its index in this executable's tests: the child is this executable.
    const index: u32 = for (builtin.test_functions, 0..) |test_fn, i| {
        if (std.mem.endsWith(u8, test_fn.name, fixture_name)) break @intCast(i);
    } else return error.NoFixtureTest;

    const exe = try std.process.executablePathAlloc(io, allocator);
    defer allocator.free(exe);
    var environment = try testing.environ.createMap(allocator);
    defer environment.deinit();
    try environment.put(fixture_env, "1");
    // The child runs one test, alone: no busy neighbour Browser beside it.
    _ = environment.swapRemove("CRANE_TEST_MANY_BROWSERS");

    var child = try std.process.spawn(io, .{
        .argv = &.{ exe, "--listen=-" },
        .environ_map = &environment,
        .stdin = .pipe,
        .stdout = .pipe,
        .stderr = .pipe,
    });
    defer child.kill(io);

    // The runner's protocol (std.zig.Client.Message): run_test with the
    // fixture's index, then exit. Written whole, then closed.
    const Header = std.zig.Client.Message.Header;
    var request: [2 * @sizeOf(Header) + @sizeOf(u32)]u8 = undefined;
    var w: std.Io.Writer = .fixed(&request);
    try w.writeStruct(Header{ .tag = .run_test, .bytes_len = @sizeOf(u32) }, .little);
    try w.writeInt(u32, index, .little);
    try w.writeStruct(Header{ .tag = .exit, .bytes_len = 0 }, .little);
    try child.stdin.?.writeStreamingAll(io, w.buffered());
    child.stdin.?.close(io);
    child.stdin = null;

    // Its stdout (the protocol's answers) and stderr, to their end.
    var multi_reader_buffer: std.Io.File.MultiReader.Buffer(2) = undefined;
    var multi_reader: std.Io.File.MultiReader = undefined;
    multi_reader.init(allocator, io, multi_reader_buffer.toStreams(), &.{ child.stdout.?, child.stderr.? });
    defer multi_reader.deinit();
    const deadline: std.Io.Timeout = .{ .duration = .{ .raw = .fromSeconds(120), .clock = .awake } };
    while (multi_reader.fill(64, deadline)) |_| {} else |err| switch (err) {
        error.EndOfStream => {},
        else => |e| return e,
    }
    try multi_reader.checkAnyError();
    const term = try child.wait(io);
    return .{ .term = term, .stderr = try multi_reader.toOwnedSlice(1) };
}

test "leak1 RED (#202): Server.stop with an in-process link open fails with the named invariant, naming the link - no use-after-free" {
    const allocator = testing.allocator;
    const run = try runFixture(allocator);
    defer allocator.free(run.stderr);
    const ok = std.mem.indexOf(u8, run.stderr, "invariant failed at devtools:server.zig:") != null and
        std.mem.indexOf(u8, run.stderr, "in refuseStopWithOpenLink\ndevtools Server.stop with an in-process LocalLink (the MCP server's) still open") != null and
        std.mem.indexOf(u8, run.stderr, "in-process link(s) still open, the first on connection ") != null;
    if (!ok) std.debug.print("the fixture's child ended {any}; its stderr:\n{s}\n", .{ run.term, run.stderr });
    try testing.expect(ok);
    // It ended by that panic: not a clean exit, and no fault after it.
    try testing.expect(!run.term.success());
    try testing.expect(std.mem.indexOf(u8, run.stderr, "Segmentation fault") == null);
    try testing.expect(std.mem.indexOf(u8, run.stderr, "General protection") == null);
}

test "leak1 GUARD (#202): the documented order - the link closed, then the DevTools server stopped - still stops cleanly" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    const host = try browser_mod.BrowserHost.start(allocator, .{});
    defer host.stop();
    const server = try devtools.Server.start(allocator, .{ .default_host = host });
    defer server.stop();
    // Two links, closed in either order: the server stops after both.
    const first = try server.openLocal();
    const second = try server.openLocal();
    try first.send("{\"id\":1,\"method\":\"Browser.getVersion\"}");
    second.close();
    first.close();
}
