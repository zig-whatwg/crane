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
