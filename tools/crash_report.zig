//! Opt-in crash reports (GitHub #129): the entries of the crash log
//! (tools/crash_handler.zig, GitHub #113) that a user who opted in lets
//! leave the machine, sent to Sentry's HTTP API - one event per crash, made
//! from an ALLOWLIST of the entry's fields and nothing else.
//!
//! Who sends: never the crashed process. Its handler appends the entry and,
//! when the user opted in, the entry's key to `crashes.pending`, then starts
//! a fresh process - the reporter, `<binary> --send-crash-report` - and
//! dies as before (crash_handler.zig `spawnReporter`). The reporter, and a
//! later start that finds keys still pending (one code path), call
//! `sendPending`: each pending key not yet in `crashes.sent` is read back,
//! filtered, posted with a short timeout (platform.hostRequestBlocking), and
//! recorded as sent when Sentry took it. Chrome makes the same split:
//! Crashpad uploads from a process other than the one that crashed.
//!
//! What is sent (the allowlist): the binary, its version, commit, build
//! mode, channel, OS and architecture; the crash kind (panic, or the
//! signal's name and number); the stack frames as function and
//! repository-relative file:line:column; the panic message only for Zig's
//! own safety checks (`safetyMessage`, a closed list); the time cut to the
//! hour. Never: the command line, the environment, URLs, page content,
//! cookies or storage, memory, addresses, the pid, the exact time, the host
//! name, any user or machine id - nor any line of the entry this file does
//! not know. The crash log on disk keeps what it keeps; only what leaves
//! the machine is filtered.
//!
//! The setting (`decide`): CRANE_CRASH_REPORTS first (0/off/false/no off,
//! 1/on/true/yes on), then the settings file's `crash-reports=on|off`
//! (platform.defaultConfigDirectory, one file for every channel), then off.
//! A build without a DSN (-Dcrash-report-dsn) never sends.

const std = @import("std");
const platform = @import("platform");
const crash_handler = @import("crash_handler");

/// Beside the crash log: the keys of the entries to send, one per line,
/// appended by the crash handler (only while the user opted in)...
pub const pending_file_name = "crashes.pending";
/// ...and the keys Sentry took, each with its event's id ("<key>
/// event=<id>"), appended by the reporter.
pub const sent_file_name = "crashes.sent";
/// In platform.defaultConfigDirectory(`settings_directory`).
pub const settings_file_name = "settings";
pub const setting_key = "crash-reports";
/// One settings file for every channel: the release's directory names.
pub const settings_directory: platform.DataDirectoryName = .{ .display = "Crane", .id = "crane" };
/// The setting's environment variable: it wins over the file.
pub const environment_variable = "CRANE_CRASH_REPORTS";
/// Test only: replaces the built-in DSN, and only when that DSN's host is a
/// loopback address (`effectiveDsn`), so a published build can never be
/// redirected by the environment.
pub const test_dsn_variable = "CRANE_TEST_CRASH_REPORT_DSN";
/// The reporter's command line switch.
pub const reporter_switch = "--send-crash-report";
/// The environment the reporter is given (crash_handler.zig's envp): what it
/// needs to find the setting and the log, and the proxy settings libcurl
/// reads, so a report reaches the server wherever the browser can - nothing
/// else: a parent's environment can hold secrets.
pub const reporter_environment = [_][]const u8{
    "HOME",               "TMPDIR",          "XDG_CONFIG_HOME", "XDG_STATE_HOME",
    environment_variable, test_dsn_variable, "https_proxy",     "HTTPS_PROXY",
    "http_proxy",         "HTTP_PROXY",      "all_proxy",       "ALL_PROXY",
    "no_proxy",           "NO_PROXY",
};

// ============================================================================
// The setting
// ============================================================================

pub const Setting = enum { unset, on, off };

/// A setting's word: on/1/true/yes, off/0/false/no (any case); anything
/// else is no answer.
pub fn parseSetting(word: []const u8) Setting {
    const w = std.mem.trim(u8, word, " \t\r\n");
    for ([_][]const u8{ "on", "1", "true", "yes" }) |yes| if (std.ascii.eqlIgnoreCase(w, yes)) return .on;
    for ([_][]const u8{ "off", "0", "false", "no" }) |no| if (std.ascii.eqlIgnoreCase(w, no)) return .off;
    return .unset;
}

/// The environment variable's answer: unset when it is not set.
pub fn parseSettingOrUnset(value: ?[]const u8) Setting {
    return if (value) |v| parseSetting(v) else .unset;
}

/// The settings file's answer: its last `crash-reports=` line; `#` starts a
/// comment line.
pub fn settingOfFile(bytes: []const u8) Setting {
    var answer: Setting = .unset;
    var lines = std.mem.splitScalar(u8, bytes, '\n');
    while (lines.next()) |raw| {
        const line = std.mem.trim(u8, raw, " \t\r");
        if (line.len == 0 or line[0] == '#') continue;
        const eq = std.mem.indexOfScalar(u8, line, '=') orelse continue;
        if (!std.mem.eql(u8, std.mem.trim(u8, line[0..eq], " \t"), setting_key)) continue;
        const value = parseSetting(line[eq + 1 ..]);
        if (value != .unset) answer = value;
    }
    return answer;
}

pub const Decision = enum {
    on,
    /// CRANE_CRASH_REPORTS says off.
    off_by_environment,
    /// The settings file says off.
    off_by_settings,
    /// Nothing said on: the default.
    off_by_default,
    /// This build has no DSN: it never sends.
    no_dsn,

    pub fn text(d: Decision) []const u8 {
        return switch (d) {
            .on => "on",
            .off_by_environment => "off (" ++ environment_variable ++ ")",
            .off_by_settings => "off (the settings file)",
            .off_by_default => "off (the default: nothing is sent unless you turn it on)",
            .no_dsn => "off: this build cannot send crash reports (it was built without a crash-report address)",
        };
    }
};

/// The environment variable, then the settings file, then off; a build
/// without a DSN never sends.
pub fn decide(dsn: []const u8, environment: Setting, file: Setting) Decision {
    if (dsn.len == 0) return .no_dsn;
    return switch (environment) {
        .off => .off_by_environment,
        .on => .on,
        .unset => switch (file) {
            .on => .on,
            .off => .off_by_settings,
            .unset => .off_by_default,
        },
    };
}

/// The settings file's path. OWNED; null where the OS gives no directory.
pub fn settingsPath(allocator: std.mem.Allocator) !?[]u8 {
    const dir = (try platform.defaultConfigDirectory(allocator, settings_directory)) orelse return null;
    defer allocator.free(dir);
    return try std.fs.path.join(allocator, &.{ dir, settings_file_name });
}

/// The settings file's answer on this machine (unset when there is none).
pub fn readSetting(allocator: std.mem.Allocator) Setting {
    const path = (settingsPath(allocator) catch return .unset) orelse return .unset;
    defer allocator.free(path);
    const bytes = platform.readFile(allocator, platform.Str.from(path), 64 * 1024) catch return .unset;
    defer allocator.free(bytes);
    return settingOfFile(bytes);
}

/// `bytes` (a settings file, or empty) with its `crash-reports=` lines
/// replaced by one saying `on`. OWNED.
pub fn withSetting(allocator: std.mem.Allocator, bytes: []const u8, on: bool) ![]u8 {
    var out: std.Io.Writer.Allocating = .init(allocator);
    errdefer out.deinit();
    var lines = std.mem.splitScalar(u8, bytes, '\n');
    while (lines.next()) |raw| {
        const line = std.mem.trim(u8, raw, " \t\r");
        if (line.len == 0) continue;
        if (line[0] != '#') if (std.mem.indexOfScalar(u8, line, '=')) |eq| {
            if (std.mem.eql(u8, std.mem.trim(u8, line[0..eq], " \t"), setting_key)) continue;
        };
        try out.writer.print("{s}\n", .{line});
    }
    try out.writer.print("{s}={s}\n", .{ setting_key, if (on) "on" else "off" });
    return out.toOwnedSlice();
}

/// Write the setting to the settings file, making its directory; answers
/// the file's path. OWNED.
pub fn writeSetting(allocator: std.mem.Allocator, on: bool) ![]u8 {
    const path = (try settingsPath(allocator)) orelse return error.NoSettingsDirectory;
    errdefer allocator.free(path);
    try platform.makeDirectoryPath(platform.Str.from(std.fs.path.dirname(path).?));
    const old = platform.readFile(allocator, platform.Str.from(path), 64 * 1024) catch |err| switch (err) {
        error.NotFound => try allocator.dupe(u8, ""),
        else => return err,
    };
    defer allocator.free(old);
    const new = try withSetting(allocator, old, on);
    defer allocator.free(new);
    try platform.writeFilePrivate(platform.Str.from(path), platform.Bytes.from(new));
    return path;
}

// ============================================================================
// The DSN
// ============================================================================

/// A Sentry DSN, `<scheme>://<public key>@<host>[:<port>][/<path>]/<project>`.
/// Slices of the text it was parsed from.
pub const Dsn = struct {
    scheme: []const u8,
    public_key: []const u8,
    /// The host, with its port when one is given.
    host: []const u8,
    /// Any path before the project id ("" or "/sub").
    path: []const u8,
    project: []const u8,

    pub fn parse(text: []const u8) ?Dsn {
        const scheme_end = std.mem.indexOf(u8, text, "://") orelse return null;
        const scheme = text[0..scheme_end];
        if (!std.mem.eql(u8, scheme, "https") and !std.mem.eql(u8, scheme, "http")) return null;
        const rest = text[scheme_end + 3 ..];
        const at = std.mem.indexOfScalar(u8, rest, '@') orelse return null;
        const key = rest[0..at];
        if (key.len == 0 or std.mem.indexOfScalar(u8, key, ':') != null) return null;
        const after = rest[at + 1 ..];
        const slash = std.mem.indexOfScalar(u8, after, '/') orelse return null;
        const host = after[0..slash];
        if (host.len == 0) return null;
        const tail = std.mem.trimEnd(u8, after[slash..], "/");
        const last = std.mem.lastIndexOfScalar(u8, tail, '/') orelse return null;
        const project = tail[last + 1 ..];
        if (project.len == 0) return null;
        for (project) |c| if (!std.ascii.isDigit(c)) return null;
        return .{ .scheme = scheme, .public_key = key, .host = host, .path = tail[0..last], .project = project };
    }

    /// Whether the host is a loopback address (127.0.0.1, [::1], localhost).
    pub fn isLoopback(dsn: Dsn) bool {
        const host = if (std.mem.startsWith(u8, dsn.host, "[")) dsn.host[0 .. (std.mem.indexOfScalar(u8, dsn.host, ']') orelse return false) + 1] else dsn.host[0 .. std.mem.indexOfScalar(u8, dsn.host, ':') orelse dsn.host.len];
        return std.mem.eql(u8, host, "127.0.0.1") or std.mem.eql(u8, host, "[::1]") or std.ascii.eqlIgnoreCase(host, "localhost");
    }

    /// Sentry's envelope endpoint for this project. OWNED.
    pub fn envelopeUrl(dsn: Dsn, allocator: std.mem.Allocator) ![]u8 {
        return std.fmt.allocPrint(allocator, "{s}://{s}{s}/api/{s}/envelope/", .{ dsn.scheme, dsn.host, dsn.path, dsn.project });
    }

    /// The X-Sentry-Auth header's value. OWNED.
    pub fn authHeader(dsn: Dsn, allocator: std.mem.Allocator, client: []const u8) ![]u8 {
        return std.fmt.allocPrint(allocator, "Sentry sentry_version=7, sentry_key={s}, sentry_client={s}", .{ dsn.public_key, client });
    }
};

/// The DSN a build sends to: its own, or - only when its own is a loopback
/// one (a test build) - `test_override`. A published build's DSN is never
/// redirected; a build without one never sends.
pub fn effectiveDsn(built_in: []const u8, test_override: ?[]const u8) []const u8 {
    const own = Dsn.parse(built_in) orelse return if (built_in.len == 0) "" else built_in;
    if (!own.isLoopback()) return built_in;
    const override = test_override orelse return built_in;
    return if (Dsn.parse(override) != null) override else built_in;
}

// ============================================================================
// An entry, and what of it may leave the machine
// ============================================================================

pub const Kind = union(enum) {
    /// The raw message, as the log keeps it (never sent unless
    /// `safetyMessage` allows it).
    panic: []const u8,
    signal: Signal,
};

pub const Signal = struct {
    name: []const u8,
    number: u8,
};

pub const Frame = struct {
    function: ?[]const u8 = null,
    /// Repository-relative (`relativeSourcePath`); null when unknown.
    file: ?[]const u8 = null,
    line: ?u32 = null,
    column: ?u32 = null,
    in_app: bool = false,
};

/// An entry's fields, slices of its text; `frames` is OWNED (`deinit`).
pub const Entry = struct {
    /// "YYYY-MM-DDTHH:MM:SSZ pid=N": the line it is recorded under, never
    /// sent.
    key: []const u8,
    /// "YYYY-MM-DDTHH", the hour the event is sent with.
    hour: []const u8,
    binary: []const u8,
    version: []const u8,
    commit: []const u8,
    build: []const u8,
    os: []const u8,
    arch: []const u8,
    kind: Kind,
    frames: []Frame,

    pub fn deinit(entry: *Entry, allocator: std.mem.Allocator) void {
        allocator.free(entry.frames);
        entry.frames = &.{};
    }
};

/// The key of the entry whose header line (or key) is `line`: its first two
/// words, "YYYY-MM-DDTHH:MM:SSZ pid=N".
pub fn entryKey(line: []const u8) ?[]const u8 {
    const head = "YYYY-MM-DDTHH:MM:SSZ pid=";
    if (line.len <= head.len) return null;
    if (line[4] != '-' or line[7] != '-' or line[10] != 'T' or line[13] != ':' or line[16] != ':' or line[19] != 'Z') return null;
    if (!std.mem.eql(u8, line[20..head.len], " pid=")) return null;
    const end = std.mem.indexOfScalarPos(u8, line, head.len, ' ') orelse line.len;
    if (end == head.len) return null;
    for (line[head.len..end]) |c| if (!std.ascii.isDigit(c)) return null;
    return line[0..end];
}

/// The entry recorded under `key` in `log`: from its header line to the
/// blank line that ends it. A slice of `log`.
pub fn findEntry(log: []const u8, key: []const u8) ?[]const u8 {
    var start: usize = 0;
    while (std.mem.indexOfPos(u8, log, start, key)) |i| {
        start = i + 1;
        if (i != 0 and log[i - 1] != '\n') continue;
        if (log.len > i + key.len and log[i + key.len] != ' ') continue;
        const end = std.mem.indexOfPos(u8, log, i, "\n\n") orelse log.len;
        return log[i..end];
    }
    return null;
}

/// The newest entry of `log`: from its last header line to the blank line
/// that ends it. A slice of `log`.
pub fn newestEntry(log: []const u8) ?[]const u8 {
    var i: usize = log.len;
    while (i > 0) {
        i -= 1;
        if (i != 0 and log[i - 1] != '\n') continue;
        const line_end = std.mem.indexOfScalarPos(u8, log, i, '\n') orelse log.len;
        if (entryKey(log[i..line_end]) == null) continue;
        const end = std.mem.indexOfPos(u8, log, i, "\n\n") orelse log.len;
        return log[i..end];
    }
    return null;
}

/// Parse an entry (crash_handler.writeLogHeader's header line, then the
/// trace). Lines it does not know are ignored, so they can never be sent.
pub fn parseEntry(allocator: std.mem.Allocator, text: []const u8) !Entry {
    const header_end = std.mem.indexOfScalar(u8, text, '\n') orelse text.len;
    const header = text[0..header_end];
    const key = entryKey(header) orelse return error.NotAnEntry;
    if (key.len >= header.len) return error.NotAnEntry;
    var words = std.mem.splitScalar(u8, header[key.len + 1 ..], ' ');
    const binary = words.next() orelse return error.NotAnEntry;
    const version = words.next() orelse return error.NotAnEntry;
    const commit_word = words.next() orelse return error.NotAnEntry;
    if (commit_word.len < 2 or commit_word[0] != '(' or commit_word[commit_word.len - 1] != ')') return error.NotAnEntry;
    const build = words.next() orelse return error.NotAnEntry;
    const os_arch = words.next() orelse return error.NotAnEntry;
    const dash = std.mem.indexOfScalar(u8, os_arch, '-') orelse return error.NotAnEntry;
    const what = words.rest();
    const os = os_arch[0..dash];
    const kind: Kind = if (std.mem.startsWith(u8, what, "panic: "))
        .{ .panic = what["panic: ".len..] }
    else if (std.mem.startsWith(u8, what, "signal: ")) blk: {
        const after = what["signal: ".len..];
        const name = after[0 .. std.mem.indexOfScalar(u8, after, ' ') orelse after.len];
        break :blk .{ .signal = .{ .name = name, .number = signalNumber(name, os) } };
    } else return error.NotAnEntry;

    var frames: std.ArrayList(Frame) = .empty;
    errdefer frames.deinit(allocator);
    const body = text[@min(header_end + 1, text.len)..];
    // The stack's frames: after "Stack trace:" when an error return trace
    // came first, else every frame line.
    const stack = if (std.mem.indexOf(u8, body, "Stack trace:\n")) |i| body[i + "Stack trace:\n".len ..] else body;
    var lines = std.mem.splitScalar(u8, stack, '\n');
    while (lines.next()) |line| {
        if (parseFrame(line)) |frame| try frames.append(allocator, frame);
    }
    return .{
        .key = key,
        .hour = key[0..13],
        .binary = binary,
        .version = version,
        .commit = commit_word[1 .. commit_word.len - 1],
        .build = build,
        .os = os,
        .arch = os_arch[dash + 1 ..],
        .kind = kind,
        .frames = try frames.toOwnedSlice(allocator),
    };
}

/// A trace's frame line, as std.debug writes it:
///   <path>:<line>:<column>: 0x<address> in <function> (<module>)
///   ???:?:?: 0x<address> in <function> (<module>)
/// Source and caret lines (indented) are not frames. The address and the
/// module are never kept.
pub fn parseFrame(line: []const u8) ?Frame {
    if (line.len == 0 or line[0] == ' ' or line[0] == '\t') return null;
    const address = std.mem.indexOf(u8, line, ": 0x") orelse return null;
    const location = line[0..address];
    const in = std.mem.indexOfPos(u8, line, address, " in ") orelse return null;
    var function_text = line[in + " in ".len ..];
    if (std.mem.lastIndexOf(u8, function_text, " (")) |paren| {
        if (std.mem.endsWith(u8, function_text, ")")) function_text = function_text[0..paren];
    }
    const col_colon = std.mem.lastIndexOfScalar(u8, location, ':') orelse return null;
    const line_colon = std.mem.lastIndexOfScalar(u8, location[0..col_colon], ':') orelse return null;
    const path = location[0..line_colon];
    const file = relativeSourcePath(path);
    return .{
        .function = if (function_text.len == 0 or std.mem.eql(u8, function_text, "???")) null else function_text,
        .file = file,
        .line = if (file == null) null else std.fmt.parseUnsigned(u32, location[line_colon + 1 .. col_colon], 10) catch null,
        .column = if (file == null) null else std.fmt.parseUnsigned(u32, location[col_colon + 1 ..], 10) catch null,
        .in_app = if (file) |f| std.mem.endsWith(u8, f, ".zig") and !std.mem.startsWith(u8, f, "zig/") else false,
    };
}

/// A source path cut to the repository's: from its last src/, tools/,
/// tests/ or capi/ directory; Zig's own library from lib/zig/ (as
/// "zig/std/..."); null for anything else (a system library, "???") - an
/// absolute path, which names the machine that built the binary, never
/// leaves.
pub fn relativeSourcePath(path: []const u8) ?[]const u8 {
    if (std.mem.lastIndexOf(u8, path, "/lib/zig/")) |i| return path[i + "/lib/".len ..];
    var best: ?usize = null;
    for ([_][]const u8{ "/src/", "/tools/", "/tests/", "/capi/" }) |marker| {
        if (std.mem.lastIndexOf(u8, path, marker)) |i| {
            if (best == null or i > best.?) best = i;
        }
    }
    if (best) |i| return path[i + 1 ..];
    for ([_][]const u8{ "src/", "tools/", "tests/", "capi/" }) |root| {
        if (std.mem.startsWith(u8, path, root)) return path;
    }
    return null;
}

/// The signal's number on the entry's OS (signal(7), <sys/signal.h>).
fn signalNumber(name: []const u8, os: []const u8) u8 {
    const linux = std.mem.eql(u8, os, "linux");
    const table = [_]struct { []const u8, u8, u8 }{
        .{ "SIGILL", 4, 4 },
        .{ "SIGTRAP", 5, 5 },
        .{ "SIGABRT", 6, 6 },
        .{ "SIGFPE", 8, 8 },
        .{ "SIGBUS", 7, 10 },
        .{ "SIGSEGV", 11, 11 },
    };
    for (table) |row| if (std.mem.eql(u8, name, row[0])) return if (linux) row[1] else row[2];
    return 0;
}

/// Zig 0.17's runtime safety checks (std/debug.zig `FullPanic`): the
/// messages that name a bug in Crane's code and carry nothing of a page,
/// sent as they are.
pub const safety_messages = [_][]const u8{
    "reached unreachable code",
    "attempt to use null value",
    "cast causes pointer to be null",
    "incorrect alignment",
    "invalid error code",
    "integer does not fit in destination type",
    "integer overflow",
    "left shift overflowed bits",
    "right shift overflowed bits",
    "division by zero",
    "exact division produced remainder",
    "integer part of floating point value out of bounds",
    "switch on corrupt value",
    "shift amount is greater than the type size",
    "invalid enum value",
    "for loop over objects with non-equal lengths",
    "source and destination arguments have non-equal lengths",
    "@memcpy arguments alias",
    "'noreturn' function returned",
    "attempt to load uninstantiable type",
};

/// The grammar of line 1 of Crane's own checks' panics (src/base/invariant.zig,
/// queue 273; reporter queue 270): `<kind> at <module>:<file>:<L>:<C> in
/// <ident>`, `<kind>` one of `invariant_kinds` or `unexpected error <Name>`.
/// Copies of invariant.zig's exports - the reporter does not link the
/// module - which tests/cli/cli3_crash_report_test.zig holds equal.
/// TODO(270): red stub.
pub const invariant_kinds = [_][]const u8{};
pub const invariant_unexpected_prefix = "";
pub const invariant_site_separator = "";
pub const invariant_fn_separator = "";

/// The text sent for a panic `message`, written into `buffer`: one of
/// `safety_messages` as it is; one of the safety checks that format values
/// with its values dropped (an index, a length, a sentinel), keeping only
/// the code's own identifiers (an error's or a union field's name); null for
/// any other panic, which sends only its call site.
pub fn safetyMessage(buffer: []u8, message: []const u8) ?[]const u8 {
    for (safety_messages) |m| if (std.mem.eql(u8, message, m)) return m;
    // Prefix, a text the message must also hold, and what is sent.
    const valued = [_]struct { []const u8, []const u8, []const u8 }{
        .{ "index out of bounds: index ", ", len ", "index out of bounds" },
        .{ "start index ", " is larger than end index ", "start index is larger than end index" },
        .{ "sentinel mismatch: expected ", ", found ", "sentinel mismatch" },
        .{ "slice length '", "' does not divide exactly into destination elements", "slice length does not divide exactly into destination elements" },
    };
    for (valued) |row| {
        if (std.mem.startsWith(u8, message, row[0]) and std.mem.indexOf(u8, message, row[1]) != null) return row[2];
    }
    if (std.mem.startsWith(u8, message, "attempt to unwrap error: ")) {
        const name = message["attempt to unwrap error: ".len..];
        if (!isIdentifier(name)) return "attempt to unwrap error";
        return std.fmt.bufPrint(buffer, "attempt to unwrap error: {s}", .{name}) catch null;
    }
    if (std.mem.startsWith(u8, message, "unexpected error code, found error.")) {
        const name = message["unexpected error code, found error.".len..];
        if (!isIdentifier(name)) return "unexpected error code";
        return std.fmt.bufPrint(buffer, "unexpected error code, found error.{s}", .{name}) catch null;
    }
    const union_head = "access of union field '";
    const union_mid = "' while field '";
    const union_tail = "' is active";
    if (std.mem.startsWith(u8, message, union_head) and std.mem.endsWith(u8, message, union_tail)) {
        const inner = message[union_head.len .. message.len - union_tail.len];
        if (std.mem.indexOf(u8, inner, union_mid)) |mid| {
            const a = inner[0..mid];
            const b = inner[mid + union_mid.len ..];
            if (isIdentifier(a) and isIdentifier(b)) return std.fmt.bufPrint(buffer, "access of union field '{s}' while field '{s}' is active", .{ a, b }) catch null;
        }
        return "access of inactive union field";
    }
    return null;
}

/// A Zig identifier (an error's or a field's name): letters, digits and _,
/// at most 64 bytes, not starting with a digit.
fn isIdentifier(text: []const u8) bool {
    if (text.len == 0 or text.len > 64 or std.ascii.isDigit(text[0])) return false;
    for (text) |c| if (!std.ascii.isAlphanumeric(c) and c != '_') return false;
    return true;
}

// ============================================================================
// The event: Sentry's JSON, made from the allowlist alone
// ============================================================================

const JsonFrame = struct {
    function: ?[]const u8 = null,
    filename: ?[]const u8 = null,
    lineno: ?u32 = null,
    colno: ?u32 = null,
    in_app: bool,
};

const JsonSignal = struct { number: u8, name: []const u8 };

const JsonMechanism = struct {
    type: []const u8,
    handled: bool = false,
    meta: ?struct { signal: JsonSignal } = null,
};

const JsonException = struct {
    type: []const u8,
    value: ?[]const u8 = null,
    mechanism: JsonMechanism,
    stacktrace: struct { frames: []const JsonFrame },
};

const JsonEvent = struct {
    event_id: []const u8,
    timestamp: []const u8,
    platform: []const u8 = "native",
    level: []const u8 = "fatal",
    release: []const u8,
    environment: []const u8,
    tags: struct { channel: []const u8, binary: []const u8, build: []const u8, commit: []const u8 },
    contexts: struct { os: struct { name: []const u8 }, device: struct { arch: []const u8 } },
    exception: struct { values: []const JsonException },
};

/// Write the Sentry event for `entry`: the allowlist's fields and nothing
/// else. `event_id` is 32 lower-case hex digits, random per event;
/// `channel` is the sending binary's (the log is its channel's).
pub fn writeEvent(allocator: std.mem.Allocator, writer: *std.Io.Writer, entry: Entry, event_id: []const u8, channel: []const u8) !void {
    // Sentry wants the outermost frame first; the log has the crash first.
    const frames = try allocator.alloc(JsonFrame, entry.frames.len);
    defer allocator.free(frames);
    for (entry.frames, 0..) |frame, i| {
        frames[entry.frames.len - 1 - i] = .{
            .function = frame.function,
            .filename = frame.file,
            .lineno = frame.line,
            .colno = frame.column,
            .in_app = frame.in_app,
        };
    }
    var timestamp: [20]u8 = undefined;
    _ = try std.fmt.bufPrint(&timestamp, "{s}:00:00Z", .{entry.hour});
    var release_buffer: [256]u8 = undefined;
    const release = if (std.mem.eql(u8, entry.commit, "unknown"))
        try std.fmt.bufPrint(&release_buffer, "{s}@{s}", .{ entry.binary, entry.version })
    else
        try std.fmt.bufPrint(&release_buffer, "{s}@{s}+{s}", .{ entry.binary, entry.version, entry.commit });
    var message_buffer: [256]u8 = undefined;
    const exception: JsonException = switch (entry.kind) {
        .panic => |message| .{
            .type = "panic",
            .value = safetyMessage(&message_buffer, message),
            .mechanism = .{ .type = "panic" },
            .stacktrace = .{ .frames = frames },
        },
        .signal => |signal| .{
            .type = signal.name,
            .mechanism = .{ .type = "signalhandler", .meta = .{ .signal = .{ .number = signal.number, .name = signal.name } } },
            .stacktrace = .{ .frames = frames },
        },
    };
    const event: JsonEvent = .{
        .event_id = event_id,
        .timestamp = &timestamp,
        .release = release,
        .environment = channel,
        .tags = .{ .channel = channel, .binary = entry.binary, .build = entry.build, .commit = entry.commit },
        .contexts = .{
            .os = .{ .name = if (std.mem.eql(u8, entry.os, "macos")) "macOS" else if (std.mem.eql(u8, entry.os, "linux")) "Linux" else entry.os },
            .device = .{ .arch = entry.arch },
        },
        .exception = .{ .values = &.{exception} },
    };
    try std.json.Stringify.value(event, .{ .emit_null_optional_fields = false }, writer);
}

/// Sentry's envelope for one event: its header, the item's header, the
/// event (https://develop.sentry.dev/sdk/data-model/envelopes/).
pub fn writeEnvelope(writer: *std.Io.Writer, event_id: []const u8, event_json: []const u8) !void {
    try writer.print("{{\"event_id\":\"{s}\"}}\n{{\"type\":\"event\",\"length\":{d}}}\n{s}\n", .{ event_id, event_json.len, event_json });
}

/// 32 random lower-case hex digits: an event's id, no id of the machine.
pub fn newEventId() [32]u8 {
    var random: [16]u8 = undefined;
    platform.fillRandom(&random);
    return std.fmt.bytesToHex(random, .lower);
}

// ============================================================================
// Pending and sent
// ============================================================================

/// The keys in `pending` that `sent` does not hold, in order, each once.
/// Slices of `pending`; the list is OWNED.
pub fn unsentKeys(allocator: std.mem.Allocator, pending: []const u8, sent: []const u8) ![]const []const u8 {
    var keys: std.ArrayList([]const u8) = .empty;
    errdefer keys.deinit(allocator);
    var lines = std.mem.splitScalar(u8, pending, '\n');
    outer: while (lines.next()) |raw| {
        const key = std.mem.trim(u8, raw, " \t\r");
        if (entryKey(key) == null) continue;
        var done = std.mem.splitScalar(u8, sent, '\n');
        while (done.next()) |s| {
            const sent_key = entryKey(std.mem.trim(u8, s, " \t\r")) orelse continue;
            if (std.mem.eql(u8, sent_key, key)) continue :outer;
        }
        for (keys.items) |k| if (std.mem.eql(u8, k, key)) continue :outer;
        try keys.append(allocator, key);
    }
    return keys.toOwnedSlice(allocator);
}

fn readOrEmpty(allocator: std.mem.Allocator, path: []const u8, limit: usize) ![]u8 {
    return platform.readFile(allocator, platform.Str.from(path), limit) catch |err| switch (err) {
        error.NotFound => try allocator.dupe(u8, ""),
        else => return err,
    };
}

/// Whether the crash log in `log_dir` has a pending entry not yet sent.
pub fn hasUnsent(allocator: std.mem.Allocator, log_dir: []const u8) bool {
    const pending_path = std.fs.path.join(allocator, &.{ log_dir, pending_file_name }) catch return false;
    defer allocator.free(pending_path);
    const sent_path = std.fs.path.join(allocator, &.{ log_dir, sent_file_name }) catch return false;
    defer allocator.free(sent_path);
    const pending = readOrEmpty(allocator, pending_path, 1 << 20) catch return false;
    defer allocator.free(pending);
    if (pending.len == 0) return false;
    const sent = readOrEmpty(allocator, sent_path, 1 << 20) catch return false;
    defer allocator.free(sent);
    const keys = unsentKeys(allocator, pending, sent) catch return false;
    defer allocator.free(keys);
    return keys.len != 0;
}

// ============================================================================
// Sending
// ============================================================================

pub const Context = struct {
    /// The crash log's directory (crashes.log, crashes.pending,
    /// crashes.sent).
    log_dir: []const u8,
    /// The DSN to send to (`effectiveDsn`).
    dsn: []const u8,
    /// The sending binary's channel: "release" or "nightly".
    channel: []const u8,
    /// sentry_client: "crane/<version>".
    client: []const u8,
    connect_timeout_ms: u32 = 3_000,
    total_timeout_ms: u32 = 10_000,
};

pub const Summary = struct {
    /// Taken by the server (2xx) and recorded as sent.
    sent: usize = 0,
    /// Not taken (no answer, refused, a timeout, another status): still
    /// pending, for the next start.
    failed: usize = 0,
    /// Pending keys whose entry the log no longer holds (trimmed away):
    /// recorded as sent, since there is nothing left to send.
    missing: usize = 0,
};

/// The request that sends one event. Its strings are OWNED (`deinit`).
pub const Prepared = struct {
    url: []u8,
    auth: []u8,
    body: []u8,
    /// The event's id: recorded beside its key once sent, so a person can
    /// find the event (a bug report can name it).
    event_id: [32]u8,

    pub fn deinit(p: *Prepared, allocator: std.mem.Allocator) void {
        allocator.free(p.url);
        allocator.free(p.auth);
        allocator.free(p.body);
    }
};

/// The envelope for `entry_text`, addressed to `dsn`. Exactly what
/// `crane crash-reports show` prints and what the reporter posts.
pub fn prepare(allocator: std.mem.Allocator, entry_text: []const u8, dsn_text: []const u8, channel: []const u8, client: []const u8) !Prepared {
    const dsn = Dsn.parse(dsn_text) orelse return error.InvalidDsn;
    var entry = try parseEntry(allocator, entry_text);
    defer entry.deinit(allocator);
    const id = newEventId();
    var event: std.Io.Writer.Allocating = .init(allocator);
    defer event.deinit();
    try writeEvent(allocator, &event.writer, entry, &id, channel);
    var envelope: std.Io.Writer.Allocating = .init(allocator);
    errdefer envelope.deinit();
    try writeEnvelope(&envelope.writer, &id, event.written());
    const url = try dsn.envelopeUrl(allocator);
    errdefer allocator.free(url);
    const auth = try dsn.authHeader(allocator, client);
    errdefer allocator.free(auth);
    return .{ .url = url, .auth = auth, .body = try envelope.toOwnedSlice(), .event_id = id };
}

/// Post one prepared event: whether the server took it (a 2xx).
pub fn post(allocator: std.mem.Allocator, prepared: Prepared, ctx: Context) bool {
    const headers = [_]platform.Header{
        .{ .name = .from("Content-Type"), .value = .from("application/x-sentry-envelope") },
        .{ .name = .from("X-Sentry-Auth"), .value = .from(prepared.auth) },
    };
    const status = platform.hostRequestBlocking(allocator, &.{
        .method = "POST",
        .url = prepared.url,
        .headers = &headers,
        .body = prepared.body,
        .connect_timeout_ms = ctx.connect_timeout_ms,
        .total_timeout_ms = ctx.total_timeout_ms,
    }) catch return false;
    return status >= 200 and status < 300;
}

/// Send every pending entry not yet sent, recording each that the server
/// took. The reporter's whole job, and a start's retry.
pub fn sendPending(allocator: std.mem.Allocator, ctx: Context) !Summary {
    var summary: Summary = .{};
    const log_path = try std.fs.path.join(allocator, &.{ ctx.log_dir, "crashes.log" });
    defer allocator.free(log_path);
    const pending_path = try std.fs.path.join(allocator, &.{ ctx.log_dir, pending_file_name });
    defer allocator.free(pending_path);
    const sent_path = try std.fs.path.join(allocator, &.{ ctx.log_dir, sent_file_name });
    defer allocator.free(sent_path);

    const pending = try readOrEmpty(allocator, pending_path, 1 << 20);
    defer allocator.free(pending);
    const sent = try readOrEmpty(allocator, sent_path, 1 << 20);
    defer allocator.free(sent);
    const keys = try unsentKeys(allocator, pending, sent);
    defer allocator.free(keys);
    if (keys.len == 0) return summary;
    const log = try readOrEmpty(allocator, log_path, 64 << 20);
    defer allocator.free(log);

    var record: std.Io.Writer.Allocating = .init(allocator);
    defer record.deinit();
    try record.writer.writeAll(sent);
    if (sent.len != 0 and sent[sent.len - 1] != '\n') try record.writer.writeByte('\n');
    for (keys) |key| {
        const entry_text = findEntry(log, key) orelse {
            summary.missing += 1;
            try record.writer.print("{s}\n", .{key});
            continue;
        };
        var prepared = prepare(allocator, entry_text, ctx.dsn, ctx.channel, ctx.client) catch {
            // An entry that cannot be read is never sent: recorded, so it is
            // not tried at every start.
            summary.missing += 1;
            try record.writer.print("{s}\n", .{key});
            continue;
        };
        defer prepared.deinit(allocator);
        if (post(allocator, prepared, ctx)) {
            summary.sent += 1;
            try record.writer.print("{s} event={s}\n", .{ key, prepared.event_id });
        } else {
            summary.failed += 1;
        }
    }
    if (summary.sent + summary.missing != 0) {
        try platform.writeFilePrivate(platform.Str.from(sent_path), platform.Bytes.from(record.written()));
    }
    return summary;
}

// ============================================================================
// A front end's part (tools/browser_cli.zig: the CLI's and the console's)
// ============================================================================

/// What a front end knows about crash reports: its build's DSN
/// (-Dcrash-report-dsn; empty: it never sends), its channel, its client
/// name for Sentry, and its process's environment.
pub const Front = struct {
    dsn: []const u8,
    /// "release" or "nightly": the log is the channel's.
    channel: []const u8,
    /// sentry_client: "<binary>/<version>".
    client: []const u8,
    environ: *const std.process.Environ.Map,
    io: std.Io,

    /// The DSN this process sends to (`effectiveDsn`).
    pub fn sendsTo(front: Front) []const u8 {
        return effectiveDsn(front.dsn, front.environ.get(test_dsn_variable));
    }

    /// Whether crash reports are on here, and why not.
    pub fn decision(front: Front, allocator: std.mem.Allocator) Decision {
        return decide(front.sendsTo(), parseSettingOrUnset(front.environ.get(environment_variable)), readSetting(allocator));
    }
};

const report_log = std.log.scoped(.crash_report);

/// At a front end's start, once its crash log is set up in `log_dir`: when
/// the user opted in and the build has a DSN, arm the crash handler's
/// reporter - this binary with `--send-crash-report`, its environment the
/// allowlist `reporter_environment` - and, when an earlier crash is still
/// pending (its reporter could not start, or could not reach the server),
/// start the reporter now, detached: a start's only part in sending.
pub fn armAtStart(allocator: std.mem.Allocator, log_dir: []const u8, front: Front) void {
    if (front.decision(allocator) != .on) return;
    arm(allocator, log_dir, front) catch |err| {
        report_log.warn("crash reports are on, but the reporter could not be prepared: {t}", .{err});
        return;
    };
    if (hasUnsent(allocator, log_dir)) _ = crash_handler.spawnReporter();
}

fn arm(allocator: std.mem.Allocator, log_dir: []const u8, front: Front) !void {
    const exe = try std.process.executablePathAlloc(front.io, allocator);
    defer allocator.free(exe);
    const pending = try std.fs.path.join(allocator, &.{ log_dir, pending_file_name });
    defer allocator.free(pending);
    var pairs: [reporter_environment.len][]const u8 = undefined;
    var count: usize = 0;
    defer for (pairs[0..count]) |pair| allocator.free(pair);
    for (reporter_environment) |name| {
        const value = front.environ.get(name) orelse continue;
        pairs[count] = try std.fmt.allocPrint(allocator, "{s}={s}", .{ name, value });
        count += 1;
    }
    if (!crash_handler.armReporter(.{ .exe = exe, .switch_arg = reporter_switch, .env = pairs[0..count], .pending_path = pending })) return error.TooLong;
}

/// The reporter process (`--send-crash-report`): send what is pending in
/// `log_dir`, if crash reports are still on, and exit. It prints nothing -
/// its stdout and stderr are /dev/null. 0 unless nothing could be tried.
pub fn runReporter(allocator: std.mem.Allocator, log_dir: []const u8, front: Front) u8 {
    if (front.decision(allocator) != .on) return 0;
    _ = sendPending(allocator, .{
        .log_dir = log_dir,
        .dsn = front.sendsTo(),
        .channel = front.channel,
        .client = front.client,
    }) catch return 1;
    return 0;
}
