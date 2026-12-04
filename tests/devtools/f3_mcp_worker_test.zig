//! The MCP server's --blockedUrlPattern reaches a page's workers (lane
//! cdpworker1 batch F3b, GH #87; the worker half lane mcp4's F2 left open,
//! [ruling mcp4-21]). chrome-devtools-mcp's Puppeteer sends the rules to every
//! worker target's session (TargetManager #onAttachedToTarget ->
//! #maybeSetupNetworkConditions: Network.enable and
//! Network.emulateNetworkConditionsByRule, then
//! Runtime.runIfWaitingForDebugger - chrome-devtools-mcp 1.13.0's bundle,
//! out/Default/gen/src/third_party/index.js); Chrome applies them to that
//! worker's own requests (tmp/probes/mcp4-workers/result-3.txt).

const std = @import("std");
const testing = std.testing;
const Harness = @import("mcp1_harness.zig").Harness;
const site_mod = @import("f3_worker_site.zig");

test "F3b MCP: --blockedUrlPattern blocks a dedicated worker's fetch of a blocked URL, and its other fetches load" {
    var h: Harness = .{ .options = .{ .blocked_url_patterns = &.{"*://*:*/blocked.json"} } };
    try h.start();
    defer h.stop();
    const site = try site_mod.Site.start(h.gpa.allocator());
    defer site.stop();
    const a = h.arena.allocator();
    var buf: [128]u8 = undefined;
    const nav = try h.tool("navigate_page", try std.fmt.allocPrint(a, "{{\"pageId\":1,\"url\":\"{s}\"}}", .{try site.url(&buf, "/page.html")}));
    try testing.expect(!nav.is_error);

    const function =
        \\async () => {
        \\  const w = new Worker('/dw.js');
        \\  const next = () => new Promise((r) => { w.onmessage = (e) => r(e.data); });
        \\  const got = [await next()];
        \\  w.postMessage('fetch|/blocked.json'); got.push(await next());
        \\  w.postMessage('fetch|/data.json'); got.push(await next());
        \\  return got.join(',');
        \\}
    ;
    const r = try h.tool("evaluate_script", try std.fmt.allocPrint(a, "{{\"pageId\":1,\"function\":{f}}}", .{std.json.fmt(function, .{})}));
    try testing.expectEqualStrings("Script ran on page and returned:\n```json\n\"started,ERR TypeError,status 200\"\n```", r.text);
}
