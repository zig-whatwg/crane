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
//! - `armReporter(setup)` -> opt-in crash reports (GitHub #129): when the
//!   user opted in, a crash also records its entry's key in
//!   crashes.pending and starts the reporter, a fresh process
//!   (`spawnReporter`) that sends it (tools/crash_report.zig).
//! - A bounded fatal path (lane infra1, queue 254, [ruling infra1-4]):
//!   `unblockFatalSignals` first, `armFatalDeadline` after the record and
//!   the report; `BoundedStdHandler(seconds)` bounds Zig std's own segfault
//!   handler and panic for the pool tools (gc_bench, perf_bench, the WPT
//!   runners), which keep std's output. Each path keeps its report's first
//!   line before it arms the deadline, and the deadline writes that line
//!   before it ends the process (`keepDeadlineLine`, GH #433): a stall
//!   longer than the deadline before the report's first write no longer
//!   erases the whole report. The deadline's own backstops never abort that
//!   write while the kernel holds it (`armBackstops`, GH #457).
//! - Chrome's crash model (queue 268a, 270; [ruling infra1-6], -7, -8): at
//!   start-up `installSignalHandlers` records every loaded module (start,
//!   span, build ID, Crane's or not: `recordImages`, never asked of the
//!   loader in the crash path). An entry then carries, before its
//!   symbolized trace, a `Context:` line (how the process started, the
//!   crashing thread's role, uptime and open-tab buckets) and `Images:` /
//!   `Frames:` sections: each frame as its module and its offset inside it,
//!   never an absolute address - what the crash reporter sends, for Sentry
//!   to symbolize from the uploaded debug files (Crashpad's minidump
//!   module list and Sentry's native `debug_meta` do the same). The banner
//!   names the build ID and lists the frames as `<module>+0x<offset>`. The
//!   entry is written under a bounded lock on the log (`lockLog`).

const std = @import("std");
const builtin = @import("builtin");
const root = @import("root");

/// Where a crash is reported (the user, 2026-12-17): Crane takes bug reports
/// in GitHub Discussions, and the Crane team opens each issue from a
/// discussion; pull requests are off. The banner names the discussions, a
/// search of the issues (open and closed) and the Bugs category's
/// new-discussion form, never a new issue.
pub const discussions_url = "https://github.com/crane-casa/crane/discussions";
pub const issues_search_url = "https://github.com/crane-casa/crane/issues?q=is%3Aissue";
pub const new_discussion_url = "https://github.com/crane-casa/crane/discussions/new?category=bugs";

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
    /// The binary's version (its -Dcrane-version: build.zig.zon's for a
    /// release, the date for a nightly); every binary names its own.
    version: []const u8 = "unknown",
    git_sha: []const u8 = "unknown",
    build_mode: []const u8 = modeName(builtin.mode),
    os: []const u8 = @tagName(builtin.os.tag),
    arch: []const u8 = @tagName(builtin.cpu.arch),
    zig_version: []const u8 = builtin.zig_version_string,
    command: ?[]const u8 = null,
    /// What became of this crash's crash-log entry, for the banner's
    /// "Crash log:" line (none before a log is set up).
    crash_log: LogStatus = .off,
    /// How long a crash's tail - the stderr banner and the symbolized stack
    /// trace, after the crash log entry and the opt-in report - may take
    /// before SIGALRM ends the process (`armFatalDeadline`).
    fatal_deadline_s: u32 = 30,
    /// The program's build ID (lower-case hex: an ELF NT_GNU_BUILD_ID, a
    /// Mach-O LC_UUID), for the banner's "Build ID:" line: the key its
    /// debug files are found by (queue 268a). Filled at the crash from the
    /// module table; empty when the program has none.
    build_id: []const u8 = "",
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
// The reporter's command line and environment, prepared at start-up
// (`armReporter`) for the same reason.
// process-wide: init-once by setCrashLog and armReporter in main before any thread; path_len and reporter.armed publish them (release/acquire); read only while crashing.
var crash_log: CrashLog = .{};

const CrashLog = struct {
    path: [max_log_path_len + 1]u8 = undefined,
    path_len: std.atomic.Value(usize) = .init(0),
    reporter: Reporter = .{},
};

/// The longest reporter executable path `armReporter` takes.
pub const max_reporter_path_len = 1024;
/// The reporter's environment: at most this many variables, in this many
/// bytes ("NAME=value" each, NUL-terminated).
pub const max_reporter_env = 16;
pub const max_reporter_env_bytes = 8192;

const is_darwin = builtin.os.tag.isDarwin();
const is_linux = builtin.os.tag == .linux;

/// What a crash needs to start the reporter, all of it made at start-up: a
/// crash handler may neither allocate nor format a path.
const Reporter = struct {
    armed: std.atomic.Value(bool) = .init(false),
    /// crashes.pending, NUL-terminated.
    pending_path: [max_log_path_len + 1]u8 = undefined,
    exe: [max_reporter_path_len + 1]u8 = undefined,
    switch_arg: [64]u8 = undefined,
    argv: [3]?[*:0]const u8 = .{ null, null, null },
    env_text: [max_reporter_env_bytes]u8 = undefined,
    envp: [max_reporter_env + 1]?[*:0]const u8 = @splat(null),
    /// Linux: the descriptors to close when close_range(2) is missing (a
    /// kernel before 5.9): every one below the soft RLIMIT_NOFILE.
    max_fd: i32 = 1024,
    /// macOS: posix_spawn's attributes and file actions (each allocated by
    /// its init, so made here, at start-up).
    attr: if (is_darwin) std.c.posix_spawnattr_t else void = undefined,
    actions: if (is_darwin) std.c.posix_spawn_file_actions_t else void = undefined,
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
// Chrome's crash model (queue 268a, 270): modules, frames, context
// ============================================================================

/// The most modules the table keeps (a Crane process loads a few hundred).
pub const max_images = 1024;
/// The longest build ID kept: an ELF SHA-1 build ID is 20 bytes, a Mach-O
/// UUID 16.
pub const max_build_id_len = 32;
/// The most frames an entry's `Frames:` section lists.
pub const max_frames = 128;

pub const ImageFormat = enum { elf, macho };

/// One loaded module (a program or a shared library): where its first byte
/// is mapped, how far it reaches, and its build ID.
pub const Image = struct {
    start: usize = 0,
    size: usize = 0,
    build_id: [max_build_id_len]u8 = @splat(0),
    build_id_len: u8 = 0,
    format: ImageFormat = .elf,
    /// Crane's own code: the module this handler is in.
    crane: bool = false,

    pub fn buildId(self: *const Image) []const u8 {
        return self.build_id[0..self.build_id_len];
    }

    pub fn contains(self: *const Image, address: usize) bool {
        return address >= self.start and address - self.start < self.size;
    }
};

/// The format of the modules this platform loads.
pub const native_format: ImageFormat = if (is_darwin) .macho else .elf;
/// The architecture an entry's `Images:` lines name.
pub const native_arch: []const u8 = @tagName(builtin.cpu.arch);

/// The loaded modules, recorded once at start-up (`recordImages`) - the
/// crash path never asks the dynamic loader (PLCrashReporter's model:
/// dyld's and glibc's loader APIs take locks a crashing thread may hold).
const ImageTable = struct {
    images: [max_images]Image = undefined,
    count: std.atomic.Value(usize) = .init(0),
};
// process-wide: init-once by installSignalHandlers (recordImages) in main before any thread exists; count publishes it (release/acquire); read only while crashing.
var image_table: ImageTable = .{};

/// The modules `recordImages` found.
pub fn loadedImages() []const Image {
    return image_table.images[0..image_table.count.load(.acquire)];
}

/// Record every module loaded now (at most `max_images`): its start, span,
/// build ID, and whether it is Crane's own. Called by
/// `installSignalHandlers`, in main before any thread exists; a module
/// loaded later is not in the table, and its frames are sent as in no
/// module.
/// - macOS: dyld's image list (`_dyld_image_count`, `_dyld_get_image_header`),
///   each image's load commands walked in memory: its start is its Mach-O
///   header (__TEXT's vmaddr plus the slide), its span __TEXT's vmsize, its
///   build ID LC_UUID.
/// - Linux: `dl_iterate_phdr`: its start is the load bias plus its lowest
///   PT_LOAD vaddr, its span to the end of its highest PT_LOAD, its build ID
///   the PT_NOTE NT_GNU_BUILD_ID.
/// So a frame's offset is from where the module's own first load address
/// is mapped, the address a symbolizer adds it to (Sentry's symbolic:
/// MachObject and ElfObject `load_address`).
pub fn recordImages() void {
    const self_address = @intFromPtr(&recordImages);
    var count: usize = 0;
    if (comptime is_darwin) {
        const n = std.c._dyld_image_count();
        var i: u32 = 0;
        while (i < n and count < max_images) : (i += 1) {
            const header = std.c._dyld_get_image_header(i) orelse continue;
            if (machoImage(@intFromPtr(header), self_address)) |image| {
                image_table.images[count] = image;
                count += 1;
            }
        }
    } else if (comptime is_linux and builtin.link_libc) {
        var walk: LinuxWalk = .{ .self_address = self_address };
        _ = std.c.dl_iterate_phdr(linuxImage, &walk);
        count = walk.count;
    }
    image_table.count.store(count, .release);
}

/// A Mach-O load command's head, read from memory (the field types std
/// names are enums: a raw word is never one of theirs here).
const RawLoadCommand = extern struct { cmd: u32, cmdsize: u32 };
const RawSegment64 = extern struct { cmd: u32, cmdsize: u32, segname: [16]u8, vmaddr: u64, vmsize: u64 };
const lc_segment_64: u32 = 0x19;
const lc_uuid: u32 = 0x1b;

/// The module whose 64-bit Mach-O header is mapped at `header_address`.
fn machoImage(header_address: usize, self_address: usize) ?Image {
    const header: *const std.macho.mach_header_64 = @ptrFromInt(header_address);
    if (header.magic != std.macho.MH_MAGIC_64) return null;
    var image: Image = .{ .start = header_address, .format = .macho };
    var at = header_address + @sizeOf(std.macho.mach_header_64);
    const end = at + header.sizeofcmds;
    var i: u32 = 0;
    while (i < header.ncmds and at + @sizeOf(RawLoadCommand) <= end) : (i += 1) {
        const command: *align(1) const RawLoadCommand = @ptrFromInt(at);
        if (command.cmdsize < @sizeOf(RawLoadCommand) or at + command.cmdsize > end) break;
        if (command.cmd == lc_segment_64 and command.cmdsize >= @sizeOf(RawSegment64)) {
            const segment: *align(1) const RawSegment64 = @ptrFromInt(at);
            if (std.mem.eql(u8, segment.segname[0..7], "__TEXT\x00")) image.size = @intCast(segment.vmsize);
        } else if (command.cmd == lc_uuid and command.cmdsize >= 24) {
            const uuid: *align(1) const [16]u8 = @ptrFromInt(at + 8);
            @memcpy(image.build_id[0..16], uuid);
            image.build_id_len = 16;
        }
        at += command.cmdsize;
    }
    if (image.size == 0) return null;
    image.crane = image.contains(self_address);
    return image;
}

const LinuxWalk = struct { self_address: usize, count: usize = 0 };

/// dl_iterate_phdr's callback: one module into the table.
fn linuxImage(info: *std.c.dl_phdr_info, size: usize, data: ?*anyopaque) callconv(.c) c_int {
    _ = size;
    const walk: *LinuxWalk = @ptrCast(@alignCast(data orelse return 1));
    if (walk.count >= max_images) return 1;
    var low: usize = std.math.maxInt(usize);
    var high: usize = 0;
    for (info.phdr[0..info.phnum]) |ph| if (ph.type == .LOAD) {
        low = @min(low, @as(usize, @intCast(ph.vaddr)));
        high = @max(high, @as(usize, @intCast(ph.vaddr + ph.memsz)));
    };
    if (high <= low) return 0;
    var image: Image = .{ .start = info.addr +% low, .size = high - low, .format = .elf };
    for (info.phdr[0..info.phnum]) |ph| if (ph.type == .NOTE) {
        if (noteBuildId(info.addr +% @as(usize, @intCast(ph.vaddr)), @intCast(ph.memsz), &image)) break;
    };
    image.crane = image.contains(walk.self_address);
    image_table.images[walk.count] = image;
    walk.count += 1;
    return 0;
}

/// The NT_GNU_BUILD_ID note among the notes mapped at `address`, into
/// `image`; false when there is none.
fn noteBuildId(address: usize, len: usize, image: *Image) bool {
    var at = address;
    const end = address + len;
    while (at + 12 <= end) {
        const words: *align(1) const [3]u32 = @ptrFromInt(at);
        const name_at = at + 12;
        const desc_at = name_at + std.mem.alignForward(usize, words[0], 4);
        const next = desc_at + std.mem.alignForward(usize, words[1], 4);
        if (next > end or next <= at) return false;
        const name: *align(1) const [4]u8 = @ptrFromInt(name_at);
        if (words[2] == std.elf.NT_GNU_BUILD_ID and words[0] == 4 and std.mem.eql(u8, name, "GNU\x00")) {
            const n = @min(words[1], max_build_id_len);
            const desc: [*]const u8 = @ptrFromInt(desc_at);
            @memcpy(image.build_id[0..n], desc[0..n]);
            image.build_id_len = @intCast(n);
            return true;
        }
        at = next;
    }
    return false;
}

/// An entry's `Images:` and `Frames:` sections (queue 268a): the modules
/// `addresses` reach, re-indexed in the order they are first reached
/// (`<i> <elf|macho> <arch> <build ID hex, or -> 0x<span> <crane|system>`),
/// then each address as its module's index and its offset from the
/// module's start (`<i> 0x<offset>`), or `- ?` when it is in no module.
/// Never an absolute address. Nothing when there is no address. Every
/// line of a section is indented, so the crash reporter never reads one as
/// a frame of the symbolized trace. A caller's writer; no allocation.
pub fn writeModuleSections(writer: *std.Io.Writer, images: []const Image, arch: []const u8, addresses: []const usize) std.Io.Writer.Error!void {
    const n = @min(addresses.len, max_frames);
    if (n == 0) return;
    var used: [max_frames]usize = undefined;
    var used_len: usize = 0;
    var frame_image: [max_frames]?usize = undefined;
    for (addresses[0..n], 0..) |address, k| {
        frame_image[k] = null;
        for (images, 0..) |*image, table_index| {
            if (!image.contains(address)) continue;
            const index = std.mem.indexOfScalar(usize, used[0..used_len], table_index) orelse blk: {
                used[used_len] = table_index;
                used_len += 1;
                break :blk used_len - 1;
            };
            frame_image[k] = index;
            break;
        }
    }
    try writer.writeAll("Images:\n");
    for (used[0..used_len], 0..) |table_index, index| {
        const image = &images[table_index];
        try writer.print("  {d} {t} {s} ", .{ index, image.format, arch });
        if (image.build_id_len == 0) try writer.writeAll("-") else try writer.print("{x}", .{image.buildId()});
        try writer.print(" 0x{x} {s}\n", .{ image.size, if (image.crane) "crane" else "system" });
    }
    try writer.writeAll("Frames:\n");
    for (addresses[0..n], 0..) |address, k| {
        if (frame_image[k]) |index| {
            try writer.print("  {d} 0x{x}\n", .{ index, address - images[used[index]].start });
        } else try writer.writeAll("  - ?\n");
    }
}

/// The banner's frames as `<module>+0x<offset>` (queue 268a): a crash's
/// stack a person can symbolize with the symbols asset (atos -o
/// <program>.dSYM -l <load address>, addr2line -e <program>.debug) when no
/// symbols were beside the program. Crane's module is named `name`, any
/// other `system`.
pub fn writeModuleFrames(writer: *std.Io.Writer, images: []const Image, name: []const u8, addresses: []const usize) std.Io.Writer.Error!void {
    if (addresses.len == 0) return;
    try writer.writeAll("Module offsets:\n");
    for (addresses[0..@min(addresses.len, max_frames)]) |address| {
        const image = for (images) |*image| {
            if (image.contains(address)) break image;
        } else null;
        if (image) |i| {
            try writer.print("  {s}+0x{x}\n", .{ if (i.crane) name else "system", address - i.start });
        } else try writer.writeAll("  ?\n");
    }
}

/// The build ID of Crane's own module, lower-case hex, into `buffer`;
/// empty when the table has none.
pub fn craneBuildId(images: []const Image, buffer: *[2 * max_build_id_len]u8) []const u8 {
    for (images) |*image| {
        if (!image.crane) continue;
        const id = image.buildId();
        const hex = "0123456789abcdef";
        for (id, 0..) |byte, i| {
            buffer[2 * i] = hex[byte >> 4];
            buffer[2 * i + 1] = hex[byte & 0xf];
        }
        return buffer[0 .. 2 * id.len];
    }
    return "";
}

/// How the process was started (the Context line's `entry`): set once by
/// the front end. "embedder" never occurs: a C embedder's libcrane installs
/// no crash handler. (The retired browser console's entry is gone with it;
/// crash_report.zig still reads it in the crash logs older builds wrote.)
pub const EntryMode = enum { cli, mcp, cdp };

/// The Context line's facts (queue 270, [ruling infra1-8]).
const ContextState = struct {
    /// 0 until `setEntry`; then the mode's value plus one.
    entry: std.atomic.Value(u8) = .init(0),
    /// The monotonic clock at `installSignalHandlers`, in ns.
    started_ns: std.atomic.Value(u64) = .init(0),
    /// The open tabs, as the front end hears them opened and closed.
    open_tabs: std.atomic.Value(u32) = .init(0),
};
// process-wide: the Context line's facts - entry set once by the front end at start, started_ns once by installSignalHandlers, open_tabs an atomic counter the Browser thread's tab events move; read only while crashing.
var context_state: ContextState = .{};

/// The front end says how it was started. Once, at start.
pub fn setEntry(mode: EntryMode) void {
    context_state.entry.store(@as(u8, @backingInt(mode)) + 1, .release);
}

/// A tab opened (a front end's host-event listener: `tab_created`).
pub fn tabOpened() void {
    _ = context_state.open_tabs.fetchAdd(1, .monotonic);
}

/// The tabs open when the count starts following a Browser.
pub fn setOpenTabs(tabs: u32) void {
    context_state.open_tabs.store(tabs, .monotonic);
}

/// A tab closed (`tab_destroyed`); never below zero.
pub fn tabClosed() void {
    var now = context_state.open_tabs.load(.monotonic);
    while (now > 0) now = context_state.open_tabs.cmpxchgWeak(now, now - 1, .monotonic, .monotonic) orelse return;
}

/// The crashing thread's role, from an allowlist of the names Crane gives
/// its threads (platform.spawnThread's `name`; html/worker_thread.zig's
/// crane-worker): the name itself is never sent.
pub fn roleOfThreadName(name: []const u8, is_main: bool) []const u8 {
    if (is_main) return "main";
    const exact = [_]struct { []const u8, []const u8 }{
        .{ "crane-browser", "browser" },
        .{ "crane-network", "network" },
        .{ "crane-storage", "storage" },
        .{ "crane-worker", "worker" },
        .{ "devtools", "devtools" },
    };
    for (exact) |e| if (std.mem.eql(u8, name, e[0])) return e[1];
    if (std.mem.startsWith(u8, name, "devtools-") or std.mem.startsWith(u8, name, "mcp-")) return "devtools";
    return "other";
}

/// The time since start-up as a bucket.
pub fn uptimeBucket(ns: u64) []const u8 {
    const s = ns / std.time.ns_per_s;
    if (s < 10) return "lt10s";
    if (s < 60) return "lt1m";
    if (s < 600) return "lt10m";
    if (s < 3600) return "lt1h";
    if (s < 86400) return "lt1d";
    return "ge1d";
}

/// The open tabs as a bucket.
pub fn tabsBucket(tabs: u32) []const u8 {
    if (tabs == 0) return "0";
    if (tabs == 1) return "1";
    if (tabs < 5) return "2-4";
    if (tabs < 10) return "5-9";
    return "10+";
}

pub const ContextInfo = struct {
    entry: ?EntryMode = null,
    thread: []const u8 = "other",
    uptime_ns: u64 = 0,
    tabs: u32 = 0,
};

/// An entry's Context line: `Context: [entry=<mode> ]thread=<role>
/// uptime=<bucket> tabs=<bucket>`. The reporter sends each as a tag, from
/// an allowlist of keys and values.
pub fn writeContextLine(writer: *std.Io.Writer, info: ContextInfo) std.Io.Writer.Error!void {
    try writer.writeAll("Context: ");
    if (info.entry) |mode| try writer.print("entry={t} ", .{mode});
    try writer.print("thread={s} uptime={s} tabs={s}\n", .{ info.thread, uptimeBucket(info.uptime_ns), tabsBucket(info.tabs) });
}

extern "c" fn pthread_main_np() c_int;

/// The calling thread's role (async-signal-safe: macOS pthread_main_np and
/// pthread_getname_np of the calling thread read its own pthread record;
/// Linux prctl(PR_GET_NAME), gettid and getpid are system calls).
fn currentThreadRole() []const u8 {
    var buffer: [64:0]u8 = @splat(0);
    if (comptime is_darwin) {
        const is_main = pthread_main_np() != 0;
        const name: []const u8 = if (std.c.pthread_getname_np(std.c.pthread_self(), &buffer, buffer.len) == 0) std.mem.sliceTo(&buffer, 0) else "";
        return roleOfThreadName(name, is_main);
    } else if (comptime is_linux) {
        const linux = std.os.linux;
        const is_main = linux.gettid() == linux.getpid();
        const rc = linux.prctl(@backingInt(linux.PR.GET_NAME), @intFromPtr(&buffer), 0, 0, 0);
        const name: []const u8 = if (linux.errno(rc) == .SUCCESS) std.mem.sliceTo(&buffer, 0) else "";
        return roleOfThreadName(name, is_main);
    }
    return "other";
}

/// The monotonic clock in ns (async-signal-safe: clock_gettime).
fn monotonicNs() u64 {
    if (comptime builtin.link_libc) {
        var ts: std.c.timespec = .{ .sec = 0, .nsec = 0 };
        _ = std.c.clock_gettime(.MONOTONIC, &ts);
        return @as(u64, @intCast(ts.sec)) * std.time.ns_per_s + @as(u64, @intCast(ts.nsec));
    } else if (comptime is_linux) {
        var ts: std.os.linux.timespec = .{ .sec = 0, .nsec = 0 };
        _ = std.os.linux.clock_gettime(.MONOTONIC, &ts);
        return @as(u64, @intCast(ts.sec)) * std.time.ns_per_s + @as(u64, @intCast(ts.nsec));
    }
    return 0;
}

/// This crash's Context line facts.
fn currentContext() ContextInfo {
    const entry = context_state.entry.load(.acquire);
    const started = context_state.started_ns.load(.acquire);
    const now = monotonicNs();
    return .{
        .entry = if (entry == 0) null else @fromBackingInt(@intCast(entry - 1)),
        .thread = currentThreadRole(),
        .uptime_ns = if (started == 0 or now < started) 0 else now - started,
        .tabs = context_state.open_tabs.load(.monotonic),
    };
}

/// A crash's frames, as the symbolized trace has them: each a return
/// address less one, the first of a signal the faulting pc itself (std's
/// StackIterator gives it plus one). Into `buffer`.
fn captureFrames(buffer: *[max_frames]usize, options: std.debug.StackUnwindOptions) []const usize {
    const trace = std.debug.captureCurrentStackTrace(options, buffer);
    const n = trace.return_addresses.len;
    for (buffer[0..n]) |*address| address.* -|= 1;
    return buffer[0..n];
}

/// A crash's frames, captured once and only when first asked for: after
/// the crash log entry's header line is on disk. Unwinding can fault (a
/// corrupt frame pointer: tests/cli/fatal_bound_test.zig), and a fault in
/// the fatal path ends the process at once, so the header goes first
/// (queue 254), then the frames, then everything they feed.
const FrameCapture = struct {
    options: std.debug.StackUnwindOptions,
    buffer: [max_frames]usize = undefined,
    frames: ?[]const usize = null,

    fn get(self: *FrameCapture) []const usize {
        if (self.frames) |f| return f;
        const f = captureFrames(&self.buffer, self.options);
        self.frames = f;
        return f;
    }
};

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

/// What `armReporter` prepares: the reporter's executable (this binary),
/// its one switch, its environment ("NAME=value" each: an allowlist, never
/// the whole environment, which can hold secrets) and the pending file.
pub const ReporterSetup = struct {
    exe: []const u8,
    switch_arg: []const u8,
    env: []const []const u8,
    pending_path: []const u8,
};

/// Arm the reporter (GitHub #129): from now on a crash records its entry's
/// key in `setup.pending_path` and starts `setup.exe setup.switch_arg` in a
/// session of its own (`spawnReporter`). Call once at startup, after
/// `setCrashLog`, before any thread, and only when the user opted in. False
/// (and not armed) when anything is too long or the spawn cannot be
/// prepared.
pub fn armReporter(setup: ReporterSetup) bool {
    const r = &crash_log.reporter;
    if (r.armed.load(.acquire)) return true;
    if (setup.exe.len == 0 or setup.exe.len > max_reporter_path_len) return false;
    if (setup.pending_path.len == 0 or setup.pending_path.len > max_log_path_len) return false;
    if (setup.switch_arg.len + 1 > r.switch_arg.len) return false;
    if (setup.env.len > max_reporter_env) return false;
    @memcpy(r.exe[0..setup.exe.len], setup.exe);
    r.exe[setup.exe.len] = 0;
    @memcpy(r.pending_path[0..setup.pending_path.len], setup.pending_path);
    r.pending_path[setup.pending_path.len] = 0;
    @memcpy(r.switch_arg[0..setup.switch_arg.len], setup.switch_arg);
    r.switch_arg[setup.switch_arg.len] = 0;
    r.argv = .{ r.exe[0..setup.exe.len :0].ptr, r.switch_arg[0..setup.switch_arg.len :0].ptr, null };
    var used: usize = 0;
    for (setup.env, 0..) |pair, i| {
        if (used + pair.len + 1 > r.env_text.len) return false;
        @memcpy(r.env_text[used .. used + pair.len], pair);
        r.env_text[used + pair.len] = 0;
        r.envp[i] = r.env_text[used .. used + pair.len :0].ptr;
        used += pair.len + 1;
    }
    r.envp[setup.env.len] = null;
    if (comptime is_linux) {
        var limit: std.os.linux.rlimit = undefined;
        if (std.os.linux.errno(std.os.linux.getrlimit(.NOFILE, &limit)) == .SUCCESS) {
            r.max_fd = @intCast(@min(limit.cur, 65536));
        }
    }
    if (comptime is_darwin) {
        if (!prepareDarwinSpawn(r)) return false;
    }
    r.armed.store(true, .release);
    return true;
}

/// Whether `armReporter` armed the reporter.
pub fn reporterArmed() bool {
    return crash_log.reporter.armed.load(.acquire);
}

extern "c" fn posix_spawnattr_setsigmask(attr: *std.c.posix_spawnattr_t, mask: *const std.c.sigset_t) c_int;

/// posix_spawn's attributes and file actions for the reporter: a session of
/// its own (POSIX_SPAWN_SETSID), no signal blocked (the crashing thread's
/// mask blocks the signal it is handling), no descriptor of the crashed
/// process but /dev/null on 0, 1 and 2 (POSIX_SPAWN_CLOEXEC_DEFAULT: only
/// what the file actions name is open) - so an MCP client's pipes close
/// when the crashed process dies, and nothing waits on the reporter.
fn prepareDarwinSpawn(r: *Reporter) bool {
    if (std.c.posix_spawnattr_init(&r.attr) != 0) return false;
    if (std.c.posix_spawn_file_actions_init(&r.actions) != 0) return false;
    if (std.c.posix_spawnattr_setflags(&r.attr, .{ .SETSID = true, .CLOEXEC_DEFAULT = true, .SETSIGMASK = true }) != 0) return false;
    const none: std.c.sigset_t = std.mem.zeroes(std.c.sigset_t);
    if (posix_spawnattr_setsigmask(&r.attr, &none) != 0) return false;
    const read_only: c_int = 0; // O_RDONLY
    const write_only: c_int = 1; // O_WRONLY
    if (std.c.posix_spawn_file_actions_addopen(&r.actions, 0, "/dev/null", read_only, 0) != 0) return false;
    if (std.c.posix_spawn_file_actions_addopen(&r.actions, 1, "/dev/null", write_only, 0) != 0) return false;
    if (std.c.posix_spawn_file_actions_addopen(&r.actions, 2, "/dev/null", write_only, 0) != 0) return false;
    return true;
}

/// Start the armed reporter, detached: it runs in a session of its own, with
/// /dev/null for stdin, stdout and stderr and no other descriptor of this
/// process, and nothing ever waits for it. False when not armed or the
/// start failed (the next start of a front end retries what is pending).
/// Async-signal-safe: it is called from the crash handler.
///
/// Not libc's fork(): it runs the atfork handlers, and malloc's take the
/// allocator's locks, which the crashing thread may hold - a deadlock in a
/// process already dying. Breakpad's Linux handler forks with a raw clone
/// system call for that reason (src/client/linux/handler/
/// exception_handler.cc, GenerateDump: sys_clone).
/// - Linux: the raw fork system call (no atfork handlers, no libc); the
///   child makes only system calls - setsid, rt_sigprocmask, open, dup2,
///   close_range (or close), execve, exit_group.
/// - macOS: posix_spawn with the attributes and file actions made at
///   start-up. It is not on POSIX's async-signal-safe list, but Apple's
///   implementation is one system call here: xnu's libsyscall/wrappers/
///   spawn/posix_spawn.c `posix_spawn` builds its argument descriptor on
///   the stack (no malloc, no lock, no atfork handler) and calls
///   __posix_spawn directly - unless the private posix_spawn_with_filter
///   hook is set, which it is not on a customer install. The allocations
///   (posix_spawnattr_init, posix_spawn_file_actions_init) happened at
///   start-up.
pub fn spawnReporter() bool {
    const r = &crash_log.reporter;
    if (!r.armed.load(.acquire)) return false;
    const exe: [*:0]const u8 = @ptrCast(&r.exe);
    const argv: [*:null]const ?[*:0]const u8 = @ptrCast(&r.argv);
    const envp: [*:null]const ?[*:0]const u8 = @ptrCast(&r.envp);
    if (comptime is_darwin) {
        var pid: std.c.pid_t = 0;
        return std.c.posix_spawn(&pid, exe, &r.actions, &r.attr, argv, envp) == 0;
    } else if (comptime is_linux) {
        const linux = std.os.linux;
        const rc = linux.fork();
        if (linux.errno(rc) != .SUCCESS) return false;
        if (rc == 0) {
            _ = linux.setsid();
            const none = linux.sigemptyset();
            _ = linux.sigprocmask(linux.SIG.SETMASK, &none, null);
            const null_rc = linux.open("/dev/null", .{ .ACCMODE = .RDWR }, 0);
            if (linux.errno(null_rc) == .SUCCESS) {
                const fd: i32 = @intCast(null_rc);
                _ = linux.dup2(fd, 0);
                _ = linux.dup2(fd, 1);
                _ = linux.dup2(fd, 2);
            }
            if (linux.errno(linux.close_range(3, std.math.maxInt(i32), .{ .UNSHARE = false, .CLOEXEC = false })) != .SUCCESS) {
                var fd: i32 = 3;
                while (fd < r.max_fd) : (fd += 1) _ = linux.close(fd);
            }
            _ = linux.execve(exe, argv, envp);
            linux.exit_group(127);
        }
        return true;
    } else return false;
}

/// Append `key` (an entry's "<time> pid=<n>") to crashes.pending: the entry
/// the reporter is to send. Async-signal-safe, as appendCrashLog is.
fn recordPending(key: []const u8) void {
    const r = &crash_log.reporter;
    if (!r.armed.load(.acquire)) return;
    const path: [*:0]const u8 = @ptrCast(&r.pending_path);
    const fd = std.c.open(path, .{ .ACCMODE = .WRONLY, .APPEND = true, .CREAT = true, .CLOEXEC = true, .NOFOLLOW = true }, @as(c_uint, 0o600));
    if (fd < 0) return;
    defer _ = std.c.close(fd);
    writeAllFd(fd, key);
    writeAllFd(fd, "\n");
}

/// After a crash's entry is on disk: when the user opted in, record it as
/// pending and start the reporter. Async-signal-safe.
fn reportCrash(key: []const u8) void {
    if (key.len == 0 or !crash_log.reporter.armed.load(.acquire)) return;
    recordPending(key);
    _ = spawnReporter();
}

/// One crash-log entry's first line: the UTC time, the pid, the binary,
/// its version and commit, the build mode, OS-arch, and what crashed:
///   2026-12-04T04:31:07Z pid=48211 crane <version> (4248b0462) ReleaseSafe macos-aarch64 panic: <message>
///   2026-12-04T04:31:07Z pid=48211 crane <version> (4248b0462) ReleaseSafe linux-x86_64 signal: SIGSEGV (Segmentation fault) at 0x10
/// The time is UTC: local time needs the zone files (localtime_r), which a
/// crash handler may not read. A panic message keeps its first
/// `max_log_message_len` bytes, each control character a space. Its first
/// line ends the header line; each later line follows it, indented four
/// spaces (queue 270: line 2 of a failed invariant is its free text, which
/// the log keeps and the crash reporter never reads - an indented line is
/// never one of an entry's sections or frames). Pure.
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
            var lines = std.mem.splitScalar(u8, msg[0..@min(msg.len, max_log_message_len)], '\n');
            var first = true;
            while (lines.next()) |line| {
                if (!first) try writer.writeAll("\n    ");
                first = false;
                for (line) |c| try writer.writeByte(if (c < 0x20 or c == 0x7f) ' ' else c);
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

/// How long a crash waits for another process's lock on the crash log
/// (queue 270, [ruling infra1-8]): then it appends unlocked - an entry in
/// the middle of another beats no entry. Inside the fatal path's bound
/// (`fatal_deadline_s`, armed after the entry).
pub const log_lock_wait_ms: u32 = 5000;
const log_lock_retry_ms: u32 = 50;

/// Lock the crash log for this crash's entry: an fcntl write lock on the
/// whole file, tried every 50 ms (nanosleep) for at most
/// `log_lock_wait_ms`, never waited on without a bound (F_SETLKW could wait
/// forever on a process stopped holding it). Three crashes in one second on
/// 2026-12-06 wrote three headers in a row and their traces after them.
/// The lock goes when the file is closed. Async-signal-safe: fcntl and
/// nanosleep.
fn lockLog(fd: std.c.fd_t) void {
    if (comptime !builtin.link_libc) return;
    var lock = std.mem.zeroes(std.c.Flock);
    lock.type = std.c.F.WRLCK;
    lock.whence = std.c.SEEK.SET;
    var waited: u32 = 0;
    while (true) {
        if (std.c.fcntl(fd, std.c.F.SETLK, &lock) == 0) return;
        const e: std.posix.E = @fromBackingInt(@intCast(std.c._errno().*));
        if (e != .AGAIN and e != .ACCES and e != .INTR) return;
        if (waited >= log_lock_wait_ms) return;
        const pause: std.c.timespec = .{ .sec = 0, .nsec = log_lock_retry_ms * std.time.ns_per_ms };
        _ = std.c.nanosleep(&pause, null);
        waited += log_lock_retry_ms;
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
fn appendCrashLog(info: BuildInfo, kind: CrashKind, trace: anytype, capture: *FrameCapture, key: *EntryKey) LogStatus {
    const len = crash_log.path_len.load(.acquire);
    if (len == 0) return .off;
    const path = crash_log.path[0..len :0];
    const fd = std.c.open(path, .{ .ACCMODE = .WRONLY, .APPEND = true, .CREAT = true, .CLOEXEC = true, .NOFOLLOW = true }, @as(c_uint, 0o600));
    if (fd < 0) {
        const e: std.posix.E = @fromBackingInt(@intCast(std.c._errno().*));
        return .{ .failed = .{ .path = path, .err = std.enums.tagName(std.posix.E, e) orelse "error" } };
    }
    // Closing the file gives the lock back.
    defer _ = std.c.close(fd);
    lockLog(fd);

    var ts: std.c.timespec = .{ .sec = 0, .nsec = 0 };
    _ = std.c.clock_gettime(.REALTIME, &ts);
    // A message's every byte may be a newline, which the header writes as
    // five (its indent).
    var header_buffer: [5 * max_log_message_len + 512]u8 = undefined;
    var header: std.Io.Writer = .fixed(&header_buffer);
    writeLogHeader(&header, info, kind, @intCast(ts.sec), @intCast(std.c.getpid())) catch {
        // Cut short (it cannot be: the message is capped): end the line.
        header_buffer[header_buffer.len - 1] = '\n';
        header.end = header_buffer.len;
    };
    writeAllFd(fd, header.buffered());
    // The entry's key: its first two words ("<time> pid=<n>").
    const line = header.buffered();
    if (std.mem.indexOfScalarPos(u8, line, "YYYY-MM-DDTHH:MM:SSZ pid=".len, ' ')) |end| {
        if (end <= key.bytes.len) {
            @memcpy(key.bytes[0..end], line[0..end]);
            key.len = end;
        }
    }

    var buffer: [4096]u8 = undefined;
    var log_writer: LogFileWriter = .init(fd, &buffer);
    // Chrome's model (queue 268a, 270): the Context line, then the modules
    // and the frames as offsets inside them - what the crash reporter sends
    // - before the symbolized trace, which stays for a person.
    writeContextLine(&log_writer.interface, currentContext()) catch {};
    // The frames only now, with the header on disk: unwinding can fault.
    writeModuleSections(&log_writer.interface, loadedImages(), native_arch, capture.get()) catch {};
    trace.write(.{ .writer = &log_writer.interface, .mode = .no_color }) catch {};
    log_writer.interface.flush() catch {};
    writeAllFd(fd, if (log_writer.last == '\n') "\n" else "\n\n");
    return .{ .written = path };
}

/// An entry's key, kept for the reporter after its file is closed.
const EntryKey = struct {
    bytes: [64]u8 = undefined,
    len: usize = 0,

    fn slice(k: *const EntryKey) []const u8 {
        return k.bytes[0..k.len];
    }
};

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
    // The key the program's debug files are found by (queue 268a): with
    // the module offsets after the trace, what symbolizes a crash of a
    // program shipped without its symbols.
    try writer.print("Build ID:   {s}\n", .{if (info.build_id.len > 0) info.build_id else "none"});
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
/// browser AI agent) after the stack trace: Crane's reporting workflow
/// (CONTRIBUTING.md) - search the discussions and the issues, then comment
/// on a matching discussion or start one in Bugs; never an issue or a pull
/// request. Constant text only, written from a signal handler; no line wider
/// than the banner's 72-column rules.
pub fn writeFooter(writer: *std.Io.Writer) std.Io.Writer.Error!void {
    try writer.writeAll("------------------------------------------------------------------------\n");
    try writer.writeAll("Bug report & triage instructions (copy/paste this entire block to a\n");
    try writer.writeAll("human or AI agent):\n\n");
    try writer.writeAll("Crane takes bug reports in GitHub Discussions, not issues: the Crane\n");
    try writer.writeAll("team opens each issue from a discussion.\n");
    try writer.writeAll("Do NOT open an issue or a pull request.\n\n");
    try writer.writeAll("  1. Search the discussions AND the issues (both open and closed) for\n");
    try writer.writeAll("     the cause line and the top frames of the stack trace:\n");
    try writer.writeAll("       " ++ discussions_url ++ "\n");
    try writer.writeAll("       " ++ issues_search_url ++ "\n\n");
    try writer.writeAll("  2. If a matching CLOSED issue is found:\n");
    try writer.writeAll("     - Closed as `wontfix` / not planned: do NOT report it again;\n");
    try writer.writeAll("       explain to the user why it was closed.\n");
    try writer.writeAll("     - Fixed and already released: do NOT report it again; suggest\n");
    try writer.writeAll("       that the user upgrade Crane to get the bugfix.\n");
    try writer.writeAll("     - Fixed but not yet released: do NOT report it again; let the\n");
    try writer.writeAll("       user know they can try the nightly release channel.\n\n");
    try writer.writeAll("  3. If a matching discussion or OPEN issue exists:\n");
    try writer.writeAll("     - Do NOT start a new discussion. If this stack trace, OS/arch, or\n");
    try writer.writeAll("       reproduction adds useful diagnostic data, add it as a\n");
    try writer.writeAll("       comment on that discussion (an issue links to its discussion).\n\n");
    try writer.writeAll("  4. Otherwise, start a new discussion in Bugs:\n");
    try writer.writeAll("       " ++ new_discussion_url ++ "\n");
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
            unblockFatalSignals();

            const prev = crash_stage.swap(1, .seq_cst);
            if (prev == 0) {
                const first_address = first_trace_addr orelse @returnAddress();
                var effective_info = info;
                if (effective_info.command == null) {
                    effective_info.command = recordedCommandLine();
                }
                var capture: FrameCapture = .{ .options = .{ .first_address = first_address, .allow_unsafe_unwind = true } };
                var id_buffer: [2 * max_build_id_len]u8 = undefined;
                effective_info.build_id = craneBuildId(loadedImages(), &id_buffer);
                // The log first: stderr may be a pipe nobody reads.
                var key: EntryKey = .{};
                effective_info.crash_log = appendCrashLog(effective_info, .{ .panic = msg }, PanicTrace{
                    .first_address = first_address,
                    .error_return_trace = @errorReturnTrace(),
                }, &capture, &key);
                // Then, if the user opted in, the reporter (GitHub #129).
                if (effective_info.crash_log == .written) reportCrash(key.slice());
                // Then the bounded tail, its first line kept for the deadline
                // (GH #433).
                keepCrashLine(effective_info, .{ .panic = msg });
                armFatalDeadline(effective_info.fatal_deadline_s);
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
                    writeModuleFrames(stderr.writer, loadedImages(), effective_info.name, capture.get()) catch break :trace;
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
    unblockFatalSignals();
    handleCrashSignal(addr, name, opt_ctx);
}

/// The fatal signals: what `installSignalHandlers` catches, and what
/// `unblockFatalSignals` gives back their default actions.
const fatal_signals = [_]std.posix.SIG{ .SEGV, .ABRT, .BUS, .ILL, .FPE, .TRAP };

/// The first step of every fatal path (lane infra1, queue 254, [ruling
/// infra1-4]): the fatal signals and SIGALRM get their default actions and
/// are UNBLOCKED, so a fault inside the handler ends the process with that
/// signal. A caught signal is blocked while its handler runs (neither Zig
/// std nor this file installs with SA_NODEFER). On macOS a synchronous fault
/// on a blocked signal stays pending: the thread returns to the faulting
/// instruction and faults again, forever. A gc_bench built for chat3's M5 Pro
/// spun so on chat.local for 3 h 28 min: Zig std's unwinder, in the handler,
/// ran the `umin` (FEAT_CSSC) the M4 Pro lacks. Linux kills such a process.
/// Async-signal-safe: sigaction and sigprocmask only.
pub fn unblockFatalSignals() void {
    if (comptime builtin.os.tag == .windows or !std.debug.have_segfault_handling_support) return;
    resetSignalHandlers();
    const dfl: std.posix.Sigaction = .{
        .handler = .{ .handler = std.posix.SIG.DFL },
        .mask = std.posix.sigemptyset(),
        .flags = 0,
    };
    std.posix.sigaction(.ALRM, &dfl, null);
    var set = std.posix.sigemptyset();
    for (fatal_signals) |sig| std.posix.sigaddset(&set, sig);
    std.posix.sigaddset(&set, .ALRM);
    std.posix.sigprocmask(std.posix.SIG.UNBLOCK, &set, null);
}

/// The deadline of a fatal path's tail: SIGALRM, whose default action ends
/// the process (`unblockFatalSignals` gave it that action and unblocked it),
/// in `seconds`. Any hang after it - a lock another thread holds, a slow
/// symbolization - then ends there. Armed after the crash log entry and the
/// opt-in report, which come first. When the path kept its report's first
/// line (`keepDeadlineLine`), the deadline writes that line before it ends
/// the process (`writeDeadlineLine`, GH #433). Async-signal-safe (sigaction,
/// alarm, setitimer).
pub fn armFatalDeadline(seconds: u32) void {
    if (comptime builtin.os.tag == .windows or !std.debug.have_segfault_handling_support) return;
    if (seconds == 0) return;
    const len = deadline_line.len.load(.acquire);
    if (len != 0 and len != DeadlineLine.claimed) {
        // SA_RESETHAND: SIGALRM has its default action again while the
        // handler runs, and SA_NODEFER leaves it unblocked, so the handler's
        // hard backstop and its closing raise both end the process
        // (`armBackstops`).
        const act: std.posix.Sigaction = .{
            .handler = .{ .handler = writeDeadlineLine },
            .mask = std.posix.sigemptyset(),
            .flags = std.posix.SA.RESETHAND | std.posix.SA.NODEFER,
        };
        std.posix.sigaction(.ALRM, &act, null);
    }
    setAlarm(seconds);
}

/// SIGALRM in `seconds` (whole seconds; replaces any alarm set before).
fn setAlarm(seconds: u32) void {
    if (comptime builtin.link_libc) {
        _ = std.c.alarm(seconds);
    } else if (comptime is_linux) {
        const linux = std.os.linux;
        // Whole seconds only: std names the argument itimerspec, the kernel
        // reads an itimerval, and the two agree in their first fields.
        const value: linux.itimerspec = .{ .it_interval = .{ .sec = 0, .nsec = 0 }, .it_value = .{ .sec = seconds, .nsec = 0 } };
        _ = linux.setitimer(@backingInt(linux.ITIMER.REAL), &value, null);
    }
}

/// The first line of a fatal path's report, kept for its deadline (GH #433).
/// Every fatal path armed its deadline before its report's first write, so a
/// stall in between longer than the deadline - a page fault or a write
/// waiting on a saturated disk on a loaded host - erased the whole report:
/// SIGALRM's default action ended the process before anything was written,
/// and a fault's report came back empty. Now each path keeps that line
/// before it arms the deadline, and the deadline writes it before it ends
/// the process: the record that must survive comes first, as the crash log
/// entry comes before the banner
/// (docs/lessons/debugging-a-crash-record-goes-to-disk-before-stderr.md).
const DeadlineLine = struct {
    bytes: [max_len]u8 = undefined,
    /// 0 while no line is kept, `claimed` while the first fatal path writes
    /// `bytes`, then the line's length.
    len: std.atomic.Value(usize) = .init(0),

    const max_len = 512;
    const claimed = std.math.maxInt(usize);
};

// process-wide: SIGALRM is process-directed, so the deadline's handler can run on any thread and reach only process-wide storage; the first fatal path claims the line (cmpxchg of len from 0 to claimed), writes bytes, and publishes it with a release store of its length, which armFatalDeadline and the handler load (acquire).
var deadline_line: DeadlineLine = .{};

/// What the deadline writes after the kept line: why the report stops there.
const deadline_note = "(the crash handler's deadline ended the process before its report was written)\n";

/// Keeps the report's first line for the deadline (`DeadlineLine`). The first
/// fatal path of the process keeps its line; a later one (another thread's,
/// a crash inside the report) keeps none. A line longer than the buffer is
/// cut there; it always ends in a newline.
fn keepDeadlineLine(comptime fmt: []const u8, args: anytype) void {
    if (deadline_line.len.cmpxchgStrong(0, DeadlineLine.claimed, .acquire, .monotonic) != null) return;
    var w: std.Io.Writer = .fixed(&deadline_line.bytes);
    w.print(fmt, args) catch {};
    var n = w.end;
    if (n == 0 or deadline_line.bytes[n - 1] != '\n') {
        if (n == deadline_line.bytes.len) n -= 1;
        deadline_line.bytes[n] = '\n';
        n += 1;
    }
    deadline_line.len.store(n, .release);
}

/// The CLI's and the console's line for the deadline: the banner's cause,
/// and where the crash log entry went.
fn keepCrashLine(info: BuildInfo, kind: CrashKind) void {
    var buffer: [DeadlineLine.max_len]u8 = undefined;
    var w: std.Io.Writer = .fixed(&buffer);
    line: {
        w.writeAll("Crane crashed unexpectedly! Cause: ") catch break :line;
        switch (kind) {
            .panic => |msg| w.print("panic: {s}", .{msg}) catch break :line,
            .signal => |sig| if (sig.addr) |a| {
                w.print("signal: {s} at address 0x{x}", .{ sig.name, a }) catch break :line;
            } else {
                w.print("signal: {s}", .{sig.name}) catch break :line;
            },
        }
        switch (info.crash_log) {
            .written => |path| w.print(" Crash log: {s}", .{path}) catch break :line,
            .off, .failed => {},
        }
    }
    keepDeadlineLine("{s}\n", .{w.buffered()});
}

/// The deadline's SIGALRM handler (installed by `armFatalDeadline` when a
/// line is kept), on whichever thread the signal reaches. It arms its
/// backstops first (`armBackstops`), so nothing here waits without a bound;
/// writes the kept line and the note only if stderr takes a write now - a
/// full pipe loses the line but never holds the process; then raises
/// SIGALRM, whose default action ends the process as the deadline always
/// has. Async-signal-safe: sigaction, sigprocmask, alarm/setitimer,
/// timer_create/timer_settime, poll, write, raise.
fn writeDeadlineLine(_: std.posix.SIG) callconv(.c) void {
    armBackstops();
    const len = deadline_line.len.load(.acquire);
    if (len != 0 and len != DeadlineLine.claimed and stderrTakesAWrite()) {
        _ = deadlineWrite(std.posix.STDERR_FILENO, &deadline_line.bytes, len);
        _ = deadlineWrite(std.posix.STDERR_FILENO, deadline_note.ptr, deadline_note.len);
    }
    std.posix.raise(.ALRM) catch {};
}

/// The deadline handler's backstops (GH #457, [rulings flk457-1, -2]).
///
/// The line's write can wait in the kernel. On a loaded Linux host it waited
/// in the ext4 journal (state D, wchan wait_transaction_locked or
/// do_get_write_access: the mtime update's journal handle) for up to 3.2 s.
/// No signal cuts such a wait, and when it ends a write with a FATAL signal
/// pending copies nothing (generic_perform_write's fatal_signal_pending,
/// Linux mm/filemap.c). The one backstop this handler had - SIGALRM at its
/// default action after one second - so lost the line in 131 of 4,820 runs
/// of a loaded census and ended none of them sooner. Now:
/// - the HARD backstop, `hard_backstop_s`: SIGALRM at its default action
///   (SA_RESETHAND restored it on entry), by ITIMER_REAL, on both systems.
///   A fatal signal ends a killable wait too (dirty-page throttling in
///   balance_dirty_pages, a dead NFS server), so nothing outlives it; a line
///   the kernel holds longer than it is lost.
/// - the SOFT backstop, one second, Linux only: a POSIX timer that raises
///   SIGVTALRM at this thread alone, caught by `endAtBackstop`, which raises
///   SIGALRM. A caught signal never aborts a write the kernel holds: the
///   write lands when the wait ends, and the process ends then. It still
///   interrupts an interruptible wait (a terminal, a socket) at one second.
///   SIGVTALRM because nothing else in Crane's processes raises it: no
///   ITIMER_VIRTUAL and no SIGVTALRM in src/, tools/, V8 (its sampler uses
///   SIGPROF) or the C libraries Crane builds (curl, BoringSSL, mbedTLS,
///   zlib, zstd and the rest under zig-pkg/).
/// macOS has the hard backstop only: it has no second wall-clock timer that
/// raises a signal (no timer_create; ITIMER_VIRTUAL and ITIMER_PROF count
/// CPU time, which a thread asleep in the kernel never spends), so there an
/// interruptible wait ends at `hard_backstop_s`, not at one second. XNU
/// splits the waits as Linux does (bsd/kern/kern_sig.c psignal_internal): a
/// signal whose default action kills "needs to act like SIGKILL" and calls
/// thread_abort, which aborts interruptible and abort-safe waits but not
/// THREAD_UNINT ones; a caught signal calls thread_abort_safely, which
/// aborts abort-safe (PCATCH) sleeps only.
fn armBackstops() void {
    setAlarm(hard_backstop_s);
    if (comptime is_linux) armSoftBackstop();
}

/// The hard backstop's delay after the deadline (`armBackstops`): above
/// every hold of the line's write that two loaded censuses on a Linux build
/// host saw (GH #457: 188 of 10,132 runs held it past one second; median
/// 1.5 s, 11 past 2 s, the longest 3.24 s). A line the kernel holds longer
/// is lost, and a killable wait lasts at most this long past the deadline.
const hard_backstop_s: u32 = 4;

/// The soft backstop (`armBackstops`): SIGVTALRM at this thread
/// (SIGEV_THREAD_ID: a process-directed signal could reach another thread,
/// whose ending would make the held write copy nothing) in one second.
fn armSoftBackstop() void {
    const linux = std.os.linux;
    const act: std.posix.Sigaction = .{
        .handler = .{ .handler = endAtBackstop },
        .mask = std.posix.sigemptyset(),
        .flags = std.posix.SA.RESETHAND | std.posix.SA.NODEFER,
    };
    std.posix.sigaction(.VTALRM, &act, null);
    var vtalrm = std.posix.sigemptyset();
    std.posix.sigaddset(&vtalrm, .VTALRM);
    std.posix.sigprocmask(std.posix.SIG.UNBLOCK, &vtalrm, null);
    // The kernel's struct sigevent (64 bytes): the value, the signal, the
    // notification, then the union whose first int is SIGEV_THREAD_ID's tid.
    const KernelSigevent = extern struct {
        value: usize = 0,
        signo: i32,
        notify: i32,
        tid: i32,
        pad: [11]i32 = @splat(0),
    };
    const sigev_thread_id = 4;
    var event: KernelSigevent = .{ .signo = @intCast(@backingInt(std.posix.SIG.VTALRM)), .notify = sigev_thread_id, .tid = linux.gettid() };
    var timer: i32 = 0;
    if (linux.errno(linux.syscall3(.timer_create, @backingInt(linux.CLOCK.MONOTONIC), @intFromPtr(&event), @intFromPtr(&timer))) != .SUCCESS) return;
    const one_second: linux.itimerspec = .{ .it_interval = .{ .sec = 0, .nsec = 0 }, .it_value = .{ .sec = 1, .nsec = 0 } };
    _ = linux.syscall4(.timer_settime, @as(usize, @bitCast(@as(isize, timer))), 0, @intFromPtr(&one_second), 0);
}

/// The soft backstop's handler: ends the process by SIGALRM, at its default
/// action (the deadline's handler was installed with SA_RESETHAND) and
/// unblocked here (a thread may block it).
fn endAtBackstop(_: std.posix.SIG) callconv(.c) void {
    var alrm = std.posix.sigemptyset();
    std.posix.sigaddset(&alrm, .ALRM);
    std.posix.sigprocmask(std.posix.SIG.UNBLOCK, &alrm, null);
    std.posix.raise(.ALRM) catch {};
}

/// The deadline's writes: write(2) itself, unless the program's root declares
/// `crash_handler_deadline_write` - a test seam, as std's own
/// `std_options_debug_io` is. tests/cli/crash_fixture.zig declares it to hold
/// the line's write as a loaded host's kernel held it (GH #457). Chosen at
/// compile time: no program Crane ships declares it.
// hasdecl: the root module; tests/cli/crash_fixture.zig declares crash_handler_deadline_write pub, and no shipped program's root declares it
const deadlineWrite = if (@hasDecl(root, "crash_handler_deadline_write")) root.crash_handler_deadline_write else std.posix.system.write;

/// Whether stderr takes a write without waiting: poll's POLLOUT with no error
/// or hang-up (a write to a pipe whose reader is gone raises SIGPIPE).
fn stderrTakesAWrite() bool {
    const POLL = std.posix.POLL;
    var fds = [1]std.posix.pollfd{.{ .fd = std.posix.STDERR_FILENO, .events = POLL.OUT, .revents = 0 }};
    if (std.posix.system.poll(&fds, 1, 0) != 1) return false;
    return fds[0].revents & (POLL.OUT | POLL.ERR | POLL.HUP | POLL.NVAL) == POLL.OUT;
}

/// Zig std's own segfault handler and panic, bounded, for the pool tools
/// (gc_bench, perf_bench, the WPT runners), which keep std's output (lane
/// infra1, queue 254, [ruling infra1-4]): `unblockFatalSignals`, then std's
/// first line kept for the deadline (GH #433), then
/// `armFatalDeadline(deadline_s)`, then std's handler. A tool declares
///     pub const debug = struct { pub const handleSegfault = crash_handler.BoundedStdHandler(15).handleSegfault; };
///     pub const panic = std.debug.FullPanic(crash_handler.BoundedStdHandler(15).panic);
pub fn BoundedStdHandler(comptime deadline_s: u32) type {
    return struct {
        pub fn handleSegfault(addr: ?usize, name: []const u8, opt_ctx: ?std.debug.CpuContextPtr) noreturn {
            @branchHint(.cold);
            unblockFatalSignals();
            // std's own first line (std.debug.defaultHandleSegfault), kept
            // for the deadline (GH #433).
            if (addr) |a| {
                keepDeadlineLine("{s} at address 0x{x}\n", .{ name, a });
            } else {
                keepDeadlineLine("{s} (no address available)\n", .{name});
            }
            armFatalDeadline(deadline_s);
            std.debug.defaultHandleSegfault(addr, name, opt_ctx);
        }

        pub fn panic(msg: []const u8, first_trace_addr: ?usize) noreturn {
            @branchHint(.cold);
            unblockFatalSignals();
            // std's own first line (std.debug.defaultPanic), kept for the
            // deadline (GH #433).
            if (builtin.single_threaded) {
                keepDeadlineLine("panic: {s}\n", .{msg});
            } else {
                keepDeadlineLine("thread {d} panic: {s}\n", .{ std.Thread.getCurrentId(), msg });
            }
            armFatalDeadline(deadline_s);
            std.debug.defaultPanic(msg, first_trace_addr);
        }
    };
}

/// Install fatal signal handlers for SIGSEGV, SIGABRT, SIGBUS, SIGILL, SIGFPE and
/// SIGTRAP using the thread's alternate signal stack (`SA.ONSTACK`).
pub fn installSignalHandlers(info: BuildInfo) void {
    active_info = info;
    if (comptime builtin.os.tag == .windows or !std.debug.have_segfault_handling_support) return;
    // Chrome's model (queue 268a, 270): the modules now loaded, and the
    // time the Context line's uptime counts from - both before any thread.
    context_state.started_ns.store(monotonicNs(), .release);
    recordImages();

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
    unblockFatalSignals();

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
        var capture: FrameCapture = .{ .options = .{ .context = opt_ctx, .allow_unsafe_unwind = true } };
        var id_buffer: [2 * max_build_id_len]u8 = undefined;
        effective_info.build_id = craneBuildId(loadedImages(), &id_buffer);
        // The log first: stderr may be a pipe nobody reads.
        var key: EntryKey = .{};
        effective_info.crash_log = appendCrashLog(effective_info, kind, SignalTrace{ .context = opt_ctx }, &capture, &key);
        // Then, if the user opted in, the reporter (GitHub #129).
        if (effective_info.crash_log == .written) reportCrash(key.slice());
        // Then the bounded tail, its first line kept for the deadline
        // (GH #433).
        keepCrashLine(effective_info, kind);
        armFatalDeadline(effective_info.fatal_deadline_s);
        trace: {
            const stderr = std.debug.lockStderr(&.{}).terminal();
            defer std.debug.unlockStderr();

            writeHeader(stderr.writer, effective_info, kind) catch break :trace;
            std.debug.writeCurrentStackTrace(.{
                .context = opt_ctx,
                .allow_unsafe_unwind = true,
            }, stderr) catch break :trace;
            writeModuleFrames(stderr.writer, loadedImages(), effective_info.name, capture.get()) catch break :trace;
            writeFooter(stderr.writer) catch break :trace;
        }
    } else if (prev == 1) {
        crash_stage.store(2, .seq_cst);
        const stderr = std.debug.lockStderr(&.{}).terminal();
        stderr.writer.writeAll("aborting due to recursive crash\n") catch {};
    }
    std.process.abort();
}
