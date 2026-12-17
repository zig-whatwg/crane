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
//! signal's name and number); the stack frames; the panic message only for
//! Zig's own safety checks and Crane's own checks' line 1 (`safetyMessage`,
//! closed grammars); the Context line's allowlisted values (how the process
//! started, the crashing thread's role, uptime and open-tab buckets); the
//! time cut to the hour. The frames, in Chrome's model (queue 268a,
//! [ruling infra1-6]): when the entry has `Images:` and `Frames:` sections
//! (crash_handler.zig `writeModuleSections`), each module's build ID as
//! Sentry's `debug_meta` image (debug ID, code ID, size, arch) and each
//! frame as an offset inside its module (`addr_mode` `rel:<image>`), which
//! Sentry symbolizes from the debug files the nightly uploads - no function
//! or file name, never an absolute address; an older entry without them
//! sends its frames as function and repository-relative file:line:column.
//! Never: the command line, the environment, URLs, page content, cookies
//! or storage, memory, absolute addresses, the pid, the exact time, the
//! host name, a thread's own name, any user or machine id - nor any line of
//! the entry this file does not know. The crash log on disk keeps what it
//! keeps; only what leaves the machine is filtered.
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

/// One module of an entry's `Images:` section (crash_handler.zig
/// `writeModuleSections`): slices of the entry, validated.
pub const Module = struct {
    /// "elf" or "macho".
    format: []const u8,
    arch: []const u8,
    /// Lower-case hex; empty when the module has none ("-").
    build_id: []const u8,
    size: u64,
    crane: bool,
};

/// One frame of an entry's `Frames:` section: its module (an index into
/// `Entry.modules`) and its offset inside it.
pub const ModuleFrame = struct { module: usize, offset: u64 };

/// The Context line's values, each one of its allowlist's (never a slice of
/// the entry): null when absent or not on the list.
pub const ContextTags = struct {
    entry: ?[]const u8 = null,
    thread: ?[]const u8 = null,
    uptime: ?[]const u8 = null,
    tabs: ?[]const u8 = null,
};

pub const context_allowlist = struct {
    /// crash_handler.EntryMode's names, and "repl": the retired browser
    /// console's (lane norepl1, GitHub #549), which the crash logs older
    /// builds wrote still carry and their pending reports still send.
    pub const entry = [_][]const u8{ "repl", "cli", "mcp", "cdp" };
    pub const thread = [_][]const u8{ "main", "browser", "network", "storage", "devtools", "worker", "other" };
    pub const uptime = [_][]const u8{ "lt10s", "lt1m", "lt10m", "lt1h", "lt1d", "ge1d" };
    pub const tabs = [_][]const u8{ "0", "1", "2-4", "5-9", "10+" };
};

/// The allowlist's own copy of `value`, or null.
fn allowed(comptime list: []const []const u8, value: []const u8) ?[]const u8 {
    for (list) |v| if (std.mem.eql(u8, v, value)) return v;
    return null;
}

/// A `Context: k=v ...` line's allowlisted values; any other key or value
/// is dropped.
pub fn parseContext(line: []const u8) ContextTags {
    var tags: ContextTags = .{};
    var words = std.mem.tokenizeScalar(u8, line["Context:".len..], ' ');
    while (words.next()) |word| {
        const eq = std.mem.indexOfScalar(u8, word, '=') orelse continue;
        const key = word[0..eq];
        const value = word[eq + 1 ..];
        if (std.mem.eql(u8, key, "entry")) tags.entry = allowed(&context_allowlist.entry, value);
        if (std.mem.eql(u8, key, "thread")) tags.thread = allowed(&context_allowlist.thread, value);
        if (std.mem.eql(u8, key, "uptime")) tags.uptime = allowed(&context_allowlist.uptime, value);
        if (std.mem.eql(u8, key, "tabs")) tags.tabs = allowed(&context_allowlist.tabs, value);
    }
    return tags;
}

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
    /// Chrome's model (queue 268a): the `Images:` and `Frames:` sections,
    /// OWNED; empty for an older build's entry, which sends `frames`.
    modules: []Module = &.{},
    module_frames: []ModuleFrame = &.{},
    context: ContextTags = .{},

    pub fn deinit(entry: *Entry, allocator: std.mem.Allocator) void {
        allocator.free(entry.frames);
        entry.frames = &.{};
        allocator.free(entry.modules);
        entry.modules = &.{};
        allocator.free(entry.module_frames);
        entry.module_frames = &.{};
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
    var context: ContextTags = .{};
    var modules: std.ArrayList(Module) = .empty;
    errdefer modules.deinit(allocator);
    var module_frames: std.ArrayList(ModuleFrame) = .empty;
    errdefer module_frames.deinit(allocator);
    try parseSections(allocator, body, &context, &modules, &module_frames);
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
        .modules = try modules.toOwnedSlice(allocator),
        .module_frames = try module_frames.toOwnedSlice(allocator),
        .context = context,
    };
}

/// An entry's `Context:` line and `Images:` / `Frames:` sections (queue
/// 268a, 270): each section's heading at the start of a line, its items
/// indented two spaces, until the next unindented line. A panic's later
/// lines (indented four, right after the header) and the symbolized trace
/// are neither. A section with any item that does not read as
/// crash_handler.zig writes it is dropped whole (the entry is then sent
/// the old way), and so are both when Crane's own module has no build ID;
/// another image without a build ID stays, and its frames are not sent.
fn parseSections(allocator: std.mem.Allocator, body: []const u8, context: *ContextTags, modules: *std.ArrayList(Module), module_frames: *std.ArrayList(ModuleFrame)) !void {
    const Section = enum { none, images, frames };
    var section: Section = .none;
    var valid = true;
    var lines = std.mem.splitScalar(u8, body, '\n');
    while (lines.next()) |line| {
        if (line.len == 0) continue;
        if (line[0] != ' ') {
            section = .none;
            if (std.mem.startsWith(u8, line, "Context: ")) context.* = parseContext(line);
            if (std.mem.eql(u8, line, "Images:") and modules.items.len == 0) section = .images;
            if (std.mem.eql(u8, line, "Frames:") and module_frames.items.len == 0) section = .frames;
            continue;
        }
        if (section == .none) continue;
        if (!std.mem.startsWith(u8, line, "  ") or (line.len > 2 and line[2] == ' ')) {
            section = .none;
            continue;
        }
        const item = line[2..];
        switch (section) {
            .none => {},
            .images => if (parseModule(item, modules.items.len)) |m| try modules.append(allocator, m) else {
                valid = false;
            },
            .frames => if (std.mem.eql(u8, item, "- ?")) {} else if (parseModuleFrame(item)) |f| try module_frames.append(allocator, f) else {
                valid = false;
            },
        }
    }
    for (module_frames.items) |f| if (f.module >= modules.items.len) {
        valid = false;
    };
    // Crane's own module without a build ID (a build whose linker wrote
    // none: Zig's own ELF linker, a Debug build on Linux) names no debug
    // file its offsets could be symbolized from: the old way sends more.
    const crane_has_id = for (modules.items) |m| {
        if (m.crane and m.build_id.len > 0) break true;
    } else false;
    if (!valid or !crane_has_id or modules.items.len == 0 or module_frames.items.len == 0) {
        modules.clearRetainingCapacity();
        module_frames.clearRetainingCapacity();
    }
}

/// `<i> <elf|macho> <arch> <build ID hex, or -> 0x<size> <crane|system>`,
/// its index `index`.
fn parseModule(item: []const u8, index: usize) ?Module {
    var words = std.mem.splitScalar(u8, item, ' ');
    const i = std.fmt.parseUnsigned(usize, words.next() orelse return null, 10) catch return null;
    if (i != index) return null;
    const format = words.next() orelse return null;
    if (!std.mem.eql(u8, format, "elf") and !std.mem.eql(u8, format, "macho")) return null;
    const arch = words.next() orelse return null;
    if (arch.len == 0 or arch.len > 16) return null;
    for (arch) |c| if (!std.ascii.isLower(c) and !std.ascii.isDigit(c) and c != '_') return null;
    const id_text = words.next() orelse return null;
    const id = if (std.mem.eql(u8, id_text, "-")) "" else id_text;
    if (id.len % 2 != 0 or id.len > 64) return null;
    for (id) |c| if (!std.ascii.isDigit(c) and !(c >= 'a' and c <= 'f')) return null;
    const size_text = words.next() orelse return null;
    if (!std.mem.startsWith(u8, size_text, "0x")) return null;
    const size = std.fmt.parseUnsigned(u64, size_text[2..], 16) catch return null;
    const owner = words.next() orelse return null;
    if (words.next() != null) return null;
    const crane = std.mem.eql(u8, owner, "crane");
    if (!crane and !std.mem.eql(u8, owner, "system")) return null;
    return .{ .format = format, .arch = arch, .build_id = id, .size = size, .crane = crane };
}

/// `<i> 0x<offset>`.
fn parseModuleFrame(item: []const u8) ?ModuleFrame {
    const sp = std.mem.indexOfScalar(u8, item, ' ') orelse return null;
    const module = std.fmt.parseUnsigned(usize, item[0..sp], 10) catch return null;
    const offset_text = item[sp + 1 ..];
    if (!std.mem.startsWith(u8, offset_text, "0x")) return null;
    const offset = std.fmt.parseUnsigned(u64, offset_text[2..], 16) catch return null;
    return .{ .module = module, .offset = offset };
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
pub const invariant_kinds = [_][]const u8{ "assertion failed", "invariant failed" };
pub const invariant_unexpected_prefix = "unexpected error ";
pub const invariant_site_separator = " at ";
pub const invariant_fn_separator = " in ";

/// Line 1 of a Crane check's panic, read: its kind (one of
/// `invariant_kinds`, or "unexpected error" with the error's `name`), and
/// its site - the module (the compile's name for it: an identifier), the
/// file relative to the module's root, line and column (1-based), and the
/// function. Slices of the message, each validated against invariant.zig's
/// grammar (assert1's answers, queue 273): anything else is no check's.
pub const InvariantSite = struct {
    kind: []const u8,
    name: ?[]const u8 = null,
    module: []const u8,
    file: []const u8,
    line: u32,
    column: u32,
    function: []const u8,

    /// `<module>:<file>:<line>:<column>`: the check_site tag. Into `buffer`.
    pub fn site(self: InvariantSite, buffer: []u8) ?[]const u8 {
        return std.fmt.bufPrint(buffer, "{s}:{s}:{d}:{d}", .{ self.module, self.file, self.line, self.column }) catch null;
    }

    /// Line 1 rebuilt from its parts (never the text as it came). Into
    /// `buffer`.
    pub fn message(self: InvariantSite, buffer: []u8) ?[]const u8 {
        var b: [256]u8 = undefined;
        const at = self.site(&b) orelse return null;
        return if (self.name) |n|
            std.fmt.bufPrint(buffer, "{s}{s}{s}{s}{s}{s}", .{ invariant_unexpected_prefix, n, invariant_site_separator, at, invariant_fn_separator, self.function }) catch null
        else
            std.fmt.bufPrint(buffer, "{s}{s}{s}{s}{s}", .{ self.kind, invariant_site_separator, at, invariant_fn_separator, self.function }) catch null;
    }
};

/// `message` read as line 1 of a Crane check's panic, or null.
pub fn parseInvariant(message: []const u8) ?InvariantSite {
    var kind: []const u8 = "";
    var name: ?[]const u8 = null;
    var rest: []const u8 = "";
    for (invariant_kinds) |k| {
        if (std.mem.startsWith(u8, message, k) and std.mem.startsWith(u8, message[k.len..], invariant_site_separator)) {
            kind = k;
            rest = message[k.len + invariant_site_separator.len ..];
        }
    }
    if (kind.len == 0) {
        if (!std.mem.startsWith(u8, message, invariant_unexpected_prefix)) return null;
        const after = message[invariant_unexpected_prefix.len..];
        const sep = std.mem.indexOf(u8, after, invariant_site_separator) orelse return null;
        if (!isIdentifier(after[0..sep])) return null;
        kind = "unexpected error";
        name = after[0..sep];
        rest = after[sep + invariant_site_separator.len ..];
    }
    // The site has no space: the first " in " ends it.
    const fn_at = std.mem.indexOf(u8, rest, invariant_fn_separator) orelse return null;
    const at = rest[0..fn_at];
    const function = rest[fn_at + invariant_fn_separator.len ..];
    if (!isIdentifier(function)) return null;
    const c3 = std.mem.lastIndexOfScalar(u8, at, ':') orelse return null;
    const c2 = std.mem.lastIndexOfScalar(u8, at[0..c3], ':') orelse return null;
    const c1 = std.mem.indexOfScalar(u8, at, ':') orelse return null;
    if (c1 >= c2) return null;
    const module = at[0..c1];
    const file = at[c1 + 1 .. c2];
    const line = positiveDecimal(at[c2 + 1 .. c3]) orelse return null;
    const column = positiveDecimal(at[c3 + 1 ..]) orelse return null;
    if (!isIdentifier(module) or !isModuleFile(file)) return null;
    return .{ .kind = kind, .name = name, .module = module, .file = file, .line = line, .column = column, .function = function };
}

/// A file named relative to its module's root: `[A-Za-z0-9_./-]+` ending
/// `.zig`, with no empty, `.` or `..` segment (so neither a leading `/`
/// nor `//`).
fn isModuleFile(file: []const u8) bool {
    if (file.len == 0 or file.len > 200 or !std.mem.endsWith(u8, file, ".zig")) return false;
    for (file) |c| if (!std.ascii.isAlphanumeric(c) and c != '_' and c != '.' and c != '/' and c != '-') return false;
    var segments = std.mem.splitScalar(u8, file, '/');
    while (segments.next()) |seg| {
        if (seg.len == 0 or std.mem.eql(u8, seg, ".") or std.mem.eql(u8, seg, "..")) return false;
    }
    return true;
}

/// A decimal number above zero, digits only.
fn positiveDecimal(text: []const u8) ?u32 {
    if (text.len == 0 or text.len > 9) return null;
    for (text) |c| if (!std.ascii.isDigit(c)) return null;
    const n = std.fmt.parseUnsigned(u32, text, 10) catch return null;
    return if (n == 0) null else n;
}

/// The text sent for a panic `message`, written into `buffer`: one of
/// `safety_messages` as it is; line 1 of a Crane check's panic rebuilt from
/// its parts (`parseInvariant`); one of the safety checks that format values
/// with its values dropped (an index, a length, a sentinel), keeping only
/// the code's own identifiers (an error's or a union field's name); null for
/// any other panic, which sends only its call site.
pub fn safetyMessage(buffer: []u8, message: []const u8) ?[]const u8 {
    for (safety_messages) |m| if (std.mem.eql(u8, message, m)) return m;
    // Crane's own checks (src/base/invariant.zig): line 1, rebuilt.
    if (parseInvariant(message)) |site| return site.message(buffer);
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
    /// Chrome's model: the offset inside the module `addr_mode` names.
    instruction_addr: ?[]const u8 = null,
    addr_mode: ?[]const u8 = null,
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
    stacktrace: struct {
        frames: []const JsonFrame,
        /// "none" for module frames: their addresses are already the ones
        /// the crash's own trace symbolized (a return address less one).
        instruction_addr_adjustment: ?[]const u8 = null,
    },
};

/// A module of Sentry's native `debug_meta` (develop.sentry.dev, "Debug
/// Meta Interface"): its debug ID, its code ID (ELF: the whole build ID),
/// its size, and image_addr 0, so each frame's address is its offset
/// inside it (`addr_mode` "rel:<index>").
const JsonImage = struct {
    type: []const u8,
    debug_id: []const u8,
    code_id: ?[]const u8 = null,
    image_addr: []const u8 = "0x0",
    image_size: u64,
    arch: []const u8,
};

const JsonEvent = struct {
    event_id: []const u8,
    timestamp: []const u8,
    platform: []const u8 = "native",
    level: []const u8 = "fatal",
    release: []const u8,
    environment: []const u8,
    /// No location: Sentry's Relay fills `user.geo` from the connection's
    /// address whenever the event has none (relay-event-normalization
    /// `normalize_user_geoinfo`, given the raw client IP whatever the
    /// project's IP settings say) and skips that lookup for a geo the event
    /// already has. An empty one is stored as nothing. No `ip_address`
    /// either, and never "{{auto}}", which asks Sentry to take the sender's.
    user: struct { geo: struct {} = .{} } = .{},
    tags: struct {
        channel: []const u8,
        binary: []const u8,
        build: []const u8,
        commit: []const u8,
        entry: ?[]const u8 = null,
        thread: ?[]const u8 = null,
        uptime: ?[]const u8 = null,
        tabs: ?[]const u8 = null,
        check_site: ?[]const u8 = null,
        check_fn: ?[]const u8 = null,
    },
    contexts: struct { os: struct { name: []const u8 }, device: struct { arch: []const u8 } },
    debug_meta: ?struct { images: []const JsonImage } = null,
    exception: struct { values: []const JsonException },
};

/// A build ID's debug ID, as Sentry (symbolic's DebugId) and Breakpad make
/// it: a Mach-O UUID as it is; an ELF build ID's first 16 bytes (zero-padded)
/// as a little-endian GUID - the first three fields byte-swapped. Into
/// `buffer`; null for an ID that is not hex.
pub fn debugId(buffer: *[36]u8, format: []const u8, build_id_hex: []const u8) ?[]const u8 {
    var bytes: [16]u8 = @splat(0);
    const n = @min(build_id_hex.len / 2, 16);
    for (0..n) |i| bytes[i] = std.fmt.parseUnsigned(u8, build_id_hex[2 * i .. 2 * i + 2], 16) catch return null;
    if (std.mem.eql(u8, format, "elf")) {
        std.mem.reverse(u8, bytes[0..4]);
        std.mem.reverse(u8, bytes[4..6]);
        std.mem.reverse(u8, bytes[6..8]);
    }
    const hex = std.fmt.bytesToHex(bytes, .lower);
    _ = std.fmt.bufPrint(buffer, "{s}-{s}-{s}-{s}-{s}", .{ hex[0..8], hex[8..12], hex[12..16], hex[16..20], hex[20..32] }) catch return null;
    return buffer;
}

/// Sentry's name of an architecture.
fn sentryArch(arch: []const u8) []const u8 {
    if (std.mem.eql(u8, arch, "aarch64")) return "arm64";
    return arch;
}

/// Write the Sentry event for `entry`: the allowlist's fields and nothing
/// else. `event_id` is 32 lower-case hex digits, random per event;
/// `channel` is the sending binary's (the log is its channel's).
pub fn writeEvent(allocator: std.mem.Allocator, writer: *std.Io.Writer, entry: Entry, event_id: []const u8, channel: []const u8) !void {
    var arena_state: std.heap.ArenaAllocator = .init(allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    // Sentry wants the outermost frame first; the log has the crash first.
    var frames: std.ArrayList(JsonFrame) = .empty;
    var images: std.ArrayList(JsonImage) = .empty;
    if (entry.modules.len > 0) {
        // Chrome's model (queue 268a): a module with a build ID is a
        // debug_meta image; a frame is sent as an offset inside its module,
        // or not at all when its module has no build ID.
        const index_of = try arena.alloc(?usize, entry.modules.len);
        for (entry.modules, 0..) |m, i| {
            index_of[i] = null;
            if (m.build_id.len == 0) continue;
            const id = try arena.create([36]u8);
            const debug_id = debugId(id, m.format, m.build_id) orelse continue;
            index_of[i] = images.items.len;
            try images.append(arena, .{
                .type = m.format,
                .debug_id = debug_id,
                .code_id = if (std.mem.eql(u8, m.format, "elf")) m.build_id else null,
                .image_size = m.size,
                .arch = sentryArch(m.arch),
            });
        }
        var i = entry.module_frames.len;
        while (i > 0) {
            i -= 1;
            const f = entry.module_frames[i];
            const image = index_of[f.module] orelse continue;
            try frames.append(arena, .{
                .instruction_addr = try std.fmt.allocPrint(arena, "0x{x}", .{f.offset}),
                .addr_mode = try std.fmt.allocPrint(arena, "rel:{d}", .{image}),
                .in_app = entry.modules[f.module].crane,
            });
        }
    } else {
        var i = entry.frames.len;
        while (i > 0) {
            i -= 1;
            const frame = entry.frames[i];
            try frames.append(arena, .{
                .function = frame.function,
                .filename = frame.file,
                .lineno = frame.line,
                .colno = frame.column,
                .in_app = frame.in_app,
            });
        }
    }
    var timestamp: [20]u8 = undefined;
    _ = try std.fmt.bufPrint(&timestamp, "{s}:00:00Z", .{entry.hour});
    var release_buffer: [256]u8 = undefined;
    const release = if (std.mem.eql(u8, entry.commit, "unknown"))
        try std.fmt.bufPrint(&release_buffer, "{s}@{s}", .{ entry.binary, entry.version })
    else
        try std.fmt.bufPrint(&release_buffer, "{s}@{s}+{s}", .{ entry.binary, entry.version, entry.commit });
    var message_buffer: [256]u8 = undefined;
    var site_buffer: [256]u8 = undefined;
    var check_site: ?[]const u8 = null;
    var check_fn: ?[]const u8 = null;
    const adjustment: ?[]const u8 = if (entry.modules.len > 0) "none" else null;
    const exception: JsonException = switch (entry.kind) {
        .panic => |message| blk: {
            if (parseInvariant(message)) |site| {
                check_site = site.site(&site_buffer);
                check_fn = site.function;
            }
            break :blk .{
                .type = "panic",
                .value = safetyMessage(&message_buffer, message),
                .mechanism = .{ .type = "panic" },
                .stacktrace = .{ .frames = frames.items, .instruction_addr_adjustment = adjustment },
            };
        },
        .signal => |signal| .{
            .type = signal.name,
            .mechanism = .{ .type = "signalhandler", .meta = .{ .signal = .{ .number = signal.number, .name = signal.name } } },
            .stacktrace = .{ .frames = frames.items, .instruction_addr_adjustment = adjustment },
        },
    };
    const event: JsonEvent = .{
        .event_id = event_id,
        .timestamp = &timestamp,
        .release = release,
        .environment = channel,
        .tags = .{
            .channel = channel,
            .binary = entry.binary,
            .build = entry.build,
            .commit = entry.commit,
            .entry = entry.context.entry,
            .thread = entry.context.thread,
            .uptime = entry.context.uptime,
            .tabs = entry.context.tabs,
            .check_site = check_site,
            .check_fn = check_fn,
        },
        .contexts = .{
            .os = .{ .name = if (std.mem.eql(u8, entry.os, "macos")) "macOS" else if (std.mem.eql(u8, entry.os, "linux")) "Linux" else entry.os },
            .device = .{ .arch = entry.arch },
        },
        .debug_meta = if (images.items.len > 0) .{ .images = images.items } else null,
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

/// Beside the log: the reporters' lock (queue 270, [ruling infra1-8]).
pub const lock_file_name = "crashes.lock";
/// How long a reporter waits for another to finish: then it leaves what is
/// pending to the next start.
pub const lock_wait_ms: u64 = 30_000;
const lock_retry_ms: u64 = 100;

/// Take the reporters' lock, an flock on crashes.lock: one reporter at a
/// time reads the pending keys and sends them. Three crashes in one second
/// on 2026-12-06 started three reporters, which each read the same keys,
/// sent them all and rewrote the sent record whole: 8 events for 4 entries.
/// flock, not fcntl: a lock of each open, so two reporters' opens conflict
/// even inside one process. The descriptor holds it; closing it gives it
/// back. Never in a fatal path: only the reporter and a start take it.
fn lockReporters(allocator: std.mem.Allocator, log_dir: []const u8) !std.c.fd_t {
    const path = try std.fs.path.joinZ(allocator, &.{ log_dir, lock_file_name });
    defer allocator.free(path);
    const fd = std.c.open(path, .{ .ACCMODE = .RDWR, .CREAT = true, .CLOEXEC = true, .NOFOLLOW = true }, @as(c_uint, 0o600));
    if (fd < 0) return error.LockFailed;
    errdefer _ = std.c.close(fd);
    var waited: u64 = 0;
    while (std.c.flock(fd, std.c.LOCK.EX | std.c.LOCK.NB) != 0) {
        if (waited >= lock_wait_ms) return error.LockBusy;
        platform.sleepThread(lock_retry_ms * std.time.ns_per_ms);
        waited += lock_retry_ms;
    }
    return fd;
}

/// Append `line` to the sent record in one write (O_APPEND: a record line
/// is never torn or lost by another writer), first ending a last line that
/// has no newline.
fn appendSent(allocator: std.mem.Allocator, sent_path: []const u8, line: []const u8) !void {
    const path = try allocator.dupeSentinel(u8, sent_path, 0);
    defer allocator.free(path);
    const fd = std.c.open(path, .{ .ACCMODE = .WRONLY, .APPEND = true, .CREAT = true, .CLOEXEC = true, .NOFOLLOW = true }, @as(c_uint, 0o600));
    if (fd < 0) return error.RecordFailed;
    defer _ = std.c.close(fd);
    var done: usize = 0;
    while (done < line.len) {
        const n = std.c.write(fd, line.ptr + done, line.len - done);
        if (n <= 0) return error.RecordFailed;
        done += @intCast(n);
    }
}

/// Send every pending entry not yet sent, recording each that the server
/// took. The reporter's whole job, and a start's retry. Under the
/// reporters' lock (`lockReporters`): the pending keys and the sent record
/// are read once the lock is held, and each entry sent or found missing is
/// recorded at once, one appended line, so a reporter that dies part way
/// leaves the rest pending and none recorded twice.
pub fn sendPending(allocator: std.mem.Allocator, ctx: Context) !Summary {
    var summary: Summary = .{};
    const log_path = try std.fs.path.join(allocator, &.{ ctx.log_dir, "crashes.log" });
    defer allocator.free(log_path);
    const pending_path = try std.fs.path.join(allocator, &.{ ctx.log_dir, pending_file_name });
    defer allocator.free(pending_path);
    const sent_path = try std.fs.path.join(allocator, &.{ ctx.log_dir, sent_file_name });
    defer allocator.free(sent_path);

    const lock = try lockReporters(allocator, ctx.log_dir);
    defer _ = std.c.close(lock);

    const pending = try readOrEmpty(allocator, pending_path, 1 << 20);
    defer allocator.free(pending);
    const sent = try readOrEmpty(allocator, sent_path, 1 << 20);
    defer allocator.free(sent);
    const keys = try unsentKeys(allocator, pending, sent);
    defer allocator.free(keys);
    if (keys.len == 0) return summary;
    const log = try readOrEmpty(allocator, log_path, 64 << 20);
    defer allocator.free(log);

    if (sent.len != 0 and sent[sent.len - 1] != '\n') try appendSent(allocator, sent_path, "\n");
    var line_buffer: [256]u8 = undefined;
    for (keys) |key| {
        const entry_text = findEntry(log, key) orelse {
            summary.missing += 1;
            try appendSent(allocator, sent_path, try std.fmt.bufPrint(&line_buffer, "{s}\n", .{key}));
            continue;
        };
        var prepared = prepare(allocator, entry_text, ctx.dsn, ctx.channel, ctx.client) catch {
            // An entry that cannot be read is never sent: recorded, so it is
            // not tried at every start.
            summary.missing += 1;
            try appendSent(allocator, sent_path, try std.fmt.bufPrint(&line_buffer, "{s}\n", .{key}));
            continue;
        };
        defer prepared.deinit(allocator);
        if (post(allocator, prepared, ctx)) {
            summary.sent += 1;
            try appendSent(allocator, sent_path, try std.fmt.bufPrint(&line_buffer, "{s} event={s}\n", .{ key, prepared.event_id }));
        } else {
            summary.failed += 1;
        }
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
