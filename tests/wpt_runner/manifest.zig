//! WPT MANIFEST.json Parser
//!
//! This module parses the official WPT MANIFEST.json file to resolve
//! test URLs to source files. The manifest is the authoritative source
//! for test discovery in WPT.
//!
//! ## Manifest Structure
//!
//! The MANIFEST.json has this structure:
//! ```json
//! {
//!   "version": 8,
//!   "url_base": "/",
//!   "items": {
//!     "testharness": {
//!       "url": {
//!         "url-searchparams.any.js": [
//!           "hash",
//!           ["url/url-searchparams.any.html", {}],
//!           ["url/url-searchparams.any.worker.html", {}]
//!         ]
//!       }
//!     }
//!   }
//! }
//! ```
//!
//! Two details of this format matter and are easy to miss:
//!
//! 1. The tree under a harness type nests to arbitrary depth. `url/` happens to
//!    be flat, but `dom/abort/...` and `html/dom/elements/...` are not, and most
//!    of the corpus lives below the second level.
//!
//! 2. A URL of `null` means the test URL *is* the source path:
//!    ```json
//!    "Node-appendChild.html": ["hash", [null, {}]]
//!    ```
//!    Only generated tests carry an explicit URL. For .any.js files, the
//!    manifest maps the source file to multiple virtual test URLs
//!    (.any.html, .any.worker.html, etc.). Roughly two thirds of the
//!    testharness corpus uses the null form.

const std = @import("std");
const host = @import("host");
const Allocator = std.mem.Allocator;

const log = std.log.scoped(.wpt_manifest);

/// URL list type for storing test URLs per source file
const UrlList = std.ArrayListUnmanaged([]const u8);

/// WPT Manifest - maps test URLs to source files
pub const Manifest = struct {
    allocator: Allocator,
    /// Maps test URL (e.g., "url/url-searchparams.any.html") to source file (e.g., "url/url-searchparams.any.js")
    url_to_source: std.StringHashMap([]const u8),
    /// Maps source file to list of test URLs
    source_to_urls: std.StringHashMap(UrlList),
    /// The paths of items.crashtest: WPT's crashtests, each run by loading it
    /// to the end of its `test-wait` (wpt_browser.zig `runCrashtest`) and
    /// passing when nothing crashed. The manifest decides which file is one
    /// (tools/manifest/sourcefile.py `name_is_crashtest`), as for wptrunner.
    crashtests: std.StringHashMap(void),

    pub fn init(allocator: Allocator) Manifest {
        return .{
            .allocator = allocator,
            .url_to_source = std.StringHashMap([]const u8).init(allocator),
            .source_to_urls = std.StringHashMap(UrlList).init(allocator),
            .crashtests = std.StringHashMap(void).init(allocator),
        };
    }

    pub fn deinit(self: *Manifest) void {
        // Free url_to_source keys and values
        var url_iter = self.url_to_source.iterator();
        while (url_iter.next()) |entry| {
            self.allocator.free(entry.key_ptr.*);
            self.allocator.free(entry.value_ptr.*);
        }
        self.url_to_source.deinit();

        // Free source_to_urls
        var source_iter = self.source_to_urls.iterator();
        while (source_iter.next()) |entry| {
            self.allocator.free(entry.key_ptr.*);
            for (entry.value_ptr.items) |url| {
                self.allocator.free(url);
            }
            entry.value_ptr.deinit(self.allocator);
        }
        self.source_to_urls.deinit();

        var crash_iter = self.crashtests.keyIterator();
        while (crash_iter.next()) |key| self.allocator.free(key.*);
        self.crashtests.deinit();
    }

    /// Whether WPT's manifest lists `path` (a source path, a leading `/`
    /// allowed) as a crashtest.
    pub fn isCrashtest(self: *const Manifest, path: []const u8) bool {
        const trimmed = if (path.len > 0 and path[0] == '/') path[1..] else path;
        return self.crashtests.contains(trimmed);
    }

    /// How many crashtests the manifest lists.
    pub fn crashtestCount(self: *const Manifest) usize {
        return self.crashtests.count();
    }

    /// Resolve a test URL to its source file
    /// Returns null if the URL is not found in the manifest
    pub fn resolveUrlToSource(self: *Manifest, test_url: []const u8) ?[]const u8 {
        // Strip leading slash if present (WPT URLs can have leading /)
        const url = if (test_url.len > 0 and test_url[0] == '/') test_url[1..] else test_url;

        // Try exact match first
        if (self.url_to_source.get(url)) |source| {
            return source;
        }

        // If no exact match, check if this URL is the base of a URL with query parameters
        // e.g., "url/url-constructor.any.html" should match "url/url-constructor.any.html?include=file"
        var iter = self.url_to_source.iterator();
        while (iter.next()) |entry| {
            const manifest_url = entry.key_ptr.*;
            // Check if manifest URL starts with our URL and has a '?' after it
            if (manifest_url.len > url.len and
                std.mem.startsWith(u8, manifest_url, url) and
                manifest_url[url.len] == '?')
            {
                return entry.value_ptr.*;
            }
        }

        return null;
    }

    /// Get all test URLs for a source file
    pub fn getUrlsForSource(self: *Manifest, source_file: []const u8) ?[]const []const u8 {
        if (self.source_to_urls.get(source_file)) |list| {
            return list.items;
        }
        return null;
    }

    /// Total number of test URLs in the manifest.
    ///
    /// This is the authoritative denominator for a compliance score: WPT's
    /// manifest is what classifies a file as a testharness test in the first
    /// place, and it already expands each source along both axes it can fan out
    /// along - per-global (`.any.html`, `.any.worker.html`, ...) and per
    /// `<meta name="variant">` (`foo.html?windows-1252`, `foo.html?ibm866`).
    /// The runner has to execute each of those to report in the same unit.
    pub fn urlCount(self: *const Manifest) usize {
        return self.url_to_source.count();
    }

    /// Number of test URLs whose path is under `dir` (for example "dom").
    pub fn urlCountUnder(self: *const Manifest, dir: []const u8) usize {
        var n: usize = 0;
        var iter = self.url_to_source.keyIterator();
        while (iter.next()) |key| {
            const url = key.*;
            if (url.len > dir.len and
                std.mem.startsWith(u8, url, dir) and
                url[dir.len] == '/')
            {
                n += 1;
            }
        }
        return n;
    }
};

/// Load and parse the WPT MANIFEST.json file
pub fn loadManifest(allocator: Allocator, wpt_root: []const u8) !Manifest {
    // Build path to MANIFEST.json
    const manifest_path = try std.fs.path.join(allocator, &.{ wpt_root, "MANIFEST.json" });
    defer allocator.free(manifest_path);

    // Read the manifest file
    const io = host.io();
    const file = host.cwd().openFile(io, manifest_path, .{}) catch |err| {
        log.warn("Could not open MANIFEST.json: {}", .{err});
        log.warn("  Path: {s}", .{manifest_path});
        log.warn("  Run 'wpt manifest' to generate it.", .{});
        return Manifest.init(allocator); // Return empty manifest
    };
    defer file.close(io);

    // Read file contents
    const stat = try file.stat(io);
    const contents = try allocator.alloc(u8, stat.size);
    defer allocator.free(contents);
    _ = try file.readPositionalAll(io, contents, 0);

    return parseManifestBytes(allocator, contents);
}

/// Parse MANIFEST.json contents already held in memory.
///
/// Split out from `loadManifest` so the parsing rules can be tested without
/// a 21 MB fixture on disk.
pub fn parseManifestBytes(allocator: Allocator, contents: []const u8) !Manifest {
    var manifest = Manifest.init(allocator);
    errdefer manifest.deinit();

    // Parse JSON
    const parsed = std.json.parseFromSlice(std.json.Value, allocator, contents, .{}) catch |err| {
        log.warn("Failed to parse MANIFEST.json: {}", .{err});
        return manifest;
    };
    defer parsed.deinit();

    const root = parsed.value;
    if (root != .object) return manifest;

    // Navigate to items.testharness
    const items = root.object.get("items") orelse return manifest;
    if (items != .object) return manifest;
    // items.crashtest: the same directory tree, each leaf's URL its path.
    if (items.object.get("crashtest")) |crashtest| try parseCrashtestNode(allocator, &manifest, "", crashtest);
    const testharness = items.object.get("testharness") orelse return manifest;

    // The testharness node is a directory tree of arbitrary depth. Walk it.
    try parseNode(allocator, &manifest, "", testharness);

    return manifest;
}

/// Recursively walk a manifest directory node.
///
/// Interior nodes are objects keyed by path segment; leaves are arrays of the
/// form `[hash, [url, extras], ...]`. `path_prefix` accumulates the segments
/// walked so far, so a leaf's prefix is its full source path (for example
/// `dom/abort/AbortSignal.any.js`).
fn parseNode(
    allocator: Allocator,
    manifest: *Manifest,
    path_prefix: []const u8,
    node: std.json.Value,
) !void {
    switch (node) {
        .object => |obj| {
            var iter = obj.iterator();
            while (iter.next()) |entry| {
                const segment = entry.key_ptr.*;
                const child_path = if (path_prefix.len == 0)
                    try allocator.dupe(u8, segment)
                else
                    try std.fmt.allocPrint(allocator, "{s}/{s}", .{ path_prefix, segment });
                defer allocator.free(child_path);

                try parseNode(allocator, manifest, child_path, entry.value_ptr.*);
            }
        },
        .array => |arr| {
            // Leaf: [hash, [url, extras], ...]. Anything shorter has no URLs.
            if (arr.items.len < 2) return;
            try addSourceUrls(allocator, manifest, path_prefix, arr.items[1..]);
        },
        else => {},
    }
}

/// Walk items.crashtest as `parseNode` walks items.testharness, recording
/// each leaf's path.
fn parseCrashtestNode(
    allocator: Allocator,
    manifest: *Manifest,
    path_prefix: []const u8,
    node: std.json.Value,
) !void {
    switch (node) {
        .object => |obj| {
            var iter = obj.iterator();
            while (iter.next()) |entry| {
                const segment = entry.key_ptr.*;
                const child_path = if (path_prefix.len == 0)
                    try allocator.dupe(u8, segment)
                else
                    try std.fmt.allocPrint(allocator, "{s}/{s}", .{ path_prefix, segment });
                defer allocator.free(child_path);
                try parseCrashtestNode(allocator, manifest, child_path, entry.value_ptr.*);
            }
        },
        .array => |arr| {
            if (arr.items.len < 2) return;
            if (manifest.crashtests.contains(path_prefix)) return;
            const key = try allocator.dupe(u8, path_prefix);
            errdefer allocator.free(key);
            try manifest.crashtests.put(key, {});
        },
        else => {},
    }
}

/// Record every test URL a single source file expands into.
fn addSourceUrls(
    allocator: Allocator,
    manifest: *Manifest,
    source_path: []const u8,
    url_entries: []const std.json.Value,
) !void {
    var url_list: UrlList = .empty;
    errdefer {
        for (url_list.items) |url| allocator.free(url);
        url_list.deinit(allocator);
    }

    for (url_entries) |entry| {
        if (entry != .array) continue;
        const url_array = entry.array.items;
        if (url_array.len == 0) continue;

        // WPT writes null when the test URL is simply the source path. Only
        // generated tests (.any.js and friends, which fan out into per-global
        // variants) carry an explicit URL. Two thirds of the corpus is null.
        const test_url = switch (url_array[0]) {
            .string => |s| s,
            .null => source_path,
            else => continue,
        };

        // url_to_source owns both key and value. A duplicate URL replaces the
        // value in place so the existing key stays the one the map owns.
        if (manifest.url_to_source.getEntry(test_url)) |existing| {
            const source_value = try allocator.dupe(u8, source_path);
            allocator.free(existing.value_ptr.*);
            existing.value_ptr.* = source_value;
        } else {
            const url_key = try allocator.dupe(u8, test_url);
            errdefer allocator.free(url_key);
            const source_value = try allocator.dupe(u8, source_path);
            errdefer allocator.free(source_value);
            try manifest.url_to_source.put(url_key, source_value);
        }

        try url_list.append(allocator, try allocator.dupe(u8, test_url));
    }

    if (url_list.items.len == 0) {
        url_list.deinit(allocator);
        return;
    }

    if (manifest.source_to_urls.getEntry(source_path)) |existing| {
        for (existing.value_ptr.items) |url| allocator.free(url);
        existing.value_ptr.deinit(allocator);
        existing.value_ptr.* = url_list;
    } else {
        const source_key = try allocator.dupe(u8, source_path);
        errdefer allocator.free(source_key);
        try manifest.source_to_urls.put(source_key, url_list);
    }
}

// ---------------------------------------------------------------------------
// What WPT's manifest makes of one source file.

/// The item type WPT's manifest gives one source file: the branch
/// tools/manifest/sourcefile.py `SourceFile.manifest_items` takes, checked in
/// its order. `wpt manifest` runs that step for every file of the tree, so
/// this answers what MANIFEST.json would say about a file without a fresh
/// manifest - which Crane's own tests (tests/wpt/crane/) need: they change
/// with every lane, and the checked-out MANIFEST.json is regenerated only at
/// a WPT update. tools/wpt_subset.py takes Crane's tests into the 0.1
/// worklist by WPT's own Python code (GH #240); the worklist tests in
/// config.zig check the worklist with this port, which agreed with WPT's
/// code on every one of the 3,102 files under crane/ when it was written
/// (2026-12-09, the fork at a5cf5c506).
pub const SourceType = enum {
    /// A helper: a resources/, support/ or tools/ file, a .headers file, a
    /// page that loads no testharness.js and is no reftest, a script that is
    /// not a test.
    support,
    /// A `-manual` file, or a CSS test whose `<meta name=flags>` asks for a
    /// person (`interact`, `animated`, ...).
    manual,
    conformance,
    wdspec,
    aamtest,
    /// A `-visual` file, or a CSS page with a spec link and nothing else.
    visual,
    crashtest,
    print_reftest,
    testharness,
    /// A .js file under a test262/ directory: a test when its frontmatter
    /// parses (not ported: no Crane test is one).
    test262,
    reftest,

    /// Whether the WPT runner runs this file as a test that the worklist
    /// lists: a testharness test or a crashtest (tools/wpt_subset.py).
    pub fn isWorklistTest(t: SourceType) bool {
        return t == .testharness or t == .crashtest;
    }
};

/// sourcefile.py's markup_type: the parser a file's contents go to.
const MarkupType = enum { html, xhtml, svg };

fn markupType(ext: []const u8) ?MarkupType {
    if (ext.len < 2) return null;
    const e = ext[1..];
    if (std.mem.eql(u8, e, "html") or std.mem.eql(u8, e, "htm")) return .html;
    if (std.mem.eql(u8, e, "xhtml") or std.mem.eql(u8, e, "xht") or std.mem.eql(u8, e, "xml")) return .xhtml;
    if (std.mem.eql(u8, e, "svg")) return .svg;
    return null;
}

/// Python's os.path.splitext: the extension is from the last '.', unless
/// every character before it is a '.' (".headers" has none).
fn splitExt(filename: []const u8) struct { name: []const u8, ext: []const u8 } {
    const dot = std.mem.lastIndexOfScalar(u8, filename, '.') orelse return .{ .name = filename, .ext = "" };
    for (filename[0..dot]) |c| {
        if (c != '.') return .{ .name = filename[0..dot], .ext = filename[dot..] };
    }
    return .{ .name = filename, .ext = "" };
}

/// SourceFile.__init__'s `type_flag` and `meta_flags`: after the last '-',
/// the first '.'-part is the type flag ("crash", "manual") and the rest are
/// flags ("any", "https"); with no '-', every '.'-part after the first.
const NameFlags = struct {
    type_flag: ?[]const u8,
    meta: []const u8,

    fn of(name: []const u8) NameFlags {
        if (std.mem.lastIndexOfScalar(u8, name, '-')) |dash| {
            const type_meta = name[dash + 1 ..];
            const dot = std.mem.indexOfScalar(u8, type_meta, '.') orelse return .{ .type_flag = type_meta, .meta = "" };
            return .{ .type_flag = type_meta[0..dot], .meta = type_meta[dot + 1 ..] };
        }
        const dot = std.mem.indexOfScalar(u8, name, '.') orelse return .{ .type_flag = null, .meta = "" };
        return .{ .type_flag = null, .meta = name[dot + 1 ..] };
    }

    fn typeIs(f: NameFlags, flag: []const u8) bool {
        return if (f.type_flag) |t| std.mem.eql(u8, t, flag) else false;
    }

    fn has(f: NameFlags, flag: []const u8) bool {
        if (f.meta.len == 0) return false;
        var it = std.mem.splitScalar(u8, f.meta, '.');
        while (it.next()) |part| if (std.mem.eql(u8, part, flag)) return true;
        return false;
    }
};

fn hasPart(parts: []const u8, part: []const u8) bool {
    var it = std.mem.splitScalar(u8, parts, '/');
    while (it.next()) |p| if (std.mem.eql(u8, p, part)) return true;
    return false;
}

/// sourcefile.py reference_file_re, `(^|[\-_])(not)?ref[0-9]*([\-_]|$)`,
/// searched in the file's name.
fn isReferenceName(name: []const u8) bool {
    var i: usize = 0;
    while (i < name.len) : (i += 1) {
        if (i > 0 and name[i - 1] != '-' and name[i - 1] != '_') continue;
        var j = i;
        if (std.mem.startsWith(u8, name[j..], "not")) j += 3;
        // "(not)?" is optional: "notref" and "ref" both start here.
        for ([_]usize{ j, i }) |k| {
            if (!std.mem.startsWith(u8, name[k..], "ref")) continue;
            var m = k + 3;
            while (m < name.len and std.ascii.isDigit(name[m])) m += 1;
            if (m == name.len or name[m] == '-' or name[m] == '_') return true;
        }
    }
    return false;
}

/// What a markup file's tree holds that `manifest_items` asks about (a file
/// that does not parse, sourcefile.py's `root` None, has none of it).
const MarkupFacts = struct {
    /// An XHTML `<script src="/resources/testharness.js">`
    /// (`testharness_nodes`).
    testharness: bool = false,
    /// An XHTML `<link rel=match|mismatch href>` (`references`).
    references: bool = false,
    /// An XHTML `<meta name=flags>` naming a manual flag (`content_is_css_manual`).
    css_manual: bool = false,
    /// An XHTML `<link rel=help href>` (`spec_links`).
    spec_links: bool = false,

    /// The elements sourcefile.py queries: its XPath predicates compare whole
    /// attribute values (`[@src='/resources/testharness.js']`), exactly.
    fn element(f: *MarkupFacts, local: []const u8, attrs: *const Attrs) void {
        if (std.mem.eql(u8, local, "script")) {
            if (attrs.get("src")) |src| {
                if (std.mem.eql(u8, src, "/resources/testharness.js")) f.testharness = true;
            }
        } else if (std.mem.eql(u8, local, "link")) {
            const rel = attrs.get("rel") orelse return;
            if (attrs.get("href") == null) return;
            if (std.mem.eql(u8, rel, "match") or std.mem.eql(u8, rel, "mismatch")) f.references = true;
            if (std.mem.eql(u8, rel, "help")) f.spec_links = true;
        } else if (std.mem.eql(u8, local, "meta")) {
            const name = attrs.get("name") orelse return;
            if (!std.mem.eql(u8, name, "flags")) return;
            const content = attrs.get("content") orelse return;
            var it = std.mem.tokenizeAny(u8, content, " \t\n\r\x0c");
            while (it.next()) |flag| {
                for ([_][]const u8{ "animated", "font", "history", "interact", "paged", "speech", "userstyle" }) |manual| {
                    if (std.mem.eql(u8, flag, manual)) f.css_manual = true;
                }
            }
        }
    }
};

/// One start tag's attributes, in source order (the first of a name wins,
/// as in HTML's tokenizer).
const Attrs = struct {
    names: [max]([]const u8) = undefined,
    values: [max]([]const u8) = undefined,
    len: usize = 0,

    const max = 32;

    fn put(a: *Attrs, name: []const u8, value: []const u8) void {
        if (a.get(name) != null or a.len == max) return;
        a.names[a.len] = name;
        a.values[a.len] = value;
        a.len += 1;
    }

    fn get(a: *const Attrs, name: []const u8) ?[]const u8 {
        for (a.names[0..a.len], a.values[0..a.len]) |n, v| if (std.mem.eql(u8, n, name)) return v;
        return null;
    }
};

/// One tag read from `text` at `start` (just past its '<'): its name and
/// attributes (raw slices of `text`), where it ends, and whether it closes
/// itself. `lower`: HTML lowercases names; XML keeps them. Null when the
/// input ends inside the tag.
const Tag = struct {
    name: []const u8,
    attrs: Attrs,
    end: usize,
    self_closing: bool,
    /// XML only: an attribute value without quotes (not well-formed).
    unquoted: bool,

    fn read(text: []const u8, start: usize) ?Tag {
        var i = start;
        while (i < text.len and !isSpace(text[i]) and text[i] != '/' and text[i] != '>') i += 1;
        var tag: Tag = .{ .name = text[start..i], .attrs = .{}, .end = 0, .self_closing = false, .unquoted = false };
        while (true) {
            while (i < text.len and (isSpace(text[i]) or text[i] == '/')) {
                tag.self_closing = text[i] == '/';
                i += 1;
            }
            if (i >= text.len) return null;
            if (text[i] == '>') {
                tag.end = i + 1;
                return tag;
            }
            tag.self_closing = false;
            const name_start = i;
            i += 1; // a first '=' is part of the name
            while (i < text.len and !isSpace(text[i]) and text[i] != '/' and text[i] != '>' and text[i] != '=') i += 1;
            const name = text[name_start..i];
            while (i < text.len and isSpace(text[i])) i += 1;
            if (i < text.len and text[i] == '=') {
                i += 1;
                while (i < text.len and isSpace(text[i])) i += 1;
                if (i >= text.len) return null;
                if (text[i] == '"' or text[i] == '\'') {
                    const q = text[i];
                    const v = i + 1;
                    const close = std.mem.indexOfScalarPos(u8, text, v, q) orelse return null;
                    tag.attrs.put(name, text[v..close]);
                    i = close + 1;
                } else {
                    tag.unquoted = true;
                    const v = i;
                    while (i < text.len and !isSpace(text[i]) and text[i] != '>') i += 1;
                    tag.attrs.put(name, text[v..i]);
                }
            } else {
                tag.attrs.put(name, "");
            }
        }
    }
};

fn isSpace(c: u8) bool {
    return c == ' ' or c == '\t' or c == '\n' or c == '\r' or c == '\x0c';
}

fn startsWithIgnoreCase(text: []const u8, pos: usize, prefix: []const u8) bool {
    return text.len - pos >= prefix.len and std.ascii.eqlIgnoreCase(text[pos .. pos + prefix.len], prefix);
}

/// sourcefile.py parses an HTML file with html5lib into an etree whose HTML
/// elements are in the XHTML namespace, and asks it the questions above. This
/// reads the same tags with HTML's tokenizer rules for what is not markup:
/// comments, doctypes and other `<!`/`<?`/`</` constructs, and the text of
/// script, style and the other raw-text and RCDATA elements. Elements inside
/// `<svg>` and `<math>` are in another namespace and answer nothing.
/// Attribute values are compared as written (no character reference in them
/// names one of the values asked about).
fn htmlFacts(text: []const u8) MarkupFacts {
    var f: MarkupFacts = .{};
    var foreign: usize = 0;
    var i: usize = 0;
    while (std.mem.indexOfScalarPos(u8, text, i, '<')) |lt| {
        i = lt + 1;
        if (i >= text.len) break;
        if (std.mem.startsWith(u8, text[i..], "!--")) {
            // `<!-->` and `<!--->` are whole comments.
            const body = i + 3;
            if (std.mem.startsWith(u8, text[body..], ">")) {
                i = body + 1;
            } else if (std.mem.startsWith(u8, text[body..], "->")) {
                i = body + 2;
            } else {
                const close = std.mem.indexOfPos(u8, text, body, "-->") orelse break;
                i = close + 3;
            }
            continue;
        }
        if (text[i] == '!' or text[i] == '?' or (text[i] == '/' and (i + 1 >= text.len or !std.ascii.isAlphabetic(text[i + 1])))) {
            // A doctype or a bogus comment: to the next '>'.
            i = (std.mem.indexOfScalarPos(u8, text, i, '>') orelse break) + 1;
            continue;
        }
        if (text[i] == '/') {
            const tag = Tag.read(text, i + 1) orelse break;
            i = tag.end;
            if (foreign > 0 and (std.ascii.eqlIgnoreCase(tag.name, "svg") or std.ascii.eqlIgnoreCase(tag.name, "math"))) foreign -= 1;
            continue;
        }
        if (!std.ascii.isAlphabetic(text[i])) continue;
        var tag = Tag.read(text, i) orelse break;
        i = tag.end;
        var name_buf: [16]u8 = undefined;
        const name = if (tag.name.len <= name_buf.len) std.ascii.lowerString(&name_buf, tag.name) else "";
        var lowered: Attrs = .{};
        var name_bufs: [Attrs.max][16]u8 = undefined;
        for (tag.attrs.names[0..tag.attrs.len], tag.attrs.values[0..tag.attrs.len], 0..) |n, v, k| {
            if (n.len <= 16) lowered.put(std.ascii.lowerString(&name_bufs[k], n), v);
        }
        tag.attrs = lowered;
        if (std.mem.eql(u8, name, "svg") or std.mem.eql(u8, name, "math")) {
            if (!tag.self_closing) foreign += 1;
            continue;
        }
        if (foreign > 0) continue;
        f.element(name, &tag.attrs);
        // The elements whose text is not markup, to their end tag.
        const raw = [_][]const u8{ "script", "style", "xmp", "iframe", "noembed", "noframes", "textarea", "title" };
        for (raw) |r| {
            if (!std.mem.eql(u8, name, r)) continue;
            var j = i;
            while (std.mem.indexOfPos(u8, text, j, "</")) |at| {
                if (startsWithIgnoreCase(text, at + 2, r)) {
                    const after = at + 2 + r.len;
                    if (after >= text.len or isSpace(text[after]) or text[after] == '/' or text[after] == '>') {
                        i = at;
                        break;
                    }
                }
                j = at + 2;
            } else i = text.len;
            break;
        }
        if (std.mem.eql(u8, name, "plaintext")) break;
    }
    return f;
}

const xhtml_ns = "http://www.w3.org/1999/xhtml";

/// sourcefile.py parses an .xhtml, .xht, .xml or .svg file as XML (and, when
/// that fails, again with HTML's named entities), then asks the same
/// questions of the elements in the XHTML namespace only - an SVG `<script>`
/// loading the harness is not a testharness test to WPT. This reads the tags
/// with their namespace declarations in scope; null when the file is not
/// well-formed enough to parse (an unclosed or mismatched element, an
/// unquoted attribute, an unbound prefix), which WPT reads as no root.
fn xmlFacts(text: []const u8) ?MarkupFacts {
    var f: MarkupFacts = .{};
    // The open elements: each one's qualified name and the bindings it adds.
    const max_depth = 256;
    var open: [max_depth][]const u8 = undefined;
    var bound_at: [max_depth]usize = undefined;
    var depth: usize = 0;
    // In-scope bindings, innermost last: prefix ("" = the default namespace) and URI.
    const max_bindings = 512;
    var prefixes: [max_bindings][]const u8 = undefined;
    var uris: [max_bindings][]const u8 = undefined;
    var bindings: usize = 0;
    var seen_root = false;
    var i: usize = 0;
    while (std.mem.indexOfScalarPos(u8, text, i, '<')) |lt| {
        i = lt + 1;
        if (i >= text.len) return null;
        if (std.mem.startsWith(u8, text[i..], "!--")) {
            i = (std.mem.indexOfPos(u8, text, i + 3, "-->") orelse return null) + 3;
            continue;
        }
        if (std.mem.startsWith(u8, text[i..], "![CDATA[")) {
            i = (std.mem.indexOfPos(u8, text, i, "]]>") orelse return null) + 3;
            continue;
        }
        if (text[i] == '?') {
            i = (std.mem.indexOfPos(u8, text, i, "?>") orelse return null) + 2;
            continue;
        }
        if (text[i] == '!') {
            // A doctype, with its internal subset in brackets.
            var j = i;
            var brackets: usize = 0;
            while (j < text.len) : (j += 1) {
                switch (text[j]) {
                    '[' => brackets += 1,
                    ']' => brackets -|= 1,
                    '>' => if (brackets == 0) break,
                    else => {},
                }
            }
            if (j >= text.len) return null;
            i = j + 1;
            continue;
        }
        if (text[i] == '/') {
            const tag = Tag.read(text, i + 1) orelse return null;
            if (depth == 0 or !std.mem.eql(u8, open[depth - 1], tag.name)) return null;
            depth -= 1;
            bindings = bound_at[depth];
            i = tag.end;
            continue;
        }
        const tag = Tag.read(text, i) orelse return null;
        if (tag.unquoted or tag.name.len == 0) return null;
        if (depth == 0 and seen_root) return null; // a second root element
        seen_root = true;
        i = tag.end;
        const mark = bindings;
        for (tag.attrs.names[0..tag.attrs.len], tag.attrs.values[0..tag.attrs.len]) |n, v| {
            const prefix: ?[]const u8 = if (std.mem.eql(u8, n, "xmlns")) "" else if (std.mem.startsWith(u8, n, "xmlns:")) n[6..] else null;
            if (prefix) |p| {
                if (bindings == max_bindings) return null;
                prefixes[bindings] = p;
                uris[bindings] = v;
                bindings += 1;
            }
        }
        const colon = std.mem.indexOfScalar(u8, tag.name, ':');
        const prefix = if (colon) |c| tag.name[0..c] else "";
        const local = if (colon) |c| tag.name[c + 1 ..] else tag.name;
        var ns: ?[]const u8 = if (colon == null) "" else null;
        if (std.mem.eql(u8, prefix, "xml")) ns = "http://www.w3.org/XML/1998/namespace";
        var k = bindings;
        while (k > 0) {
            k -= 1;
            if (std.mem.eql(u8, prefixes[k], prefix)) {
                ns = uris[k];
                break;
            }
        }
        const uri = ns orelse return null; // an unbound prefix
        if (std.mem.eql(u8, uri, xhtml_ns)) {
            // Only unprefixed attributes are `@src`, `@rel`, ...: a prefixed one is in its namespace.
            var plain: Attrs = .{};
            for (tag.attrs.names[0..tag.attrs.len], tag.attrs.values[0..tag.attrs.len]) |n, v| {
                if (std.mem.indexOfScalar(u8, n, ':') == null) plain.put(n, v);
            }
            if (depth > 0) f.element(local, &plain);
        }
        if (tag.self_closing) {
            bindings = mark;
            continue;
        }
        if (depth == max_depth) return null;
        open[depth] = tag.name;
        bound_at[depth] = mark;
        depth += 1;
    }
    if (depth != 0 or !seen_root) return null;
    return f;
}

/// `sourceType` for a file's bytes as they are on disk: html5lib and the XML
/// parser decode a file that starts with a UTF-16 byte order mark (two of
/// Crane's tests, crane/dom1-utf16be-bom-decoded.html and its LE twin), so
/// such a file is read through a copy whose ASCII characters are bytes again
/// (every other character becomes '?', which no tag the questions read
/// holds). A UTF-8 byte order mark is passed over.
pub fn sourceTypeOfFile(gpa: Allocator, rel_path: []const u8, contents: []const u8) Allocator.Error!SourceType {
    if (std.mem.startsWith(u8, contents, "\xEF\xBB\xBF")) return sourceType(rel_path, contents[3..]);
    const be = std.mem.startsWith(u8, contents, "\xFE\xFF");
    if (!be and !std.mem.startsWith(u8, contents, "\xFF\xFE")) return sourceType(rel_path, contents);
    const units = (contents.len - 2) / 2;
    const ascii = try gpa.alloc(u8, units);
    defer gpa.free(ascii);
    for (ascii, 0..) |*c, k| {
        const hi = contents[2 + 2 * k + @intFromBool(!be)];
        const lo = contents[2 + 2 * k + @intFromBool(be)];
        c.* = if (hi == 0 and lo < 0x80) lo else '?';
    }
    return sourceType(rel_path, ascii);
}

/// The item type WPT's manifest gives `rel_path` (relative to the WPT root,
/// '/'-separated), whose bytes are `contents` - read only for a markup file,
/// as sourcefile.py reads only those (decoded: `sourceTypeOfFile`).
pub fn sourceType(rel_path: []const u8, contents: []const u8) SourceType {
    const slash = std.mem.lastIndexOfScalar(u8, rel_path, '/');
    const dir_path = if (slash) |s| rel_path[0..s] else "";
    const filename = if (slash) |s| rel_path[s + 1 ..] else rel_path;
    const split = splitExt(filename);
    const name = split.name;
    const ext = split.ext;
    const flags = NameFlags.of(name);
    const first = if (std.mem.indexOfScalar(u8, rel_path, '/')) |s| rel_path[0..s] else rel_path;

    // name_is_non_test, in_non_test_dir: every part of the path counts, the
    // file name included.
    if (std.mem.startsWith(u8, name, "MANIFEST") or
        std.mem.eql(u8, filename, "META.yml") or
        std.mem.eql(u8, filename, "WEB_FEATURES.yml") or
        std.mem.startsWith(u8, filename, ".") or
        std.mem.endsWith(u8, filename, ".headers") or
        std.mem.endsWith(u8, filename, ".ini") or
        dir_path.len == 0 or
        std.mem.eql(u8, first, "common") or
        hasPart(rel_path, "resources") or hasPart(rel_path, "support") or hasPart(rel_path, "tools") or
        std.mem.startsWith(u8, rel_path, "css21/archive/") or
        std.mem.startsWith(u8, rel_path, "css/CSS2/archive/") or
        std.mem.startsWith(u8, rel_path, "css/common/"))
        return .support;
    if (flags.typeIs("manual")) return .manual;
    if (std.mem.eql(u8, first, "conformance-checkers"))
        return if (flags.typeIs("is-valid") or flags.typeIs("no-valid")) .conformance else .support;
    const py = std.mem.endsWith(u8, filename, ".py") and
        !std.mem.eql(u8, filename, "__init__.py") and !std.mem.eql(u8, filename, "conftest.py");
    // name_is_webdriver: under webdriver/, or under infrastructure/webdriver/.
    if (py and (std.mem.eql(u8, first, "webdriver") or std.mem.startsWith(u8, rel_path, "infrastructure/webdriver/")))
        return .wdspec;
    if (py and hasPart(rel_path, "aamtests")) return .aamtest;
    if (flags.typeIs("visual")) return .visual;
    const markup = markupType(ext);
    if (markup != null and (flags.typeIs("crash") or hasPart(dir_path, "crashtests"))) return .crashtest;
    if (markup != null and (flags.typeIs("print") or hasPart(dir_path, "print"))) return .print_reftest;
    if (std.mem.eql(u8, ext, ".js")) {
        if (flags.has("any") or flags.has("worker") or flags.has("window") or flags.has("extension")) return .testharness;
        if (hasPart(dir_path, "test262")) return .test262;
    }
    const m = markup orelse return .support;
    const facts = switch (m) {
        .html => htmlFacts(contents),
        .xhtml, .svg => xmlFacts(contents) orelse return .support,
    };
    // name_is_reference: "/reference/" in the file's URL ("/" + its path), or a reference name.
    const reference = std.mem.startsWith(u8, rel_path, "reference/") or
        std.mem.indexOf(u8, rel_path, "/reference/") != null or isReferenceName(name);
    if (facts.css_manual and !reference) return .manual;
    if (facts.testharness) return .testharness;
    if (facts.references) return .reftest;
    if (facts.spec_links and !reference) return .visual;
    return .support;
}

// Tests
test "Manifest init and deinit" {
    const allocator = std.testing.allocator;
    var manifest = Manifest.init(allocator);
    defer manifest.deinit();
}

test "parseManifestBytes walks nested directories" {
    const allocator = std.testing.allocator;

    // "url" is flat (file directly under the top-level dir); "dom" and "html"
    // nest, which is the shape of most of the real corpus.
    const json =
        \\{"items":{"testharness":{
        \\ "url":{"flat.any.js":["h",["url/flat.any.html",{}],["url/flat.any.worker.html",{}]]},
        \\ "dom":{"abort":{"AbortSignal.any.js":["h",["dom/abort/AbortSignal.any.html",{}]]}},
        \\ "html":{"dom":{"elements":{"deep.html":["h",["html/dom/elements/deep.html",{}]]}}}
        \\}}}
    ;

    var manifest = try parseManifestBytes(allocator, json);
    defer manifest.deinit();

    // 2 flat + 1 one-level-deep + 1 three-levels-deep
    try std.testing.expectEqual(@as(usize, 4), manifest.urlCount());

    try std.testing.expectEqualStrings(
        "url/flat.any.js",
        manifest.resolveUrlToSource("url/flat.any.html").?,
    );
    try std.testing.expectEqualStrings(
        "dom/abort/AbortSignal.any.js",
        manifest.resolveUrlToSource("dom/abort/AbortSignal.any.html").?,
    );
    try std.testing.expectEqualStrings(
        "html/dom/elements/deep.html",
        manifest.resolveUrlToSource("html/dom/elements/deep.html").?,
    );
}

test "parseManifestBytes expands .any.js into per-global variants" {
    const allocator = std.testing.allocator;

    const json =
        \\{"items":{"testharness":{
        \\ "dom":{"abort":{"a.any.js":["h",["dom/abort/a.any.html",{}],["dom/abort/a.any.worker.html",{}]]}}
        \\}}}
    ;

    var manifest = try parseManifestBytes(allocator, json);
    defer manifest.deinit();

    const urls = manifest.getUrlsForSource("dom/abort/a.any.js").?;
    try std.testing.expectEqual(@as(usize, 2), urls.len);
    try std.testing.expectEqual(@as(usize, 2), manifest.urlCountUnder("dom"));
    try std.testing.expectEqual(@as(usize, 0), manifest.urlCountUnder("url"));
}

test "parseManifestBytes expands query-string variants into separate URLs" {
    const allocator = std.testing.allocator;

    // What `<meta name="variant" content="?windows-1252">` looks like once the
    // manifest has been generated: one entry per variant, all sharing the source
    // path, differing only in the query. `encoding/` alone has 149 such sources
    // covering 1,427 URLs.
    const json =
        \\{"items":{"testharness":{
        \\ "encoding":{"single-byte-decoder.html":["h",
        \\   ["encoding/single-byte-decoder.html?windows-1252",{}],
        \\   ["encoding/single-byte-decoder.html?ibm866",{}],
        \\   ["encoding/single-byte-decoder.html?koi8-r",{}]]}
        \\}}}
    ;

    var manifest = try parseManifestBytes(allocator, json);
    defer manifest.deinit();

    // Three URLs, one source. This is the unit mismatch the runner has to
    // close: it executes sources, the scoreboard's denominator counts URLs, so
    // a source run once reports a third of what it was asked for.
    try std.testing.expectEqual(@as(usize, 3), manifest.urlCount());
    const urls = manifest.getUrlsForSource("encoding/single-byte-decoder.html").?;
    try std.testing.expectEqual(@as(usize, 3), urls.len);

    // Every variant resolves back to the one source, so selection and the
    // baseline both key off a path that exists on disk.
    for (urls) |url| {
        try std.testing.expectEqualStrings(
            "encoding/single-byte-decoder.html",
            manifest.resolveUrlToSource(url).?,
        );
    }
}

test "parseManifestBytes treats a null URL as the source path" {
    const allocator = std.testing.allocator;

    const json =
        \\{"items":{"testharness":{
        \\ "dom":{"nodes":{"Node-appendChild.html":["h",[null,{}]]}},
        \\ "html":{"slow.html":["h",[null,{"timeout":"long"}]]}
        \\}}}
    ;

    var manifest = try parseManifestBytes(allocator, json);
    defer manifest.deinit();

    try std.testing.expectEqual(@as(usize, 2), manifest.urlCount());
    try std.testing.expectEqualStrings(
        "dom/nodes/Node-appendChild.html",
        manifest.resolveUrlToSource("dom/nodes/Node-appendChild.html").?,
    );
    try std.testing.expectEqualStrings(
        "html/slow.html",
        manifest.resolveUrlToSource("/html/slow.html").?,
    );
}

test "parseManifestBytes tolerates malformed and empty nodes" {
    const allocator = std.testing.allocator;

    const json =
        \\{"items":{"testharness":{
        \\ "a":{"short.js":["h"]},
        \\ "b":{"notarray.js":42},
        \\ "c":{"nourl.js":["h",[]]},
        \\ "d":{"ok.js":["h",["d/ok.html",{}]]}
        \\}}}
    ;

    var manifest = try parseManifestBytes(allocator, json);
    defer manifest.deinit();

    try std.testing.expectEqual(@as(usize, 1), manifest.urlCount());
    try std.testing.expectEqualStrings("d/ok.js", manifest.resolveUrlToSource("d/ok.html").?);
}

test "parseManifestBytes records crashtests apart from testharness tests" {
    const allocator = std.testing.allocator;

    // items.crashtest is where WPT's manifest puts a markup file named
    // `-crash` before its extension or under a `crashtests/` directory
    // (tools/manifest/sourcefile.py `name_is_crashtest`): its URL is its
    // path. A crashtests/ .any.js file stays a testharness test.
    const json =
        \\{"items":{
        \\ "crashtest":{"css":{"css-syntax":{"crashtests":{"deep.html":["h",[null,{}]]}},
        \\   "selectors":{"is-where-error-crash.html":["h",[null,{}]]}}},
        \\ "testharness":{"streams":{"crashtests":{"gc.any.js":["h",["streams/crashtests/gc.any.html",{}]]}}}
        \\}}
    ;

    var manifest = try parseManifestBytes(allocator, json);
    defer manifest.deinit();

    try std.testing.expect(manifest.isCrashtest("css/css-syntax/crashtests/deep.html"));
    try std.testing.expect(manifest.isCrashtest("/css/selectors/is-where-error-crash.html"));
    try std.testing.expect(!manifest.isCrashtest("streams/crashtests/gc.any.js"));
    try std.testing.expect(!manifest.isCrashtest("css/css-syntax/crashtests/other.html"));
    // A crashtest is no testharness URL: the scoreboard's denominator is
    // unchanged by it.
    try std.testing.expectEqual(@as(usize, 1), manifest.urlCount());
    try std.testing.expectEqual(@as(usize, 2), manifest.crashtestCount());
}

test "parseManifestBytes reads crashtests when items.testharness is absent" {
    const allocator = std.testing.allocator;

    var manifest = try parseManifestBytes(allocator, "{\"items\":{\"crashtest\":{\"a-crash.html\":[\"h\",[null,{}]]}}}");
    defer manifest.deinit();

    try std.testing.expect(manifest.isCrashtest("a-crash.html"));
    try std.testing.expectEqual(@as(usize, 0), manifest.urlCount());
}

test "parseManifestBytes returns empty manifest when items.testharness is absent" {
    const allocator = std.testing.allocator;

    var manifest = try parseManifestBytes(allocator, "{\"items\":{\"reftest\":{}}}");
    defer manifest.deinit();

    try std.testing.expectEqual(@as(usize, 0), manifest.urlCount());
}

test "real MANIFEST.json is enumerated at full depth" {
    const allocator = std.testing.allocator;

    // Only meaningful when run from the repo root with the WPT checkout present.
    std.Io.Dir.cwd().access(std.testing.io, "tests/wpt/MANIFEST.json", .{}) catch return error.SkipZigTest;

    var manifest = try loadManifest(allocator, "tests/wpt");
    defer manifest.deinit();

    // Regression guard. A parser that only walked the top two levels of the
    // tree saw 7316 of 36553 URLs, and *zero* under html/ or fetch/ - both of
    // which nest immediately. Floors rather than exact counts, because the
    // upstream corpus grows.
    // Regression guards for two separate parsing bugs, using floors rather
    // than exact counts because the vendored corpus grows:
    //
    // 1. Walking only the top two levels of the tree saw 7316 of 36553 URLs,
    //    and *zero* under html/ or fetch/ - both of which nest immediately.
    // 2. Ignoring null URLs saw 12310 of 36553; null is the form used by
    //    plain .html tests, about two thirds of the corpus.
    try std.testing.expect(manifest.urlCount() > 30_000);
    try std.testing.expect(manifest.urlCountUnder("html") > 5_000);
    try std.testing.expect(manifest.urlCountUnder("fetch") > 500);
    try std.testing.expect(manifest.urlCountUnder("dom") > 500);

    // A nested test in null form: exercises both fixes at once.
    try std.testing.expectEqualStrings(
        "dom/nodes/Node-appendChild.html",
        manifest.resolveUrlToSource("dom/nodes/Node-appendChild.html").?,
    );
    // A nested test in explicit-URL form.
    try std.testing.expectEqualStrings(
        "dom/abort/AbortSignal.any.js",
        manifest.resolveUrlToSource("dom/abort/AbortSignal.any.html").?,
    );

    // Crashtests (lane crash1): the 60,000-bracket crashtest anim1 fixed,
    // a `-crash` file, and a crashtests/ .any.js that is a testharness test.
    try std.testing.expect(manifest.crashtestCount() > 1_000);
    try std.testing.expect(manifest.isCrashtest("css/css-syntax/crashtests/unclosed-open-brackets.html"));
    try std.testing.expect(manifest.isCrashtest("css/selectors/is-where-error-crash.html"));
    try std.testing.expect(!manifest.isCrashtest("streams/readable-streams/crashtests/garbage-collection.any.js"));
    try std.testing.expect(!manifest.isCrashtest("dom/nodes/Node-appendChild.html"));
}

test "resolveUrlToSource strips leading slash" {
    const allocator = std.testing.allocator;
    var manifest = Manifest.init(allocator);
    defer manifest.deinit();

    // Add a test mapping
    const url = try allocator.dupe(u8, "url/test.any.html");
    const source = try allocator.dupe(u8, "url/test.any.js");
    try manifest.url_to_source.put(url, source);

    // Should resolve with or without leading slash
    try std.testing.expectEqualStrings("url/test.any.js", manifest.resolveUrlToSource("url/test.any.html").?);
    try std.testing.expectEqualStrings("url/test.any.js", manifest.resolveUrlToSource("/url/test.any.html").?);
}

// sourceType: each case is what WPT's own tools/manifest/sourcefile.py
// `SourceFile(tests_root, path, "/").manifest_items()[0]` answered for the
// same path and bytes (Python 3, the fork at a5cf5c506, 2026-12-09).

const harness_page = "<!doctype html><script src=\"/resources/testharness.js\"></script><script>test(() => {});</script>";

test "sourceType: a path WPT reads as a helper, whatever the file holds" {
    const t = std.testing;
    try t.expectEqual(SourceType.support, sourceType("crane/resources/child.html", harness_page));
    try t.expectEqual(SourceType.support, sourceType("crane/support/x.any.js", ""));
    try t.expectEqual(SourceType.support, sourceType("dom/tools/x.html", harness_page));
    try t.expectEqual(SourceType.support, sourceType("common/x.html", harness_page));
    try t.expectEqual(SourceType.support, sourceType("crane/x.html.headers", ""));
    try t.expectEqual(SourceType.support, sourceType("crane/.hidden.html", harness_page));
    try t.expectEqual(SourceType.support, sourceType("crane/META.yml", ""));
    try t.expectEqual(SourceType.support, sourceType("x.html", harness_page)); // the tree's root holds no tests
    try t.expectEqual(SourceType.support, sourceType("css/common/x.html", harness_page));
    // A file NAMED like a helper directory is one too: sourcefile.py checks every part of the path.
    try t.expectEqual(SourceType.support, sourceType("crane/x/resources", ""));
}

test "sourceType: the type flag after the last '-' and the flags after it" {
    const t = std.testing;
    // An automated test named "-manual" is a manual test to WPT: no runner runs it.
    try t.expectEqual(SourceType.manual, sourceType("crane/rt-response-status-manual.html", harness_page));
    try t.expectEqual(SourceType.visual, sourceType("crane/x-visual.html", harness_page));
    try t.expectEqual(SourceType.crashtest, sourceType("crane/x-crash.html", ""));
    try t.expectEqual(SourceType.crashtest, sourceType("crane/crashtests/x.html", ""));
    try t.expectEqual(SourceType.crashtest, sourceType("crane/x-crash.https.html", ""));
    // A crashtests/ script is still a multi-global test (it is not markup).
    try t.expectEqual(SourceType.testharness, sourceType("streams/crashtests/x.any.js", ""));
    try t.expectEqual(SourceType.testharness, sourceType("crane/x.any.js", ""));
    try t.expectEqual(SourceType.testharness, sourceType("crane/ws3-flag.https.any.js", ""));
    try t.expectEqual(SourceType.testharness, sourceType("crane/x.window.js", ""));
    try t.expectEqual(SourceType.testharness, sourceType("crane/x.worker.js", ""));
    try t.expectEqual(SourceType.testharness, sourceType("crane/x.extension.js", ""));
    // "-any" is a type flag, not the multi-global flag; a plain script is a helper.
    try t.expectEqual(SourceType.support, sourceType("crane/x-any.js", ""));
    try t.expectEqual(SourceType.support, sourceType("crane/helper.js", ""));
    try t.expectEqual(SourceType.support, sourceType("crane/x.any.mjs", ""));
    try t.expectEqual(SourceType.wdspec, sourceType("webdriver/tests/x.py", ""));
    try t.expectEqual(SourceType.support, sourceType("webdriver/tests/__init__.py", ""));
    try t.expectEqual(SourceType.support, sourceType("crane/handler.py", ""));
}

test "sourceType: an HTML page is a testharness test when an element loads /resources/testharness.js" {
    const t = std.testing;
    try t.expectEqual(SourceType.testharness, sourceType("crane/a.html", harness_page));
    try t.expectEqual(SourceType.testharness, sourceType("crane/a.htm", "<SCRIPT SRC='/resources/testharness.js'></SCRIPT>"));
    try t.expectEqual(SourceType.testharness, sourceType("crane/a.html", "<title>x</title><script src=/resources/testharness.js></script>"));
    try t.expectEqual(SourceType.testharness, sourceType("crane/a.html", "<script async src=\"/resources/testharness.js\" defer></script>"));
    // The value is compared whole.
    try t.expectEqual(SourceType.support, sourceType("crane/a.html", "<script src=\"/resources/testharness.js?x\"></script>"));
    try t.expectEqual(SourceType.support, sourceType("crane/a.html", "<script src=\"resources/testharness.js\"></script>"));
    // Text that is not markup: a comment, another script's text, an RCDATA element's text.
    try t.expectEqual(SourceType.support, sourceType("crane/a.html", "<!-- <script src=\"/resources/testharness.js\"></script> -->"));
    try t.expectEqual(SourceType.support, sourceType("crane/a.html", "<script>w.document.write('<script src=\"/resources/testharness.js\"><\\/script>')</script>"));
    try t.expectEqual(SourceType.support, sourceType("crane/a.html", "<textarea><script src=\"/resources/testharness.js\"></script></textarea>"));
    // `<!-->` is a whole comment: what follows it is markup.
    try t.expectEqual(SourceType.testharness, sourceType("crane/a.html", "<!--><script src=\"/resources/testharness.js\"></script>"));
    // An SVG script in an HTML page is in the SVG namespace.
    try t.expectEqual(SourceType.support, sourceType("crane/a.html", "<svg><script src=\"/resources/testharness.js\"></script></svg>"));
    try t.expectEqual(SourceType.testharness, sourceType("crane/a.html", "<svg></svg><script src=\"/resources/testharness.js\"></script>"));
    // A popup or iframe helper that loads no harness.
    try t.expectEqual(SourceType.support, sourceType("crane/ck2-websocket-cookie-popup.https.html", "<!doctype html><script src=\"/resources/testdriver.js\"></script>"));
}

test "sourceType: a reftest, a CSS manual test and a CSS visual test by their elements" {
    const t = std.testing;
    try t.expectEqual(SourceType.reftest, sourceType("crane/a.html", "<link rel=match href=a-ref.html>"));
    try t.expectEqual(SourceType.reftest, sourceType("crane/a.html", "<link rel=\"mismatch\" href=\"b.html\">"));
    // No href, no reference.
    try t.expectEqual(SourceType.support, sourceType("crane/a.html", "<link rel=match>"));
    try t.expectEqual(SourceType.manual, sourceType("crane/a.html", "<meta name=flags content=\"dom interact\">"));
    try t.expectEqual(SourceType.visual, sourceType("crane/a.html", "<link rel=help href=\"https://drafts.csswg.org/\">"));
    // A reference file with a spec link is a helper, and testharness wins over a spec link.
    try t.expectEqual(SourceType.support, sourceType("crane/a-ref.html", "<link rel=help href=\"https://drafts.csswg.org/\">"));
    try t.expectEqual(SourceType.support, sourceType("crane/reference/a.html", "<link rel=help href=\"https://drafts.csswg.org/\">"));
    try t.expectEqual(SourceType.testharness, sourceType("crane/a.html", "<link rel=help href=\"https://x/\">" ++ harness_page));
}

test "sourceType: an XML file loads the harness only through an XHTML-namespace script" {
    const t = std.testing;
    const xhtml = "<?xml version=\"1.0\"?><html xmlns=\"http://www.w3.org/1999/xhtml\"><head><script src=\"/resources/testharness.js\"/></head><body/></html>";
    try t.expectEqual(SourceType.testharness, sourceType("crane/a.xhtml", xhtml));
    try t.expectEqual(SourceType.testharness, sourceType("crane/a.xht", xhtml));
    const svg_h = "<?xml version=\"1.0\"?><svg xmlns=\"http://www.w3.org/2000/svg\" xmlns:h=\"http://www.w3.org/1999/xhtml\"><h:script src=\"/resources/testharness.js\"></h:script><script><![CDATA[ test(() => {}, '<x>'); ]]></script></svg>";
    try t.expectEqual(SourceType.testharness, sourceType("crane/a.svg", svg_h));
    // An SVG script is not WPT's harness script (crane/xm1-svg-external.svg).
    const svg = "<?xml version=\"1.0\"?><svg xmlns=\"http://www.w3.org/2000/svg\" xmlns:xlink=\"http://www.w3.org/1999/xlink\"><script xlink:href=\"/resources/testharness.js\"/></svg>";
    try t.expectEqual(SourceType.support, sourceType("crane/a.svg", svg));
    // No namespace, no XHTML script.
    try t.expectEqual(SourceType.support, sourceType("crane/a.xml", "<root><script src=\"/resources/testharness.js\"/></root>"));
    const xml_h = "<?xml version=\"1.0\"?><!DOCTYPE root [<!ENTITY e \"x\">]><root xmlns:h=\"http://www.w3.org/1999/xhtml\"><!-- <h:script> --><h:script src=\"/resources/testharness.js\"></h:script></root>";
    try t.expectEqual(SourceType.testharness, sourceType("crane/a.xml", xml_h));
    // The root element itself is not one of the elements WPT's `.//` query reaches.
    try t.expectEqual(SourceType.support, sourceType("crane/a.xml", "<script xmlns=\"http://www.w3.org/1999/xhtml\" src=\"/resources/testharness.js\"/>"));
    // A file that does not parse has no root: a helper.
    try t.expectEqual(SourceType.support, sourceType("crane/a.xhtml", "<html xmlns=\"http://www.w3.org/1999/xhtml\"><script src=\"/resources/testharness.js\"></script>"));
    try t.expectEqual(SourceType.support, sourceType("crane/a.xhtml", "<html xmlns=\"http://www.w3.org/1999/xhtml\"><body><script src=\"/resources/testharness.js\"></script></html>"));
    try t.expectEqual(SourceType.support, sourceType("crane/a.xml", "<root><p:script xmlns:q=\"http://www.w3.org/1999/xhtml\" src=\"/resources/testharness.js\"/></root>"));
}

test "sourceTypeOfFile: a page that starts with a UTF-16 byte order mark is read as html5lib decodes it" {
    const t = std.testing;
    const page = "<script src=\"/resources/testharness.js\"></script>";
    var be: [2 + 2 * page.len]u8 = undefined;
    var le: [2 + 2 * page.len]u8 = undefined;
    be[0..2].* = .{ 0xFE, 0xFF };
    le[0..2].* = .{ 0xFF, 0xFE };
    for (page, 0..) |c, k| {
        be[2 + 2 * k ..][0..2].* = .{ 0, c };
        le[2 + 2 * k ..][0..2].* = .{ c, 0 };
    }
    try t.expectEqual(SourceType.testharness, try sourceTypeOfFile(t.allocator, "crane/dom1-utf16be-bom-decoded.html", &be));
    try t.expectEqual(SourceType.testharness, try sourceTypeOfFile(t.allocator, "crane/dom1-utf16le-bom-decoded.html", &le));
    // The bytes themselves hold no "<script" (a NUL between every two characters).
    try t.expectEqual(SourceType.support, sourceType("crane/dom1-utf16be-bom-decoded.html", &be));
    try t.expectEqual(SourceType.testharness, try sourceTypeOfFile(t.allocator, "crane/a.html", "\xEF\xBB\xBF" ++ page));
}

test "isWorklistTest: the worklist runs testharness tests and crashtests" {
    const t = std.testing;
    try t.expect(SourceType.testharness.isWorklistTest());
    try t.expect(SourceType.crashtest.isWorklistTest());
    for ([_]SourceType{ .support, .manual, .visual, .reftest, .print_reftest, .wdspec, .test262 }) |other| try t.expect(!other.isWorklistTest());
}
