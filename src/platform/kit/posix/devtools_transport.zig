//! The remote debugging transport over POSIX sockets and inherited pipes
//! (platform protocol 6.12, capability `devtools_transport`): a TCP listener
//! on 127.0.0.1 and its accepted connections, and the pipe pair of
//! --remote-debugging-pipe. Darwin and Linux.
//!
//! Chrome's DevToolsHttpHandler takes its listener from a
//! TCPServerSocketFactory bound to 127.0.0.1 (content/browser/devtools/
//! devtools_http_handler.cc; chrome/browser/devtools/
//! remote_debugging_server.cc), with SO_REUSEADDR as net::TCPServerSocket
//! sets it; that is what this does. Only loopback: Crane never binds another
//! address (tmp/plans/cdp-part1-design.md 2.1, "Security, as Chrome").

const std = @import("std");
const invariant = @import("invariant");
const builtin = @import("builtin");
const platform = @import("platform");
const tls_server = @import("tls_server.zig");

pub const devtoolsTlsServerNew = tls_server.devtoolsTlsServerNew;
pub const devtoolsTlsServerClose = tls_server.devtoolsTlsServerClose;
pub const devtoolsTlsAccept = tls_server.devtoolsTlsAccept;
pub const devtoolsTlsRead = tls_server.devtoolsTlsRead;
pub const devtoolsTlsWrite = tls_server.devtoolsTlsWrite;
pub const devtoolsTlsClose = tls_server.devtoolsTlsClose;

const c = std.c;
const Error = platform.Error;

const is_darwin = builtin.os.tag.isDarwin();
const is_linux = builtin.os.tag == .linux;

/// Darwin's SO_NOSIGPIPE (<sys/socket.h>): a write to a connection whose peer
/// has gone fails with EPIPE instead of raising SIGPIPE.
const darwin_so_nosigpipe: u32 = 0x1022;
/// Linux's MSG_NOSIGNAL: the same, per send.
const send_flags: u32 = if (is_linux) 0x4000 else 0;

fn lastError() c.E {
    return @fromBackingInt(@intCast(c._errno().*));
}

fn mapError(err: c.E) Error {
    return switch (err) {
        .ADDRINUSE => error.Busy,
        .ACCES, .PERM => error.AccessDenied,
        .NOMEM, .NOBUFS => error.OutOfMemory,
        .BADF => error.NotFound,
        else => error.Io,
    };
}

fn fdOf(handle: i64) c.fd_t {
    return @intCast(handle);
}

/// 127.0.0.1 in network order.
fn loopbackAddress(port: u16) c.sockaddr.in {
    return .{
        .port = std.mem.nativeToBig(u16, port),
        .addr = std.mem.nativeToBig(u32, 0x7f000001),
    };
}

pub fn devtoolsListen(port: u16) Error!platform.DevtoolsListener {
    const fd = c.socket(c.AF.INET, c.SOCK.STREAM, 0);
    if (fd < 0) return mapError(lastError());
    errdefer _ = c.close(fd);
    setCloseOnExec(fd);

    const one: c_int = 1;
    _ = c.setsockopt(fd, c.SOL.SOCKET, c.SO.REUSEADDR, &one, @sizeOf(c_int));

    var address = loopbackAddress(port);
    if (c.bind(fd, @ptrCast(&address), @sizeOf(c.sockaddr.in)) != 0) return mapError(lastError());
    // Chrome's backlog (devtools_http_handler.cc kBackLog = 10).
    if (c.listen(fd, 10) != 0) return mapError(lastError());

    var bound: c.sockaddr.in = undefined;
    var length: c.socklen_t = @sizeOf(c.sockaddr.in);
    if (c.getsockname(fd, @ptrCast(&bound), &length) != 0) return mapError(lastError());
    return .{ .handle = fd, .port = std.mem.bigToNative(u16, bound.port) };
}

/// Parse an IPv4 dotted-quad literal (`a.b.c.d`) into 4 network-order bytes.
pub fn parseIpv4(text: []const u8) ?[4]u8 {
    var out: [4]u8 = undefined;
    var it = std.mem.splitScalar(u8, text, '.');
    var i: usize = 0;
    while (it.next()) |part| {
        if (i >= 4 or part.len == 0 or part.len > 3) return null;
        if (part.len > 1 and part[0] == '0') return null;
        out[i] = std.fmt.parseUnsigned(u8, part, 10) catch return null;
        i += 1;
    }
    return if (i == 4) out else null;
}

extern "c" fn inet_pton(af: c_int, src: [*:0]const u8, dst: *anyopaque) c_int;

/// Parse an IPv6 literal (with or without surrounding `[...]`) into 16
/// network-order bytes via POSIX `inet_pton(AF_INET6, ...)`.
pub fn parseIpv6(text: []const u8) ?[16]u8 {
    var inner = text;
    if (inner.len >= 2 and inner[0] == '[' and inner[inner.len - 1] == ']') {
        inner = inner[1 .. inner.len - 1];
    }
    if (inner.len == 0 or inner.len >= 64) return null;
    if (std.mem.indexOfScalar(u8, inner, ':') == null) return null;
    var buf: [64]u8 = undefined;
    @memcpy(buf[0..inner.len], inner);
    buf[inner.len] = 0;
    var out: [16]u8 = undefined;
    if (inet_pton(c.AF.INET6, @ptrCast(&buf), &out) != 1) return null;
    return out;
}

pub fn devtoolsListenAddress(host: platform.Str, port: u16) Error!platform.DevtoolsListener {
    const raw = std.mem.trim(u8, host.slice(), " \t");
    if (raw.len == 0 or std.ascii.eqlIgnoreCase(raw, "localhost")) {
        return devtoolsListen(port);
    }
    if (parseIpv4(raw)) |octets| {
        const fd = c.socket(c.AF.INET, c.SOCK.STREAM, 0);
        if (fd < 0) return mapError(lastError());
        errdefer _ = c.close(fd);
        setCloseOnExec(fd);
        const one: c_int = 1;
        _ = c.setsockopt(fd, c.SOL.SOCKET, c.SO.REUSEADDR, &one, @sizeOf(c_int));
        var address: c.sockaddr.in = .{
            .port = std.mem.nativeToBig(u16, port),
            .addr = @bitCast(octets),
        };
        if (c.bind(fd, @ptrCast(&address), @sizeOf(c.sockaddr.in)) != 0) return mapError(lastError());
        if (c.listen(fd, 64) != 0) return mapError(lastError());
        var bound: c.sockaddr.in = undefined;
        var length: c.socklen_t = @sizeOf(c.sockaddr.in);
        if (c.getsockname(fd, @ptrCast(&bound), &length) != 0) return mapError(lastError());
        return .{ .handle = fd, .port = std.mem.bigToNative(u16, bound.port) };
    }
    if (parseIpv6(raw)) |octets| {
        const fd = c.socket(c.AF.INET6, c.SOCK.STREAM, 0);
        if (fd < 0) return mapError(lastError());
        errdefer _ = c.close(fd);
        setCloseOnExec(fd);
        const one: c_int = 1;
        _ = c.setsockopt(fd, c.SOL.SOCKET, c.SO.REUSEADDR, &one, @sizeOf(c_int));
        _ = c.setsockopt(fd, c.IPPROTO.IPV6, c.IPV6.V6ONLY, &one, @sizeOf(c_int));
        var address: c.sockaddr.in6 = .{
            .port = std.mem.nativeToBig(u16, port),
            .flowinfo = 0,
            .addr = octets,
            .scope_id = 0,
        };
        if (c.bind(fd, @ptrCast(&address), @sizeOf(c.sockaddr.in6)) != 0) return mapError(lastError());
        if (c.listen(fd, 64) != 0) return mapError(lastError());
        var bound: c.sockaddr.in6 = undefined;
        var length: c.socklen_t = @sizeOf(c.sockaddr.in6);
        if (c.getsockname(fd, @ptrCast(&bound), &length) != 0) return mapError(lastError());
        return .{ .handle = fd, .port = std.mem.bigToNative(u16, bound.port) };
    }
    return error.AccessDenied;
}

pub fn devtoolsWakeNew() Error!platform.DevtoolsWake {
    var fds: [2]c.fd_t = undefined;
    if (c.pipe(&fds) != 0) return mapError(lastError());
    setCloseOnExec(fds[0]);
    setCloseOnExec(fds[1]);
    return .{ .read = fds[0], .write = fds[1] };
}

pub fn devtoolsWake(wake: platform.DevtoolsWake) void {
    // One byte, never read: the read end stays readable, so every wait on it
    // - this one and any later one - returns at once.
    const byte = [1]u8{1};
    while (c.write(fdOf(wake.write), &byte, byte.len) < 0) {
        if (lastError() != .INTR) return;
    }
}

pub fn devtoolsWakeClose(wake: platform.DevtoolsWake) void {
    _ = c.close(fdOf(wake.read));
    _ = c.close(fdOf(wake.write));
}

/// Wait, with no timeout, until `fd` is readable (true) or `wake` was woken
/// (false; a wake wins when both are).
fn waitReadableOrWoken(fd: c.fd_t, wake: platform.DevtoolsWake) Error!bool {
    return switch (try waitReadableOrWokenFor(fd, wake, -1)) {
        .readable => true,
        .woken => false,
        .timed_out => invariant.fail(@src(), "a wait with no timeout never times out"),
    };
}

const Waited = enum { readable, woken, timed_out };

/// Wait until `fd` is readable, `wake` was woken (a wake wins when both
/// are), or `timeout_ms` passed (-1: never).
fn waitReadableOrWokenFor(fd: c.fd_t, wake: platform.DevtoolsWake, timeout_ms: c_int) Error!Waited {
    var poll_fds = [_]c.pollfd{
        .{ .fd = fd, .events = c.POLL.IN, .revents = 0 },
        .{ .fd = fdOf(wake.read), .events = c.POLL.IN, .revents = 0 },
    };
    while (true) {
        const ready = c.poll(&poll_fds, poll_fds.len, timeout_ms);
        if (ready < 0) {
            const err = lastError();
            // An interrupted timed wait starts its interval again: the
            // timeout only paces the FIFO's probes (readFifoOrWake).
            if (err == .INTR) continue;
            return mapError(err);
        }
        if (ready == 0) return .timed_out;
        if (poll_fds[1].revents != 0) return .woken;
        // Readable, or the peer's end closed (POLLHUP): the caller's read or
        // accept says which.
        if (poll_fds[0].revents != 0) return .readable;
    }
}

/// Darwin: whether `fd` is a FIFO - a named pipe, as `crane --mcp < fifo`
/// has for stdin. An anonymous pipe reports S_IFIFO too, but only a FIFO is
/// a file with a path (F_GETPATH; a pipe's fails with EBADF, measured by
/// lane cli2), and only a FIFO needs `readFifoOrWake`.
fn isDarwinFifo(fd: c.fd_t) bool {
    if (comptime !is_darwin) return false;
    var info: c.Stat = undefined;
    if (c.fstat(fd, &info) != 0) return false;
    if (!c.S.ISFIFO(@as(u32, info.mode))) return false;
    var path: [darwin_max_path_len]u8 = undefined;
    return c.fcntl(fd, c.F.GETPATH, &path) != -1;
}

/// Darwin's MAXPATHLEN (<sys/param.h>): F_GETPATH's buffer.
const darwin_max_path_len = 1024;

/// The first quiet interval of a FIFO's timed wait, doubled after each
/// probe up to `fifo_probe_max_ms`: a writer that closes right after its
/// last message is seen within tens of milliseconds, and an idle FIFO costs
/// one probe each `fifo_probe_max_ms`.
const fifo_probe_first_ms: c_int = 10;
const fifo_probe_max_ms: c_int = 250;

/// `devtoolsReadOrWake` on a Darwin FIFO. Darwin reports a FIFO readable
/// only while it holds bytes: when its last writer closes, poll raises no
/// POLLHUP (nor POLLIN), select nothing, and kqueue's EVFILT_READ no EV_EOF
/// - while read(2) returns 0, the end (measured by lane cli2 on Darwin
/// 27.2; an anonymous pipe reports POLLIN|POLLHUP and EV_EOF). Go's runtime
/// keeps FIFOs off its kqueue poller on Darwin for that reason and reads
/// them blocking (golang/go#24164; src/os/file_unix.go newFile: "closing
/// the last writer does not cause a kqueue event for any readers"). A
/// blocking read could not be woken here (the wake is for a client that
/// keeps its end open), so the wait is timed instead: bytes or a wake end
/// it as on any stream, and each quiet interval ends with one read that
/// cannot block - 0 is the end, EAGAIN a writer still there.
fn readFifoOrWake(fd: c.fd_t, buffer: []u8, wake: platform.DevtoolsWake) Error!?usize {
    var interval_ms = fifo_probe_first_ms;
    while (true) {
        switch (try waitReadableOrWokenFor(fd, wake, interval_ms)) {
            .woken => return null,
            .readable => return try devtoolsRead(.{ .handle = fd }, buffer),
            .timed_out => {
                if (try readWithoutBlocking(fd, buffer)) |n| return n;
                interval_ms = @min(interval_ms * 2, fifo_probe_max_ms);
            },
        }
    }
}

/// One read of `fd` that cannot block: what has arrived (0: the end), or
/// null when nothing has and a writer is still there (EAGAIN). O_NONBLOCK
/// is set for this read only and the flags restored after it: they belong
/// to the open file description, which another process may share.
fn readWithoutBlocking(fd: c.fd_t, buffer: []u8) Error!?usize {
    const flags = c.fcntl(fd, c.F.GETFL);
    if (flags < 0) return mapError(lastError());
    const nonblock: c_int = @bitCast(@as(u32, @bitCast(c.O{ .NONBLOCK = true })));
    const set_here = (flags & nonblock) == 0;
    if (set_here and c.fcntl(fd, c.F.SETFL, flags | nonblock) < 0) return mapError(lastError());
    defer if (set_here) {
        _ = c.fcntl(fd, c.F.SETFL, flags);
    };
    while (true) {
        const n = c.read(fd, buffer.ptr, buffer.len);
        if (n >= 0) return @intCast(n);
        const err = lastError();
        if (err == .INTR) continue;
        if (err == .AGAIN) return null;
        return mapError(err);
    }
}

pub fn devtoolsAccept(listener: platform.DevtoolsListener, wake: platform.DevtoolsWake) Error!?platform.DevtoolsStream {
    const fd = fdOf(listener.handle);
    const connection = while (true) {
        if (!try waitReadableOrWoken(fd, wake)) return null;
        const accepted = c.accept(fd, null, null);
        if (accepted >= 0) break accepted;
        const err = lastError();
        // The connection went before it was taken: wait again.
        if (err == .INTR or err == .AGAIN or err == .CONNABORTED) continue;
        return mapError(err);
    };
    setCloseOnExec(connection);
    if (is_darwin) {
        const one: c_int = 1;
        _ = c.setsockopt(connection, c.SOL.SOCKET, darwin_so_nosigpipe, &one, @sizeOf(c_int));
    }
    // CDP is small request/response messages: no Nagle delay, as Chrome's
    // TCPServerSocket sets TCP_NODELAY on what it accepts.
    const one: c_int = 1;
    _ = c.setsockopt(connection, c.IPPROTO.TCP, c.TCP.NODELAY, &one, @sizeOf(c_int));
    return .{ .handle = connection };
}

pub fn devtoolsRead(stream: platform.DevtoolsStream, buffer: []u8) Error!usize {
    const fd = fdOf(stream.handle);
    while (true) {
        const n = c.read(fd, buffer.ptr, buffer.len);
        if (n >= 0) return @intCast(n);
        const err = lastError();
        if (err == .INTR) continue;
        // A shut-down or reset connection ends like a closed one.
        if (err == .CONNRESET or err == .NOTCONN or err == .PIPE) return 0;
        return mapError(err);
    }
}

pub fn devtoolsReadOrWake(stream: platform.DevtoolsStream, buffer: []u8, wake: platform.DevtoolsWake) Error!?usize {
    const fd = fdOf(stream.handle);
    // A Darwin FIFO's end raises no event: its wait is timed (queue 187).
    if (is_darwin and isDarwinFifo(fd)) return readFifoOrWake(fd, buffer, wake);
    if (!try waitReadableOrWoken(fd, wake)) return null;
    return try devtoolsRead(stream, buffer);
}

pub fn devtoolsWrite(stream: platform.DevtoolsStream, bytes: platform.Bytes) Error!void {
    const fd = fdOf(stream.handle);
    var rest = bytes.slice();
    while (rest.len > 0) {
        const n = if (isSocket(fd)) c.send(fd, rest.ptr, rest.len, send_flags) else c.write(fd, rest.ptr, rest.len);
        if (n < 0) {
            const err = lastError();
            if (err == .INTR) continue;
            return error.Io;
        }
        rest = rest[@intCast(n)..];
    }
}

pub fn devtoolsShutdown(stream: platform.DevtoolsStream) void {
    // SHUT_RDWR ends a read blocked in another thread with 0 on both Linux
    // and Darwin. On a pipe it fails (ENOTSOCK); a pipe's reader ends when
    // its client closes its end.
    _ = c.shutdown(fdOf(stream.handle), c.SHUT.RDWR);
}

pub fn devtoolsClose(stream: platform.DevtoolsStream) void {
    _ = c.close(fdOf(stream.handle));
}

pub fn devtoolsCloseListener(listener: platform.DevtoolsListener) void {
    _ = c.close(fdOf(listener.handle));
}

pub fn devtoolsOpenInheritedPipe(read_fd: i32, write_fd: i32) Error!platform.DevtoolsPipe {
    if (c.fcntl(read_fd, c.F.GETFD) < 0) return error.NotFound;
    if (c.fcntl(write_fd, c.F.GETFD) < 0) return error.NotFound;
    setCloseOnExec(read_fd);
    setCloseOnExec(write_fd);
    return .{ .read = .{ .handle = read_fd }, .write = .{ .handle = write_fd } };
}

/// FD_CLOEXEC (<fcntl.h>): 1 on Linux and Darwin.
const fd_cloexec: c_int = 1;

fn setCloseOnExec(fd: c.fd_t) void {
    _ = c.fcntl(fd, c.F.SETFD, fd_cloexec);
}

/// Whether `fd` is a socket (send with no SIGPIPE) or a pipe (write).
fn isSocket(fd: c.fd_t) bool {
    var kind: c_int = 0;
    var length: c.socklen_t = @sizeOf(c_int);
    return c.getsockopt(fd, c.SOL.SOCKET, c.SO.TYPE, @ptrCast(&kind), &length) == 0;
}

test "devtoolsListen binds a free loopback port when asked for 0; a woken wake ends an accept with nothing to take, then and every time after" {
    const listener = try devtoolsListen(0);
    defer devtoolsCloseListener(listener);
    try std.testing.expect(listener.port != 0);
    const wake = try devtoolsWakeNew();
    defer devtoolsWakeClose(wake);
    devtoolsWake(wake);
    try std.testing.expect((try devtoolsAccept(listener, wake)) == null);
    try std.testing.expect((try devtoolsAccept(listener, wake)) == null);
}

test {
    _ = tls_server;
}
