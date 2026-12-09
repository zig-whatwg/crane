//! The 2D context's drawing and readback with Crane 0.1's answers (GitHub
//! #221; [ruling user-canvas-a], [ruling canvas1-5]): text is not laid out
//! (measureText is all zeros) or painted; rectangles and images paint only
//! where the answer is exact - an axis-aligned matrix applied to their
//! corners, no clip, a solid color (an image: alpha 1, source-over, no
//! shadow, no filter); putImageData always writes; a context created with
//! alpha false is opaque black; getImageData's default color space is the
//! context's (lane canvas1).
const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");

fn onFreshThread(comptime exercise: fn () anyerror!void) !void {
    const Run = struct {
        fn run(failure: *?anyerror) void {
            exercise() catch |err| {
                failure.* = err;
            };
        }
    };
    var failure: ?anyerror = null;
    const thread = try std.Thread.spawn(.{}, Run.run, .{&failure});
    thread.join();
    if (failure) |err| return err;
}

fn open() !*browser_mod.Browser {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    errdefer browser.deinit();
    try browser.navigate("about:blank", .window);
    const page = browser.current_context orelse return error.NoPage;
    try page.loadHTML("<!doctype html><body><canvas id=c width=100 height=50><button id=b>b</button></canvas><button id=out>o</button></body>", .{ .base_url = "https://canvas1.test/page.html" });
    _ = try browser.runEventLoopBlocking(10);
    // throws(f): the name of what f throws, or 'none'.
    try expect(browser,
        \\globalThis.ctx = document.getElementById('c').getContext('2d');
        \\globalThis.throws = (f) => { try { f(); return 'none'; } catch (e) { return e.name; } };
        \\'ok'
    , "ok");
    return browser;
}

/// Run `source` and expect its string value to be `want`.
fn expect(browser: *browser_mod.Browser, source: []const u8, want: []const u8) !void {
    const page = browser.current_context orelse return error.NoPage;
    const got = try page.evaluateScriptToString(source, testing.allocator);
    defer testing.allocator.free(got);
    if (!std.mem.eql(u8, want, got)) std.debug.print("{s}\n  answered {s}, want {s}\n", .{ source, got, want });
    try testing.expectEqualStrings(want, got);
}

fn text() !void {
    const browser = try open();
    defer browser.deinit();
    try expect(browser, "[() => ctx.fillText('hi', 0, 10), () => ctx.strokeText('hi', 0, 10, 50), () => ctx.fillText('hi', NaN, 0), () => ctx.fillText('hi', 0, 0, -1)].map(throws).join(',')", "none,none,none,none");
    try expect(browser,
        \\const m = ctx.measureText('Hello'), n = ctx.measureText('Hello');
        \\const names = ['width', 'actualBoundingBoxLeft', 'actualBoundingBoxRight', 'fontBoundingBoxAscent', 'fontBoundingBoxDescent', 'actualBoundingBoxAscent', 'actualBoundingBoxDescent', 'emHeightAscent', 'emHeightDescent', 'hangingBaseline', 'alphabeticBaseline', 'ideographicBaseline'];
        \\[m instanceof TextMetrics, m !== n, names.every((k) => m[k] === 0)].join(',')
    , "true,true,true");
    try expect(browser, "new OffscreenCanvas(1, 1).getContext('2d').measureText('x').width", "0");
    // drawFocusIfNeeded: both overloads; a focused descendant, another
    // element, and a Path2D.
    try expect(browser, "document.getElementById('b').focus(); [() => ctx.drawFocusIfNeeded(document.getElementById('b')), () => ctx.drawFocusIfNeeded(document.getElementById('out')), () => ctx.drawFocusIfNeeded(new Path2D('M0 0 h5'), document.getElementById('b')), () => ctx.drawFocusIfNeeded({})].map(throws).join(',')", "none,none,none,TypeError");
}

test "canvas1 drawing: text paints nothing and measures zero; drawFocusIfNeeded runs its steps" {
    try onFreshThread(text);
}

fn exactPainting() !void {
    const browser = try open();
    defer browser.deinit();
    try expect(browser, "globalThis.px = (c, x, y) => Array.from(c.getImageData(x, y, 1, 1).data).join(','); 'ok'", "ok");
    // An axis-aligned matrix moves and scales the rectangle.
    try expect(browser, "ctx.fillStyle = '#0f0'; ctx.translate(50, 0); ctx.scale(2, 1); ctx.fillRect(0, 0, 10, 10); ctx.resetTransform(); [px(ctx, 55, 5), px(ctx, 69, 5), px(ctx, 5, 5), px(ctx, 71, 5)].join(' ')", "0,255,0,255 0,255,0,255 0,0,0,0 0,0,0,0");
    // A rotation, a clip that is no rectangle, a rectangle clip with an edge
    // inside a pixel, or a gradient: nothing painted.
    try expect(browser, "ctx.clearRect(0, 0, 100, 50); ctx.rotate(0.1); ctx.fillRect(0, 0, 100, 50); ctx.resetTransform(); ctx.save(); ctx.arc(50, 25, 20, 0, 6); ctx.clip(); ctx.fillRect(0, 0, 100, 50); ctx.restore(); ctx.save(); ctx.beginPath(); ctx.rect(0.5, 0, 100, 50); ctx.clip(); ctx.fillRect(0, 0, 100, 50); ctx.restore(); ctx.fillStyle = ctx.createLinearGradient(0, 0, 100, 0); ctx.fillRect(0, 0, 100, 50); px(ctx, 50, 25)", "0,0,0,0");
    // A clip rectangle on whole pixels: the shape within it is painted.
    try expect(browser, "ctx.fillStyle = '#0f0'; ctx.save(); ctx.beginPath(); ctx.rect(10, 10, 20, 20); ctx.clip(); ctx.fillRect(0, 0, 100, 50); ctx.restore(); ctx.beginPath(); const r = [px(ctx, 15, 15), px(ctx, 5, 5), px(ctx, 35, 15)].join(' '); ctx.clearRect(0, 0, 100, 50); r", "0,255,0,255 0,0,0,0 0,0,0,0");
    // strokeRect's width scales with the matrix: 2x across the vertical sides.
    try expect(browser, "ctx.strokeStyle = '#00f'; ctx.lineWidth = 2; ctx.scale(2, 1); ctx.strokeRect(10, 10, 20, 20); ctx.resetTransform(); [px(ctx, 18, 20), px(ctx, 22, 20), px(ctx, 40, 10)].join(' ')", "0,0,255,255 0,0,0,0 0,0,255,255");
    // putImageData writes whatever the matrix and clip are.
    try expect(browser, "ctx.clearRect(0, 0, 100, 50); ctx.rotate(1); ctx.putImageData(new ImageData(new Uint8ClampedArray([255, 0, 0, 255]), 1, 1), 3, 3); ctx.resetTransform(); px(ctx, 3, 3)", "255,0,0,255");
    // drawImage: painted under alpha 1 and a translation; not under alpha 0.5.
    try expect(browser,
        \\const src = document.createElement('canvas'); src.width = 2; src.height = 2;
        \\src.getContext('2d').fillStyle = '#f0f'; src.getContext('2d').fillRect(0, 0, 2, 2);
        \\ctx.clearRect(0, 0, 100, 50); ctx.translate(10, 0); ctx.drawImage(src, 0, 0); ctx.resetTransform();
        \\ctx.globalAlpha = 0.5; ctx.drawImage(src, 30, 0); ctx.globalAlpha = 1;
        \\[px(ctx, 10, 0), px(ctx, 0, 0), px(ctx, 30, 0)].join(' ')
    , "255,0,255,255 0,0,0,0 0,0,0,0");
}

test "canvas1 drawing: rectangles and images paint only where the answer is exact" {
    try onFreshThread(exactPainting);
}

fn settingsReadback() !void {
    const browser = try open();
    defer browser.deinit();
    try expect(browser,
        \\const o = document.createElement('canvas'); o.width = 2; o.height = 1;
        \\const c = o.getContext('2d', { alpha: false });
        \\const read = () => Array.from(c.getImageData(0, 0, 1, 1).data).join(',');
        \\const fresh = read(); c.fillStyle = '#fff'; c.fillRect(0, 0, 2, 1); c.clearRect(0, 0, 2, 1); const cleared = read();
        \\c.putImageData(new ImageData(new Uint8ClampedArray([10, 20, 30, 0, 0, 0, 0, 0]), 2, 1), 0, 0); const put = read();
        \\[fresh, cleared, put].join(' ')
    , "0,0,0,255 0,0,0,255 10,20,30,255");
    try expect(browser,
        \\const p3 = document.createElement('canvas').getContext('2d', { colorSpace: 'display-p3' });
        \\[p3.getImageData(0, 0, 1, 1).colorSpace, ctx.getImageData(0, 0, 1, 1).colorSpace].join(',')
    , "display-p3,srgb");
}

test "canvas1 drawing: alpha false is opaque black; getImageData's color space is the context's" {
    try onFreshThread(settingsReadback);
}
