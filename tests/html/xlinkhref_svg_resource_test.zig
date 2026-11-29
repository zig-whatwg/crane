//! SVG 2 §16.1.2 / §16.1.7: an SVG element's URL reference is its href
//! attribute, or xlink:href (the XLink namespace) when href is absent, and a
//! change to either re-processes the reference - Blink's
//! SVGURIReference::IsKnownAttribute is href in either namespace, and
//! SVGImageElement / SVGUseElement / SVGFEImageElement::SvgAttributeChanged
//! restart their resource for it. DOM's "handle attribute changes" runs the
//! attribute change steps for every attribute, namespace included; Crane's
//! Element returned before its typed steps for a namespaced attribute, so an
//! xlink:href change on a connected <image> or <use> fetched nothing (lane
//! xlinkhref, queue 28).
const std = @import("std");
const browser_mod = @import("browser");

const LogGoal = struct {
    browser: *browser_mod.Browser,
    want: []const u8,

    fn met(context: *anyopaque) bool {
        const self: *LogGoal = @ptrCast(@alignCast(context));
        const ctx = self.browser.current_context orelse return false;
        const text = ctx.evaluateScriptToString("[...log].sort().join(' ')", std.testing.allocator) catch return false;
        defer std.testing.allocator.free(text);
        return std.mem.eql(u8, text, self.want);
    }
};

/// Spin the loop until the sorted `log` reads `want` (events of two
/// elements may come in either order), then let it settle and
/// read it again (no later event may follow).
fn expectLog(browser: *browser_mod.Browser, want: []const u8) !void {
    var goal: LogGoal = .{ .browser = browser, .want = want };
    try std.testing.expectEqual(browser_mod.Browser.SpinOutcome.met, try browser.spinEventLoopUntil(.{ .context = &goal, .met = LogGoal.met }, 5_000));
    _ = try browser.runEventLoopBlocking(50);
    try std.testing.expect(LogGoal.met(&goal));
}

fn start() !*browser_mod.Browser {
    const browser = try browser_mod.Browser.init(std.testing.allocator, .{ .snapshot_path = "" });
    errdefer browser.deinit();
    try browser.navigate("about:blank", .window);
    const page = browser.current_context orelse return error.NoPage;
    try page.loadHTML("<!doctype html><body><svg id=root></svg></body>", .{ .base_url = "about:blank" });
    const setup = try browser.evaluateScript(
        \\globalThis.log = [];
        \\globalThis.SVG = 'http://www.w3.org/2000/svg';
        \\globalThis.XLINK = 'http://www.w3.org/1999/xlink';
        \\globalThis.make = (name, tag) => {
        \\  const element = document.createElementNS(SVG, name);
        \\  element.onload = () => log.push(tag + ':load');
        \\  element.onerror = () => log.push(tag + ':error');
        \\  return element;
        \\};
        \\true
    );
    setup.release();
    return browser;
}

fn run(browser: *browser_mod.Browser, script: []const u8) !void {
    const result = try browser.evaluateScript(script);
    result.release();
}

test "an xlink:href change on a connected <image> fetches the new reference" {
    const browser = try start();
    defer browser.deinit();
    // data:,... is no image: each fetch ends in an error event.
    try run(browser, "globalThis.image = make('image', 'image'); image.setAttributeNS(XLINK, 'xlink:href', 'data:,first'); root.append(image); true");
    try expectLog(browser, "image:error");
    try run(browser, "image.setAttributeNS(XLINK, 'xlink:href', 'data:,second'); true");
    try expectLog(browser, "image:error image:error");
    // Removing xlink:href (no href left) cancels; nothing is fetched.
    try run(browser, "image.removeAttributeNS(XLINK, 'href'); true");
    try expectLog(browser, "image:error image:error");
}

test "an xlink:href change on a connected <use> processes the new reference" {
    const browser = try start();
    defer browser.deinit();
    // SVG 2 §5.5: a data: URL reference is an error.
    try run(browser, "globalThis.use = make('use', 'use'); use.setAttributeNS(XLINK, 'xlink:href', 'data:,first'); root.append(use); true");
    try expectLog(browser, "use:error");
    try run(browser, "use.setAttributeNS(XLINK, 'xlink:href', 'data:,second'); true");
    try expectLog(browser, "use:error use:error");
}

test "with href set, an xlink:href change does nothing: href wins (SVG 2 §16.1.2)" {
    const browser = try start();
    defer browser.deinit();
    try run(browser,
        \\globalThis.image = make('image', 'image');
        \\image.setAttribute('href', 'data:,href');
        \\image.setAttributeNS(XLINK, 'xlink:href', 'data:,xlink');
        \\globalThis.use = make('use', 'use');
        \\use.setAttribute('href', 'data:,href');
        \\use.setAttributeNS(XLINK, 'xlink:href', 'data:,xlink');
        \\root.append(image, use);
        \\true
    );
    try expectLog(browser, "image:error use:error");
    try run(browser, "image.setAttributeNS(XLINK, 'xlink:href', 'data:,changed'); use.setAttributeNS(XLINK, 'xlink:href', 'data:,changed'); true");
    try expectLog(browser, "image:error use:error");
    // An href in another namespace is no reference.
    try run(browser, "image.setAttributeNS('urn:crane-other', 'o:href', 'data:,other'); true");
    try expectLog(browser, "image:error use:error");
    // With href gone, xlink:href is the reference again: the removal
    // re-processes it, and its next change does too.
    try run(browser, "image.removeAttribute('href'); true");
    try expectLog(browser, "image:error image:error use:error");
    try run(browser, "image.setAttributeNS(XLINK, 'xlink:href', 'data:,again'); true");
    try expectLog(browser, "image:error image:error image:error use:error");
}

const InFlightGoal = struct {
    browser: *browser_mod.Browser,
    fn met(context: *anyopaque) bool {
        const self: *InFlightGoal = @ptrCast(@alignCast(context));
        return self.browser.agent_host.fetches.inFlight() == 0;
    }
};

test "an xlink:href change on a connected <feImage> fetches the new image" {
    const browser = try start();
    defer browser.deinit();
    // Port 65533 refuses: each request starts, then fails.
    try run(browser, "globalThis.fe = document.createElementNS(SVG, 'feImage'); fe.setAttributeNS(XLINK, 'xlink:href', 'http://127.0.0.1:65533/xlinkhref-first'); root.append(document.createElementNS(SVG, 'filter')); root.lastChild.append(fe); true");
    var idle: InFlightGoal = .{ .browser = browser };
    try std.testing.expectEqual(browser_mod.Browser.SpinOutcome.met, try browser.spinEventLoopUntil(.{ .context = &idle, .met = InFlightGoal.met }, 5_000));
    // Filter Effects 1 §15.13: the new reference is fetched at once.
    try run(browser, "fe.setAttributeNS(XLINK, 'xlink:href', 'http://127.0.0.1:65533/xlinkhref-second'); true");
    try std.testing.expect(browser.agent_host.fetches.inFlight() != 0);
    try std.testing.expectEqual(browser_mod.Browser.SpinOutcome.met, try browser.spinEventLoopUntil(.{ .context = &idle, .met = InFlightGoal.met }, 5_000));
}
