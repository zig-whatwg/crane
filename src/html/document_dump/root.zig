//! The HTML engine's document dumps (GitHub #465): "dump in format X", the
//! operation the CLI (`--html-dump`), the C API and Crane's MCP server ask
//! of the HTML engine, never reaching DOM internals themselves. When the
//! HTML engine becomes pluggable (0.4) each engine provides the formats it
//! supports - `formats` here - and the `--html-` flags pass through to it.
//!
//! - `html`: the serialized DOM, as Chrome's `--dump-dom` prints it
//!   (`document.documentElement.outerHTML`, HTML 13.3's fragment
//!   serialization of the node itself).
//! - `markdown`: Markdown built from the flat tree (markdown.zig); no HTML
//!   serialization runs on that path.
//! - `links`: every link of the page as JSON lines after one record of the
//!   page's crawl signals (links.zig), from the whole flat tree whatever
//!   fit mode drops.
//!
//! A dump names its subtree by a CSS selector (the first match) or by a
//! node, and may be capped in bytes: a soft cap, cut at a line end or a
//! UTF-8 boundary, never on a code fence's opening, then a `[truncated]`
//! line (markdown_writer.truncate).

const std = @import("std");
const Allocator = std.mem.Allocator;
const runtime = @import("runtime");
const interfaces = @import("interfaces");

pub const markdown = @import("markdown.zig");
pub const links = @import("links.zig");
pub const markdown_writer = @import("markdown_writer.zig");
pub const MarkdownOptions = markdown.Options;

pub const Format = enum { html, markdown, links };

/// The formats this HTML engine provides.
pub const formats = [_]Format{ .html, .markdown, .links };

pub const Request = struct {
    format: Format,
    /// Dump this node's subtree instead of the document.
    root: ?*runtime.Instance = null,
    /// Dump the first element this selector matches (after `root`, when
    /// both are given, the selector is matched within it).
    selector: ?[]const u8 = null,
    /// A soft cap on the output's bytes.
    max_bytes: ?usize = null,
    markdown: MarkdownOptions = .{},
    /// `--html-with-frames`: each frame's document inline (Markdown), its
    /// links too (links).
    with_frames: bool = false,
};

pub const Dump = struct {
    /// OWNED by the allocator `dump` took.
    text: []u8,
    truncated: bool = false,
    /// Fit mode fell back to raw for this page (markdown.Output).
    fell_back_to_raw: bool = false,

    pub fn deinit(self: *Dump, allocator: Allocator) void {
        allocator.free(self.text);
        self.* = undefined;
    }
};

pub const Error = error{
    /// The selector matched nothing (#465: "fail if nothing matches").
    NoMatch,
    /// The selector does not parse (DOM's "scope-match a selectors string"
    /// throws a SyntaxError).
    InvalidSelector,
    /// The root is not a node of a document.
    NoDocument,
} || Allocator.Error;

/// Dump `document` (or the subtree `request` names) in `request.format`.
/// On the document's event loop thread, between tasks: nothing here runs
/// script.
pub fn dump(allocator: Allocator, document: *runtime.Instance, request: Request) anyerror!Dump {
    var root = request.root orelse document;
    if (request.selector) |selector| {
        var selectors = try runtime.DOMString.initDupe(root.ctx.allocator, selector);
        defer selectors.deinit(root.ctx.allocator);
        const found = interfaces.ParentNode.call_querySelector(root, selectors) catch |err| switch (err) {
            error.OutOfMemory => return error.OutOfMemory,
            else => return error.InvalidSelector,
        };
        root = found orelse return error.NoMatch;
    }
    const owner = if (root == document) document else (try interfaces.Node.get_ownerDocument(root)) orelse return error.NoDocument;
    var result: Dump = switch (request.format) {
        .html => .{ .text = try serialized(allocator, document, root) },
        .markdown => blk: {
            var options = request.markdown;
            options.with_frames = request.with_frames;
            const output = try markdown.write(allocator, owner, root, options);
            break :blk .{ .text = output.text, .fell_back_to_raw = output.fell_back_to_raw };
        },
        .links => .{ .text = try links.write(allocator, owner, root, .{ .with_frames = request.with_frames }) },
    };
    errdefer allocator.free(result.text);
    if (request.max_bytes) |max| {
        if (try markdown_writer.truncate(allocator, result.text, max, request.format == .markdown)) |cut| {
            allocator.free(result.text);
            result.text = cut;
            result.truncated = true;
        }
    }
    return result;
}

/// Whether an element of `document` matches `selector` now (#465's
/// `--wait-selector`): DOM's querySelector on the document, as the dump's
/// own selector is found. error.InvalidSelector for one that does not
/// parse. Runs no script.
pub fn matches(document: *runtime.Instance, selector: []const u8) Error!bool {
    var selectors = try runtime.DOMString.initDupe(document.ctx.allocator, selector);
    defer selectors.deinit(document.ctx.allocator);
    const found = interfaces.ParentNode.call_querySelector(document, selectors) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        else => return error.InvalidSelector,
    };
    return found != null;
}

/// The page's crawl signals - the links dump's page record (links.zig), one
/// JSON object and a newline - which a run of several pages with `--json`
/// gives every page, whatever its formats. OWNED by `allocator`.
pub fn pageRecord(allocator: Allocator, document: *runtime.Instance) ![]u8 {
    return links.pageRecord(allocator, document);
}

/// The URL of the Markdown version `document` links to (links.zig
/// markdownAlternate), or null. OWNED by `allocator`.
pub fn markdownAlternate(allocator: Allocator, document: *runtime.Instance) !?[]u8 {
    return links.markdownAlternate(allocator, document);
}

/// A text/plain or text/markdown document's text, as served (HTML "load a
/// text document": the body's one `pre` holds it; text/markdown is a text
/// document in Crane, GitHub #527) - what `--html-markdown-negotiate` and
/// `--html-markdown-alternate` print for Markdown the server sent as either.
/// Null for a document of any other type. OWNED by `allocator`.
pub fn plainText(allocator: Allocator, document: *runtime.Instance) !?[]u8 {
    var content_type = try interfaces.Document.get_contentType(document);
    defer content_type.deinit(document.ctx.allocator);
    const type_essence = content_type.asSlice();
    if (!std.ascii.eqlIgnoreCase(type_essence, "text/plain") and !std.ascii.eqlIgnoreCase(type_essence, "text/markdown")) return null;
    const body = (try interfaces.Document.get_body(document)) orelse return try allocator.dupe(u8, "");
    var text = (try interfaces.Node.get_textContent(body)) orelse return try allocator.dupe(u8, "");
    defer text.deinit(document.ctx.allocator);
    return try allocator.dupe(u8, text.asSlice());
}

/// `root`'s markup, the node itself included, then a newline - the
/// document's root element for the document (Chrome's --dump-dom prints
/// `document.documentElement.outerHTML`). OWNED.
fn serialized(allocator: Allocator, document: *runtime.Instance, root: *runtime.Instance) ![]u8 {
    const node = if (root == document) (try interfaces.Document.get_documentElement(document)) orelse return allocator.dupe(u8, "") else root;
    var markup = try @import("../serialization.zig").outer(node);
    defer markup.deinit(node.ctx.allocator);
    const text = markup.asSlice();
    const out = try allocator.alloc(u8, text.len + 1);
    @memcpy(out[0..text.len], text);
    out[text.len] = '\n';
    return out;
}

test {
    _ = markdown_writer;
    _ = @import("fit_scoring.zig");
}

// #465 "Done when": "No HTML serialization runs on the Markdown path, and a
// test proves it: the serializer is never entered" - proved from the source
// ([ruling md1-9] Q4: no test-only counter in serialization.zig). The
// serializer is src/html/serialization.zig, reached from script only through
// innerHTML, outerHTML, getHTML and XMLSerializer. The Markdown path is
// `dump`'s markdown arm and the files it reaches: none imports the
// serializer, none names a member that serializes, each imports only the
// others and the shared modules, and the one function it calls in another
// file of this module (focus.zig contentDocumentOf) serializes nothing.
test "the Markdown path never enters the HTML serializer: its sources import only each other and name no serializing member" {
    const Source = struct { name: []const u8, text: []const u8 };
    const path = [_]Source{
        .{ .name = "markdown.zig", .text = @embedFile("markdown.zig") },
        .{ .name = "markdown_writer.zig", .text = @embedFile("markdown_writer.zig") },
        .{ .name = "fit_scoring.zig", .text = @embedFile("fit_scoring.zig") },
        .{ .name = "flat_tree.zig", .text = @embedFile("flat_tree.zig") },
    };
    const forbidden = [_][]const u8{ "serialization", "outerHTML", "innerHTML", "getHTML", "XMLSerializer", "serializeToString" };
    const files_allowed = [_][]const u8{ "markdown_writer.zig", "fit_scoring.zig", "flat_tree.zig", "../focus.zig" };
    const modules_allowed = [_][]const u8{ "std", "runtime", "interfaces", "dom" };
    for (path) |source| {
        for (forbidden) |name| {
            if (std.mem.indexOf(u8, source.text, name) != null) {
                std.debug.print("{s} names {s}\n", .{ source.name, name });
                return error.SerializerOnTheMarkdownPath;
            }
        }
        var rest = source.text;
        while (std.mem.indexOf(u8, rest, "@import(\"")) |at| {
            rest = rest[at + "@import(\"".len ..];
            const target = rest[0 .. std.mem.indexOfScalar(u8, rest, '"') orelse return error.Unterminated];
            const allowed = for (files_allowed ++ modules_allowed) |a| {
                if (std.mem.eql(u8, a, target)) break true;
            } else false;
            if (!allowed) {
                std.debug.print("{s} imports {s}\n", .{ source.name, target });
                return error.UnexpectedImport;
            }
        }
    }
    // focus.zig: markdown.zig calls contentDocumentOf and nothing else of it.
    const markdown_text = @embedFile("markdown.zig");
    var uses = std.mem.splitSequence(u8, markdown_text, "focus.");
    _ = uses.next();
    while (uses.next()) |after| try std.testing.expect(std.mem.startsWith(u8, after, "contentDocumentOf(") or std.mem.startsWith(u8, after, "zig\")"));
    const focus_text = @embedFile("../focus.zig");
    const start = std.mem.indexOf(u8, focus_text, "pub fn contentDocumentOf(") orelse return error.NoContentDocumentOf;
    const body = focus_text[start .. start + (std.mem.indexOf(u8, focus_text[start..], "\n}\n") orelse return error.Unterminated)];
    for (forbidden) |name| try std.testing.expect(std.mem.indexOf(u8, body, name) == null);
    try std.testing.expect(std.mem.indexOf(u8, body, "@import") == null);
    // `dump`'s markdown arm calls markdown.write, never `serialized`.
    const root_text = @embedFile("root.zig");
    const arm_start = std.mem.indexOf(u8, root_text, ".markdown => blk: {") orelse return error.NoMarkdownArm;
    const arm_end = arm_start + (std.mem.indexOf(u8, root_text[arm_start..], ".links =>") orelse return error.NoLinksArm);
    const arm = root_text[arm_start..arm_end];
    try std.testing.expect(std.mem.indexOf(u8, arm, "markdown.write(") != null);
    try std.testing.expect(std.mem.indexOf(u8, arm, "serialized(") == null);
}
