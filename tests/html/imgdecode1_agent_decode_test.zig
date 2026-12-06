//! Where an img's pixels are decoded [ruling imgdecode1-1].
//!
//! HTML "update the image data" fires load once "the user agent is able to
//! determine image request's image's width and height" and the resource is
//! completely downloaded; the pixels are decoded later, when something
//! needs them ("Decoding images": "the user agent can choose when to
//! perform decoding"). The browsers read only the header there: Blink's
//! DeferredImageDecoder::SetDataInternal feeds only its metadata decoder
//! and decodes when drawn; Gecko's RasterImage::OnImageDataComplete fires
//! the load event once its metadata decode has the size; WebKit's
//! ImageLoader::notifyFinished dispatches load without a decode. decode()
//! decodes in parallel (Blink: ChromeClient::RequestDecode; Gecko: the
//! DecodePool; WebKit: BitmapImage::decode), and a canvas decodes what it
//! draws when it draws it.
//!
//! So: after every load event, no pixel decode has run on the agent's
//! thread; img.decode() decodes on the Browser's image decode thread; and a
//! canvas draws a decoded image as it is, and decodes an undecoded one
//! itself. The counts are the test-build probe of dom.image_decodes.
const std = @import("std");
const Browser = @import("browser").Browser;
const dom = @import("dom");
const platform = @import("platform");
const http = @import("module1_http_server.zig");

const testing = std.testing;

fn readWpt(comptime path: []const u8) ![]u8 {
    return std.Io.Dir.cwd().readFileAlloc(testing.io, "tests/wpt/" ++ path, testing.allocator, .limited(1 << 20));
}

const page_url = "http://imgdecode.test/page.html";

const page =
    \\<!doctype html><script>var order = [];</script>
    \\<img id=png src="/smiley.png" onload="order.push('png')" onerror="order.push('png-error')">
    \\<img id=jpg src="/computer.jpg" onload="order.push('jpg')" onerror="order.push('jpg-error')">
    \\<img id=gif src="/anim-gr.gif" onload="order.push('gif')" onerror="order.push('gif-error')">
    \\<img id=svg src="/green.svg" onload="order.push('svg')" onerror="order.push('svg-error')">
;

fn evaluate(browser: *Browser, source: []const u8) ![]u8 {
    const current = browser.current_context orelse return error.NoPage;
    return current.evaluateScriptToString(source, browser.allocator);
}

/// Run `source` for its effects.
fn run(browser: *Browser, source: []const u8) !void {
    browser.allocator.free(try evaluate(browser, source));
}

/// Run the loop until `condition` (a script expression) is true.
fn waitFor(browser: *Browser, condition: []const u8) !void {
    var buffer: [512]u8 = undefined;
    const source = try std.fmt.bufPrint(&buffer, "({s}) ? 'yes' : 'no'", .{condition});
    for (0..500) |_| {
        const answer = try evaluate(browser, source);
        defer browser.allocator.free(answer);
        if (std.mem.eql(u8, answer, "yes")) return;
        _ = try browser.runEventLoopBlocking(10);
    }
    return error.TimedOut;
}

fn expectEvaluates(browser: *Browser, source: []const u8, want: []const u8) !void {
    const got = try evaluate(browser, source);
    defer browser.allocator.free(got);
    try testing.expectEqualStrings(want, got);
}

const Fixture = struct {
    server: *http.Server,
    browser: *Browser,
    bodies: [5][]u8,

    fn start(fixture: *Fixture) !void {
        fixture.bodies = .{
            try readWpt("images/smiley.png"),
            try readWpt("images/computer.jpg"),
            try readWpt("images/anim-gr.gif"),
            try readWpt("images/green.svg"),
            try readWpt("images/smiley.png"),
        };
        errdefer for (fixture.bodies) |body| testing.allocator.free(body);
        const routes = [_]http.Route{
            .{ .path = "/smiley.png", .content_type = "image/png", .body = fixture.bodies[0] },
            .{ .path = "/computer.jpg", .content_type = "image/jpeg", .body = fixture.bodies[1] },
            .{ .path = "/anim-gr.gif", .content_type = "image/gif", .body = fixture.bodies[2] },
            .{ .path = "/green.svg", .content_type = "image/svg+xml", .body = fixture.bodies[3] },
            .{ .path = "/smiley-again.png", .content_type = "image/png", .body = fixture.bodies[4] },
        };
        fixture.server = try http.Server.start(testing.allocator, try testing.allocator.dupe(http.Route, &routes));
        errdefer fixture.server.stop();
        var proxy_buf: [64]u8 = undefined;
        const proxy = try fixture.server.proxyUrl(&proxy_buf);
        fixture.browser = try Browser.init(testing.allocator, .{
            .snapshot_path = "",
            .proxy = .{ .manual = .{ .http = proxy, .no_proxy = "" } },
        });
        errdefer fixture.browser.deinit();
        try fixture.browser.navigateWithOptions(page_url, .window, .{ .skip_load = true });
        const current = fixture.browser.current_context orelse return error.NoPage;
        try current.loadHTML(page, .{ .base_url = page_url });
        try waitFor(fixture.browser, "order.length >= 4");
        try expectEvaluates(fixture.browser, "order.slice().sort().join()", "gif,jpg,png,svg");
    }

    fn stop(fixture: *Fixture) void {
        fixture.browser.deinit();
        const routes = fixture.server.routes;
        fixture.server.stop();
        testing.allocator.free(routes);
        for (fixture.bodies) |body| testing.allocator.free(body);
    }

    fn decodes(fixture: *Fixture) *dom.image_decodes.ImageDecodes {
        return dom.image_decodes.of(fixture.browser.scope).?;
    }
};

test "imgdecode1: every img fires load with no pixel decode on the agent's thread" {
    if (platform.capabilities.image_decoding == .unsupported) return;
    var fixture: Fixture = undefined;
    try fixture.start();
    defer fixture.stop();
    // The sizes are the header's.
    try expectEvaluates(fixture.browser, "[...document.images].map(i => i.naturalWidth + 'x' + i.naturalHeight).join()", "300x150,320x240,100x50,100x50");
    try testing.expectEqual(@as(u32, 0), fixture.decodes().probe.agent.load(.monotonic));
}

test "imgdecode1: decode() decodes on the Browser's image decode thread, an SVG with no decode" {
    if (platform.capabilities.image_decoding == .unsupported) return;
    var fixture: Fixture = undefined;
    try fixture.start();
    defer fixture.stop();
    try run(fixture.browser, "Promise.all([...document.images].map(i => i.decode())).then(() => order.push('decoded'), e => order.push('rejected ' + e.name))");
    try waitFor(fixture.browser, "order.length >= 5");
    try expectEvaluates(fixture.browser, "order[4]", "decoded");
    // The PNG, the JPEG and the GIF; an SVG is a vector graphic, which
    // decode() resolves without decoding.
    try testing.expectEqual(@as(u32, 3), fixture.decodes().probe.thread.load(.monotonic));
    try testing.expectEqual(@as(u32, 0), fixture.decodes().probe.agent.load(.monotonic));
}

test "imgdecode1: a canvas draws a decoded image as it is and decodes an undecoded one on the agent's thread" {
    if (platform.capabilities.image_decoding == .unsupported) return;
    var fixture: Fixture = undefined;
    try fixture.start();
    defer fixture.stop();
    // smiley.png's pixel at (100, 75), from the platform's own decode.
    const smiley = fixture.bodies[0];
    const image = try platform.decodeImage(testing.allocator, platform.Str.from("image/png"), platform.Bytes.from(smiley), .{ .max_dimension = 1 << 15, .max_pixels = 1 << 24 });
    defer testing.allocator.free(image.pixels.slice());
    const at = (75 * 300 + 100) * 4;
    const rgba = image.pixels.slice()[at..][0..4];
    try testing.expectEqual(@as(u8, 255), rgba[3]);
    var want_buffer: [32]u8 = undefined;
    const want = try std.fmt.bufPrint(&want_buffer, "{d},{d},{d},{d}", .{ rgba[0], rgba[1], rgba[2], rgba[3] });

    const draw =
        \\(img => { const c = document.createElement('canvas'); c.width = 300; c.height = 150;
        \\  const g = c.getContext('2d'); g.drawImage(img, 0, 0); return [...g.getImageData(100, 75, 1, 1).data].join(); })
    ;
    // decode() first: the canvas draws the pixels it made.
    try run(fixture.browser, "png.decode().then(() => order.push('decoded'))");
    try waitFor(fixture.browser, "order.length >= 5");
    try expectEvaluates(fixture.browser, draw ++ "(png)", want);
    try testing.expectEqual(@as(u32, 0), fixture.decodes().probe.agent.load(.monotonic));
    // An image nothing decoded yet: drawing it decodes it, on the agent's
    // thread (Gecko's synchronous decode for a canvas, Blink's decode at
    // draw), once.
    try run(fixture.browser, "var again = new Image(); again.onload = () => order.push('again'); again.src = '/smiley-again.png'");
    try waitFor(fixture.browser, "order.length >= 6");
    try testing.expectEqual(@as(u32, 0), fixture.decodes().probe.agent.load(.monotonic));
    try expectEvaluates(fixture.browser, draw ++ "(again)", want);
    try expectEvaluates(fixture.browser, draw ++ "(again)", want);
    try testing.expectEqual(@as(u32, 1), fixture.decodes().probe.agent.load(.monotonic));
}

test "imgdecode1: a Browser starts at most one decode thread fewer than its processors, at least one, at most four" {
    const ImageDecodes = dom.image_decodes.ImageDecodes;
    try testing.expectEqual(@as(u32, 1), ImageDecodes.limitFor(0));
    try testing.expectEqual(@as(u32, 1), ImageDecodes.limitFor(1));
    try testing.expectEqual(@as(u32, 1), ImageDecodes.limitFor(2));
    try testing.expectEqual(@as(u32, 2), ImageDecodes.limitFor(3));
    try testing.expectEqual(@as(u32, 4), ImageDecodes.limitFor(5));
    try testing.expectEqual(@as(u32, 4), ImageDecodes.limitFor(64));
}
