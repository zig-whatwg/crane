//! Lane cli2 (queue 187): platform.devtoolsReadOrWake on a FIFO - a named
//! pipe, as `crane --mcp < fifo` reads its client's messages - ends with 0
//! once the last writer closes, as it does on a pipe (docs/platform-protocol.md
//! 6.12: "0: the peer closed its end").
//!
//! On Darwin no readiness call reports a FIFO's writers going: poll, select
//! and kqueue's EVFILT_READ report its bytes only - no POLLHUP, no EV_EOF -
//! while read(2) returns 0 (measured by lane cli2 on Darwin 27.2; an
//! anonymous pipe reports POLLIN|POLLHUP and EV_EOF). Go's runtime keeps
//! FIFOs off its kqueue poller on Darwin for that reason (golang/go#24164,
//! src/os/file_unix.go newFile). Linux's poll reports POLLHUP for a FIFO
//! whose writers have gone, so these tests pass there before and after.
//!
//! Each test has a watchdog: a wait that the end never ends is woken after
//! `watchdog_ms`, and the read's null fails the test instead of hanging it.

const std = @import("std");
const testing = std.testing;
const platform = @import("platform");
const c = std.c;

extern "c" fn mkfifo(path: [*:0]const u8, mode: c.mode_t) c_int;

const line = "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"initialize\"}\n";
const watchdog_ms: u64 = 5_000;

/// A FIFO in a fresh temporary directory: its read end open and blocking (as
/// a shell's `< fifo` opens it), its write end open.
const Fifo = struct {
    tmp: testing.TmpDir,
    read: c.fd_t,
    write: c.fd_t,

    fn open() !Fifo {
        var tmp = testing.tmpDir(.{});
        errdefer tmp.cleanup();
        const dir = try tmp.dir.realPathFileAlloc(testing.io, ".", testing.allocator);
        defer testing.allocator.free(dir);
        const path = try std.fs.path.joinZ(testing.allocator, &.{ dir, "stdin.fifo" });
        defer testing.allocator.free(path);
        if (mkfifo(path, 0o600) != 0) return error.MkfifoFailed;
        // Non-blocking, so the open does not wait for a writer; then the
        // writer; then the read end blocks again.
        const read = c.open(path, .{ .ACCMODE = .RDONLY, .NONBLOCK = true });
        if (read < 0) return error.OpenFailed;
        errdefer _ = c.close(read);
        const write = c.open(path, .{ .ACCMODE = .WRONLY });
        if (write < 0) return error.OpenFailed;
        errdefer _ = c.close(write);
        const flags = c.fcntl(read, c.F.GETFL);
        if (flags < 0) return error.FcntlFailed;
        const nonblock: c_int = @bitCast(@as(u32, @bitCast(c.O{ .NONBLOCK = true })));
        if (c.fcntl(read, c.F.SETFL, flags & ~nonblock) < 0) return error.FcntlFailed;
        return .{ .tmp = tmp, .read = read, .write = write };
    }

    fn stream(self: *const Fifo) platform.DevtoolsStream {
        return .{ .handle = self.read };
    }

    /// The write end, for a helper thread to close; no longer this one's.
    fn takeWrite(self: *Fifo) c.fd_t {
        const fd = self.write;
        self.write = -1;
        return fd;
    }

    fn close(self: *Fifo) void {
        if (self.write >= 0) _ = c.close(self.write);
        _ = c.close(self.read);
        self.tmp.cleanup();
    }
};

fn writeAll(fd: c.fd_t, bytes: []const u8) !void {
    var rest = bytes;
    while (rest.len > 0) {
        const n = c.write(fd, rest.ptr, rest.len);
        if (n <= 0) return error.WriteFailed;
        rest = rest[@intCast(n)..];
    }
}

/// The other side of a test, on a thread of its own: after `act_after_ms`
/// it writes `write_line` (if any) and closes the write end (if
/// `close_write`), or wakes the reader (if `wake_instead`); then, unless the
/// test is done first, it wakes the reader after `watchdog_ms`.
const Helper = struct {
    write: c.fd_t,
    wake: platform.DevtoolsWake,
    act_after_ms: u64 = 0,
    write_line: ?[]const u8 = null,
    close_write: bool = false,
    wake_instead: bool = false,
    done: std.atomic.Value(bool) = .init(false),

    fn run(context: ?*anyopaque) callconv(.c) void {
        const self: *Helper = @ptrCast(@alignCast(context.?));
        platform.sleepThread(self.act_after_ms * std.time.ns_per_ms);
        if (self.write_line) |bytes| writeAll(self.write, bytes) catch {};
        if (self.close_write) _ = c.close(self.write);
        if (self.wake_instead) {
            platform.devtoolsWake(self.wake);
            return;
        }
        var waited: u64 = 0;
        while (waited < watchdog_ms) : (waited += 10) {
            if (self.done.load(.acquire)) return;
            platform.sleepThread(10 * std.time.ns_per_ms);
        }
        platform.devtoolsWake(self.wake);
    }
};

/// One devtoolsReadOrWake with `helper` running beside it; the helper is
/// joined before the result is returned.
fn readWith(fifo: *const Fifo, buffer: []u8, helper: *Helper) !?usize {
    const thread = try platform.spawnThread(.{ .name = .from("fifo-helper") }, Helper.run, helper);
    const result = platform.devtoolsReadOrWake(fifo.stream(), buffer, helper.wake);
    helper.done.store(true, .release);
    platform.joinThread(thread);
    return result;
}

test "devtoolsReadOrWake on a FIFO: the line, then 0 when the writer closes while the reader waits" {
    if (comptime platform.capabilities.devtools_transport == .unsupported) return error.SkipZigTest;
    var fifo = try Fifo.open();
    defer fifo.close();
    const wake = try platform.devtoolsWakeNew();
    defer platform.devtoolsWakeClose(wake);
    var buffer: [256]u8 = undefined;

    try writeAll(fifo.write, line);
    const n = (try platform.devtoolsReadOrWake(fifo.stream(), &buffer, wake)) orelse return error.Woken;
    try testing.expectEqualStrings(line, buffer[0..n]);

    var helper: Helper = .{ .write = fifo.takeWrite(), .wake = wake, .act_after_ms = 100, .close_write = true };
    // null: the watchdog woke a wait the end never ended.
    try testing.expectEqual(@as(?usize, 0), try readWith(&fifo, &buffer, &helper));
}

test "devtoolsReadOrWake on a FIFO: the line, then 0 when the writer wrote and closed before the reader waited" {
    if (comptime platform.capabilities.devtools_transport == .unsupported) return error.SkipZigTest;
    var fifo = try Fifo.open();
    defer fifo.close();
    const wake = try platform.devtoolsWakeNew();
    defer platform.devtoolsWakeClose(wake);
    var buffer: [256]u8 = undefined;

    const write = fifo.takeWrite();
    try writeAll(write, line);
    _ = c.close(write);
    const n = (try platform.devtoolsReadOrWake(fifo.stream(), &buffer, wake)) orelse return error.Woken;
    try testing.expectEqualStrings(line, buffer[0..n]);

    var helper: Helper = .{ .write = -1, .wake = wake };
    try testing.expectEqual(@as(?usize, 0), try readWith(&fifo, &buffer, &helper));
}

test "devtoolsReadOrWake on a FIFO: a line written after a quiet spell is read whole, and the end comes after it" {
    if (comptime platform.capabilities.devtools_transport == .unsupported) return error.SkipZigTest;
    var fifo = try Fifo.open();
    defer fifo.close();
    const wake = try platform.devtoolsWakeNew();
    defer platform.devtoolsWakeClose(wake);
    var buffer: [256]u8 = undefined;

    // Quiet for 400 ms (several probes of a timed wait), then a line, then
    // the end.
    var helper: Helper = .{ .write = fifo.takeWrite(), .wake = wake, .act_after_ms = 400, .write_line = line, .close_write = true };
    const thread = try platform.spawnThread(.{ .name = .from("fifo-helper") }, Helper.run, &helper);
    var got: std.ArrayList(u8) = .empty;
    defer got.deinit(testing.allocator);
    const ended: anyerror!bool = while (true) {
        const n = platform.devtoolsReadOrWake(fifo.stream(), &buffer, wake) catch |err| break err;
        if (n) |count| {
            if (count == 0) break true;
            got.appendSlice(testing.allocator, buffer[0..count]) catch |err| break err;
        } else break false;
    };
    helper.done.store(true, .release);
    platform.joinThread(thread);
    try testing.expectEqualStrings(line, got.items);
    // false: the watchdog woke a wait the end never ended.
    try testing.expect(try ended);
}

test "devtoolsReadOrWake on a FIFO whose writer stays open: no false end, and a wake still ends the wait" {
    if (comptime platform.capabilities.devtools_transport == .unsupported) return error.SkipZigTest;
    var fifo = try Fifo.open();
    defer fifo.close();
    const wake = try platform.devtoolsWakeNew();
    defer platform.devtoolsWakeClose(wake);
    var buffer: [256]u8 = undefined;

    // Woken after 400 ms with the writer still open: null, never 0.
    var helper: Helper = .{ .write = fifo.write, .wake = wake, .act_after_ms = 400, .wake_instead = true };
    try testing.expectEqual(@as(?usize, null), try readWith(&fifo, &buffer, &helper));
}
