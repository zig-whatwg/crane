//! Lane mcpflags1: with --categoryExperimentalThirdParty, a page tool's
//! answer lists the page's third-party developer tools when the tool asks
//! for them, as chrome-devtools-mcp v1.13.0 does: navigate_page (like
//! list_pages, select_page, close_page and new_page) calls
//! response.setListThirdPartyDeveloperTools() (src/tools/pages.ts at
//! b1e35e3ab), and McpResponse prints the "## Third-party developer tools"
//! section when the category is on AND the response has a page
//! (#handleThirdPartyDeveloperTools: `this.#page`, which only
//! ToolHandler's page-scoped path sets - so list_pages, a browser-wide tool,
//! prints none). The differential's "third-party tools" case call 1 is the
//! same check against the reference.

const std = @import("std");
const testing = std.testing;
const Harness = @import("mcp1_harness.zig").Harness;

const page_url =
    "data:text/html,<title>T</title><script>window.addEventListener('devtoolstooldiscovery', (e) => { e.respondWith({name: 'Fixture', description: 'Tools', tools: [{name: 'sum', description: 'Adds', inputSchema: {type: 'object', properties: {}}, execute: () => 1}]}); });</script>";

fn has(text: []const u8, needle: []const u8) bool {
    return std.mem.indexOf(u8, text, needle) != null;
}

test "--categoryExperimentalThirdParty: navigate_page's answer lists the page's third-party developer tools" {
    var h: Harness = .{ .options = .{ .category_experimental_third_party = true } };
    try h.start();
    defer h.stop();
    const r = try h.tool("navigate_page", "{\"pageId\":1,\"url\":\"" ++ page_url ++ "\"}");
    try testing.expect(!r.is_error);
    if (!has(r.text, "## Pages\n1: T (") or !has(r.text, "## Third-party developer tools\nFixture: Tools\nAvailable tools:\nname=\"sum\", description=\"Adds\", inputSchema={\"type\":\"object\",\"properties\":{}}")) {
        std.log.err("navigate_page: {s}", .{r.text});
        return error.TestUnexpectedResult;
    }
    // The section comes after the pages.
    try testing.expect(std.mem.indexOf(u8, r.text, "## Pages").? < std.mem.indexOf(u8, r.text, "## Third-party developer tools").?);
    // list_pages is browser-wide: its response has no page, so no section.
    const l = try h.tool("list_pages", "{}");
    try testing.expect(!has(l.text, "Third-party developer tools"));
    // list_3p_developer_tools answers with the same section.
    const t = try h.tool("list_3p_developer_tools", "{\"pageId\":1}");
    try testing.expect(has(t.text, "## Third-party developer tools\nFixture: Tools\nAvailable tools:"));
}

test "--categoryExperimentalThirdParty: a page with none says so after a navigation" {
    var h: Harness = .{ .options = .{ .category_experimental_third_party = true } };
    try h.start();
    defer h.stop();
    const r = try h.tool("navigate_page", "{\"pageId\":1,\"url\":\"data:text/html,<title>N</title>\"}");
    try testing.expect(has(r.text, "## Third-party developer tools\nNo third-party developer tools available."));
}

test "without --categoryExperimentalThirdParty navigate_page lists no third-party developer tools" {
    var h: Harness = .{};
    try h.start();
    defer h.stop();
    const r = try h.tool("navigate_page", "{\"pageId\":1,\"url\":\"" ++ page_url ++ "\"}");
    try testing.expect(!r.is_error);
    try testing.expect(!has(r.text, "Third-party developer tools"));
}
