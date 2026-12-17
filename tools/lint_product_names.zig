//! lint-product-names: Crane's public names say crane, never whatwg.
//!
//! The project began as "whatwg" (the first repository of the GitHub
//! organization then named zig-whatwg, crane-casa since 2026-12-17), and its
//! public surface kept that name after it became Crane:
//! C headers include/whatwg*.h, the libraries libwhatwg and libwhatwg_full,
//! 48 exported whatwg_* functions, the Swift (WhatWG) and Kotlin (com.whatwg)
//! bindings and the build's `whatwg` module. GitHub #519 renamed them to
//! crane / Crane, or retired them where include/crane.h already covers them
//! (and removed both bindings); this lint keeps a new one from coming back,
//! in a binding to come as anywhere else.
//!
//! What is flagged, by where a product name lives:
//! - `path`: a file or directory under include/, bindings/, examples/ or
//!   tests/c_abi/ whose name holds "whatwg" (a header, a binding's module,
//!   package or framework directory);
//! - `code`: in the other files there (C and C++ headers and sources, Swift,
//!   Kotlin, Gradle, CMake, module maps, property lists), "whatwg" in code or
//!   a string literal - an identifier, a symbol, a module, package, library or
//!   log-tag name - with comments taken out first: prose about the standards
//!   body stays free;
//! - `export`: a Zig declaration under src/, tests/c_abi/ or examples/ that
//!   exports a symbol (`export fn` / `const` / `var`, `@export(..., .{ .name
//!   = "..." })`) whose name holds "whatwg";
//! - `build`: in build.zig, the build files it imports (`*_build.zig`,
//!   `*_build_protocol.zig`, an engine's `build/`) and examples' build.zig, a
//!   string that names a product - `.name = "..."` (an artifact, an import),
//!   or an argument of addModule, addImport, graphModule, the install and
//!   output-file calls - holding "whatwg".
//!
//! Every match is case-insensitive (whatwg, WhatWG, WHATWG). Not product
//! names, so never flagged: the standards body's web addresses ("whatwg.org",
//! as in https://html.spec.whatwg.org/), wherever they appear; prose
//! (comments, Markdown); a step's description; a string that is no name (an
//! embedded script). The GitHub organization's old name, "zig-whatwg", is
//! flagged like any other spelling since the organization became crane-casa
//! (2026-12-17): in code it is a stale address, which GitHub redirects only
//! until another account takes the name, while prose that records the old
//! name (a lesson, a comment quoting an old URL) is never scanned. Not scanned:
//! a directory whose name starts with "." (a tool's state - SwiftPM's
//! .swiftpm, Gradle's .gradle) and xcuserdata (a developer's Xcode state).
//!
//! Not a ratchet: there is no baseline, and any name fails.
//!
//!   zig build lint-product-names            (part of `zig build test`)
//!   zig build lint-product-names -- --list  (every site, exit 0)

const std = @import("std");
const stdout_stream = @import("stdout_stream.zig");

/// The old product name, matched without regard to case.
pub const old_name = "whatwg";

/// What each kind of site is.
pub const Kind = enum {
    path,
    code,
    @"export",
    build,

    fn describe(kind: Kind) []const u8 {
        return switch (kind) {
            .path => "a file or directory named whatwg",
            .code => "a name in code or a string",
            .@"export" => "an exported symbol",
            .build => "a build product or module name",
        };
    }
};

/// One site: its 1-based line and column (a path's are 0), its kind, and the
/// text that holds the name (a slice of the scanned source or path).
pub const Site = struct {
    line: usize,
    column: usize,
    kind: Kind,
    text: []const u8,
};

/// The trees whose paths and non-Zig files are held to the `path` and `code`
/// rules, and whose Zig files to the `export` rule.
const tree_roots = [_][]const u8{ "include", "bindings", "examples", "tests/c_abi" };

/// The trees whose Zig files are held to the `export` rule.
const export_roots = [_][]const u8{ "src", "tests/c_abi", "examples" };

/// Where an unflagged spelling of the old name starts, or null: the first
/// case-insensitive "whatwg" in `text` that is not part of "whatwg.org".
pub fn productName(text: []const u8) ?usize {
    var from: usize = 0;
    while (std.ascii.findIgnoreCasePos(text, from, old_name)) |at| {
        from = at + old_name.len;
        const web_address = std.ascii.startsWithIgnoreCase(text[at..], old_name ++ ".org");
        if (!web_address) return at;
    }
    return null;
}

/// Whether a path component holds the old name.
pub fn pathHoldsName(path: []const u8) bool {
    var parts = std.mem.splitScalar(u8, path, '/');
    while (parts.next()) |part| if (productName(part) != null) return true;
    return false;
}

/// How a non-Zig file writes its comments.
pub const CommentStyle = enum {
    /// `//` to the end of the line and `/* ... */`, outside string and
    /// character literals: C, C++, Objective-C, Swift, Kotlin, Gradle's
    /// Kotlin scripts, module maps.
    c,
    /// `#` to the end of the line: CMake, .gitignore, properties.
    hash,
    /// `<!-- ... -->`: property lists and other XML.
    xml,
};

/// The comment style of the file at `path`, by its name.
pub fn commentStyle(path: []const u8) CommentStyle {
    const base = std.fs.path.basename(path);
    if (std.mem.eql(u8, base, "CMakeLists.txt") or std.mem.endsWith(u8, base, ".cmake") or
        std.mem.endsWith(u8, base, ".properties") or std.mem.startsWith(u8, base, ".git")) return .hash;
    if (std.mem.endsWith(u8, base, ".plist") or std.mem.endsWith(u8, base, ".xml") or
        std.mem.endsWith(u8, base, ".xcscheme") or std.mem.endsWith(u8, base, ".xcworkspacedata")) return .xml;
    return .c;
}

/// `source` with every comment's characters replaced by spaces (line breaks
/// kept, so lines and columns still match). Caller frees.
pub fn withoutComments(gpa: std.mem.Allocator, source: []const u8, style: CommentStyle) ![]u8 {
    const out = try gpa.dupe(u8, source);
    var i: usize = 0;
    switch (style) {
        .hash => while (i < out.len) : (i += 1) {
            if (out[i] != '#') continue;
            while (i < out.len and out[i] != '\n') : (i += 1) out[i] = ' ';
        },
        .xml => while (std.mem.indexOfPos(u8, out, i, "<!--")) |start| {
            const end = if (std.mem.indexOfPos(u8, out, start + 4, "-->")) |e| e + 3 else out.len;
            blank(out[start..end]);
            i = end;
        },
        .c => while (i < out.len) {
            const c = out[i];
            if (c == '"') {
                // A string literal: up to its unescaped closing quote. Swift's
                // and Kotlin's """ multi-line strings come out the same: open,
                // empty, open ... close, empty, close.
                i += 1;
                while (i < out.len and out[i] != '"') : (i += 1) {
                    if (out[i] == '\\') i += 1;
                }
                i += 1;
            } else if (c == '\'') {
                // A character literal, when it closes on its line; otherwise
                // a lone apostrophe, left as it is.
                var j = i + 1;
                while (j < out.len and out[j] != '\'' and out[j] != '\n') : (j += 1) {
                    if (out[j] == '\\') j += 1;
                }
                i = if (j < out.len and out[j] == '\'') j + 1 else i + 1;
            } else if (c == '/' and i + 1 < out.len and out[i + 1] == '/') {
                while (i < out.len and out[i] != '\n') : (i += 1) out[i] = ' ';
            } else if (c == '/' and i + 1 < out.len and out[i + 1] == '*') {
                const end = if (std.mem.indexOfPos(u8, out, i + 2, "*/")) |e| e + 2 else out.len;
                blank(out[i..end]);
                i = end;
            } else i += 1;
        },
    }
    return out;
}

/// Spaces for every character of `text` but its line breaks.
fn blank(text: []u8) void {
    for (text) |*c| if (c.* != '\n') {
        c.* = ' ';
    };
}

/// The `code` sites of a non-Zig file: each line's first unflagged spelling
/// of the old name outside comments. `text` slices `source`.
pub fn codeSites(gpa: std.mem.Allocator, source: []const u8, style: CommentStyle) !std.ArrayList(Site) {
    var found: std.ArrayList(Site) = .empty;
    errdefer found.deinit(gpa);
    const code = try withoutComments(gpa, source, style);
    defer gpa.free(code);
    var line_start: usize = 0;
    var line: usize = 1;
    while (line_start <= code.len) : (line += 1) {
        const line_end = std.mem.indexOfScalarPos(u8, code, line_start, '\n') orelse code.len;
        if (productName(code[line_start..line_end])) |at| {
            try found.append(gpa, .{ .line = line, .column = at + 1, .kind = .code, .text = std.mem.trim(u8, source[line_start..line_end], " \t\r") });
        }
        line_start = line_end + 1;
    }
    return found;
}

/// Line and column (1-based) of byte `offset` in `source`.
fn place(source: []const u8, offset: usize) struct { line: usize, column: usize } {
    const line_start = if (std.mem.lastIndexOfScalar(u8, source[0..offset], '\n')) |nl| nl + 1 else 0;
    return .{ .line = std.mem.count(u8, source[0..line_start], "\n") + 1, .column = offset - line_start + 1 };
}

fn siteAt(source: []const u8, loc: std.zig.Token.Loc, kind: Kind) Site {
    const p = place(source, loc.start);
    return .{ .line = p.line, .column = p.column, .kind = kind, .text = source[loc.start..loc.end] };
}

/// The `export` sites of a Zig file: each exported symbol's name that holds
/// the old name.
pub fn exportSites(gpa: std.mem.Allocator, source: [:0]const u8) !std.ArrayList(Site) {
    var found: std.ArrayList(Site) = .empty;
    errdefer found.deinit(gpa);
    var tokenizer = std.zig.Tokenizer.init(source);
    // The token two and one before this one.
    var before: [2]std.zig.Token.Tag = .{ .eof, .eof };
    // Inside `@export(`: the parenthesis depth its call opened at.
    var export_call: ?usize = null;
    var depth: usize = 0;
    var after_name_field: u2 = 0;
    while (true) {
        const token = tokenizer.next();
        if (token.tag == .eof) break;
        defer {
            before[0] = before[1];
            before[1] = token.tag;
        }
        switch (token.tag) {
            .l_paren => depth += 1,
            .r_paren => {
                depth -|= 1;
                if (export_call) |d| if (depth == d) {
                    export_call = null;
                };
            },
            .builtin => if (std.mem.eql(u8, source[token.loc.start..token.loc.end], "@export")) {
                export_call = depth;
            },
            .identifier => {
                const exported = before[0] == .keyword_export and
                    (before[1] == .keyword_fn or before[1] == .keyword_const or before[1] == .keyword_var);
                if (exported and productName(source[token.loc.start..token.loc.end]) != null) try found.append(gpa, siteAt(source, token.loc, .@"export"));
                after_name_field = if (export_call != null and before[1] == .period and std.mem.eql(u8, source[token.loc.start..token.loc.end], "name")) 1 else 0;
                continue;
            },
            .equal => if (after_name_field == 1) {
                after_name_field = 2;
                continue;
            },
            .string_literal => if (after_name_field == 2 and productName(source[token.loc.start..token.loc.end]) != null) {
                try found.append(gpa, siteAt(source, token.loc, .@"export"));
            },
            else => {},
        }
        after_name_field = 0;
    }
    return found;
}

/// The build calls whose string arguments name a product: a module, an
/// import, an installed or output file.
const name_calls = [_][]const u8{
    "addModule",                "addImport",         "graphModule",
    "addInstallFileWithDir",    "addInstallFile",    "addInstallHeaderFile",
    "addInstallLibFile",        "addInstallBinFile", "installHeader",
    "addPrefixedOutputFileArg", "addOutputFileArg",  "addNamedWriteFiles",
};

fn isNameCall(name: []const u8) bool {
    for (name_calls) |call| if (std.mem.eql(u8, name, call)) return true;
    return false;
}

/// The `build` sites of a build file: each product name - a `.name =`
/// string, or a string argument of a name-taking call (`name_calls`, not one
/// nested in a further call or struct) - that holds the old name.
pub fn buildSites(gpa: std.mem.Allocator, source: [:0]const u8) !std.ArrayList(Site) {
    var found: std.ArrayList(Site) = .empty;
    errdefer found.deinit(gpa);
    var tokenizer = std.zig.Tokenizer.init(source);
    const Open = struct { parens: usize, braces: usize };
    var calls: std.ArrayList(Open) = .empty;
    defer calls.deinit(gpa);
    var parens: usize = 0;
    var braces: usize = 0;
    var previous: std.zig.Token = .{ .tag = .eof, .loc = .{ .start = 0, .end = 0 } };
    var after_name_field: u2 = 0;
    while (true) {
        const token = tokenizer.next();
        if (token.tag == .eof) break;
        defer previous = token;
        switch (token.tag) {
            .l_paren => {
                if (previous.tag == .identifier and isNameCall(source[previous.loc.start..previous.loc.end])) {
                    try calls.append(gpa, .{ .parens = parens, .braces = braces });
                }
                parens += 1;
            },
            .r_paren => {
                parens -|= 1;
                if (calls.items.len > 0 and calls.items[calls.items.len - 1].parens == parens) _ = calls.pop();
            },
            .l_brace => braces += 1,
            .r_brace => braces -|= 1,
            .identifier => {
                after_name_field = if (previous.tag == .period and std.mem.eql(u8, source[token.loc.start..token.loc.end], "name")) 1 else 0;
                continue;
            },
            .equal => if (after_name_field == 1) {
                after_name_field = 2;
                continue;
            },
            .string_literal => {
                const text = source[token.loc.start..token.loc.end];
                const named = after_name_field == 2;
                const argument = calls.items.len > 0 and
                    calls.items[calls.items.len - 1].parens + 1 == parens and
                    calls.items[calls.items.len - 1].braces == braces;
                if ((named or argument) and productName(text) != null) try found.append(gpa, siteAt(source, token.loc, .build));
            },
            else => {},
        }
        after_name_field = 0;
    }
    return found;
}

/// Whether the Zig file at `path` is a build file held to the `build` rule.
pub fn isBuildFile(path: []const u8) bool {
    if (!std.mem.endsWith(u8, path, ".zig")) return false;
    if (std.mem.eql(u8, path, "build.zig")) return true;
    if (std.mem.startsWith(u8, path, "examples/") and std.mem.eql(u8, std.fs.path.basename(path), "build.zig")) return true;
    if (!std.mem.startsWith(u8, path, "src/")) return false;
    const base = std.fs.path.basename(path);
    return std.mem.endsWith(u8, base, "_build.zig") or std.mem.endsWith(u8, base, "_build_protocol.zig") or
        std.mem.indexOf(u8, path, "/build/") != null;
}

/// Whether a walk skips `path` (relative to its root): a directory whose name
/// starts with "." (a tool's own state) or xcuserdata (a developer's Xcode
/// state), and Zig's caches and outputs.
pub fn skipped(path: []const u8) bool {
    // Every directory on the way; the entry's own name is not one.
    const dir_end = std.mem.lastIndexOfScalar(u8, path, '/') orelse return false;
    var parts = std.mem.splitScalar(u8, path[0..dir_end], '/');
    while (parts.next()) |part| {
        if (part.len > 0 and part[0] == '.') return true;
        if (std.mem.endsWith(u8, part, ".xcuserdatad") or std.mem.eql(u8, part, "xcuserdata")) return true;
        if (std.mem.eql(u8, part, "zig-out")) return true;
    }
    return false;
}

/// A file named for the report: its path and its sites.
const Report = struct {
    out: *std.Io.Writer,
    count: usize = 0,

    fn site(r: *Report, path: []const u8, s: Site) !void {
        r.count += 1;
        if (s.kind == .path) {
            try r.out.print("{s}: error: {s} - Crane's names are crane / Crane (GitHub #519)\n", .{ path, s.kind.describe() });
        } else {
            try r.out.print("{s}:{d}:{d}: error: {s} holds \"whatwg\": {s} - Crane's names are crane / Crane (GitHub #519; whatwg stays only in whatwg.org addresses; the organization is crane-casa)\n", .{ path, s.line, s.column, s.kind.describe(), s.text });
        }
    }
};

fn readText(io: std.Io, gpa: std.mem.Allocator, dir: std.Io.Dir, path: []const u8) ![:0]u8 {
    return dir.readFileAllocOptions(io, path, gpa, .limited(64 << 20), .of(u8), 0);
}

/// Check the trees under `dir`; print each site to `out`. The number of
/// sites.
pub fn check(io: std.Io, gpa: std.mem.Allocator, dir: std.Io.Dir, out: *std.Io.Writer) !usize {
    var report: Report = .{ .out = out };
    // `path` and `code`, and `export` for the Zig files of these trees.
    for (tree_roots) |root_path| try checkTree(io, gpa, dir, root_path, &report);
    // `export` under src/ (tests/c_abi and examples came above).
    try checkSrc(io, gpa, dir, &report);
    // `build`: build.zig itself.
    if (readText(io, gpa, dir, "build.zig")) |source| {
        defer gpa.free(source);
        try reportZig(gpa, "build.zig", source, &report);
    } else |err| switch (err) {
        error.FileNotFound => {},
        else => return err,
    }
    return report.count;
}

/// The Zig rules for one file: `export` and, for a build file, `build`.
fn reportZig(gpa: std.mem.Allocator, path: []const u8, source: [:0]const u8, report: *Report) !void {
    if (productName(source) == null) return;
    var exported = try exportSites(gpa, source);
    defer exported.deinit(gpa);
    for (exported.items) |s| try report.site(path, s);
    if (isBuildFile(path)) {
        var built = try buildSites(gpa, source);
        defer built.deinit(gpa);
        for (built.items) |s| try report.site(path, s);
    }
}

fn checkTree(io: std.Io, gpa: std.mem.Allocator, dir: std.Io.Dir, root_path: []const u8, report: *Report) !void {
    var root = dir.openDir(io, root_path, .{ .iterate = true }) catch |err| switch (err) {
        error.FileNotFound => return,
        else => return err,
    };
    defer root.close(io);
    var walker = try root.walk(gpa);
    defer walker.deinit();
    while (try walker.next(io)) |entry| {
        const path = try std.fmt.allocPrint(gpa, "{s}/{s}", .{ root_path, entry.path });
        defer gpa.free(path);
        std.mem.replaceScalar(u8, path, '\\', '/');
        if (skipped(path)) continue;
        // The part that holds the name, once: not every file below it.
        if (productName(entry.basename) != null) {
            try report.site(path, .{ .line = 0, .column = 0, .kind = .path, .text = entry.basename });
        }
        if (entry.kind != .file) continue;
        if (std.mem.endsWith(u8, path, ".md")) continue;
        const source = try readText(io, gpa, dir, path);
        defer gpa.free(source);
        if (std.mem.indexOfScalar(u8, source, 0) != null) continue; // a binary file
        if (std.mem.endsWith(u8, path, ".zig")) {
            try reportZig(gpa, path, source, report);
            continue;
        }
        if (productName(source) == null) continue;
        var sites = try codeSites(gpa, source, commentStyle(path));
        defer sites.deinit(gpa);
        for (sites.items) |s| try report.site(path, s);
    }
}

fn checkSrc(io: std.Io, gpa: std.mem.Allocator, dir: std.Io.Dir, report: *Report) !void {
    var root = dir.openDir(io, "src", .{ .iterate = true }) catch |err| switch (err) {
        error.FileNotFound => return,
        else => return err,
    };
    defer root.close(io);
    var walker = try root.walk(gpa);
    defer walker.deinit();
    while (try walker.next(io)) |entry| {
        if (entry.kind != .file or !std.mem.endsWith(u8, entry.basename, ".zig")) continue;
        const path = try std.fmt.allocPrint(gpa, "src/{s}", .{entry.path});
        defer gpa.free(path);
        std.mem.replaceScalar(u8, path, '\\', '/');
        if (skipped(path)) continue;
        const source = try readText(io, gpa, dir, path);
        defer gpa.free(source);
        try reportZig(gpa, path, source, report);
    }
}

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    var stdout_buf: [4096]u8 = undefined;
    var stdout_writer = stdout_stream.writer(io, &stdout_buf);
    const out = &stdout_writer.interface;
    defer out.flush() catch {};

    var arena_state = std.heap.ArenaAllocator.init(init.gpa);
    defer arena_state.deinit();
    var args = try init.minimal.args.iterateAllocator(arena_state.allocator());
    defer args.deinit();
    _ = args.next();
    var list = false;
    while (args.next()) |arg| {
        if (std.mem.eql(u8, arg, "--list")) {
            list = true;
        } else {
            try out.print("lint-product-names: unknown argument '{s}' (only --list)\n", .{arg});
            try out.flush();
            std.process.exit(2);
        }
    }
    const count = try check(io, init.gpa, std.Io.Dir.cwd(), out);
    if (count > 0 and !list) {
        try out.print("\nlint-product-names: {d} public name(s) say whatwg (tools/lint_product_names.zig): rename each to crane / Crane, or retire it.\n", .{count});
        try out.flush();
        std.process.exit(1);
    }
    try out.print("lint-product-names: {d} public name(s) say whatwg.\n", .{count});
}

// ============================================================================
// Tests
// ============================================================================

const testing = std.testing;

test "the old name in any case is found, the old organization's too; the standards body's addresses are not" {
    try testing.expectEqual(@as(?usize, 0), productName("whatwg_platform_create"));
    try testing.expectEqual(@as(?usize, 7), productName("import WhatWG"));
    try testing.expectEqual(@as(?usize, 1), productName("CWhatWG.xcframework"));
    try testing.expectEqual(@as(?usize, 0), productName("WHATWG_CAP_TIMER"));
    try testing.expectEqual(@as(?usize, null), productName("https://html.spec.whatwg.org/multipage/"));
    // The organization is crane-casa since 2026-12-17: zig-whatwg in code or
    // a string is a stale address (GitHub redirects it only until another
    // account takes the name), so it fails like any other spelling.
    try testing.expectEqual(@as(?usize, 23), productName("https://github.com/zig-whatwg/crane"));
    try testing.expectEqual(@as(?usize, 4), productName("zig-whatwg.github.io/crane"));
    try testing.expectEqual(@as(?usize, null), productName("https://github.com/crane-casa/crane"));
    try testing.expectEqual(@as(?usize, null), productName("crane-casa.github.io/crane"));
    try testing.expectEqual(@as(?usize, null), productName("crane_platform_create"));
    // An address first, then a name on the same line: the name is found.
    try testing.expectEqual(@as(?usize, 30), productName("\"https://dom.spec.whatwg.org\" whatwg"));
}

test "a path names the old name in any of its parts" {
    try testing.expect(pathHoldsName("include/whatwg.h"));
    try testing.expect(pathHoldsName("bindings/swift/CWhatWG.xcframework/Info.plist"));
    try testing.expect(pathHoldsName("bindings/kotlin/whatwg/build.gradle.kts"));
    try testing.expect(!pathHoldsName("include/crane_platform.h"));
    try testing.expect(!pathHoldsName("bindings/kotlin/crane/src/main/kotlin/com/crane/CraneContext.kt"));
}

test "code: names in identifiers and strings are found, comments and addresses are not" {
    var found = try codeSites(testing.allocator,
        \\/* whatwg.h - the WHATWG platform backend */
        \\#include "whatwg.h"
        \\// WHATWG standards: comment
        \\whatwg_platform_t *p = whatwg_platform_create(); // trailing whatwg
        \\const char *u = "https://html.spec.whatwg.org/"; int whatwg_x;
        \\#define LOG_TAG "WhatWG-JNI"
        \\char q = '"'; int WhatWGContext;
        \\/* a comment
        \\   over lines: WhatWG */ int fine;
    , .c);
    defer found.deinit(testing.allocator);
    try testing.expectEqual(@as(usize, 5), found.items.len);
    try testing.expectEqual(@as(usize, 2), found.items[0].line);
    try testing.expectEqual(@as(usize, 4), found.items[1].line);
    try testing.expectEqual(@as(usize, 1), found.items[1].column);
    try testing.expectEqual(@as(usize, 5), found.items[2].line);
    try testing.expectEqual(@as(usize, 6), found.items[3].line);
    try testing.expectEqual(@as(usize, 7), found.items[4].line);
}

test "code: a // inside a string is no comment, and Swift's \"\"\" strings stay strings" {
    var found = try codeSites(testing.allocator,
        \\let url = "http://example.com"; let name = "WhatWG"
        \\let text = """
        \\WhatWG inside a multi-line string
        \\"""
        \\let fine = 1 // WhatWG in a comment
    , .c);
    defer found.deinit(testing.allocator);
    try testing.expectEqual(@as(usize, 2), found.items.len);
    try testing.expectEqual(@as(usize, 1), found.items[0].line);
    try testing.expectEqual(@as(usize, 3), found.items[1].line);
}

test "code: CMake's and .gitignore's # comments, and XML's <!-- --> comments, are taken out" {
    var cmake = try codeSites(testing.allocator,
        \\# The whatwg library
        \\project("whatwg-jni")
        \\add_library(crane-jni SHARED x.cpp) # whatwg
    , .hash);
    defer cmake.deinit(testing.allocator);
    try testing.expectEqual(@as(usize, 1), cmake.items.len);
    try testing.expectEqual(@as(usize, 2), cmake.items[0].line);

    var plist = try codeSites(testing.allocator,
        \\<!-- whatwg -->
        \\<key>BinaryPath</key>
        \\<string>libwhatwg.a</string>
    , .xml);
    defer plist.deinit(testing.allocator);
    try testing.expectEqual(@as(usize, 1), plist.items.len);
    try testing.expectEqual(@as(usize, 3), plist.items[0].line);
}

test "comment styles follow the file's name" {
    try testing.expectEqual(CommentStyle.hash, commentStyle("bindings/kotlin/crane/src/main/cpp/CMakeLists.txt"));
    try testing.expectEqual(CommentStyle.hash, commentStyle("bindings/kotlin/.gitignore"));
    try testing.expectEqual(CommentStyle.xml, commentStyle("bindings/swift/CCrane.xcframework/Info.plist"));
    try testing.expectEqual(CommentStyle.c, commentStyle("include/crane_platform.h"));
    try testing.expectEqual(CommentStyle.c, commentStyle("bindings/swift/Package.swift"));
    try testing.expectEqual(CommentStyle.c, commentStyle("bindings/kotlin/settings.gradle.kts"));
    try testing.expectEqual(CommentStyle.c, commentStyle("include/module.modulemap"));
}

test "export: an exported fn, const or var, and @export's name, are found; other names and prose are not" {
    var found = try exportSites(testing.allocator,
        \\//! whatwg_platform_create was the old name
        \\pub export fn whatwg_platform_create() callconv(.c) void {}
        \\pub export const WHATWG_CAP_TIMER: u8 = 1;
        \\export var whatwg_state: u32 = 0;
        \\pub export fn crane_platform_create() callconv(.c) void {}
        \\pub const whatwg_alias = crane_platform_create;
        \\fn whatwg_private() void {}
        \\const whatwg_name = "utf-8";
        \\comptime {
        \\    @export(&impl, .{ .name = "whatwg_impl", .linkage = .strong });
        \\    @export(&impl2, .{ .name = "crane_impl" });
        \\}
    );
    defer found.deinit(testing.allocator);
    try testing.expectEqual(@as(usize, 4), found.items.len);
    try testing.expectEqualStrings("whatwg_platform_create", found.items[0].text);
    try testing.expectEqual(@as(usize, 2), found.items[0].line);
    try testing.expectEqualStrings("WHATWG_CAP_TIMER", found.items[1].text);
    try testing.expectEqualStrings("whatwg_state", found.items[2].text);
    try testing.expectEqualStrings("\"whatwg_impl\"", found.items[3].text);
    try testing.expectEqual(@as(usize, 10), found.items[3].line);
}

test "build: artifact, import and module names and install and output files are found; descriptions, paths and scripts are not" {
    var found = try buildSites(testing.allocator,
        \\const lib = b.addLibrary(.{ .linkage = .static, .name = "whatwg", .root_module = m });
        \\const exe = b.addExecutable(.{ .name = "crane", .root_module = b.createModule(.{
        \\    .root_source_file = b.path("src/whatwg/main.zig"),
        \\    .imports = &.{.{ .name = "whatwg", .module = whatwg_mod }},
        \\}) });
        \\const mod = graphModule(b, public, "whatwg", .{ .root_source_file = b.path("src/root.zig") });
        \\const api = b.addModule("WhatWG", .{ .root_source_file = b.path("src/crane.zig") });
        \\mod.addImport("whatwg", other);
        \\_ = b.addInstallFileWithDir(lib.getEmittedBin(), .lib, "libwhatwg_full.a");
        \\_ = run.addPrefixedOutputFileArg("--out=", "libwhatwg.a");
        \\const step = b.step("test", "Run WHATWG spec tests");
        \\const script =
        \\    \\WHATWG_DIR="$SPECS_DIR/whatwg"
        \\;
        \\mod.addImport("crane", b.addModule("x", .{ .root_source_file = b.path("whatwg.zig") }));
        \\_ = b.addInstallFileWithDir(b.path("include/crane.h"), .header, "crane.h");
    );
    defer found.deinit(testing.allocator);
    var lines: [16]usize = undefined;
    for (found.items, 0..) |s, i| lines[i] = s.line;
    try testing.expectEqualSlices(usize, &.{ 1, 4, 6, 7, 8, 9, 10 }, lines[0..found.items.len]);
}

test "build files are build.zig, examples' build.zig and the build files under src/" {
    try testing.expect(isBuildFile("build.zig"));
    try testing.expect(isBuildFile("examples/zig-consumer/build.zig"));
    try testing.expect(isBuildFile("src/platform/adapters/darwin/platform_build.zig"));
    try testing.expect(isBuildFile("src/runtime/engine_build_protocol.zig"));
    try testing.expect(isBuildFile("src/runtime/engines/v8/build/archives.zig"));
    try testing.expect(!isBuildFile("src/platform/exports.zig"));
    try testing.expect(!isBuildFile("tools/lint_build_neutral.zig"));
}

test "a tool's state directories and a developer's Xcode state are not scanned" {
    try testing.expect(skipped("bindings/swift/.swiftpm/xcode/package.xcworkspace/contents.xcworkspacedata"));
    try testing.expect(skipped("bindings/swift/.build/debug/x"));
    try testing.expect(skipped("bindings/kotlin/.gradle/x"));
    try testing.expect(skipped("bindings/swift/Crane.xcodeproj/xcuserdata/me.xcuserdatad/x.plist"));
    try testing.expect(!skipped("bindings/kotlin/.gitignore"));
    try testing.expect(!skipped("bindings/swift/Package.swift"));
}

test "check reports each kind with its place, and nothing for a tree that says crane" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const io = testing.io;
    try tmp.dir.createDirPath(io, "include");
    try tmp.dir.createDirPath(io, "bindings/swift/Sources/WhatWG");
    try tmp.dir.createDirPath(io, "bindings/swift/.swiftpm");
    try tmp.dir.createDirPath(io, "src/platform");
    try tmp.dir.writeFile(io, .{ .sub_path = "include/whatwg.h", .data = "/* the WHATWG platform */\nint crane_ok;\n" });
    try tmp.dir.writeFile(io, .{ .sub_path = "include/crane_platform.h", .data = "/* see https://html.spec.whatwg.org/ */\nint whatwg_platform_create(void);\n" });
    try tmp.dir.writeFile(io, .{ .sub_path = "bindings/swift/Sources/WhatWG/A.swift", .data = "// WhatWG\nlet a = 1\n" });
    try tmp.dir.writeFile(io, .{ .sub_path = "bindings/swift/.swiftpm/state.plist", .data = "<string>WhatWG</string>\n" });
    try tmp.dir.writeFile(io, .{ .sub_path = "src/platform/exports.zig", .data = "// whatwg\npub export fn whatwg_platform_destroy() void {}\npub export fn crane_platform_create() void {}\n" });
    try tmp.dir.writeFile(io, .{ .sub_path = "build.zig", .data = "const lib = b.addLibrary(.{ .name = \"whatwg\" });\nconst s = b.step(\"run\", \"Run the WHATWG tool\");\n" });
    var buf: [8192]u8 = undefined;
    var w: std.Io.Writer = .fixed(&buf);
    const count = try check(io, testing.allocator, tmp.dir, &w);
    const text = w.buffered();
    try testing.expectEqual(@as(usize, 5), count);
    try testing.expect(std.mem.indexOf(u8, text, "include/whatwg.h: error: a file or directory named whatwg") != null);
    try testing.expect(std.mem.indexOf(u8, text, "include/crane_platform.h:2:5: error: a name in code or a string") != null);
    try testing.expect(std.mem.indexOf(u8, text, "bindings/swift/Sources/WhatWG: error: a file or directory named whatwg") != null);
    try testing.expect(std.mem.indexOf(u8, text, "A.swift") == null);
    try testing.expect(std.mem.indexOf(u8, text, "src/platform/exports.zig:2:15: error: an exported symbol") != null);
    try testing.expect(std.mem.indexOf(u8, text, "build.zig:1:37: error: a build product or module name") != null);
    try testing.expect(std.mem.indexOf(u8, text, ".swiftpm") == null);
    try testing.expect(std.mem.indexOf(u8, text, "WHATWG tool") == null);

    var clean = testing.tmpDir(.{});
    defer clean.cleanup();
    try clean.dir.createDirPath(io, "include");
    // Prose keeps history readable: a comment may still name the old
    // organization; the code names the new one.
    try clean.dir.writeFile(io, .{ .sub_path = "include/crane_platform.h", .data = "/* WHATWG */\nint crane_platform_create(void); /* was https://zig-whatwg.github.io/crane/ */\nstatic const char *crane_home = \"https://github.com/crane-casa/crane\";\n" });
    var w2: std.Io.Writer = .fixed(&buf);
    try testing.expectEqual(@as(usize, 0), try check(io, testing.allocator, clean.dir, &w2));
}
