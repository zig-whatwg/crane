//! The order of an img's load and error events and its decode() promises,
//! with the pixels decoded on the Browser's image decode thread
//! [ruling imgdecode1-1].
//!
//! HTML 4.8.4.1, decode() step 2.3: "in parallel, wait for" the current
//! request to change or break - reject with an "EncodingError" - or to
//! become completely available - "Decode the image. If decoding does not
//! need to be performed for this image (for example because it is a vector
//! graphic) or the decoding process completes successfully, then queue a
//! global task ... to resolve promise with undefined. If decoding fails ...
//! reject promise with an "EncodingError" DOMException." Completely
//! available comes with the load event (update the image data, step 30's
//! last networking task), so decode() resolves after load.
//!
//! The cases: decode() before the load; an image whose data goes bad after
//! its dimensions (load, then decode() rejects: nothing decodes); one whose
//! dimensions cannot be obtained (error, and decode() rejects); a src change
//! while a decode waits (the old promise rejects, the new one resolves, the
//! old decode's pixels are freed); an SVG the rasterizer cannot draw
//! (decode() resolves: a vector graphic needs no decoding); and a page or a
//! Browser that ends with a decode in flight (nothing leaks: each Browser's
//! heap fails the test on a leak).
const std = @import("std");
const Browser = @import("browser").Browser;
const dom = @import("dom");
const platform = @import("platform");
const http = @import("module1_http_server.zig");

const testing = std.testing;

const page_url = "http://imgorder.test/page.html";

fn evaluate(browser: *Browser, source: []const u8) ![]u8 {
    const current = browser.current_context orelse return error.NoPage;
    return current.evaluateScriptToString(source, browser.allocator);
}

/// Run `source` for its effects.
fn run(browser: *Browser, source: []const u8) !void {
    browser.allocator.free(try evaluate(browser, source));
}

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

/// The page's `order` once it has `count` entries.
fn expectOrder(browser: *Browser, count: usize, want: []const u8) !void {
    var buffer: [64]u8 = undefined;
    try waitFor(browser, try std.fmt.bufPrint(&buffer, "order.length >= {d}", .{count}));
    const got = try evaluate(browser, "order.join()");
    defer browser.allocator.free(got);
    try testing.expectEqualStrings(want, got);
}

/// smiley.png with its image data's zlib header broken: the dimensions are
/// known (its IHDR and the first IDAT's header are whole), no scanline
/// inflates - a partial image with nothing decoded, whose decoding fails.
fn corruptAfterDimensions(smiley: []const u8) ![]u8 {
    const copy = try testing.allocator.dupe(u8, smiley);
    // smiley.png's IDAT data begins at 131 (image_decoding_partial_test).
    try testing.expectEqualStrings("IDAT", copy[127..131]);
    copy[131] = 0xff;
    copy[132] = 0xff;
    return copy;
}

/// An SVG whose root gives its size but whose one shape NanoSVG cannot
/// rasterize (kit/image_codecs/svg.c raster_geometry): the platform's
/// decode is partial and empty.
const unrasterizable_svg =
    \\<svg xmlns="http://www.w3.org/2000/svg" width="10" height="10"><rect width="1e30" height="10" fill="red"/></svg>
;

/// More images than the Browser's decode threads (dom.image_decodes:
/// at most ImageDecodes.max_threads).
const many_images = 12;

const Fixture = struct {
    server: *http.Server,
    browser: *Browser,
    smiley: []u8,
    corrupt: []u8,
    routes: []http.Route,

    fn start(fixture: *Fixture, body: []const u8) !void {
        fixture.smiley = try std.Io.Dir.cwd().readFileAlloc(testing.io, "tests/wpt/images/smiley.png", testing.allocator, .limited(1 << 20));
        errdefer testing.allocator.free(fixture.smiley);
        fixture.corrupt = try corruptAfterDimensions(fixture.smiley);
        errdefer testing.allocator.free(fixture.corrupt);
        var many: [many_images]http.Route = undefined;
        inline for (&many, 0..) |*route, i| route.* = .{ .path = std.fmt.comptimePrint("/p{d}.png", .{i}), .content_type = "image/png", .body = fixture.smiley };
        fixture.routes = try std.mem.concat(testing.allocator, http.Route, &.{ &many, &.{
            .{ .path = "/a.png", .content_type = "image/png", .body = fixture.smiley },
            .{ .path = "/b.png", .content_type = "image/png", .body = fixture.smiley },
            .{ .path = "/c.png", .content_type = "image/png", .body = fixture.smiley },
            .{ .path = "/corrupt.png", .content_type = "image/png", .body = fixture.corrupt },
            .{ .path = "/cut.png", .content_type = "image/png", .body = fixture.smiley[0..100] },
            .{ .path = "/shape.svg", .content_type = "image/svg+xml", .body = unrasterizable_svg },
        } });
        errdefer testing.allocator.free(fixture.routes);
        fixture.server = try http.Server.start(testing.allocator, fixture.routes);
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
        try current.loadHTML(body, .{ .base_url = page_url });
    }

    fn stop(fixture: *Fixture) void {
        fixture.browser.deinit();
        fixture.server.stop();
        testing.allocator.free(fixture.routes);
        testing.allocator.free(fixture.corrupt);
        testing.allocator.free(fixture.smiley);
    }
};

const record =
    \\<!doctype html><script>var order = [];
    \\function track(img, name) {
    \\  img.addEventListener('load', () => order.push(name + ':load'));
    \\  img.addEventListener('error', () => order.push(name + ':error'));
    \\}
    \\function decoded(img, name) {
    \\  return img.decode().then(() => order.push(name + ':decoded'), e => order.push(name + ':' + e.name));
    \\}
    \\</script>
;

test "imgdecode1: decode() called before the load resolves after the load event" {
    if (platform.capabilities.image_decoding == .unsupported) return;
    var fixture: Fixture = undefined;
    try fixture.start(record ++ "<script>var img = new Image(); track(img, 'a'); img.src = '/a.png'; decoded(img, 'a');</script>");
    defer fixture.stop();
    try expectOrder(fixture.browser, 2, "a:load,a:decoded");
}

test "imgdecode1: an image whose data goes bad after its dimensions loads, and decode() rejects" {
    if (platform.capabilities.image_decoding == .unsupported) return;
    var fixture: Fixture = undefined;
    try fixture.start(record ++ "<script>var img = new Image(); track(img, 'c'); img.src = '/corrupt.png'; decoded(img, 'c');</script>");
    defer fixture.stop();
    try expectOrder(fixture.browser, 2, "c:load,c:EncodingError");
    // The size is its header's.
    const size = try evaluate(fixture.browser, "img.naturalWidth + 'x' + img.naturalHeight");
    defer fixture.browser.allocator.free(size);
    try testing.expectEqualStrings("300x150", size);
}

test "imgdecode1: an image whose dimensions cannot be obtained fires error, and decode() rejects" {
    if (platform.capabilities.image_decoding == .unsupported) return;
    var fixture: Fixture = undefined;
    try fixture.start(record ++ "<script>var img = new Image(); track(img, 'cut'); img.src = '/cut.png'; decoded(img, 'cut');</script>");
    defer fixture.stop();
    try expectOrder(fixture.browser, 2, "cut:error,cut:EncodingError");
}

test "imgdecode1: a src change while a decode waits rejects it, and the new image's decode resolves" {
    if (platform.capabilities.image_decoding == .unsupported) return;
    var fixture: Fixture = undefined;
    try fixture.start(record ++ "<script>var img = new Image(); track(img, 'img'); img.src = '/a.png';</script>");
    defer fixture.stop();
    try expectOrder(fixture.browser, 1, "img:load");
    // In one task: a decode of the completely available image starts, then
    // the current request changes (update the image data step 20: a.png is
    // completely available, so b.png becomes the pending request, which
    // replaces the current request when it is in).
    try run(fixture.browser, "decoded(img, 'first'); img.src = '/b.png'; 0");
    try waitFor(fixture.browser, "order.length >= 3");
    try run(fixture.browser, "decoded(img, 'second'); 0");
    try expectOrder(fixture.browser, 4, "img:load,first:EncodingError,img:load,second:decoded");
}

test "imgdecode1: an SVG the rasterizer cannot draw needs no decoding: decode() resolves" {
    if (platform.capabilities.image_decoding == .unsupported) return;
    // HTML decode() step 2.3: "If decoding does not need to be performed
    // for this image (for example because it is a vector graphic) ... resolve
    // promise". Blink's ImageLoader::DispatchDecodeRequestsIfComplete and
    // WebKit's ImageLoader::decode resolve an SVG without decoding.
    var fixture: Fixture = undefined;
    try fixture.start(record ++ "<script>var img = new Image(); track(img, 'svg'); img.src = '/shape.svg'; decoded(img, 'svg');</script>");
    defer fixture.stop();
    try expectOrder(fixture.browser, 2, "svg:load,svg:decoded");
}

test "imgdecode1: a page that navigates away with a decode in flight leaves nothing behind" {
    if (platform.capabilities.image_decoding == .unsupported) return;
    var fixture: Fixture = undefined;
    try fixture.start(record ++ "<script>var img = new Image(); track(img, 'a'); img.src = '/a.png';</script>");
    defer fixture.stop();
    try expectOrder(fixture.browser, 1, "a:load");
    try run(fixture.browser, "decoded(img, 'a'); 0");
    try fixture.browser.navigateWithOptions("http://imgorder.test/next.html", .window, .{ .skip_load = true });
    const current = fixture.browser.current_context orelse return error.NoPage;
    try current.loadHTML("<!doctype html><p>next", .{ .base_url = "http://imgorder.test/next.html" });
    for (0..20) |_| _ = try fixture.browser.runEventLoopBlocking(10);
}

test "imgdecode1: a Browser that ends with decodes in flight joins its decode thread and leaks nothing" {
    if (platform.capabilities.image_decoding == .unsupported) return;
    var fixture: Fixture = undefined;
    try fixture.start(record ++ "<script>var imgs = ['/a.png', '/b.png', '/c.png'].map(src => { const img = new Image(); img.src = src; return img; });" ++
        "imgs.forEach(img => img.addEventListener('load', () => order.push('load')));</script>");
    defer fixture.stop();
    try expectOrder(fixture.browser, 3, "load,load,load");
    // Three decodes asked for, and the Browser ends (`stop`) without
    // running another task.
    try run(fixture.browser, "imgs.forEach(img => img.decode()); 0");
}

test "imgdecode1: more decode() calls than decode threads, some cancelled midway: every promise settles once and nothing leaks" {
    if (platform.capabilities.image_decoding == .unsupported) return;
    var fixture: Fixture = undefined;
    try fixture.start(record ++ "<script>var counts = [], outcomes = [], settled = [];" ++
        "var imgs = [...Array(12).keys()].map(i => { const img = new Image(); img.src = '/p' + i + '.png'; img.onload = () => order.push('load'); return img; });" ++
        "function settle(i, how) { counts[i] = (counts[i] || 0) + 1; outcomes[i] = how; settled.push(i); }</script>");
    defer fixture.stop();
    try waitFor(fixture.browser, "order.length >= 12");
    // Twelve decodes asked for in one task - more than the pool has threads
    // - and then, in the same task, four of the images' requests replaced:
    // their promises reject ([ruling imgdecode1-2]) and their jobs are
    // canceled, whichever thread holds them and whether or not their decode
    // has run; the other eight resolve.
    try run(fixture.browser, "imgs.forEach((img, i) => img.decode().then(() => settle(i, 'ok'), e => settle(i, e.name))); [1, 4, 7, 10].forEach(i => imgs[i].src = '/b.png'); 0");
    try waitFor(fixture.browser, "settled.length >= 12");
    // A late answer for a canceled job settles nothing more.
    for (0..30) |_| _ = try fixture.browser.runEventLoopBlocking(5);
    const got = try evaluate(fixture.browser, "settled.length + ' ' + counts.join() + ' ' + outcomes.join()");
    defer fixture.browser.allocator.free(got);
    try testing.expectEqualStrings("12 1,1,1,1,1,1,1,1,1,1,1,1 ok,EncodingError,ok,ok,EncodingError,ok,ok,EncodingError,ok,ok,EncodingError,ok", got);
    const decodes = dom.image_decodes.of(fixture.browser.scope).?;
    try testing.expect(decodes.thread_count >= 1 and decodes.thread_count <= decodes.limit);
    // Each kept image decoded once, on a decode thread; a canceled job's
    // decode may or may not have run.
    const thread_decodes = decodes.probe.thread.load(.monotonic);
    try testing.expect(thread_decodes >= 8 and thread_decodes <= 12);
    try testing.expectEqual(@as(u32, 0), decodes.probe.agent.load(.monotonic));
}
