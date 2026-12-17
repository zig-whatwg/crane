//! Crane's content tools (GitHub #465, [ruling md1-1]): additions to
//! chrome-devtools-mcp's set, in a category of their own ("content", on by
//! default; --no-category-content turns it off). Their definitions are
//! Crane's own (schemas/crane.json), not copied.
//!
//! get_page_markdown: the page - or one element of it, by a take_snapshot
//! uid or a CSS selector - as Markdown, read from the live DOM at the
//! moment of the call. One implementation: the HTML engine's dump
//! (html.document_dump), reached over the MCP server's in-process CDP link
//! by Crane's private Crane._craneDumpDocument (src/devtools/domains/
//! crane_content.zig), the same dump `--html-dump=markdown` prints - mode
//! `content` is the CLI's `fit`, `full` its `raw`.
//!
//! list_page_links ([ruling md1-6]): every link of the page - navigation,
//! headers, footers and hidden menus included, which get_page_markdown's
//! content mode drops - as the same JSON lines `--html-dump=links` prints:
//! the page's crawl signals, then each link with its resolved URL, text,
//! rel, region and whether it is same-origin. The crawl-discovery half of
//! #465: an agent reads content as Markdown and still finds the site's
//! links.
//!
//! How they differ from Chrome DevTools MCP: chrome-devtools-mcp has no tool
//! that returns page content or lists links; its agents read take_snapshot's
//! accessibility tree, or evaluate script. Inspiration (behaviour, never code - its server
//! is AGPL): Lightpanda's `markdown` tool and its documented options, a
//! selector or node scope and a byte cap.

const std = @import("std");
const registry = @import("../tools.zig");
const Context = registry.Context;
const Tool = registry.Tool;
const session_mod = @import("../session.zig");
const Page = session_mod.Page;
const Response = @import("../response.zig").Response;
const elements = @import("../elements.zig");

pub const list = [_]Tool{
    // set_page = false: the answer is the Markdown alone, with no emulation
    // or dialog lines before it; blocked while a dialog holds the page.
    .{ .name = "get_page_markdown", .page_tool = true, .blocked_by_dialog = true, .set_page = false, .crane = true, .run = getPageMarkdown },
    .{ .name = "list_page_links", .page_tool = true, .blocked_by_dialog = true, .set_page = false, .crane = true, .run = listPageLinks },
};

/// maxBytes' default (its definition's): about 25,000 tokens.
pub const default_max_bytes: u64 = 100_000;

fn getPageMarkdown(ctx: *Context, args: std.json.ObjectMap, page: ?*Page, response: *Response) anyerror!void {
    const target = page.?;
    const a = ctx.arena;
    const mode = registry.stringArg(args, "mode") orelse "content";
    const fit = std.mem.eql(u8, mode, "content");
    const max_bytes: u64 = if (registry.numberArg(args, "maxBytes")) |m| @intFromFloat(@max(1, @min(m, 9.0e15))) else default_max_bytes;
    const uid = registry.stringArg(args, "uid");
    const selector = registry.stringArg(args, "selector");
    var backend_node_id: ?i64 = null;
    if (uid) |u| backend_node_id = (try elements.targetByUid(ctx, target, u)).backend_node_id;

    var params: std.Io.Writer.Allocating = .init(a);
    try std.json.Stringify.value(.{
        .format = "markdown",
        .mode = if (fit) "fit" else "raw",
        .maxBytes = max_bytes,
        .backendNodeId = backend_node_id,
        .selector = selector,
        .withFrames = registry.boolArg(args, "includeFrames") orelse false,
    }, .{ .emit_null_optional_fields = false }, &params.writer);

    var answer = try dumpDocument(ctx, target, params.written(), uid, selector);
    defer answer.deinit();
    const result = answer.result() orelse return ctx.fail("No answer from the page.", .{});
    const text = try a.dupe(u8, stringField(result, "text"));
    const fell_back = if (result.object.get("fellBackToRaw")) |v| v == .bool and v.bool else false;
    const truncated = if (result.object.get("truncated")) |v| v == .bool and v.bool else false;

    // The text content: the Markdown, nothing else.
    try response.lines.append(a, text);
    var structured: std.json.ObjectMap = .empty;
    try structured.put(a, "url", .{ .string = try a.dupe(u8, stringField(result, "url")) });
    try structured.put(a, "title", .{ .string = try a.dupe(u8, stringField(result, "title")) });
    try structured.put(a, "bytes", .{ .integer = @intCast(text.len) });
    try structured.put(a, "truncated", .{ .bool = truncated });
    // Fit mode that would have removed most of the page fell back to the
    // whole page (#465), and says so.
    try structured.put(a, "mode", .{ .string = if (fit and !fell_back) "content" else "full" });
    if (fell_back) try structured.put(a, "fellBackToFull", .{ .bool = true });
    response.structured_crane = .{ .object = structured };
}

/// Crane._craneDumpDocument with `params_json`, its error answered as the
/// tool's failure.
fn dumpDocument(ctx: *Context, target: *Page, params_json: []const u8, uid: ?[]const u8, selector: ?[]const u8) !@import("../client.zig").Response {
    var answer = ctx.session.client.call("Crane._craneDumpDocument", params_json, target.session_id, session_mod.command_timeout_ms) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        error.Timeout => return ctx.fail("The page did not answer within {d} ms.", .{session_mod.command_timeout_ms}),
        error.Closed => return ctx.fail("The page is closed.", .{}),
    };
    errdefer answer.deinit();
    if (answer.errorMessage()) |message| {
        if (uid != null and std.mem.eql(u8, message, "No node with given id found"))
            return ctx.fail("Element with uid {s} no longer exists on the page.", .{uid.?});
        if (selector != null and std.mem.eql(u8, message, "No element matches the selector"))
            return ctx.fail("No element matches the selector \"{s}\".", .{selector.?});
        return ctx.fail("{s}", .{message});
    }
    return answer;
}

fn listPageLinks(ctx: *Context, args: std.json.ObjectMap, page: ?*Page, response: *Response) anyerror!void {
    const target = page.?;
    const a = ctx.arena;
    const max_bytes: u64 = if (registry.numberArg(args, "maxBytes")) |m| @intFromFloat(@max(1, @min(m, 9.0e15))) else default_max_bytes;
    var params: std.Io.Writer.Allocating = .init(a);
    try std.json.Stringify.value(.{
        .format = "links",
        .maxBytes = max_bytes,
        .withFrames = registry.boolArg(args, "includeFrames") orelse false,
    }, .{}, &params.writer);
    var answer = try dumpDocument(ctx, target, params.written(), null, null);
    defer answer.deinit();
    const result = answer.result() orelse return ctx.fail("No answer from the page.", .{});
    const text = try a.dupe(u8, stringField(result, "text"));
    const truncated = if (result.object.get("truncated")) |v| v == .bool and v.bool else false;
    try response.lines.append(a, text);

    // structuredContent: the page record's signals, and the links as objects.
    var structured: std.json.ObjectMap = .empty;
    var links: std.json.Array = .init(a);
    var lines = std.mem.splitScalar(u8, text, '\n');
    while (lines.next()) |line| {
        if (line.len == 0 or line[0] != '{') continue;
        var record = std.json.parseFromSliceLeaky(std.json.Value, a, line, .{}) catch continue;
        if (record != .object) continue;
        const kind = record.object.get("kind") orelse continue;
        if (kind != .string) continue;
        if (std.mem.eql(u8, kind.string, "page")) {
            for ([_][]const u8{ "url", "status", "canonical", "robots", "x_robots_tag", "lang" }) |key| {
                if (record.object.get(key)) |v| try structured.put(a, key, v);
            }
        } else if (std.mem.eql(u8, kind.string, "link")) {
            _ = record.object.orderedRemove("kind");
            try links.append(record);
        }
    }
    if (structured.get("url") == null) try structured.put(a, "url", .{ .string = try a.dupe(u8, stringField(result, "url")) });
    if (structured.get("status") == null) try structured.put(a, "status", .{ .integer = 0 });
    if (structured.get("robots") == null) try structured.put(a, "robots", .{ .array = .init(a) });
    try structured.put(a, "links", .{ .array = links });
    try structured.put(a, "truncated", .{ .bool = truncated });
    response.structured_crane = .{ .object = structured };
}

fn stringField(object: std.json.Value, key: []const u8) []const u8 {
    if (object != .object) return "";
    const v = object.object.get(key) orelse return "";
    return if (v == .string) v.string else "";
}
