//! CanvasTransform (HTML 4.12.5.1.8) on both 2D contexts: scale, rotate,
//! translate, transform, setTransform (both overloads), getTransform and
//! resetTransform compose the current transformation matrix - a part of
//! the drawing state, so save()/restore() keep it and resetting the
//! context restores the identity (4.12.5.1.3) - and every non-finite
//! argument leaves it as it was (lane canvas1, GitHub #221).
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
    try page.loadHTML("<!doctype html><body><canvas id=c width=100 height=50></canvas></body>", .{ .base_url = "https://canvas1.test/page.html" });
    _ = try browser.runEventLoopBlocking(10);
    // m(ctx): the six 2D elements of getTransform(), joined.
    try expect(browser,
        \\globalThis.ctx = document.getElementById('c').getContext('2d');
        \\globalThis.m = (c) => { const t = c.getTransform(); return [t.a, t.b, t.c, t.d, t.e, t.f].join(','); };
        \\globalThis.near = (c, want) => { const t = c.getTransform(); const got = [t.a, t.b, t.c, t.d, t.e, t.f];
        \\  return got.every((v, i) => Math.abs(v - want[i]) < 1e-12) ? 'ok' : got.join(','); };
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

fn composes() !void {
    const browser = try open();
    defer browser.deinit();
    try expect(browser, "m(ctx)", "1,0,0,1,0,0");
    // scale multiplies the first two columns (WebKit AffineTransform::
    // scaleNonUniform; the matrix product of the spec's step 2).
    try expect(browser, "ctx.scale(2, 3); m(ctx)", "2,0,0,3,0,0");
    // rotate(pi/2) after it: [2 0; 0 3] x [cos -sin; sin cos].
    try expect(browser, "ctx.rotate(Math.PI / 2); near(ctx, [0, 3, -2, 0, 0, 0])", "ok");
    // translate(1, -1) in the rotated, scaled space: e += a*1 + c*-1.
    try expect(browser, "ctx.translate(1, -1); near(ctx, [0, 3, -2, 0, 2, 3])", "ok");
    try expect(browser, "ctx.resetTransform(); m(ctx)", "1,0,0,1,0,0");
    // transform() post-multiplies: [1 2 5; 3 4 6] x [1 0 10; 0 1 20].
    try expect(browser, "ctx.setTransform(1, 3, 2, 4, 5, 6); m(ctx)", "1,3,2,4,5,6");
    try expect(browser, "ctx.transform(1, 0, 0, 1, 10, 20); m(ctx)", "1,3,2,4,55,116");
    // setTransform replaces, it does not multiply.
    try expect(browser, "ctx.setTransform(2, 0, 0, 2, 1, 1); m(ctx)", "2,0,0,2,1,1");
}

test "canvas1 transforms: the methods compose the matrix getTransform reports" {
    try onFreshThread(composes);
}

fn nonFinite() !void {
    const browser = try open();
    defer browser.deinit();
    try expect(browser, "ctx.setTransform(1, 2, 3, 4, 5, 6); m(ctx)", "1,2,3,4,5,6");
    // "If any of the arguments are infinite or NaN, then return."
    try expect(browser,
        \\ctx.scale(Infinity, 1); ctx.scale(1, NaN); ctx.rotate(NaN); ctx.rotate(-Infinity);
        \\ctx.translate(NaN, 0); ctx.translate(0, Infinity);
        \\ctx.transform(1, 0, 0, 1, Infinity, 0); ctx.transform(NaN, 0, 0, 1, 0, 0);
        \\ctx.setTransform(1, 0, 0, 1, 0, NaN); ctx.setTransform(Infinity, 0, 0, 1, 0, 0);
        \\ctx.setTransform({ m41: Infinity }); ctx.setTransform({ a: NaN });
        \\m(ctx)
    , "1,2,3,4,5,6");
}

test "canvas1 transforms: a non-finite argument leaves the matrix unchanged" {
    try onFreshThread(nonFinite);
}

fn dictionary() !void {
    const browser = try open();
    defer browser.deinit();
    // setTransform(DOMMatrix2DInit): "creating a DOMMatrix from the 2D
    // dictionary" - absent members take their aliases or the identity's.
    try expect(browser, "ctx.setTransform({ a: 2, d: 3, f: 4 }); m(ctx)", "2,0,0,3,0,4");
    try expect(browser, "ctx.setTransform({ m11: 5, m42: 7 }); m(ctx)", "5,0,0,1,0,7");
    try expect(browser, "ctx.setTransform(); m(ctx)", "1,0,0,1,0,0");
    try expect(browser, "ctx.setTransform(new DOMMatrix([1, 2, 3, 4, 5, 6])); m(ctx)", "1,2,3,4,5,6");
    // validate and fixup (2D) step 1: a member and its alias that differ.
    try expect(browser,
        \\(() => { try { ctx.setTransform({ a: 1, m11: 2 }); return 'no throw'; } catch (e) { return e.name + ' ' + m(ctx); } })()
    , "TypeError 1,2,3,4,5,6");
    // A member and its alias that are the same value are fine.
    try expect(browser, "ctx.setTransform({ b: 0, m12: -0, e: 9 }); m(ctx)", "1,0,0,1,9,0");
}

test "canvas1 transforms: setTransform takes a DOMMatrix2DInit and validates it" {
    try onFreshThread(dictionary);
}

fn newObject() !void {
    const browser = try open();
    defer browser.deinit();
    // [NewObject] DOMMatrix, a copy: "not live".
    try expect(browser,
        \\(() => { ctx.translate(3, 4); const t = ctx.getTransform();
        \\  if (!(t instanceof DOMMatrix) || !t.is2D) return 'not a 2D DOMMatrix';
        \\  if (t === ctx.getTransform()) return 'same object';
        \\  t.e = 100; if (ctx.getTransform().e !== 3) return 'live';
        \\  ctx.translate(1, 1); return String(t.f); })()
    , "4");
}

test "canvas1 transforms: getTransform returns a new DOMMatrix that is not live" {
    try onFreshThread(newObject);
}

fn stateStack() !void {
    const browser = try open();
    defer browser.deinit();
    try expect(browser, "ctx.save(); ctx.scale(2, 2); ctx.save(); ctx.translate(1, 1); m(ctx)", "2,0,0,2,2,2");
    try expect(browser, "ctx.restore(); m(ctx)", "2,0,0,2,0,0");
    try expect(browser, "ctx.restore(); m(ctx)", "1,0,0,1,0,0");
    // restore() with no saved state does nothing.
    try expect(browser, "ctx.scale(3, 3); ctx.restore(); m(ctx)", "3,0,0,3,0,0");
    // reset() and "set bitmap dimensions" reset the drawing state.
    try expect(browser, "ctx.reset(); m(ctx)", "1,0,0,1,0,0");
    try expect(browser, "ctx.scale(3, 3); ctx.canvas.width = 20; m(ctx)", "1,0,0,1,0,0");
}

test "canvas1 transforms: the matrix is drawing state - save, restore, reset and resize" {
    try onFreshThread(stateStack);
}

fn offscreen() !void {
    const browser = try open();
    defer browser.deinit();
    try expect(browser,
        \\(() => { const o = new OffscreenCanvas(10, 10).getContext('2d');
        \\  o.translate(5, 6); o.scale(2, 2); return m(o); })()
    , "2,0,0,2,5,6");
}

test "canvas1 transforms: OffscreenCanvasRenderingContext2D shares them" {
    try onFreshThread(offscreen);
}

fn overflow() !void {
    const browser = try open();
    defer browser.deinit();
    // A scale multiplies only the columns it scales (WebKit
    // AffineTransform::scale(sx, sy), which Blink's canvas scale() reaches
    // through ScaleNonUniform): the zero elements stay zero when the scaled
    // ones overflow, never NaN (0 x Infinity). 1e30 stays under Blink's
    // float clamp of each argument, so both reach Infinity the same way.
    try expect(browser, "for (let i = 0; i < 11; i++) ctx.scale(1e30, 1); m(ctx)", "Infinity,0,0,1,0,0");
}

test "canvas1 transforms: an overflowing scale keeps the structural zeros" {
    try onFreshThread(overflow);
}
