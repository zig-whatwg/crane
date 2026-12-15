//! lint-version-literals: Crane's version is written once, in build.zig.zon.
//!
//! The user, 2026-12-15 3:37 AM ET: "there should be one version string in
//! build.zig.zon and it should be used everywhere that needs a version
//! number. That way only one place needs to be changed for the version."
//! build.zig reads `.version` (`package_version`) and hands it on: the CLI's
//! and the console's `--version` (-Dcrane-version's default,
//! crane_options.package_version), and what Crane states to pages and
//! clients (build_options.crane_version: the user agent's product token and
//! client hints, CDP's Browser.getVersion, the MCP server's serverInfo,
//! WebDriver's browserVersion, libcrane's whatwg_version(), the WPT runner's
//! browser_version). A release bumps that one line (docs/releasing.md,
//! "Versions"), and this lint is what proves nothing else needed changing.
//!
//! What is flagged: the version given by `--version=<v>` (build.zig passes
//! build.zig.zon's), in two spellings, anywhere in a scanned file - code,
//! comments, strings and data alike, since a comment that quotes the
//! version goes stale at the next bump just as code does:
//!   - its core, `<major>.<minor>.<patch>` ("0.1.0" in "0.1.0", "v0.1.0",
//!     "0.1.0-dev+abc"), not inside a longer dotted number ("10.1.0",
//!     "0.1.0.4");
//!   - the user agent's product token, `Crane/<major>.<minor>` ("Crane/0.1"),
//!     not followed by more of a version ("Crane/0.10").
//!
//! Scanned: build.zig, the installer (`install`), and every file under
//! src/, tools/, tests/ and include/ - except tests/wpt/ (upstream WPT, not
//! Crane's; its own tests/wpt/crane/ is scanned), build output (.zig-cache,
//! zig-out) and binary files (a NUL byte in the first 8 KiB).
//!
//! Allowed: a version that is not Crane's and happens to read the same (a
//! dependency's, a fixture that means another program) is listed in
//! tools/version_literals_allowlist.txt, one line per site:
//! `<path>\t<text on that line>\t<why>`. An entry allows the matches on the
//! lines of `<path>` that contain `<text>`; an entry that allows nothing is
//! stale and fails the lint, so the list only shrinks with the code it
//! covers. A test fixture that needs a version but not Crane's uses one no
//! Crane release will have soon (9.8.7), and needs no entry.
//!
//! Not a ratchet: there is no baseline, and any unlisted literal fails.
//!
//!   zig build lint-version-literals      (part of `zig build test`)

const std = @import("std");
const stdout_stream = @import("stdout_stream.zig");

/// The allowlist, from the repository root.
pub const allowlist_path = "tools/version_literals_allowlist.txt";

/// The single files held to the rule.
const scanned_files = [_][]const u8{ "build.zig", "install" };

/// The directories held to the rule.
const scanned_roots = [_][]const u8{ "src", "tools", "tests", "include" };

/// Whether `path` (from the repository root, `/`-separated) is held to the
/// rule, by its name alone (binary content is skipped after reading).
pub fn isScanned(path: []const u8) bool {
    for (scanned_files) |file| if (std.mem.eql(u8, path, file)) return true;
    // The allowlist quotes the lines it allows.
    if (std.mem.eql(u8, path, allowlist_path)) return false;
    var under_root = false;
    for (scanned_roots) |root| {
        if (std.mem.startsWith(u8, path, root) and path.len > root.len and path[root.len] == '/') under_root = true;
    }
    if (!under_root) return false;
    if (std.mem.startsWith(u8, path, "tests/wpt/") and !std.mem.startsWith(u8, path, "tests/wpt/crane/")) return false;
    var parts = std.mem.splitScalar(u8, path, '/');
    while (parts.next()) |part| {
        if (std.mem.eql(u8, part, ".zig-cache") or std.mem.eql(u8, part, "zig-out")) return false;
    }
    return true;
}

/// The spellings of a version this lint looks for.
pub const Needles = struct {
    /// `<major>.<minor>.<patch>`.
    core: []const u8,
    /// `Crane/<major>.<minor>`.
    token: []const u8,

    /// Both spellings of `version` (a semantic version: "0.1.0",
    /// "0.2.0-dev"), in `buffer`.
    pub fn of(buffer: []u8, version: []const u8) !Needles {
        const parsed = std.SemanticVersion.parse(version) catch return error.NotASemanticVersion;
        const core = try std.fmt.bufPrint(buffer, "{d}.{d}.{d}", .{ parsed.major, parsed.minor, parsed.patch });
        const token = try std.fmt.bufPrint(buffer[core.len..], "Crane/{d}.{d}", .{ parsed.major, parsed.minor });
        return .{ .core = core, .token = token };
    }
};

/// One literal: its 1-based line and column, and the line's text.
pub const Literal = struct {
    line: usize,
    column: usize,
    text: []const u8,
};

fn isDigit(c: u8) bool {
    return c >= '0' and c <= '9';
}

/// Whether the match of `needle` at `at` in `source` stands alone: not the
/// tail of a longer number before it (for the core: no digit or `.`
/// before), and not continued by more of a version after it (no digit, and
/// no `.` followed by a digit).
fn standsAlone(source: []const u8, at: usize, needle: []const u8, check_before: bool) bool {
    if (check_before and at > 0) {
        const before = source[at - 1];
        if (isDigit(before) or before == '.') return false;
    }
    const end = at + needle.len;
    if (end < source.len) {
        const after = source[end];
        if (isDigit(after)) return false;
        if (after == '.' and end + 1 < source.len and isDigit(source[end + 1])) return false;
    }
    return true;
}

/// Every literal of `needles` in `source`, in order. "Crane/0.1.0" counts
/// once, as its core: the token is not alone there.
pub fn literals(gpa: std.mem.Allocator, source: []const u8, needles: Needles) !std.ArrayList(Literal) {
    var found: std.ArrayList(Literal) = .empty;
    errdefer found.deinit(gpa);
    var at: usize = 0;
    while (at < source.len) {
        const core_at = std.mem.indexOfPos(u8, source, at, needles.core);
        const token_at = std.mem.indexOfPos(u8, source, at, needles.token);
        const next: usize, const needle: []const u8, const check_before: bool = blk: {
            if (core_at == null and token_at == null) break;
            if (token_at != null and (core_at == null or token_at.? <= core_at.?)) break :blk .{ token_at.?, needles.token, false };
            break :blk .{ core_at.?, needles.core, true };
        };
        if (standsAlone(source, next, needle, check_before)) {
            const line_start = if (std.mem.lastIndexOfScalar(u8, source[0..next], '\n')) |nl| nl + 1 else 0;
            const line_end = std.mem.indexOfScalarPos(u8, source, next, '\n') orelse source.len;
            try found.append(gpa, .{
                .line = std.mem.count(u8, source[0..line_start], "\n") + 1,
                .column = next - line_start + 1,
                .text = source[line_start..line_end],
            });
            at = next + needle.len;
        } else at = next + 1;
    }
    return found;
}

/// One allowlist entry.
pub const Allowed = struct {
    path: []const u8,
    context: []const u8,
    why: []const u8,
    used: bool = false,
};

/// The allowlist's entries: `<path>\t<text>\t<why>` lines; blank lines and
/// `#` comments skipped. A line without all three fields is an error.
pub fn parseAllowlist(gpa: std.mem.Allocator, text: []const u8) !std.ArrayList(Allowed) {
    var list: std.ArrayList(Allowed) = .empty;
    errdefer list.deinit(gpa);
    var lines = std.mem.splitScalar(u8, text, '\n');
    while (lines.next()) |raw| {
        const line = std.mem.trimEnd(u8, raw, "\r");
        if (line.len == 0 or line[0] == '#') continue;
        var fields = std.mem.splitScalar(u8, line, '\t');
        const path = fields.next() orelse return error.BadAllowlistLine;
        const context = fields.next() orelse return error.BadAllowlistLine;
        const why = fields.rest();
        if (path.len == 0 or context.len == 0 or why.len == 0) return error.BadAllowlistLine;
        try list.append(gpa, .{ .path = path, .context = context, .why = why });
    }
    return list;
}

/// The entry that allows `literal` in `path`, marked used, or null.
fn allowedBy(allowlist: []Allowed, path: []const u8, literal: Literal) bool {
    for (allowlist) |*entry| {
        if (!std.mem.eql(u8, entry.path, path)) continue;
        if (std.mem.indexOf(u8, literal.text, entry.context) == null) continue;
        entry.used = true;
        return true;
    }
    return false;
}

pub const Result = struct {
    literals: usize,
    allowed: usize,
    stale: usize,
    files: usize,
};

/// Check every scanned file under `dir` for `version`; print each literal
/// not allowed, and each stale allowlist entry, to `out`.
pub fn check(io: std.Io, gpa: std.mem.Allocator, dir: std.Io.Dir, version: []const u8, allowlist: []Allowed, out: *std.Io.Writer) !Result {
    var needle_buffer: [128]u8 = undefined;
    const needles = try Needles.of(&needle_buffer, version);
    var result: Result = .{ .literals = 0, .allowed = 0, .stale = 0, .files = 0 };

    var paths: std.ArrayList([]u8) = .empty;
    defer {
        for (paths.items) |p| gpa.free(p);
        paths.deinit(gpa);
    }
    for (scanned_files) |file| {
        dir.access(io, file, .{}) catch continue;
        try paths.append(gpa, try gpa.dupe(u8, file));
    }
    for (scanned_roots) |root_name| {
        var root = dir.openDir(io, root_name, .{ .iterate = true }) catch |err| switch (err) {
            error.FileNotFound => continue,
            else => return err,
        };
        defer root.close(io);
        var walker = try root.walk(gpa);
        defer walker.deinit();
        while (try walker.next(io)) |entry| {
            if (entry.kind != .file) continue;
            const path = try std.fmt.allocPrint(gpa, "{s}/{s}", .{ root_name, entry.path });
            std.mem.replaceScalar(u8, path, '\\', '/');
            if (!isScanned(path)) {
                gpa.free(path);
                continue;
            }
            try paths.append(gpa, path);
        }
    }
    std.mem.sort([]u8, paths.items, {}, struct {
        fn lessThan(_: void, a: []u8, b: []u8) bool {
            return std.mem.order(u8, a, b) == .lt;
        }
    }.lessThan);

    for (paths.items) |path| {
        const source = dir.readFileAlloc(io, path, gpa, .limited(256 << 20)) catch |err| switch (err) {
            error.FileNotFound => continue,
            else => return err,
        };
        defer gpa.free(source);
        if (std.mem.indexOfScalar(u8, source[0..@min(source.len, 8192)], 0) != null) continue;
        result.files += 1;
        var found = try literals(gpa, source, needles);
        defer found.deinit(gpa);
        for (found.items) |literal| {
            if (allowedBy(allowlist, path, literal)) {
                result.allowed += 1;
                continue;
            }
            result.literals += 1;
            try out.print("{s}:{d}:{d}: error: Crane's version ({s}) written as a literal - build.zig.zon's .version is the only one: derive it (build_options.crane_version, crane_options.package_version), or, for a version that is not Crane's, list the line in {s}\n", .{ path, literal.line, literal.column, version, allowlist_path });
        }
    }
    for (allowlist) |entry| {
        if (entry.used) continue;
        result.stale += 1;
        try out.print("{s}: error: stale entry ({s}: \"{s}\") allows no literal of {s} - remove it\n", .{ allowlist_path, entry.path, entry.context, version });
    }
    return result;
}

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    const gpa = init.gpa;
    var stdout_buf: [4096]u8 = undefined;
    var stdout_writer = stdout_stream.writer(io, &stdout_buf);
    const out = &stdout_writer.interface;
    defer out.flush() catch {};

    const args = try init.minimal.args.toSlice(init.arena.allocator());
    var version: ?[]const u8 = null;
    for (args[1..]) |arg| {
        if (std.mem.startsWith(u8, arg, "--version=")) version = arg["--version=".len..];
    }
    const v = version orelse {
        try out.print("lint-version-literals: usage: lint_version_literals --version=<build.zig.zon's .version>\n", .{});
        try out.flush();
        std.process.exit(2);
    };

    const cwd = std.Io.Dir.cwd();
    const allow_text = cwd.readFileAlloc(io, allowlist_path, gpa, .limited(1 << 20)) catch |err| switch (err) {
        error.FileNotFound => try gpa.dupe(u8, ""),
        else => return err,
    };
    defer gpa.free(allow_text);
    var allowlist = parseAllowlist(gpa, allow_text) catch |err| {
        try out.print("lint-version-literals: {s}: {t} (each line is <path>\\t<text on the line>\\t<why>)\n", .{ allowlist_path, err });
        try out.flush();
        std.process.exit(1);
    };
    defer allowlist.deinit(gpa);

    const result = try check(io, gpa, cwd, v, allowlist.items, out);
    if (result.literals > 0 or result.stale > 0) {
        try out.print("\nlint-version-literals: {d} literal(s) of Crane's version {s} outside build.zig.zon and {d} stale allowlist entr{s} (tools/lint_version_literals.zig); {d} allowed, {d} files scanned.\n", .{ result.literals, v, result.stale, if (result.stale == 1) "y" else "ies", result.allowed, result.files });
        try out.flush();
        std.process.exit(1);
    }
    try out.print("lint-version-literals: 0 literals of Crane's version {s} outside build.zig.zon ({d} allowed, {d} files scanned).\n", .{ v, result.allowed, result.files });
}

// ============================================================================
// Tests
// ============================================================================

const testing = std.testing;

fn literalsOf(source: []const u8, version: []const u8) !std.ArrayList(Literal) {
    var buffer: [128]u8 = undefined;
    return literals(testing.allocator, source, try Needles.of(&buffer, version));
}

test "both spellings come from the version: its core and Crane's product token" {
    var buffer: [128]u8 = undefined;
    const plain = try Needles.of(&buffer, "9.8.7");
    try testing.expectEqualStrings("9.8.7", plain.core);
    try testing.expectEqualStrings("Crane/9.8", plain.token);
    const dev = try Needles.of(&buffer, "9.9.0-dev");
    try testing.expectEqualStrings("9.9.0", dev.core);
    try testing.expectEqualStrings("Crane/9.9", dev.token);
    try testing.expectError(error.NotASemanticVersion, Needles.of(&buffer, "nightly"));
}

test "the core is found in code, strings, comments and tags, with its line and column" {
    var found = try literalsOf(
        \\const a = "9.8.7";
        \\// released as v9.8.7
        \\const b = "9.8.7-dev+abc";
        \\pub const server_version = "9.8.7";
    , "9.8.7");
    defer found.deinit(testing.allocator);
    try testing.expectEqual(@as(usize, 4), found.items.len);
    try testing.expectEqual(@as(usize, 1), found.items[0].line);
    try testing.expectEqual(@as(usize, 12), found.items[0].column);
    try testing.expectEqual(@as(usize, 2), found.items[1].line);
    try testing.expectEqual(@as(usize, 17), found.items[1].column);
    try testing.expectEqualStrings("// released as v9.8.7", found.items[1].text);
    try testing.expectEqual(@as(usize, 3), found.items[2].line);
    try testing.expectEqual(@as(usize, 4), found.items[3].line);
}

test "a longer dotted number is not the version" {
    var found = try literalsOf(
        \\const a = "19.8.7";
        \\const b = "9.8.70";
        \\const c = "9.8.7.1";
        \\const d = "1.9.8.7";
        \\const e = "9.8.7.";
    , "9.8.7");
    defer found.deinit(testing.allocator);
    try testing.expectEqual(@as(usize, 1), found.items.len);
    try testing.expectEqual(@as(usize, 5), found.items[0].line);
}

test "the product token is found alone, once, and not when the minor goes on" {
    var found = try literalsOf(
        \\const ua = "Safari/537.36 Crane/9.8";
        \\const full = "Crane/9.8.7";
        \\const other = "Crane/9.80";
        \\const more = "Crane/9.8.1";
    , "9.8.7");
    defer found.deinit(testing.allocator);
    // "Crane/9.8" on line 1; "Crane/9.8.7" once, as its core; "Crane/9.80"
    // not; "Crane/9.8.1" is another version.
    try testing.expectEqual(@as(usize, 2), found.items.len);
    try testing.expectEqual(@as(usize, 1), found.items[0].line);
    try testing.expectEqual(@as(usize, 27), found.items[0].column);
    try testing.expectEqual(@as(usize, 2), found.items[1].line);
    try testing.expectEqual(@as(usize, 21), found.items[1].column);
}

test "the allowlist: three tab-separated fields, comments and blanks skipped" {
    var list = try parseAllowlist(testing.allocator, "# a comment\n\ntools/x.zig\tlibfoo 9.8.7\tlibfoo's own version\n");
    defer list.deinit(testing.allocator);
    try testing.expectEqual(@as(usize, 1), list.items.len);
    try testing.expectEqualStrings("tools/x.zig", list.items[0].path);
    try testing.expectEqualStrings("libfoo 9.8.7", list.items[0].context);
    try testing.expectError(error.BadAllowlistLine, parseAllowlist(testing.allocator, "tools/x.zig\tno why\n"));
    try testing.expectError(error.BadAllowlistLine, parseAllowlist(testing.allocator, "tools/x.zig\t\tempty text\n"));
}

test "scanned: build.zig, install, src/ tools/ tests/ include/, not upstream WPT or build output" {
    try testing.expect(isScanned("build.zig"));
    try testing.expect(isScanned("install"));
    try testing.expect(isScanned("src/devtools/mcp/server.zig"));
    try testing.expect(isScanned("tools/mcp_diff/cases.json"));
    try testing.expect(isScanned("tests/cli/crane_cli_test.zig"));
    try testing.expect(isScanned("tests/wpt/crane/html/a.html"));
    try testing.expect(isScanned("include/crane.h"));
    try testing.expect(!isScanned("build.zig.zon"));
    try testing.expect(!isScanned("README.md"));
    try testing.expect(!isScanned("docs/releasing.md"));
    try testing.expect(!isScanned("examples/zig-consumer/build.zig.zon"));
    try testing.expect(!isScanned("bindings/kotlin/build.gradle.kts"));
    try testing.expect(!isScanned("tests/wpt/html/a.html"));
    try testing.expect(!isScanned("src/.zig-cache/o/x.zig"));
    try testing.expect(!isScanned("tools/zig-out/bin/x"));
    try testing.expect(!isScanned("srcx/a.zig"));
    try testing.expect(!isScanned(allowlist_path));
}

test "check: a literal fails with its place, an allowed one does not, a stale entry fails, the zon is never read" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const io = testing.io;
    try tmp.dir.createDirPath(io, "src/devtools");
    try tmp.dir.createDirPath(io, "tools");
    try tmp.dir.createDirPath(io, "tests/wpt/html");
    try tmp.dir.writeFile(io, .{ .sub_path = "build.zig.zon", .data = ".{ .version = \"9.8.7\" }\n" });
    try tmp.dir.writeFile(io, .{ .sub_path = "src/devtools/server.zig", .data = "const a = 1;\nproduct: []const u8 = \"Crane/9.8\",\n" });
    try tmp.dir.writeFile(io, .{ .sub_path = "tools/deps.zig", .data = "const libfoo = \"libfoo 9.8.7\";\n" });
    try tmp.dir.writeFile(io, .{ .sub_path = "tests/wpt/html/upstream.html", .data = "9.8.7\n" });
    try tmp.dir.writeFile(io, .{ .sub_path = "tools/blob.bin", .data = "\x009.8.7" });
    var allow = try parseAllowlist(testing.allocator, "tools/deps.zig\tlibfoo 9.8.7\tlibfoo's own\ntools/gone.zig\t9.8.7\tremoved\n");
    defer allow.deinit(testing.allocator);
    var buf: [4096]u8 = undefined;
    var w: std.Io.Writer = .fixed(&buf);
    const result = try check(io, testing.allocator, tmp.dir, "9.8.7", allow.items, &w);
    try testing.expectEqual(@as(usize, 1), result.literals);
    try testing.expectEqual(@as(usize, 1), result.allowed);
    try testing.expectEqual(@as(usize, 1), result.stale);
    const text = w.buffered();
    try testing.expect(std.mem.indexOf(u8, text, "src/devtools/server.zig:2:24: error: Crane's version (9.8.7) written as a literal") != null);
    try testing.expect(std.mem.indexOf(u8, text, "stale entry (tools/gone.zig") != null);
    try testing.expect(std.mem.indexOf(u8, text, "upstream.html") == null);
    try testing.expect(std.mem.indexOf(u8, text, "blob.bin") == null);
    try testing.expect(std.mem.indexOf(u8, text, "build.zig.zon:") == null);
}
