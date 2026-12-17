//! A tab's document dumped by the HTML engine (GitHub #465): what the
//! CLI's `--html-dump` and Crane's MCP server ask of a top-level
//! traversable. The dump itself is the HTML engine's operation
//! (html.document_dump); this only finds the traversable's active
//! document, so no front end reaches DOM internals. On the Browser's
//! thread, between tasks.

const std = @import("std");
const Allocator = std.mem.Allocator;
const interfaces = @import("interfaces");
const html = @import("html");
const Browser = @import("Browser.zig").Browser;

pub const document_dump = html.document_dump;
pub const Format = document_dump.Format;
pub const Request = document_dump.Request;
pub const Dump = document_dump.Dump;
pub const MarkdownOptions = document_dump.MarkdownOptions;

/// The formats the HTML engine provides.
pub const formats = document_dump.formats;

/// Cut `text` at about `max_bytes` as the dump's byte cap does
/// (`--html-dump-max-bytes`): null when it fits, else the cut text with its
/// `[truncated]` line, OWNED by `allocator`. `markdown`: never inside a
/// code fence's opening.
pub fn truncate(allocator: Allocator, text: []const u8, max_bytes: usize, markdown: bool) Allocator.Error!?[]u8 {
    return document_dump.markdown_writer.truncate(allocator, text, max_bytes, markdown);
}

/// Dump traversable `id`'s active document as `request` asks. OWNED by
/// `allocator`. error.NoDocument when it has none (closed, or between two
/// documents); the dump's own errors otherwise (html.document_dump.Error:
/// a selector that matches nothing or does not parse).
pub fn dumpTraversable(browser: *Browser, id: u64, allocator: Allocator, request: Request) anyerror!Dump {
    const window = browser.traversableWindow(id) orelse return error.NoDocument;
    const document = try interfaces.Window.get_document(window);
    return document_dump.dump(allocator, document, request);
}

/// Whether an element of traversable `id`'s active document matches
/// `selector` now (#465's `--wait-selector`, the HTML engine's query).
/// False while it has no document; error.InvalidSelector for a selector
/// that does not parse.
pub fn matchesSelector(browser: *Browser, id: u64, selector: []const u8) anyerror!bool {
    const window = browser.traversableWindow(id) orelse return false;
    const document = try interfaces.Window.get_document(window);
    return document_dump.matches(document, selector);
}

/// Traversable `id`'s page record: its document's crawl signals as one JSON
/// object and a newline (html.document_dump.pageRecord). OWNED by
/// `allocator`; error.NoDocument when it has none.
pub fn pageRecord(browser: *Browser, id: u64, allocator: Allocator) anyerror![]u8 {
    const window = browser.traversableWindow(id) orelse return error.NoDocument;
    const document = try interfaces.Window.get_document(window);
    return document_dump.pageRecord(allocator, document);
}

/// The URL of the Markdown version traversable `id`'s document links to
/// (#465 `--html-markdown-alternate`), or null. OWNED by `allocator`.
pub fn markdownAlternate(browser: *Browser, id: u64, allocator: Allocator) anyerror!?[]u8 {
    const window = browser.traversableWindow(id) orelse return null;
    const document = try interfaces.Window.get_document(window);
    return document_dump.markdownAlternate(allocator, document);
}

/// Traversable `id`'s document's text when it is a text/plain or
/// text/markdown document, else null (html.document_dump.plainText). OWNED
/// by `allocator`.
pub fn plainText(browser: *Browser, id: u64, allocator: Allocator) anyerror!?[]u8 {
    const window = browser.traversableWindow(id) orelse return null;
    const document = try interfaces.Window.get_document(window);
    return document_dump.plainText(allocator, document);
}
