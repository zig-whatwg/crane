//! CanvasDrawPath's isPointInPath and isPointInStroke (HTML 4.12.5.1.13):
//! the path's geometry - the winding rules, implicit closing, points on the
//! path inside, the current transformation matrix (a non-invertible one
//! answers false, as the browsers do), Path2D arguments - and the trace's
//! line width, caps, joins, miter limit and dashes (4.12.5.1.4) (lane
//! canvas1, GitHub #221).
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

fn pathHits() !void {
    const browser = try open();
    defer browser.deinit();
    // On the edges inside, 0.01 outside (WPT 2d.path.isPointInPath.edge).
    try expect(browser, "ctx.rect(0, 0, 20, 20); [[0,0],[20,10],[20,20],[10,-0.01],[20.01,10],[10,10]].map(([x, y]) => ctx.isPointInPath(x, y)).join(',')", "true,true,true,false,false,true");
    // Nested rectangles: nonzero fills the hole, evenodd does not; non-finite is false.
    try expect(browser, "ctx.beginPath(); ctx.rect(0, 0, 100, 100); ctx.rect(25, 25, 50, 50); [ctx.isPointInPath(50, 50), ctx.isPointInPath(50, 50, 'evenodd'), ctx.isPointInPath(NaN, 50)].join(',')", "true,false,false");
    // An open subpath is closed implicitly: the triangle's inside.
    try expect(browser, "ctx.beginPath(); ctx.moveTo(0, 0); ctx.lineTo(20, 0); ctx.lineTo(0, 20); [ctx.isPointInPath(5, 5), ctx.isPointInPath(15, 15)].join(',')", "true,false");
    // The current transformation matrix applies as the path is built.
    try expect(browser, "ctx.beginPath(); ctx.translate(50, 0); ctx.rect(0, 0, 20, 20); ctx.resetTransform(); [ctx.isPointInPath(60, 10), ctx.isPointInPath(10, 10)].join(',')", "true,false");
    // A Path2D is transformed by the matrix at the call.
    try expect(browser, "const p = new Path2D('M 0 0 h 10 v 10 h -10 z'); ctx.setTransform(2, 0, 0, 2, 0, 0); const r = [ctx.isPointInPath(p, 15, 15), ctx.isPointInPath(p, 25, 5)].join(','); ctx.resetTransform(); r", "true,false");
    // A non-invertible matrix: false; a huge scale still answers.
    try expect(browser, "ctx.save(); ctx.scale(0, 0); ctx.beginPath(); ctx.rect(-10, -10, 20, 20); const z = ctx.isPointInPath(0, 0); ctx.restore(); ctx.save(); ctx.scale(Number.MAX_VALUE, Number.MAX_VALUE); ctx.beginPath(); ctx.rect(-10, -10, 20, 20); const m = ctx.isPointInPath(0, 0); ctx.restore(); [z, m].join(',')", "false,true");
    // Curves: the lower half disc of arc(50, 25, 10, 0, pi); a bezier lobe.
    try expect(browser, "ctx.beginPath(); ctx.arc(50, 25, 10, 0, Math.PI, false); [ctx.isPointInPath(50, 30), ctx.isPointInPath(50, 20), ctx.isPointInPath(50, 40)].join(',')", "true,false,false");
    try expect(browser, "ctx.beginPath(); ctx.moveTo(25, 25); ctx.bezierCurveTo(50, -50, 50, 100, 75, 25); [ctx.isPointInPath(30, 20), ctx.isPointInPath(55, 30), ctx.isPointInPath(55, 20)].join(',')", "true,true,false");
    // A whole turn the other way round is the whole circle (start 2pi, end 0).
    try expect(browser, "ctx.beginPath(); ctx.ellipse(50, 25, 10, 10, 0, 2 * Math.PI, 0); ctx.isPointInPath(50, 30) && ctx.isPointInPath(50, 20) ? 'whole' : 'none'", "whole");
}

test "canvas1 hit testing: isPointInPath reads the path's area" {
    try onFreshThread(pathHits);
}

fn strokeHits() !void {
    const browser = try open();
    defer browser.deinit();
    // A 10-wide line from (0, 10) to (40, 10) (WPT 2d.path.isPointInStroke.nobitmap).
    try expect(browser, "ctx.lineWidth = 10; ctx.moveTo(0, 10); ctx.lineTo(40, 10); [[20,10],[20,14],[20,20],[60,10],[42,10]].map(([x, y]) => ctx.isPointInStroke(x, y)).join(',')", "true,true,false,false,false");
    // Caps: square reaches half the width past the end, round a disc.
    try expect(browser, "ctx.lineCap = 'square'; const s = [ctx.isPointInStroke(44, 14), ctx.isPointInStroke(46, 10)]; ctx.lineCap = 'round'; s.push(ctx.isPointInStroke(44, 14), ctx.isPointInStroke(43, 12)); s.join(',')", "true,false,false,true");
    // Joins: a right angle at (40, 10) going down; the miter's corner is in,
    // the bevel cuts it off.
    try expect(browser, "ctx.lineCap = 'butt'; ctx.beginPath(); ctx.moveTo(0, 10); ctx.lineTo(40, 10); ctx.lineTo(40, 50); const j = [ctx.isPointInStroke(44, 6)]; ctx.lineJoin = 'bevel'; j.push(ctx.isPointInStroke(44, 6)); ctx.lineJoin = 'miter'; ctx.miterLimit = 1; j.push(ctx.isPointInStroke(44, 6)); j.join(',')", "true,false,false");
    // The matrix at the call scales the trace: under a 2x scale the width
    // is doubled; back at the identity, the same path's trace is not.
    try expect(browser, "ctx.miterLimit = 10; ctx.beginPath(); ctx.scale(2, 2); ctx.moveTo(0, 10); ctx.lineTo(40, 10); const w = [ctx.isPointInStroke(40, 29), ctx.isPointInStroke(40, 31)]; ctx.resetTransform(); w.push(ctx.isPointInStroke(40, 29), ctx.isPointInStroke(40, 24)); w.join(',')", "true,false,false,true");
    // Dashes in the path's units (WPT 2d.path.isPointInStroke.scaleddashes).
    try expect(browser, "ctx.beginPath(); ctx.lineWidth = 1; ctx.setLineDash([10, 21.4159]); ctx.scale(20, 20); ctx.ellipse(6, 10, 5, 5, 0, 2 * Math.PI, false); const d = [[11, 10], [8.70, 14.21], [4.10, 14.63], [3.74, 14.46]].map(([x, y]) => ctx.isPointInStroke(x * 20, y * 20)); ctx.resetTransform(); ctx.setLineDash([]); d.join(',')", "true,true,true,false");
    // A Path2D, and a non-invertible matrix.
    try expect(browser, "ctx.lineWidth = 4; const p = new Path2D('M 0 0 L 100 0'); const r = [ctx.isPointInStroke(p, 50, 1), ctx.isPointInStroke(p, 50, 3)]; ctx.scale(0, 1); r.push(ctx.isPointInStroke(p, 0, 1)); ctx.resetTransform(); r.join(',')", "true,false,false");
}

test "canvas1 hit testing: isPointInStroke reads the trace's width, caps, joins and dashes" {
    try onFreshThread(strokeHits);
}
