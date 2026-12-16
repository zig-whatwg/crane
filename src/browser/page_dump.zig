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

/// Dump traversable `id`'s active document as `request` asks. OWNED by
/// `allocator`. error.NoDocument when it has none (closed, or between two
/// documents); the dump's own errors otherwise (html.document_dump.Error:
/// a selector that matches nothing or does not parse).
pub fn dumpTraversable(browser: *Browser, id: u64, allocator: Allocator, request: Request) anyerror!Dump {
    const window = browser.traversableWindow(id) orelse return error.NoDocument;
    const document = try interfaces.Window.get_document(window);
    return document_dump.dump(allocator, document, request);
}
