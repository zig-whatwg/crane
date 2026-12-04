//! Custom panic and fatal-signal crash handler for the shipped `crane` CLI.
//!
//! Exports:
//! - `PanicHandler(comptime info)` -> `pub const panic = crash_handler.PanicHandler(build_info);`
//! - `handleSegfault` -> `pub const debug = struct { pub const handleSegfault = crash_handler.handleSegfault; };`
//! - `installSignalHandlers(info)` -> installs POSIX handlers for SIGSEGV, SIGABRT,
//!   SIGBUS, SIGILL, and SIGFPE using the thread's alternate signal stack (`SA.ONSTACK`).
//! - Pure `writeHeader` / `writeFooter` formatting helpers for unit testing.
//! - `setCrashLog(path)` -> the crash log (GitHub #113): every crash also
//!   appends one compact entry to that file, before the stderr banner, so a
//!   crash whose stderr nobody keeps (an MCP client's pipe) still leaves a
//!   record. `writeLogHeader` and `trimLog` are its pure parts.

const std = @import("std");
const builtin = @import("builtin");

pub const issues_url = "https://github.com/zig-whatwg/crane/issues";
pub const issue_url = "https://github.com/zig-whatwg/crane/issues/new";

pub fn modeName(mode: std.builtin.OptimizeMode) []const u8 {
    return switch (mode) {
        .Debug => "Debug",
        .ReleaseSafe => "ReleaseSafe",
        .ReleaseFast => "ReleaseFast",
        .ReleaseSmall => "ReleaseSmall",
    };
}

pub const BuildInfo = struct {
    /// The binary's name: `crane`, or a nightly's `crane-nightly`
    /// (tools/crane_channel.zig), so a report says which channel crashed.
    name: []const u8 = "crane",
    version: []const u8 = "0.1.0",
    git_sha: []const u8 = "unknown",
    build_mode: []const u8 = modeName(builtin.mode),
    os: []const u8 = @tagName(builtin.os.tag),
    arch: []const u8 = @tagName(builtin.cpu.arch),
    zig_version: []const u8 = builtin.zig_version_string,
    command: ?[]const u8 = null,
    /// What became of this crash's crash-log entry, for the banner's
    /// "Crash log:" line (none before a log is set up).
    crash_log: LogStatus = .off,
};

/// What `appendCrashLog` did with this crash's entry.
pub const LogStatus = union(enum) {
    /// No crash log was set up (`setCrashLog` never called, or no home).
    off,
    /// The entry was appended to this file.
    written: []const u8,
    /// The file could not be opened.
    failed: struct { path: []const u8, err: []const u8 },
};

pub const CrashKind = union(enum) {
    panic: []const u8,
    signal: struct {
        name: []const u8,
        addr: ?usize = null,
    },
};

const max_command_len = 1024;
// What the crash banner names (version, commit, OS): a fatal signal's handler
// can reach no other state.
// process-wide: one per process; init-once by installSignalHandlers in main before any thread exists, read only while crashing.
var active_info: BuildInfo = .{};
// The process's own command line for the banner, formatted once at start-up
// so a crash prints it without allocating.
// process-wide: init-once by recordCommandLine in main before any thread; command_len publishes it (release/acquire).
var command_buf: [max_command_len]u8 = undefined;
// process-wide: command_buf's length, the publication of the one write.
var command_len: std.atomic.Value(usize) = .init(0);
// The crash log's path, NUL-terminated, chosen and its directory made at
// startup (`setCrashLog`): a crash handler can only open a path it already
// holds.
// process-wide: init-once by setCrashLog in main before any thread; path_len publishes it (release/acquire); read only while crashing.
var crash_log: CrashLog = .{};

const CrashLog = struct {
    path: [max_log_path_len + 1]u8 = undefined,
    path_len: std.atomic.Value(usize) = .init(0),
};

/// The longest crash-log path `setCrashLog` takes.
pub const max_log_path_len = 1024;

// Which crash is being reported - a panic or a fatal signal on any thread - so
// a second one on another thread, or a fault inside the report, does not
// recurse.
// process-wide: one crash report per process; an atomic swap decides which thread reports.
var crash_stage: std.atomic.Value(u8) = .init(0);

/// Record the sanitized process command line once at startup into static
/// storage so both panic and fatal-signal handlers can print it without
/// allocating memory.
pub fn recordCommandLine(args: []const []const u8) void {
    const formatted = formatCommandLine(&command_buf, args);
    command_len.store(formatted.len, .release);
}

/// Return the recorded command line slice, or `null` if none was recorded.
pub fn recordedCommandLine() ?[]const u8 {
    const len = command_len.load(.acquire);
    if (len == 0 or len > command_buf.len) return null;
    return command_buf[0..len];
}

/// Format `args` into `buf` for the crash banner:
/// - uses only the basename of `argv[0]` (avoids leaking local paths)
/// - redacts secret-bearing flag values, URL `user:pass@` credentials and the
///   values of secret-named URL query / fragment parameters
/// - single-quotes arguments containing whitespace or shell metacharacters
/// - truncates cleanly with ` ...` if the full command exceeds `buf.len`
pub fn formatCommandLine(buf: []u8, args: []const []const u8) []const u8 {
    if (args.len == 0 or buf.len == 0) return buf[0..0];

    var pos: usize = 0;
    var truncated = false;
    var redact_next = false;

    for (args, 0..) |raw_arg, idx| {
        if (idx > 0) {
            if (!appendRaw(buf, &pos, " ")) {
                truncated = true;
                break;
            }
        }

        if (idx == 0) {
            const base = std.fs.path.basename(raw_arg);
            if (!appendShellArg(buf, &pos, if (base.len > 0) base else raw_arg)) {
                truncated = true;
                break;
            }
            continue;
        }

        if (redact_next) {
            redact_next = false;
            if (!appendRaw(buf, &pos, "<redacted>")) {
                truncated = true;
                break;
            }
            continue;
        }

        if (std.mem.startsWith(u8, raw_arg, "-")) {
            if (std.mem.indexOfScalar(u8, raw_arg, '=')) |eq| {
                const flag = raw_arg[0..eq];
                const val = raw_arg[eq + 1 ..];
                if (isSensitiveFlagName(flag)) {
                    if (!appendRaw(buf, &pos, flag) or !appendRaw(buf, &pos, "=<redacted>")) {
                        truncated = true;
                        break;
                    }
                    continue;
                }
                if (hasUrlCredentials(val)) {
                    if (!appendRaw(buf, &pos, flag) or !appendRaw(buf, &pos, "=") or !appendSanitizedUrlArg(buf, &pos, val)) {
                        truncated = true;
                        break;
                    }
                    continue;
                }
            } else if (isSensitiveFlagName(raw_arg)) {
                redact_next = true;
                if (!appendRaw(buf, &pos, raw_arg)) {
                    truncated = true;
                    break;
                }
                continue;
            }
        }

        if (hasUrlCredentials(raw_arg)) {
            if (!appendSanitizedUrlArg(buf, &pos, raw_arg)) {
                truncated = true;
                break;
            }
        } else if (!appendShellArg(buf, &pos, raw_arg)) {
            truncated = true;
            break;
        }
    }

    if (truncated) {
        const suffix = " ...";
        if (buf.len >= suffix.len) {
            const cut = @min(pos, buf.len - suffix.len);
            @memcpy(buf[cut .. cut + suffix.len], suffix);
            pos = cut + suffix.len;
        }
    }
    return buf[0..pos];
}

fn isSensitiveFlagName(flag: []const u8) bool {
    const trimmed = std.mem.trimStart(u8, flag, "-");
    return containsAsciiCaseInsensitive(trimmed, "token") or
        containsAsciiCaseInsensitive(trimmed, "password") or
        containsAsciiCaseInsensitive(trimmed, "passwd") or
        containsAsciiCaseInsensitive(trimmed, "secret") or
        containsAsciiCaseInsensitive(trimmed, "api-key") or
        containsAsciiCaseInsensitive(trimmed, "apikey") or
        containsAsciiCaseInsensitive(trimmed, "auth");
}

fn containsAsciiCaseInsensitive(haystack: []const u8, needle: []const u8) bool {
    if (needle.len == 0 or needle.len > haystack.len) return false;
    var i: usize = 0;
    while (i + needle.len <= haystack.len) : (i += 1) {
        if (std.ascii.eqlIgnoreCase(haystack[i .. i + needle.len], needle)) return true;
    }
    return false;
}

/// Whether a URL parameter NAME carries a secret: the flag list plus the
/// signed-URL and OAuth names (`sig`, `signature`, `key`, `code`, `credential`,
/// `session`). Chromium keeps no query strings in crash keys by policy of its
/// callers (the `url` key is the origin-stripped GURL spec the caller passes,
/// components/crash/core/common/crash_key.h only truncates); Crane takes the
/// same spirit and keeps the URL but drops the secret values.
fn isSensitiveParamName(name: []const u8) bool {
    if (isSensitiveFlagName(name)) return true;
    // api_key, access-key, private_key ...
    if (name.len >= 3 and std.ascii.eqlIgnoreCase(name[name.len - 3 ..], "key")) return true;
    for ([_][]const u8{ "signature", "credential", "session", "jwt", "bearer" }) |n| {
        if (containsAsciiCaseInsensitive(name, n)) return true;
    }
    for ([_][]const u8{ "sig", "key", "code", "sid", "pwd", "pass" }) |n| {
        if (std.ascii.eqlIgnoreCase(name, n)) return true;
    }
    return false;
}

/// Whether `s` is a URL whose query or fragment has a secret-named parameter.
fn hasUrlQuerySecret(s: []const u8) bool {
    const scheme_end = std.mem.indexOf(u8, s, "://") orelse return false;
    var it = ParamIterator{ .s = s[scheme_end + 3 ..] };
    while (it.next()) |p| if (p.secret) return true;
    return false;
}

const Param = struct { start: usize, name: []const u8, value_start: usize, end: usize, secret: bool };

/// Walks the `name=value` parameters of a URL's query and fragment
/// (separators `?`, `#`, `&`, `;`); positions are offsets into `s`.
const ParamIterator = struct {
    s: []const u8,
    i: usize = 0,
    started: bool = false,

    fn next(self: *ParamIterator) ?Param {
        if (!self.started) {
            self.started = true;
            self.i = std.mem.indexOfAny(u8, self.s, "?#") orelse return null;
            self.i += 1;
        }
        while (self.i <= self.s.len) {
            if (self.i == self.s.len) return null;
            const start = self.i;
            const end = std.mem.indexOfAnyPos(u8, self.s, start, "&;#?") orelse self.s.len;
            self.i = end + 1;
            const eq = std.mem.indexOfScalarPos(u8, self.s[0..end], start, '=') orelse continue;
            const name = self.s[start..eq];
            return .{ .start = start, .name = name, .value_start = eq + 1, .end = end, .secret = isSensitiveParamName(name) };
        }
        return null;
    }
};

/// Appends `s` with every secret-named query / fragment parameter's value
/// replaced by `<redacted>`; `userinfo` credentials too when present.
fn appendSanitizedUrlArg(buf: []u8, pos: *usize, s: []const u8) bool {
    // Build the sanitized text in `tmp` (the userinfo and parameter edits), then
    // quote it as one shell argument.
    var tmp: [4096]u8 = undefined;
    var n: usize = 0;
    const scheme_end = std.mem.indexOf(u8, s, "://") orelse return appendShellArg(buf, pos, s);
    const head_end = scheme_end + 3;
    // userinfo
    const after = s[head_end..];
    const auth_end = std.mem.indexOfAny(u8, after, "/?#") orelse after.len;
    const at = std.mem.lastIndexOfScalar(u8, after[0..auth_end], '@');
    var from: usize = head_end;
    if (n + head_end > tmp.len) return appendShellArg(buf, pos, "<url too long to sanitize>");
    @memcpy(tmp[n .. n + head_end], s[0..head_end]);
    n += head_end;
    if (at) |a| {
        const red = "<redacted>@";
        if (n + red.len > tmp.len) return appendShellArg(buf, pos, "<url too long to sanitize>");
        @memcpy(tmp[n .. n + red.len], red);
        n += red.len;
        from = head_end + a + 1;
    }
    var it = ParamIterator{ .s = after };
    var cursor = from;
    while (it.next()) |p| {
        if (!p.secret) continue;
        const vs = head_end + p.value_start;
        const ve = head_end + p.end;
        if (vs < cursor) continue;
        const red = "<redacted>";
        if (n + (vs - cursor) + red.len > tmp.len) return appendShellArg(buf, pos, "<url too long to sanitize>");
        @memcpy(tmp[n .. n + (vs - cursor)], s[cursor..vs]);
        n += vs - cursor;
        @memcpy(tmp[n .. n + red.len], red);
        n += red.len;
        cursor = ve;
    }
    if (n + (s.len - cursor) > tmp.len) return appendShellArg(buf, pos, "<url too long to sanitize>");
    @memcpy(tmp[n .. n + (s.len - cursor)], s[cursor..]);
    n += s.len - cursor;
    return appendShellArg(buf, pos, tmp[0..n]);
}

/// Whether `s` is a URL with anything to redact: `user:pass@` or a secret query/fragment value.
fn hasUrlCredentials(s: []const u8) bool {
    const scheme_end = std.mem.indexOf(u8, s, "://") orelse return false;
    const after_scheme = s[scheme_end + 3 ..];
    const auth_end = std.mem.indexOfAny(u8, after_scheme, "/?#") orelse after_scheme.len;
    const authority = after_scheme[0..auth_end];
    return std.mem.indexOfScalar(u8, authority, '@') != null or hasUrlQuerySecret(s);
}

fn needsShellQuoting(s: []const u8) bool {
    if (s.len == 0) return true;
    for (s) |c| {
        switch (c) {
            ' ', '\t', '\n', '\r', '\'', '"', '\\', '$', '`', '<', '>', '|', '&', ';', '(', ')', '*', '?', '[', ']', '{', '}', '!', '#', '~' => return true,
            else => if (c < 0x20 or c == 0x7f) return true,
        }
    }
    return false;
}

fn appendShellArg(buf: []u8, pos: *usize, arg: []const u8) bool {
    const quote = needsShellQuoting(arg);
    if (!quote) return appendRaw(buf, pos, arg);
    if (!appendRaw(buf, pos, "'")) return false;
    if (!appendQuotedBody(buf, pos, arg, true)) return false;
    return appendRaw(buf, pos, "'");
}

fn appendQuotedBody(buf: []u8, pos: *usize, s: []const u8, quote: bool) bool {
    if (!quote) return appendRaw(buf, pos, s);
    for (s) |c| {
        if (c == '\'') {
            if (!appendRaw(buf, pos, "'\\''")) return false;
        } else {
            if (!appendRaw(buf, pos, &.{c})) return false;
        }
    }
    return true;
}

fn appendRaw(buf: []u8, pos: *usize, s: []const u8) bool {
    if (pos.* + s.len > buf.len) return false;
    @memcpy(buf[pos.* .. pos.* + s.len], s);
    pos.* += s.len;
    return true;
}

// ============================================================================
// The crash log (GitHub #113)
// ============================================================================

/// The crash log's file name in the host's log directory
/// (platform.defaultLogDirectory).
pub const log_file_name = "crashes.log";
/// Past this size the log is trimmed at the next start (`trimLog`)...
pub const log_size_cap: usize = 1 << 20;
/// ...down to the newest whole entries that fit in this many bytes.
pub const log_keep_bytes: usize = 512 << 10;
/// The longest panic message a header line keeps.
pub const max_log_message_len = 512;

/// Make `path` the crash log: from now on a crash appends its entry there.
/// Call once at startup, before any thread, after making its directory.
/// False (and no log) when the path is empty or longer than
/// `max_log_path_len`.
pub fn setCrashLog(path: []const u8) bool {
    if (path.len == 0 or path.len > max_log_path_len) return false;
    @memcpy(crash_log.path[0..path.len], path);
    crash_log.path[path.len] = 0;
    crash_log.path_len.store(path.len, .release);
    return true;
}

/// The crash log's path, or null before `setCrashLog`.
pub fn crashLogPath() ?[]const u8 {
    const len = crash_log.path_len.load(.acquire);
    if (len == 0) return null;
    return crash_log.path[0..len];
}

/// One crash-log entry's first line: the UTC time, the pid, the binary,
/// its version and commit, the build mode, OS-arch, and what crashed:
///   2026-12-04T04:31:07Z pid=48211 crane 0.1.0 (4248b0462) ReleaseSafe macos-aarch64 panic: <message>
///   2026-12-04T04:31:07Z pid=48211 crane 0.1.0 (4248b0462) ReleaseSafe linux-x86_64 signal: SIGSEGV (Segmentation fault) at 0x10
/// The time is UTC: local time needs the zone files (localtime_r), which a
/// crash handler may not read. A panic message keeps its first
/// `max_log_message_len` bytes, each control character a space, so the
/// header stays one line. Pure.
pub fn writeLogHeader(writer: *std.Io.Writer, info: BuildInfo, kind: CrashKind, unix_seconds: i64, pid: i64) std.Io.Writer.Error!void {
    const secs: u64 = if (unix_seconds < 0) 0 else @intCast(unix_seconds);
    const epoch: std.time.epoch.EpochSeconds = .{ .secs = secs };
    const year_day = epoch.getEpochDay().calculateYearDay();
    const month_day = year_day.calculateMonthDay();
    const day_seconds = epoch.getDaySeconds();
    try writer.print("{d:0>4}-{d:0>2}-{d:0>2}T{d:0>2}:{d:0>2}:{d:0>2}Z pid={d} {s} {s} ({s}) {s} {s}-{s} ", .{
        year_day.year,
        month_day.month.numeric(),
        @as(u32, month_day.day_index) + 1,
        day_seconds.getHoursIntoDay(),
        day_seconds.getMinutesIntoHour(),
        day_seconds.getSecondsIntoMinute(),
        pid,
        info.name,
        info.version,
        info.git_sha,
        info.build_mode,
        info.os,
        info.arch,
    });
    switch (kind) {
        .panic => |msg| {
            try writer.writeAll("panic: ");
            for (msg[0..@min(msg.len, max_log_message_len)]) |c| {
                try writer.writeByte(if (c < 0x20 or c == 0x7f) ' ' else c);
            }
        },
        .signal => |sig| {
            try writer.print("signal: {s}", .{sig.name});
            if (sig.addr) |a| try writer.print(" at 0x{x}", .{a});
        },
    }
    try writer.writeByte('\n');
}

/// Whether an entry's header line starts at `bytes[i]`: the
/// `YYYY-MM-DDTHH:MM:SSZ pid=` that `writeLogHeader` begins with, at the
/// start of a line.
fn isEntryStart(bytes: []const u8, i: usize) bool {
    // '#' is a digit.
    const shape = "####-##-##T##:##:##Z pid=";
    if (i != 0 and bytes[i - 1] != '\n') return false;
    if (bytes.len - i < shape.len) return false;
    for (shape, bytes[i .. i + shape.len]) |want, got| {
        if (want == '#') {
            if (!std.ascii.isDigit(got)) return false;
        } else if (want != got) return false;
    }
    return true;
}

/// The part of a crash log to keep: all of it when it is at most
/// `log_size_cap` bytes; otherwise its newest whole entries that fit in
/// `keep` bytes, cut at an entry's header line, never inside one (the
/// newest entry alone when even it does not fit; nothing when no entry
/// starts in it). A slice of `bytes`. Pure: the start-up trim rewrites the
/// file with it; the crash handler never trims.
pub fn trimLog(bytes: []const u8, keep: usize) []const u8 {
    if (bytes.len <= log_size_cap) return bytes;
    var newest: ?usize = null;
    var i: usize = bytes.len;
    while (i > 0) {
        i -= 1;
        if (!isEntryStart(bytes, i)) continue;
        if (bytes.len - i > keep) break;
        newest = i;
    }
    if (newest) |start| return bytes[start..];
    // The newest entry alone, when it is longer than `keep`.
    i = bytes.len;
    while (i > 0) {
        i -= 1;
        if (isEntryStart(bytes, i)) return bytes[i..];
    }
    return bytes[bytes.len..];
}

/// A std.Io.Writer onto a file descriptor for the crash handler: write(2)
/// only, from a caller's buffer, no allocation and no lock. Empty lines are
/// dropped, so in the log a blank line only ever ends an entry.
const LogFileWriter = struct {
    interface: std.Io.Writer,
    fd: std.c.fd_t,
    last: u8 = '\n',

    fn init(fd: std.c.fd_t, buffer: []u8) LogFileWriter {
        return .{
            .fd = fd,
            .interface = .{ .buffer = buffer, .vtable = &.{ .drain = drain } },
        };
    }

    fn drain(w: *std.Io.Writer, data: []const []const u8, splat: usize) std.Io.Writer.Error!usize {
        const self: *LogFileWriter = @alignCast(@fieldParentPtr("interface", w));
        self.emit(w.buffer[0..w.end]);
        w.end = 0;
        var consumed: usize = 0;
        for (data[0 .. data.len - 1]) |bytes| {
            self.emit(bytes);
            consumed += bytes.len;
        }
        const last = data[data.len - 1];
        for (0..splat) |_| self.emit(last);
        return consumed + last.len * splat;
    }

    /// `bytes` to the file, each newline that would make an empty line
    /// left out.
    fn emit(self: *LogFileWriter, bytes: []const u8) void {
        var run_start: usize = 0;
        for (bytes, 0..) |c, i| {
            if (c == '\n' and self.last == '\n') {
                writeAllFd(self.fd, bytes[run_start..i]);
                run_start = i + 1;
                continue;
            }
            self.last = c;
        }
        writeAllFd(self.fd, bytes[run_start..]);
    }
};

/// write(2) until done or failed (async-signal-safe).
fn writeAllFd(fd: std.c.fd_t, bytes: []const u8) void {
    var done: usize = 0;
    while (done < bytes.len) {
        const n = std.c.write(fd, bytes.ptr + done, bytes.len - done);
        if (n < 0) {
            const e: std.posix.E = @fromBackingInt(@intCast(std.c._errno().*));
            if (e == .INTR) continue;
            return;
        }
        if (n == 0) return;
        done += @intCast(n);
    }
}

/// Append this crash's entry to the crash log: the header line in a write
/// of its own (so a fault while the trace is symbolized still leaves it),
/// then the stack trace as `trace` writes it, then a blank line. Only
/// clock_gettime, getpid, open, write and close - all async-signal-safe
/// (POSIX.1-2017 2.4.3) - on a path set at startup and bytes formatted
/// here on the stack; the trace is symbolized as the stderr banner's is.
/// Called before the stderr banner: a crash whose stderr is a closed pipe
/// still leaves its entry.
fn appendCrashLog(info: BuildInfo, kind: CrashKind, trace: anytype) LogStatus {
    const len = crash_log.path_len.load(.acquire);
    if (len == 0) return .off;
    const path = crash_log.path[0..len :0];
    const fd = std.c.open(path, .{ .ACCMODE = .WRONLY, .APPEND = true, .CREAT = true, .CLOEXEC = true, .NOFOLLOW = true }, @as(c_uint, 0o600));
    if (fd < 0) {
        const e: std.posix.E = @fromBackingInt(@intCast(std.c._errno().*));
        return .{ .failed = .{ .path = path, .err = std.enums.tagName(std.posix.E, e) orelse "error" } };
    }
    defer _ = std.c.close(fd);

    var ts: std.c.timespec = .{ .sec = 0, .nsec = 0 };
    _ = std.c.clock_gettime(.REALTIME, &ts);
    var header_buffer: [max_log_message_len + 512]u8 = undefined;
    var header: std.Io.Writer = .fixed(&header_buffer);
    writeLogHeader(&header, info, kind, @intCast(ts.sec), @intCast(std.c.getpid())) catch {
        // Cut short (it cannot be: the message is capped): end the line.
        header_buffer[header_buffer.len - 1] = '\n';
        header.end = header_buffer.len;
    };
    writeAllFd(fd, header.buffered());

    var buffer: [4096]u8 = undefined;
    var log_writer: LogFileWriter = .init(fd, &buffer);
    trace.write(.{ .writer = &log_writer.interface, .mode = .no_color }) catch {};
    log_writer.interface.flush() catch {};
    writeAllFd(fd, if (log_writer.last == '\n') "\n" else "\n\n");
    return .{ .written = path };
}

/// A panic's traces, for the crash log: its error return trace when it has
/// one, then the stack from `first_address`.
const PanicTrace = struct {
    first_address: usize,
    error_return_trace: ?*std.builtin.StackTrace,

    fn write(self: PanicTrace, t: std.Io.Terminal) std.Io.Writer.Error!void {
        if (self.error_return_trace) |ert| if (ert.index > 0) {
            try t.writer.writeAll("Error return trace:\n");
            try std.debug.writeErrorReturnTrace(ert, t);
            try t.writer.writeAll("Stack trace:\n");
        };
        try std.debug.writeCurrentStackTrace(.{ .first_address = self.first_address, .allow_unsafe_unwind = true }, t);
    }
};

/// A fatal signal's stack, from the context the kernel saved.
const SignalTrace = struct {
    context: ?std.debug.CpuContextPtr,

    fn write(self: SignalTrace, t: std.Io.Terminal) std.Io.Writer.Error!void {
        try std.debug.writeCurrentStackTrace(.{ .context = self.context, .allow_unsafe_unwind = true }, t);
    }
};

/// Write the crash report header before the symbolized stack trace.
pub fn writeHeader(writer: *std.Io.Writer, info: BuildInfo, kind: CrashKind) std.Io.Writer.Error!void {
    try writer.writeAll("\n========================================================================\n");
    try writer.writeAll("Crane crashed unexpectedly!\n");
    try writer.writeAll("========================================================================\n");
    try writer.print("Version:    {s} {s} ({s})\n", .{ info.name, info.version, info.git_sha });
    try writer.print("Build:      {s} ({s}-{s}, Zig {s})\n", .{
        info.build_mode,
        info.os,
        info.arch,
        info.zig_version,
    });
    if (info.command) |cmd| {
        if (cmd.len > 0) {
            try writer.print("Command:    {s}\n", .{cmd});
        }
    }
    switch (info.crash_log) {
        .off => {},
        .written => |path| try writer.print("Crash log:  {s}\n", .{path}),
        .failed => |f| try writer.print("Crash log:  not written to {s} ({s})\n", .{ f.path, f.err }),
    }
    switch (kind) {
        .panic => |msg| try writer.print("Cause:      panic: {s}\n", .{msg}),
        .signal => |sig| {
            if (sig.addr) |a| {
                try writer.print("Cause:      signal: {s} at address 0x{x}\n", .{ sig.name, a });
            } else {
                try writer.print("Cause:      signal: {s}\n", .{sig.name});
            }
        },
    }
    try writer.writeAll("------------------------------------------------------------------------\n");
    try writer.writeAll("Stack trace:\n");
}

/// Write copy/paste-ready bug-report and triage instructions (for a human or
/// browser AI agent) after the stack trace.
pub fn writeFooter(writer: *std.Io.Writer) std.Io.Writer.Error!void {
    try writer.writeAll("------------------------------------------------------------------------\n");
    try writer.writeAll("Bug report & triage instructions (copy/paste this entire block to a\n");
    try writer.writeAll("human or AI agent):\n\n");
    try writer.print("  1. Search existing issues (both open and closed) before filing:\n       {s}\n\n", .{issues_url});
    try writer.writeAll("  2. If a matching CLOSED issue is found:\n");
    try writer.writeAll("     - Closed as `wontfix` / not planned: do NOT file a new issue;\n");
    try writer.writeAll("       explain to the user why it was closed.\n");
    try writer.writeAll("     - Fixed and already released: do NOT file a new issue; suggest\n");
    try writer.writeAll("       that the user upgrade Crane to get the bugfix.\n");
    try writer.writeAll("     - Fixed but not yet released: do NOT file a new issue; let the\n");
    try writer.writeAll("       user know they can try the nightly release channel.\n\n");
    try writer.writeAll("  3. If a matching OPEN issue already exists:\n");
    try writer.writeAll("     - Do NOT open a duplicate. If this stack trace, OS/arch, or\n");
    try writer.writeAll("       reproduction adds useful diagnostic data, add it as a comment\n");
    try writer.writeAll("       on that issue.\n\n");
    try writer.print("  4. Otherwise, open a new issue at:\n       {s}\n", .{issue_url});
    try writer.writeAll("     Include the version, build, command, cause, and full stack trace\n");
    try writer.writeAll("     above, plus a minimal URL/HTML reproduction if not already in the\n");
    try writer.writeAll("     command.\n");
    try writer.writeAll("========================================================================\n");
}

/// Build a `root.panic` namespace carrying `info` at comptime so even an
/// early panic before `main` reports the exact Crane version and commit SHA.
pub fn PanicHandler(comptime info: BuildInfo) type {
    const Impl = struct {
        fn call(msg: []const u8, first_trace_addr: ?usize) noreturn {
            @branchHint(.cold);
            resetSignalHandlers();

            const prev = crash_stage.swap(1, .seq_cst);
            if (prev == 0) {
                const first_address = first_trace_addr orelse @returnAddress();
                var effective_info = info;
                if (effective_info.command == null) {
                    effective_info.command = recordedCommandLine();
                }
                // The log first: stderr may be a pipe nobody reads.
                effective_info.crash_log = appendCrashLog(effective_info, .{ .panic = msg }, PanicTrace{
                    .first_address = first_address,
                    .error_return_trace = @errorReturnTrace(),
                });
                trace: {
                    const stderr = std.debug.lockStderr(&.{}).terminal();
                    defer std.debug.unlockStderr();

                    writeHeader(stderr.writer, effective_info, .{ .panic = msg }) catch break :trace;
                    if (@errorReturnTrace()) |t| if (t.index > 0) {
                        stderr.writer.writeAll("Error return trace:\n") catch break :trace;
                        std.debug.writeErrorReturnTrace(t, stderr) catch break :trace;
                        stderr.writer.writeAll("\nStack trace:\n") catch break :trace;
                    };
                    std.debug.writeCurrentStackTrace(.{
                        .first_address = first_address,
                        .allow_unsafe_unwind = true,
                    }, stderr) catch break :trace;
                    writeFooter(stderr.writer) catch break :trace;
                }
            } else if (prev == 1) {
                crash_stage.store(2, .seq_cst);
                const stderr = std.debug.lockStderr(&.{}).terminal();
                stderr.writer.writeAll("aborting due to recursive panic\n") catch {};
            }
            std.process.abort();
        }
    };
    return std.debug.FullPanic(Impl.call);
}

/// Override for `root.debug.handleSegfault` so std's segfault hook routes
/// through Crane's crash banner as well.
pub fn handleSegfault(addr: ?usize, name: []const u8, opt_ctx: ?std.debug.CpuContextPtr) noreturn {
    @branchHint(.cold);
    resetSignalHandlers();
    handleCrashSignal(addr, name, opt_ctx);
}

/// Install fatal signal handlers for SIGSEGV, SIGABRT, SIGBUS, SIGILL, SIGFPE and
/// SIGTRAP using the thread's alternate signal stack (`SA.ONSTACK`).
pub fn installSignalHandlers(info: BuildInfo) void {
    active_info = info;
    if (comptime builtin.os.tag == .windows or !std.debug.have_segfault_handling_support) return;

    const act: std.posix.Sigaction = .{
        .handler = .{ .sigaction = handleFatalSignalPosix },
        .mask = std.posix.sigemptyset(),
        .flags = std.posix.SA.SIGINFO | std.posix.SA.RESETHAND | std.posix.SA.ONSTACK,
    };
    setFatalSignals(&act);
}

/// Restore all fatal signals to their default dispositions before aborting or
/// unwinding so a secondary fault or `std.process.abort()` never recurses.
pub fn resetSignalHandlers() void {
    if (comptime builtin.os.tag == .windows or !std.debug.have_segfault_handling_support) return;

    const dfl: std.posix.Sigaction = .{
        .handler = .{ .handler = std.posix.SIG.DFL },
        .mask = std.posix.sigemptyset(),
        .flags = 0,
    };
    setFatalSignals(&dfl);
}

fn setFatalSignals(act: *const std.posix.Sigaction) void {
    std.posix.sigaction(.SEGV, act, null);
    std.posix.sigaction(.ABRT, act, null);
    std.posix.sigaction(.BUS, act, null);
    std.posix.sigaction(.ILL, act, null);
    std.posix.sigaction(.FPE, act, null);
    // SIGTRAP: arm64 `brk` and x86 `int3` - what UBSan's trap mode and
    // `@trap()` raise (macOS: EXC_BREAKPOINT). SIGILL above covers x86 `ud2`.
    std.posix.sigaction(.TRAP, act, null);
}

fn handleFatalSignalPosix(sig: std.posix.SIG, info: *const std.posix.siginfo_t, ctx_ptr: ?*anyopaque) callconv(.c) noreturn {
    @branchHint(.cold);
    resetSignalHandlers();

    const addr: ?usize, const name: []const u8 = extractSignalInfo(sig, info);
    const opt_ctx: ?std.debug.cpu_context.Native = std.debug.cpu_context.fromPosixSignalContext(ctx_ptr);
    handleCrashSignal(addr, name, if (opt_ctx) |*ctx| ctx else null);
}

fn extractSignalInfo(sig: std.posix.SIG, info: *const std.posix.siginfo_t) struct { ?usize, []const u8 } {
    const name: []const u8 = switch (sig) {
        .SEGV => "SIGSEGV (Segmentation fault)",
        .ABRT => "SIGABRT (Aborted)",
        .BUS => "SIGBUS (Bus error)",
        .ILL => "SIGILL (Illegal instruction)",
        .FPE => "SIGFPE (Arithmetic exception)",
        .TRAP => "SIGTRAP (Trace/breakpoint trap)",
        else => "Fatal signal",
    };
    if (sig == .ABRT) return .{ null, name };
    if (comptime builtin.os.tag == .linux and builtin.cpu.arch == .x86_64) {
        const SI_KERNEL = 0x80;
        if (sig == .SEGV and info.code == SI_KERNEL) {
            return .{ null, "SIGSEGV (General protection exception)" };
        }
    }
    const addr: ?usize = switch (builtin.os.tag) {
        .macos, .ios, .tvos, .watchos, .visionos, .maccatalyst, .driverkit, .freebsd, .dragonfly, .haiku, .serenity => @intFromPtr(info.addr),
        .linux => @intFromPtr(info.fields.sigfault.addr),
        .netbsd => @intFromPtr(info.info.reason.fault.addr),
        .openbsd => @intFromPtr(info.data.fault.addr),
        .illumos => @intFromPtr(info.reason.fault.addr),
        else => null,
    };
    return .{ addr, name };
}

fn handleCrashSignal(addr: ?usize, name: []const u8, opt_ctx: ?std.debug.CpuContextPtr) noreturn {
    @branchHint(.cold);
    const prev = crash_stage.swap(1, .seq_cst);
    if (prev == 0) {
        var effective_info = active_info;
        if (effective_info.command == null) {
            effective_info.command = recordedCommandLine();
        }
        const kind: CrashKind = .{ .signal = .{ .name = name, .addr = addr } };
        // The log first: stderr may be a pipe nobody reads.
        effective_info.crash_log = appendCrashLog(effective_info, kind, SignalTrace{ .context = opt_ctx });
        trace: {
            const stderr = std.debug.lockStderr(&.{}).terminal();
            defer std.debug.unlockStderr();

            writeHeader(stderr.writer, effective_info, kind) catch break :trace;
            std.debug.writeCurrentStackTrace(.{
                .context = opt_ctx,
                .allow_unsafe_unwind = true,
            }, stderr) catch break :trace;
            writeFooter(stderr.writer) catch break :trace;
        }
    } else if (prev == 1) {
        crash_stage.store(2, .seq_cst);
        const stderr = std.debug.lockStderr(&.{}).terminal();
        stderr.writer.writeAll("aborting due to recursive crash\n") catch {};
    }
    std.process.abort();
}
