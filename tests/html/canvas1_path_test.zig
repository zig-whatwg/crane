//! CanvasPath (HTML 4.12.5.1.6) on both 2D contexts and on Path2D
//! (4.12.5.1.7), and CanvasDrawPath's beginPath, fill, stroke and clip
//! (4.12.5.1.13): every method is there, each runs its argument checks in
//! the spec's order - "if any of the arguments are infinite or NaN, then
//! return" before a negative radius's IndexSizeError, roundRect's radii
//! RangeErrors - and Path2D is built from nothing, a Path2D or SVG path data
//! (lane canvas1, GitHub #221). The path's geometry is pinned in
//! src/dom/canvas_path.zig's tests.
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

const path_methods = "['closePath', 'moveTo', 'lineTo', 'quadraticCurveTo', 'bezierCurveTo', 'arcTo', 'rect', 'roundRect', 'arc', 'ellipse']";

fn methods() !void {
    const browser = try open();
    defer browser.deinit();
    try expect(browser, "const names = " ++ path_methods ++ ";" ++
        \\[ctx, new OffscreenCanvas(1, 1).getContext('2d'), new Path2D()]
        \\  .flatMap((o) => names.filter((n) => typeof o[n] !== 'function').map((n) => o.constructor.name + '.' + n))
        \\  .concat(['beginPath', 'fill', 'stroke', 'clip'].filter((n) => typeof ctx[n] !== 'function'))
        \\  .join(',') || 'all there'
    , "all there");
}

test "canvas1 paths: CanvasPath is on both contexts and Path2D, CanvasDrawPath on the context" {
    try onFreshThread(methods);
}

/// `target` is an expression evaluating to a CanvasPath: the context or a
/// Path2D. Each check runs on a fresh path.
fn radiusChecks(browser: *browser_mod.Browser, comptime target: []const u8) !void {
    const t = "(" ++ target ++ ")";
    // arc/ellipse step 2: a negative radius is an IndexSizeError ...
    try expect(browser, "throws(() => " ++ t ++ ".arc(0, 0, -1, 0, 1))", "IndexSizeError");
    try expect(browser, "throws(() => " ++ t ++ ".ellipse(0, 0, -1, 1, 0, 0, 1))", "IndexSizeError");
    try expect(browser, "throws(() => " ++ t ++ ".ellipse(0, 0, 1, -1, 0, 0, 1))", "IndexSizeError");
    // ... after step 1's "infinite or NaN, then return".
    try expect(browser, "throws(() => " ++ t ++ ".arc(NaN, 0, -1, 0, 1))", "none");
    try expect(browser, "throws(() => " ++ t ++ ".ellipse(0, 0, -1, 1, Infinity, 0, 1))", "none");
    // arcTo step 3 comes after step 2's "ensure there is a subpath".
    try expect(browser, "throws(() => " ++ t ++ ".arcTo(0, 0, 1, 1, -1))", "IndexSizeError");
    try expect(browser, "throws(() => " ++ t ++ ".arcTo(Infinity, 0, 1, 1, -1))", "none");
    try expect(browser, "throws(() => " ++ t ++ ".arc(0, 0, 0, 0, 1))", "none");
    // roundRect: step 1 (x, y, w, h) returns first; then the radii.
    try expect(browser, "throws(() => " ++ t ++ ".roundRect(NaN, 0, 10, 10, -1))", "none");
    try expect(browser, "throws(() => " ++ t ++ ".roundRect(0, 0, 10, 10, []))", "RangeError");
    try expect(browser, "throws(() => " ++ t ++ ".roundRect(0, 0, 10, 10, [1, 2, 3, 4, 5]))", "RangeError");
    try expect(browser, "throws(() => " ++ t ++ ".roundRect(0, 0, 10, 10, -1))", "RangeError");
    try expect(browser, "throws(() => " ++ t ++ ".roundRect(0, 0, 10, 10, { x: -1, y: 1 }))", "RangeError");
    try expect(browser, "throws(() => " ++ t ++ ".roundRect(0, 0, 10, 10, [1, { x: 1, y: -2 }]))", "RangeError");
    // Step 5: a non-finite radius returns before a later negative one throws.
    try expect(browser, "throws(() => " ++ t ++ ".roundRect(0, 0, 10, 10, [NaN, -1]))", "none");
    try expect(browser, "throws(() => " ++ t ++ ".roundRect(0, 0, 10, 10, [{ x: Infinity, y: 1 }, -1]))", "none");
    try expect(browser, "throws(() => " ++ t ++ ".roundRect(0, 0, 10, 10))", "none");
    try expect(browser, "throws(() => " ++ t ++ ".roundRect(0, 0, -10, 10, [1, 2, { x: 3, y: 4 }]))", "none");
    // Nothing else throws for a non-finite argument.
    try expect(browser, "throws(() => { const p = " ++ t ++ "; p.moveTo(NaN, 0); p.lineTo(0, Infinity); " ++
        "p.quadraticCurveTo(NaN, 0, 0, 0); p.bezierCurveTo(0, 0, 0, 0, 0, -Infinity); p.rect(0, 0, NaN, 1); p.closePath(); })", "none");
}

fn contextRadii() !void {
    const browser = try open();
    defer browser.deinit();
    try radiusChecks(browser, "ctx.beginPath(), ctx");
}

test "canvas1 paths: the context's argument checks run in the spec's order" {
    try onFreshThread(contextRadii);
}

fn path2dRadii() !void {
    const browser = try open();
    defer browser.deinit();
    try radiusChecks(browser, "new Path2D()");
}

test "canvas1 paths: a Path2D's argument checks run in the spec's order" {
    try onFreshThread(path2dRadii);
}

fn constructors() !void {
    const browser = try open();
    defer browser.deinit();
    try expect(browser,
        \\[() => new Path2D(), () => new Path2D(new Path2D('M0 0 L10 10')), () => new Path2D('M 10 10 h 20 v 20 z'),
        \\ () => new Path2D('garbage'), () => new Path2D(''), () => new Path2D('M0 0 L 10'),
        \\ () => new Path2D(undefined)].map(throws).join(',')
    , "none,none,none,none,none,none,none");
    // addPath: a Path2D argument and a DOMMatrix2DInit validated as one.
    try expect(browser, "const p = new Path2D(); const q = new Path2D('M0 0 L1 1');" ++
        \\[() => p.addPath(q), () => p.addPath(q, { a: 2, f: 3 }), () => p.addPath(p),
        \\ () => p.addPath(q, { a: 1, m11: 2 }), () => p.addPath({}), () => p.addPath(q, new DOMMatrix([1, 0, 0, 1, 5, 5]))]
        \\  .map(throws).join(',')
    , "none,none,none,TypeError,TypeError,none");
}

test "canvas1 paths: Path2D's constructor and addPath" {
    try onFreshThread(constructors);
}

fn drawPath() !void {
    const browser = try open();
    defer browser.deinit();
    try expect(browser, "const p = new Path2D('M0 0 h10 v10 z');" ++
        \\[() => ctx.beginPath(), () => ctx.fill(), () => ctx.fill('evenodd'), () => ctx.fill(p), () => ctx.fill(p, 'nonzero'),
        \\ () => ctx.stroke(), () => ctx.stroke(p), () => ctx.clip(), () => ctx.clip('evenodd'), () => ctx.clip(p, 'evenodd'),
        \\ () => ctx.fill('bogus'), () => ctx.clip(p, 'bogus'), () => ctx.stroke({})].map(throws).join(',')
    , "none,none,none,none,none,none,none,none,none,none,TypeError,TypeError,TypeError");
    // The clipping region is drawing state: save/restore/reset carry it.
    try expect(browser, "ctx.save(); ctx.rect(0, 0, 5, 5); ctx.clip(); ctx.restore(); ctx.reset(); 'ok'", "ok");
}

test "canvas1 paths: beginPath, fill, stroke and clip take their overloads" {
    try onFreshThread(drawPath);
}
