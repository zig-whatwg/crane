//! A tool call's answer, assembled as chrome-devtools-mcp's McpResponse
//! formats it (src/McpResponse.ts `format`, chrome-devtools-mcp-v1.13.0): the
//! tool's own lines, then the sections the tool asked for, in McpResponse's
//! order - the selected page's open dialog, then the pages - joined by
//! newlines into one text item (images after it). An error the tool raises
//! is the error's message alone, with `isError` (ToolHandler's errorResult).

const std = @import("std");
const Allocator = std.mem.Allocator;
const protocol = @import("protocol.zig");
const text_util = @import("text.zig");
const session_mod = @import("session.zig");
const Session = session_mod.Session;
const Page = session_mod.Page;

pub const Response = struct {
    arena: Allocator,
    lines: std.ArrayList([]const u8) = .empty,
    /// McpResponse.setIncludePages.
    include_pages: bool = false,
    /// The page the tool ran on (McpResponse.setPage): its dialog is shown.
    page: ?*Page = null,
    images: std.ArrayList(protocol.Content) = .empty,
    /// McpResponse.setError: the answer is an error result.
    is_error: bool = false,
    /// McpResponse.setError's message: the answer's last line is
    /// "Error: <message>", after every section.
    error_message: ?[]const u8 = null,
    /// attachWaitForResult: what the action led to.
    wait_result: ?WaitResult = null,
    /// The sections McpResponse.handle computes, in format's order after
    /// the pages: the page's snapshot (includeSnapshot: its text, each line
    /// ending in a newline), the attached request's and message's detailed
    /// text, then the request list's and the console list's lines.
    snapshot: ?[]const u8 = null,
    /// includeSnapshot with a filePath: the file it went to, said in the
    /// snapshot's place ("Saved snapshot to <file>.").
    snapshot_file: ?[]const u8 = null,
    detailed_network: ?[]const u8 = null,
    detailed_console: ?[]const u8 = null,
    network_list: ?[]const []const u8 = null,
    console_list: ?[]const []const u8 = null,
    /// McpResponse.setListThirdPartyDeveloperTools: the tool asks for the
    /// page's third-party developer tools (list_3p_developer_tools, and
    /// list_pages, select_page, close_page, new_page and navigate_page in
    /// chrome-devtools-mcp v1.13.0 src/tools/pages.ts at b1e35e3ab).
    list_third_party_tools: bool = false,
    /// McpResponse's #page: the page a page-scoped tool was routed to
    /// (ToolHandler's `response.setPage(page)`, the page-scoped path only).
    /// `page` above also names the selected page for a browser-wide tool
    /// that shows the pages; this does not.
    routed_page: ?*Page = null,
    /// #handleThirdPartyDeveloperTools's groups, formatted: computed by the
    /// dispatcher when the category is on, the tool asked and there is a
    /// routed page (src/McpResponse.ts).
    third_party_tools: ?[]const []const u8 = null,
    /// McpResponse.attachWebAuthnAuthenticator: WebAuthnFormatter's text
    /// (configure_webauthn), after the lists.
    webauthn: ?[]const u8 = null,

    /// The heap snapshot tools' section (McpResponse.format's
    /// #heapSnapshotOptions block, "## Heap Snapshot Data" and what
    /// follows it): after the snapshot, before the attached request.
    heap: ?[]const []const u8 = null,
    /// Its structuredContent members, in format's order (heapSnapshot,
    /// pagination, heapSnapshotAggregates, heapSnapshotNodes, ...).
    heap_json: ?[]const Member = null,

    /// get_css_styles' section (McpResponse.format's #cssStylesData): its
    /// pagination lines and the formatter's text, after webauthn.
    css: ?[]const []const u8 = null,

    // structuredContent's members for the sections above, set where their
    // text is (--experimentalStructuredContent; lane mcp4 batch E1):
    // McpResponse.format's `structuredContent.<member> = ...` and the
    // formatters' toJSON / toJSONDetailed.
    /// snapshot: SnapshotFormatter.toJSON's tree.
    snapshot_json: ?std.json.Value = null,
    /// networkRequest: NetworkFormatter.toJSONDetailed.
    network_detail_json: ?std.json.Value = null,
    /// consoleMessage: ConsoleFormatter.toJSONDetailed.
    console_detail_json: ?std.json.Value = null,
    /// thirdPartyDeveloperTools: the discovered groups.
    third_party_json: ?std.json.Value = null,
    /// networkRequests (each NetworkFormatter.toJSON) and its pagination.
    network_list_json: ?std.json.Value = null,
    network_pagination_json: ?std.json.Value = null,
    /// consoleMessages (each ConsoleFormatter.toJSON) and its pagination.
    console_list_json: ?std.json.Value = null,
    console_pagination_json: ?std.json.Value = null,
    /// webauthnAuthenticator: WebAuthnFormatter.toJSON.
    webauthn_json: ?std.json.Value = null,
    /// matchedStyles: CssFormatter.toJSON, and its pagination when paged.
    css_json: ?std.json.Value = null,
    css_pagination_json: ?std.json.Value = null,
    /// A Crane tool's structuredContent (its definition's outputSchema, in
    /// schemas/crane.json): always sent, whatever
    /// --experimentalStructuredContent says - MCP 2025-06-18 has a tool that
    /// declares an outputSchema return conforming structuredContent. Chrome's
    /// tools never set it (GitHub #465, [ruling md1-2]).
    structured_crane: ?std.json.Value = null,

    /// A structuredContent member: its name and value.
    pub const Member = struct {
        name: []const u8,
        value: std.json.Value,
    };

    pub const WaitResult = struct {
        /// The URL after the action, when the page navigated.
        navigated_to_url: ?[]const u8 = null,
        /// Pages the action opened (popups), by MCP page.
        opened_pages: []const *Page = &.{},
    };

    pub fn init(arena: Allocator) Response {
        return .{ .arena = arena };
    }

    /// McpResponse.appendResponseLine.
    pub fn line(self: *Response, comptime format: []const u8, args: anytype) !void {
        try self.lines.append(self.arena, try std.fmt.allocPrint(self.arena, format, args));
    }

    /// The tool result (McpResponse.handle + format, the sections batch 1
    /// tools use).
    pub fn finish(self: *Response, session: *Session) !protocol.ToolResult {
        var out: std.ArrayList([]const u8) = .empty;
        const any_opened = if (self.wait_result) |r| r.opened_pages.len > 0 else false;
        if (self.include_pages or any_opened) {
            session.snapshot();
            session.refreshTitles();
        }
        if (self.include_pages) {
            if (self.page == null or self.page.?.closed) self.page = session.selected;
        }
        try out.appendSlice(self.arena, self.lines.items);
        if (self.wait_result) |result| {
            if (result.navigated_to_url) |url| try out.append(self.arena, try std.fmt.allocPrint(self.arena, "Page navigated to {s}.", .{url}));
            var opened: std.ArrayList(*Page) = .empty;
            for (result.opened_pages) |p| if (!p.closed) try opened.append(self.arena, p);
            if (opened.items.len > 0) {
                try out.append(self.arena, "## Opened pages");
                for (opened.items) |p| try out.append(self.arena, try pageLabel(self.arena, p));
            }
        }
        // The page's emulation, in McpResponse's order.
        if (self.page) |page| try emulationLines(self.arena, &page.emulation, &out);
        if (self.page) |page| if (!page.closed) if (page.dialog) |dialog| {
            const default_value = if (std.mem.eql(u8, dialog.type, "prompt"))
                try std.fmt.allocPrint(self.arena, " (default value: \"{s}\")", .{dialog.default_prompt})
            else
                "";
            try out.append(self.arena, try std.fmt.allocPrint(self.arena, "# Open dialog\n{s}: {s}{s}.\nCall handle_dialog to handle it before continuing.", .{ dialog.type, dialog.message, default_value }));
        };
        if (self.include_pages) try self.pagesSection(session, &out);
        if (self.snapshot_file) |file| {
            try out.append(self.arena, try std.fmt.allocPrint(self.arena, "Saved snapshot to {s}.", .{file}));
        } else if (self.snapshot) |text| {
            try out.append(self.arena, "## Latest page snapshot");
            try out.append(self.arena, text);
        }
        if (self.heap) |section| try out.appendSlice(self.arena, section);
        if (self.detailed_network) |text| try out.append(self.arena, text);
        if (self.detailed_console) |text| try out.append(self.arena, text);
        // McpResponse.format: the third-party developer tools after the
        // attached request and message (and extensions, which Crane has
        // none of), before the lists.
        if (self.third_party_tools) |section| try out.appendSlice(self.arena, section);
        if (self.network_list) |section| try out.appendSlice(self.arena, section);
        if (self.console_list) |section| try out.appendSlice(self.arena, section);
        if (self.webauthn) |text| try out.append(self.arena, text);
        if (self.css) |section| try out.appendSlice(self.arena, section);
        if (self.error_message) |message| try out.append(self.arena, try std.fmt.allocPrint(self.arena, "Error: {s}", .{message}));
        const text = try std.mem.join(self.arena, "\n", out.items);
        var content: std.ArrayList(protocol.Content) = .empty;
        try content.append(self.arena, .{ .text = text });
        try content.appendSlice(self.arena, self.images.items);
        var result: protocol.ToolResult = .{ .content = content.items, .is_error = self.is_error or self.error_message != null };
        if (session.experimental_structured_content) {
            // SlimMcpResponse: its text content item (`structuredContent:
            // text`, the `{type: 'text', text}` object); McpResponse: its
            // object.
            result.structured = if (session.slim) blk: {
                var item: std.json.ObjectMap = .empty;
                try item.put(self.arena, "type", .{ .string = "text" });
                try item.put(self.arena, "text", .{ .string = text });
                break :blk .{ .object = item };
            } else try self.structuredContent(session);
        }
        if (self.structured_crane) |value| result.structured = value;
        return result;
    }

    /// McpResponse.format's structuredContent (src/McpResponse.ts at
    /// chrome-devtools-mcp-v1.13.0, Copyright 2025 Google LLC, Apache-2.0;
    /// THIRD_PARTY_NOTICES.md), its members in format's order - the
    /// sections `finish` wrote the text of.
    fn structuredContent(self: *Response, session: *Session) !std.json.Value {
        const a = self.arena;
        var o: std.json.ObjectMap = .empty;
        if (self.lines.items.len > 0) try o.put(a, "message", .{ .string = try std.mem.join(a, "\n", self.lines.items) });
        if (self.wait_result) |result| {
            if (result.navigated_to_url) |url| try o.put(a, "navigatedToUrl", .{ .string = url });
            var opened: std.json.Array = .init(a);
            for (result.opened_pages) |p| if (!p.closed) try opened.append(try structuredPage(a, session, p));
            if (opened.items.len > 0) try o.put(a, "openedPages", .{ .array = opened });
        }
        if (self.page) |page| {
            const e = &page.emulation;
            if (e.network_conditions) |nc| {
                try o.put(a, "networkConditions", .{ .string = nc });
                try o.put(a, "navigationTimeout", jsNumber(@floatFromInt(session_mod.Emulation.defaultNavigationTimeoutMs(nc, e.cpu_throttling_rate))));
            }
            if (e.geolocation) |geo| {
                var g: std.json.ObjectMap = .empty;
                try g.put(a, "latitude", jsNumber(geo.latitude));
                try g.put(a, "longitude", jsNumber(geo.longitude));
                try o.put(a, "geolocation", .{ .object = g });
            }
            if (e.viewport) |v| {
                var vp: std.json.ObjectMap = .empty;
                if (v.scale) |scale| try vp.put(a, "deviceScaleFactor", jsNumber(scale));
                try vp.put(a, "isMobile", .{ .bool = v.mobile });
                try vp.put(a, "hasTouch", .{ .bool = v.touch });
                try vp.put(a, "isLandscape", .{ .bool = v.landscape });
                try vp.put(a, "width", .{ .integer = v.width });
                try vp.put(a, "height", .{ .integer = v.height });
                try o.put(a, "viewport", .{ .object = vp });
            }
            if (e.user_agent) |ua| try o.put(a, "userAgent", .{ .string = ua });
            if (e.cpu_throttling_rate > 1) try o.put(a, "cpuThrottlingRate", jsNumber(e.cpu_throttling_rate));
            if (e.color_scheme) |value| try o.put(a, "colorScheme", .{ .string = value });
            if (e.forced_colors) |value| try o.put(a, "forcedColors", .{ .string = value });
            if (e.prefers_contrast) |value| try o.put(a, "prefersContrast", .{ .string = value });
            if (e.prefers_reduced_motion) |value| try o.put(a, "prefersReducedMotion", .{ .string = value });
            if (!page.closed) if (page.dialog) |dialog| {
                var d: std.json.ObjectMap = .empty;
                try d.put(a, "type", .{ .string = dialog.type });
                try d.put(a, "message", .{ .string = dialog.message });
                try d.put(a, "defaultValue", .{ .string = dialog.default_prompt });
                try o.put(a, "dialog", .{ .object = d });
            };
        }
        if (self.include_pages) {
            var pages: std.json.Array = .init(a);
            for (try session.livePages(a)) |p| try pages.append(try structuredPage(a, session, p));
            if (pages.items.len > 0) try o.put(a, "pages", .{ .array = pages });
        }
        if (self.snapshot_file) |file| {
            try o.put(a, "snapshotFilePath", .{ .string = file });
        } else if (self.snapshot_json) |tree| try o.put(a, "snapshot", tree);
        if (self.heap_json) |members| for (members) |m| try o.put(a, m.name, m.value);
        if (self.network_detail_json) |v| try o.put(a, "networkRequest", v);
        if (self.console_detail_json) |v| try o.put(a, "consoleMessage", v);
        if (self.third_party_json) |v| try o.put(a, "thirdPartyDeveloperTools", v);
        if (self.network_list_json) |v| {
            if (self.network_pagination_json) |p| try o.put(a, "pagination", p);
            try o.put(a, "networkRequests", v);
        }
        if (self.console_list_json) |v| {
            if (self.console_pagination_json) |p| try o.put(a, "pagination", p);
            try o.put(a, "consoleMessages", v);
        }
        if (self.webauthn_json) |v| try o.put(a, "webauthnAuthenticator", v);
        if (self.css_json) |v| {
            if (self.css_pagination_json) |p| try o.put(a, "pagination", p);
            try o.put(a, "matchedStyles", v);
        }
        if (self.error_message) |message| try o.put(a, "errorMessage", .{ .string = message });
        return .{ .object = o };
    }

    fn pagesSection(self: *Response, session: *Session, out: *std.ArrayList([]const u8)) !void {
        if (session.selection_fallback) |fallback| {
            const now = if (session.selected) |s| try std.fmt.allocPrint(self.arena, " Page {d} is now selected.", .{s.id}) else "";
            try out.append(self.arena, try std.fmt.allocPrint(self.arena, "Note: the previously selected page {s}.{s}", .{ if (fallback.was_closed) "was closed" else "is no longer listed", now }));
            session.selection_fallback = null;
        }
        const pages = try session.livePages(self.arena);
        if (pages.len == 0) return;
        try out.append(self.arena, "## Pages");
        for (pages) |page| {
            const selected = if (session.selected == page) " [selected]" else "";
            const context_label = if (page.isolated_context) |name| try std.fmt.allocPrint(self.arena, " isolatedContext={s}", .{name}) else "";
            // formatWebAuthnLabel: " webauthn=<protocol>/<transport>".
            const webauthn_label = if (page.webauthn.label()) |l| try std.fmt.allocPrint(self.arena, " webauthn={s}/{s}", .{ l[0], l[1] }) else "";
            try out.append(self.arena, try std.fmt.allocPrint(self.arena, "{s}{s}{s}{s}", .{ try pageLabel(self.arena, page), selected, context_label, webauthn_label }));
        }
    }
};

/// formatPage's text: `<id>: <title> (<url>)`, or `<id>: <url>` with no
/// title - none, or a placeholder (McpPage.getTitle); truncateTitle cuts
/// the title to 50 code units, its "..." included.
/// McpResponse.format's emulation lines for the page: its viewport as
/// JSON.stringify writes McpPage's `{...defaults, ...viewport}` (a scale
/// the text left out is an undefined key, which JSON drops), its user
/// agent, then the media features.
fn emulationLines(arena: Allocator, emulation: *const session_mod.Emulation, out: *std.ArrayList([]const u8)) !void {
    if (emulation.network_conditions) |nc| {
        try out.append(arena, try std.fmt.allocPrint(arena, "Emulating network conditions: {s}", .{nc}));
        try out.append(arena, try std.fmt.allocPrint(arena, "Default navigation timeout set to {d} ms", .{session_mod.Emulation.defaultNavigationTimeoutMs(nc, emulation.cpu_throttling_rate)}));
    }
    if (emulation.geolocation) |geo| {
        try out.append(arena, try std.fmt.allocPrint(arena, "Emulating geolocation: latitude={d}, longitude={d}", .{ geo.latitude, geo.longitude }));
    }
    if (emulation.viewport) |v| {
        const scale = if (v.scale) |s| try std.fmt.allocPrint(arena, "\"deviceScaleFactor\":{d},", .{s}) else "";
        try out.append(arena, try std.fmt.allocPrint(arena, "Emulating viewport: {{{s}\"isMobile\":{},\"hasTouch\":{},\"isLandscape\":{},\"width\":{d},\"height\":{d}}}", .{ scale, v.mobile, v.touch, v.landscape, v.width, v.height }));
    }
    if (emulation.user_agent) |ua| try out.append(arena, try std.fmt.allocPrint(arena, "Emulating user agent: {s}", .{ua}));
    if (emulation.cpu_throttling_rate > 1) try out.append(arena, try std.fmt.allocPrint(arena, "Emulating CPU throttling: {d}x slowdown", .{emulation.cpu_throttling_rate}));
    if (emulation.color_scheme) |value| try out.append(arena, try std.fmt.allocPrint(arena, "Emulating color scheme: {s}", .{value}));
    if (emulation.forced_colors) |value| try out.append(arena, try std.fmt.allocPrint(arena, "Emulating forced-colors: {s}", .{value}));
    if (emulation.prefers_contrast) |value| try out.append(arena, try std.fmt.allocPrint(arena, "Emulating prefers-contrast: {s}", .{value}));
    if (emulation.prefers_reduced_motion) |value| try out.append(arena, try std.fmt.allocPrint(arena, "Emulating prefers-reduced-motion: {s}", .{value}));
}

/// createStructuredPage: `{id, url, title, selected, isolatedContext?,
/// webauthn?}`, the title truncated as the text's is ("" for a
/// placeholder title, McpPage.getTitle).
fn structuredPage(arena: Allocator, session: *Session, page: *Page) !std.json.Value {
    var o: std.json.ObjectMap = .empty;
    try o.put(arena, "id", .{ .integer = page.id });
    try o.put(arena, "url", .{ .string = page.url });
    const title = if (isPlaceholderTitle(page.title, page.url)) "" else page.title;
    try o.put(arena, "title", .{ .string = try text_util.truncateText(arena, title, 50, .{ .include_ellipsis_in_length = true }) });
    try o.put(arena, "selected", .{ .bool = session.selected == page });
    if (page.isolated_context) |name| try o.put(arena, "isolatedContext", .{ .string = name });
    if (page.webauthn.label()) |l| try o.put(arena, "webauthn", .{ .string = try std.fmt.allocPrint(arena, "{s}/{s}", .{ l[0], l[1] }) });
    return .{ .object = o };
}

/// `value` copied into `arena` (stringified and parsed again): for a
/// structuredContent member built over a CDP answer freed before the
/// response is written.
pub fn ownJson(arena: Allocator, value: std.json.Value) !std.json.Value {
    const text = try std.json.Stringify.valueAlloc(arena, value, .{});
    return std.json.parseFromSliceLeaky(std.json.Value, arena, text, .{});
}

/// A JavaScript number as a JSON value: an integer when it is one (as
/// JSON.stringify writes it), else the shortest decimal.
pub fn jsNumber(value: f64) std.json.Value {
    if (value == @floor(value) and @abs(value) < 9007199254740992) return .{ .integer = @intFromFloat(value) };
    return .{ .float = value };
}

pub fn pageLabel(arena: Allocator, page: *const Page) ![]const u8 {
    // The target's title as it is (document.title already collapsed it).
    const title = if (isPlaceholderTitle(page.title, page.url)) "" else page.title;
    if (title.len == 0) return std.fmt.allocPrint(arena, "{d}: {s}", .{ page.id, page.url });
    return std.fmt.allocPrint(arena, "{d}: {s} ({s})", .{ page.id, try text_util.truncateText(arena, title, 50, .{ .include_ellipsis_in_length = true }), page.url });
}

/// isPlaceholderTitle: the URL, or the URL without its http(s):// (and
/// without its trailing slash).
fn isPlaceholderTitle(title: []const u8, url: []const u8) bool {
    if (std.mem.eql(u8, title, url)) return true;
    var without = url;
    if (std.mem.startsWith(u8, without, "http://")) without = without["http://".len..] else if (std.mem.startsWith(u8, without, "https://")) without = without["https://".len..];
    if (std.mem.eql(u8, title, without)) return true;
    if (std.mem.endsWith(u8, without, "/") and std.mem.eql(u8, title, without[0 .. without.len - 1])) return true;
    return false;
}

test "a page's label: title and URL, the title truncated to 50 code units with its ellipsis counted" {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var page: Page = .{ .id = 2, .target_id = &.{}, .session_id = &.{}, .url = @constCast("https://a.test/"), .title = @constCast(""), .browser_context_id = &.{} };
    try std.testing.expectEqualStrings("2: https://a.test/", try pageLabel(arena, &page));
    page.title = @constCast("https://a.test/");
    try std.testing.expectEqualStrings("2: https://a.test/", try pageLabel(arena, &page));
    page.title = @constCast("a.test");
    try std.testing.expectEqualStrings("2: https://a.test/", try pageLabel(arena, &page));
    page.title = @constCast("Hello World");
    try std.testing.expectEqualStrings("2: Hello World (https://a.test/)", try pageLabel(arena, &page));
    const long: [60]u8 = @splat('a');
    const kept: [47]u8 = @splat('a');
    page.title = @constCast(&long);
    try std.testing.expectEqualStrings("2: " ++ kept ++ "... (https://a.test/)", try pageLabel(arena, &page));
}
