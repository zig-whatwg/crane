//! Forced colors mode driven the way an automation client drives it: over CDP
//! (Target.attachToTarget, Page.setDocumentContent, Emulation.setEmulatedMedia,
//! Runtime.evaluate), never by writing the tab's overrides behind the
//! protocol's back. CSS Color Adjustment 1 section 5.1's emulated forced
//! colors theme data, set the way Blink's InspectorEmulationAgent::
//! setEmulatedMedia sets it (third_party/blink/renderer/core/inspector/
//! inspector_emulation_agent.cc at 94dcf5810a): `forced-colors: active` emulates
//! forced colors with the dark palette when the same call's
//! `prefers-color-scheme` is dark, or, with none in the call, when the
//! Browser's own preferred scheme is; `none` turns them off; a call without it
//! gives them back. chromium-bidi's emulation.setForcedColorsModeThemeOverride
//! sends exactly that call (src/bidiMapper/modules/cdp/CdpTarget.ts
//! setEmulatedMedia). The palettes and the other values pinned here are what
//! Chrome 158.0.8127.37 headless answered to the same calls (lane icon2's
//! probe, tmp/plans/icon2-evidence/probe/chat1/out-chrome/cdp.json).
//!
//! Replaces lane forcedcolors1's tests/html/forcedcolors1_cdp_forced_colors_test.zig,
//! which called HostOverrides.setMedia directly.
const std = @import("std");
const give_up = @import("give_up");
const testing = std.testing;
const replay = @import("cdpr_replay.zig");
const cdp = @import("cdp_client.zig");
const browser_mod = @import("browser");
const devtools = @import("devtools");

const BrowserHost = browser_mod.BrowserHost;
const Browser = browser_mod.Browser;
const LeakChecked = replay.LeakChecked;

const Page = struct {
    host: *BrowserHost,
    server: *devtools.Server,
    client: *cdp.Client,
    session: []u8,
    frame: []u8,
    allocator: std.mem.Allocator,

    fn open(allocator: std.mem.Allocator, config: browser_mod.BrowserConfig) !Page {
        const host = try BrowserHost.start(allocator, config);
        errdefer host.stop();
        const tab = try host.createTab(.{});
        allocator.free(try host.navigate(allocator, tab, "about:blank", .{ .wait = .complete, .timeout_ms = give_up.hostCall(give_up.default_ms) }));
        const server = try devtools.Server.start(allocator, .{ .port = 0, .default_host = host });
        errdefer server.stop();
        var path_buf: [96]u8 = undefined;
        const client = try cdp.Client.openWebSocket(allocator, server.port, try std.fmt.bufPrint(&path_buf, "/devtools/browser/{s}", .{server.browser_id.slice()}), null);
        errdefer client.close();
        var targets = try client.call("Target.getTargets", "{}", "");
        defer targets.deinit();
        const infos = cdp.at(targets.value, "result.targetInfos").?.array.items;
        if (infos.len == 0) return error.NoTarget;
        var params_buf: [128]u8 = undefined;
        var attached = try client.call("Target.attachToTarget", try std.fmt.bufPrint(&params_buf, "{{\"targetId\":\"{s}\",\"flatten\":true}}", .{cdp.stringAt(infos[infos.len - 1], "targetId").?}), "");
        defer attached.deinit();
        const session = try allocator.dupe(u8, cdp.stringAt(attached.value, "result.sessionId").?);
        errdefer allocator.free(session);
        var tree = try client.call("Page.getFrameTree", "{}", session);
        defer tree.deinit();
        const frame = try allocator.dupe(u8, cdp.stringAt(tree.value, "result.frameTree.frame.id").?);
        return .{ .host = host, .server = server, .client = client, .session = session, .frame = frame, .allocator = allocator };
    }

    fn close(self: *Page) void {
        self.allocator.free(self.frame);
        self.allocator.free(self.session);
        self.client.close();
        self.server.stop();
        self.host.stop();
    }

    fn call(self: *Page, method: []const u8, params: []const u8) !void {
        var res = try self.client.call(method, params, self.session);
        defer res.deinit();
        if (cdp.at(res.value, "error") != null) {
            std.debug.print("{s} failed: {s}\n", .{ method, params });
            return error.CdpError;
        }
    }

    /// Page.setDocumentContent: the frame's document is opened, written and
    /// closed (Blink's Document::SetContent).
    fn setContent(self: *Page, html: []const u8) !void {
        const params = try std.fmt.allocPrint(self.allocator, "{{\"frameId\":\"{s}\",\"html\":{f}}}", .{ self.frame, std.json.fmt(html, .{}) });
        defer self.allocator.free(params);
        try self.call("Page.setDocumentContent", params);
    }

    fn setFeatures(self: *Page, features_json: []const u8) !void {
        const params = try std.fmt.allocPrint(self.allocator, "{{\"features\":{s}}}", .{features_json});
        defer self.allocator.free(params);
        try self.call("Emulation.setEmulatedMedia", params);
    }

    fn expectEval(self: *Page, expression: []const u8, expected: []const u8) !void {
        const params = try std.fmt.allocPrint(self.allocator, "{{\"expression\":{f},\"returnByValue\":true}}", .{std.json.fmt(expression, .{})});
        defer self.allocator.free(params);
        var res = try self.client.call("Runtime.evaluate", params, self.session);
        defer res.deinit();
        const got = cdp.stringAt(res.value, "result.result.value") orelse {
            std.debug.print("no string result for: {s}\n", .{expression});
            return error.MissingResult;
        };
        if (!std.mem.eql(u8, got, expected)) std.debug.print("eval:\n  expr:     {s}\n  expected: {s}\n  got:      {s}\n", .{ expression, expected, got });
        try testing.expectEqualStrings(expected, got);
    }
};

const forced_active_light =
    \\[{"name":"forced-colors","value":"active"},{"name":"prefers-color-scheme","value":"light"}]
;
const forced_active_dark =
    \\[{"name":"forced-colors","value":"active"},{"name":"prefers-color-scheme","value":"dark"}]
;
const forced_active =
    \\[{"name":"forced-colors","value":"active"}]
;

/// What Chrome's probe read in each state: forced colors, the color schemes,
/// prefers-contrast's matching values, the computed color-scheme, and four
/// system colors' resolved values (CanvasText as color, Canvas as
/// background, LinkText as a link's color, Mark/MarkText on <mark>).
const probe_read =
    \\JSON.stringify([
    \\  matchMedia('(forced-colors: active)').matches,
    \\  matchMedia('(prefers-color-scheme: dark)').matches,
    \\  matchMedia('(prefers-color-scheme: light)').matches,
    \\  ['no-preference', 'more', 'less', 'custom'].filter(v => matchMedia('(prefers-contrast: ' + v + ')').matches),
    \\  getComputedStyle(d).colorScheme,
    \\  getComputedStyle(d).color,
    \\  getComputedStyle(d).backgroundColor,
    \\  getComputedStyle(l).color,
    \\  getComputedStyle(m).color + '/' + getComputedStyle(m).backgroundColor,
    \\])
;
const probe_page =
    \\<!doctype html><div id=d style="color: rgb(0, 128, 0); background-color: rgb(1, 2, 3)">d</div><a id=l href="/x">link</a><mark id=m>m</mark>
;
const unforced_dark_preferred =
    \\[false,true,false,["no-preference"],"normal","rgb(0, 128, 0)","rgb(1, 2, 3)","rgb(0, 0, 238)","rgb(0, 0, 0)/rgb(255, 255, 0)"]
;
const unforced_light_preferred =
    \\[false,false,true,["no-preference"],"normal","rgb(0, 128, 0)","rgb(1, 2, 3)","rgb(0, 0, 238)","rgb(0, 0, 0)/rgb(255, 255, 0)"]
;
const forced_dark_palette =
    \\[true,true,false,["no-preference"],"light dark","rgb(255, 255, 255)","rgb(0, 0, 0)","rgb(255, 255, 0)","rgb(0, 0, 0)/rgb(255, 255, 0)"]
;
const forced_light_palette =
    \\[true,false,true,["no-preference"],"light dark","rgb(0, 0, 0)","rgb(255, 255, 255)","rgb(0, 0, 159)","rgb(0, 0, 0)/rgb(255, 255, 0)"]
;

test "forced-colors active with no prefers-color-scheme in the call takes the Browser's preferred scheme's palette, as Blink's EmulateForcedColors" {
    var gpa = LeakChecked.init;
    defer testing.expectEqual(.ok, gpa.deinit()) catch {};
    const allocator = gpa.allocator();

    // A Browser whose embedder prefers dark (Chrome's probe ran on a Mac in
    // Dark mode).
    var page = try Page.open(allocator, .{ .preferences = .{ .color_scheme = .dark } });
    defer page.close();
    try page.setContent(probe_page);
    try page.expectEval(probe_read, unforced_dark_preferred);

    try page.setFeatures(forced_active);
    try page.expectEval(probe_read, forced_dark_palette);
    try page.setFeatures(forced_active_light);
    try page.expectEval(probe_read, forced_light_palette);
    try page.setFeatures(forced_active_dark);
    try page.expectEval(probe_read, forced_dark_palette);
    // prefers-color-scheme alone emulates no forced colors.
    try page.setFeatures(
        \\[{"name":"prefers-color-scheme","value":"light"}]
    );
    try page.expectEval(probe_read, unforced_light_preferred);
    // `none` turns them off; a call without forced-colors gives them back.
    try page.setFeatures(forced_active);
    try page.setFeatures(
        \\[{"name":"forced-colors","value":"none"}]
    );
    try page.expectEval(probe_read, unforced_dark_preferred);
    try page.setFeatures(forced_active);
    try page.setFeatures("[]");
    try page.expectEval(probe_read, unforced_dark_preferred);
}

test "forced-colors active in a Browser that prefers light takes the light palette" {
    var gpa = LeakChecked.init;
    defer testing.expectEqual(.ok, gpa.deinit()) catch {};
    const allocator = gpa.allocator();

    var page = try Page.open(allocator, .{});
    defer page.close();
    try page.setContent(probe_page);
    try page.expectEval(probe_read, unforced_light_preferred);
    try page.setFeatures(forced_active);
    try page.expectEval(probe_read, forced_light_palette);
    try page.setFeatures(forced_active_dark);
    try page.expectEval(probe_read, forced_dark_palette);
    try page.setFeatures("[]");
    try page.expectEval(probe_read, unforced_light_preferred);
}

test "emulated forced colors: the cascade's overrides, getComputedStyle against computedStyleMap, opting out, and clearing" {
    var gpa = LeakChecked.init;
    defer testing.expectEqual(.ok, gpa.deinit()) catch {};
    const allocator = gpa.allocator();

    var page = try Page.open(allocator, .{});
    defer page.close();
    try page.setContent(
        \\<!doctype html>
        \\<style>
        \\  body { color: rgb(255, 0, 0); }
        \\  #box {
        \\    color: rgb(0, 128, 0);
        \\    background-color: rgba(114, 173, 218, 0.3);
        \\    border: 2px solid rgb(0, 128, 0);
        \\    outline: 1px solid rgb(0, 128, 0);
        \\    box-shadow: 2px 2px rgb(128, 0, 128);
        \\    text-shadow: 1px 1px rgb(255, 165, 0);
        \\    background-image: linear-gradient(red, yellow);
        \\    color-scheme: dark;
        \\    accent-color: rgb(0, 128, 0);
        \\    scrollbar-color: rgb(0, 128, 0) rgb(255, 0, 0);
        \\    font-variant-emoji: unicode;
        \\  }
        \\  #optout {
        \\    forced-color-adjust: none;
        \\    color: rgb(0, 128, 0);
        \\    background-color: rgb(128, 0, 128);
        \\    color-scheme: light;
        \\    accent-color: rgb(0, 128, 0);
        \\  }
        \\  #withurl {
        \\    background-image: url("https://example.test/bg.png");
        \\    accent-color: CanvasText;
        \\    font-variant-emoji: emoji;
        \\  }
        \\  #mk { color: orange; background-color: purple; }
        \\  #lnk { color: red; }
        \\  @media (forced-colors: active) {
        \\    #mq_auto { color: rgb(0, 0, 255); }
        \\    #mq_none { color: rgb(0, 128, 0); background-color: rgb(0, 0, 255); forced-color-adjust: none; }
        \\  }
        \\</style>
        \\<body>
        \\  <div id="box"></div>
        \\  <div id="optout"></div>
        \\  <div id="withurl"></div>
        \\  <mark id="mk">hi</mark>
        \\  <a id="lnk" href="https://example.test"><em id="lnk_em">go</em></a>
        \\  <p id="mq_auto"></p>
        \\  <p id="mq_none"></p>
        \\</body>
    );

    const box_read =
        \\[
        \\  matchMedia('(forced-colors: active)').matches,
        \\  getComputedStyle(box).color,
        \\  getComputedStyle(box).backgroundColor,
        \\  getComputedStyle(box).accentColor,
        \\  getComputedStyle(box).colorScheme,
        \\].join('|')
    ;
    // Not forced: the author's styles.
    try page.expectEval(
        \\[
        \\  matchMedia('(forced-colors: active)').matches,
        \\  getComputedStyle(box).color,
        \\  getComputedStyle(box).backgroundColor,
        \\  getComputedStyle(box).boxShadow !== 'none',
        \\  getComputedStyle(box).backgroundImage !== 'none',
        \\  getComputedStyle(box).colorScheme,
        \\  getComputedStyle(box).accentColor,
        \\  getComputedStyle(box).scrollbarColor,
        \\  getComputedStyle(box).fontVariantEmoji,
        \\].join('|')
    , "false|rgb(0, 128, 0)|rgba(114, 173, 218, 0.3)|true|true|dark|rgb(0, 128, 0)|rgb(0, 128, 0) rgb(255, 0, 0)|unicode");

    // Forced, light: getComputedStyle answers the forced palette while
    // computedStyleMap keeps the computed colors (WPT forced-colors-mode-40, -41).
    try page.setFeatures(forced_active_light);
    try page.expectEval(
        \\[
        \\  matchMedia('(forced-colors: active)').matches,
        \\  getComputedStyle(box).color,
        \\  box.computedStyleMap().get('color').toString(),
        \\  getComputedStyle(box).backgroundColor,
        \\  box.computedStyleMap().get('background-color').toString(),
        \\  getComputedStyle(box).borderTopColor,
        \\  getComputedStyle(box).outlineColor,
        \\  getComputedStyle(box).boxShadow,
        \\  getComputedStyle(box).textShadow,
        \\  getComputedStyle(box).backgroundImage,
        \\  getComputedStyle(box).colorScheme,
        \\  getComputedStyle(box).accentColor,
        \\  getComputedStyle(box).scrollbarColor,
        \\  getComputedStyle(box).fontVariantEmoji,
        \\].join('|')
    , "true|rgb(0, 0, 0)|rgb(0, 128, 0)|rgba(255, 255, 255, 0.3)|rgba(114, 173, 218, 0.3)|rgb(0, 0, 0)|rgb(0, 0, 0)|none|none|none|light dark|auto|auto|text");
    // Opting out, url() kept, <mark>, <a><em>, and @media (forced-colors: active).
    try page.expectEval(
        \\[
        \\  getComputedStyle(optout).color,
        \\  getComputedStyle(optout).backgroundColor,
        \\  getComputedStyle(optout).colorScheme,
        \\  getComputedStyle(optout).accentColor,
        \\  getComputedStyle(withurl).backgroundImage,
        \\  getComputedStyle(withurl).accentColor,
        \\  getComputedStyle(withurl).fontVariantEmoji,
        \\  getComputedStyle(mk).color,
        \\  getComputedStyle(mk).backgroundColor,
        \\  getComputedStyle(lnk).color,
        \\  getComputedStyle(lnk_em).color,
        \\  getComputedStyle(mq_auto).color,
        \\  getComputedStyle(mq_none).color,
        \\  getComputedStyle(mq_none).backgroundColor,
        \\].join('|')
    , "rgb(0, 128, 0)|rgb(128, 0, 128)|light|rgb(0, 128, 0)|url(\"https://example.test/bg.png\")|rgb(0, 0, 0)|emoji|rgb(0, 0, 0)|rgb(255, 255, 0)|rgb(0, 0, 159)|rgb(0, 0, 159)|rgb(0, 0, 0)|rgb(0, 128, 0)|rgb(0, 0, 255)");

    // Forced, dark: section 5.2's dark palette.
    try page.setFeatures(forced_active_dark);
    try page.expectEval(
        \\[
        \\  getComputedStyle(box).color,
        \\  getComputedStyle(box).backgroundColor,
        \\  getComputedStyle(lnk).color,
        \\  getComputedStyle(lnk_em).color,
        \\].join('|')
    , "rgb(255, 255, 255)|rgba(0, 0, 0, 0.3)|rgb(255, 255, 0)|rgb(255, 255, 0)");

    // Cleared: back to the author's styles.
    try page.setFeatures("[]");
    try page.expectEval(box_read, "false|rgb(0, 128, 0)|rgba(114, 173, 218, 0.3)|rgb(0, 128, 0)|dark");
}

test "emulated forced colors: SVG's UA rules keep the parent's color and foreignObject resets it" {
    var gpa = LeakChecked.init;
    defer testing.expectEqual(.ok, gpa.deinit()) catch {};
    const allocator = gpa.allocator();

    var page = try Page.open(allocator, .{});
    defer page.close();
    try page.setContent(
        \\<!doctype html>
        \\<style>
        \\  body { color: rgb(255, 0, 0); }
        \\  #wrap { fill: rgb(255, 0, 0); stroke: rgb(0, 0, 255); }
        \\  #s2 { fill: currentColor; stroke: currentColor; }
        \\  #fo_div { color: rgb(255, 0, 0); }
        \\</style>
        \\<body>
        \\  <div id="wrap">
        \\    <svg id="s1"><path id="p1"></path></svg>
        \\    <svg id="s2"><path id="p2"></path><foreignObject id="fo"><div id="fo_div">hi</div></foreignObject></svg>
        \\    <svg id="s3" style="forced-color-adjust: auto"><path id="p3"></path></svg>
        \\  </div>
        \\</body>
    );
    try page.setFeatures(forced_active_light);
    // CSS Color Adjust 1 section 3.2's UA rules: svg { forced-color-adjust:
    // preserve-parent-color } and foreignObject { forced-color-adjust: auto }.
    try page.expectEval(
        \\[
        \\  getComputedStyle(s1).forcedColorAdjust,
        \\  getComputedStyle(p1).forcedColorAdjust,
        \\  getComputedStyle(p1).fill,
        \\  getComputedStyle(p1).stroke,
        \\  getComputedStyle(s2).color,
        \\  getComputedStyle(p2).fill,
        \\  getComputedStyle(fo).forcedColorAdjust,
        \\  getComputedStyle(fo_div).color,
        \\  getComputedStyle(p3).fill,
        \\  getComputedStyle(p3).stroke,
        \\].join('|')
    , "preserve-parent-color|preserve-parent-color|rgb(255, 0, 0)|rgb(0, 0, 255)|rgb(0, 0, 0)|rgb(0, 0, 0)|auto|rgb(0, 0, 0)|rgb(0, 0, 0)|rgb(0, 0, 0)");
}
