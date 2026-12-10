//! CanvasFillStrokeStyles' gradients and patterns (HTML 4.12.5.1.10) and
//! CanvasSettings.getContextAttributes (4.12.5.1.2) on both 2D contexts:
//! the factories' and addColorStop's exceptions, createPattern's usability
//! and repetition checks, fillStyle/strokeStyle holding the very object
//! they were given - in the current drawing state and on the save() stack,
//! across collections - and the settings the context was created with
//! (lane canvas1, GitHub #221).
const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const runtime = @import("runtime");
const engine = @import("engine");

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
    try expect(browser,
        \\globalThis.ctx = document.getElementById('c').getContext('2d');
        \\globalThis.throws = (f) => { try { f(); return 'none'; } catch (e) { return e.name; } };
        \\globalThis.source = document.createElement('canvas'); source.width = 2; source.height = 2;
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

/// Two full collections with the page's realm entered, then turns of the
/// event loop that free what they collected - three times.
fn collect(browser: *browser_mod.Browser) !void {
    const realm = browser.getRealm() orelse return error.NoRealm;
    const Collect = struct {
        realm: runtime.Context,

        fn run(data: ?*anyopaque) void {
            const self: *@This() = @ptrCast(@alignCast(data.?));
            if (self.realm.agent) |agent| {
                engine.requestGarbageCollection(agent);
                engine.requestGarbageCollection(agent);
            }
        }
    };
    var entered: Collect = .{ .realm = realm };
    for (0..3) |_| {
        try engine.runInRealm(realm, Collect.run, &entered);
        for (0..5) |_| _ = try browser.runEventLoopBlocking(5);
    }
}

fn gradients() !void {
    const browser = try open();
    defer browser.deinit();
    try expect(browser,
        \\[ctx.createLinearGradient(0, 0, 1, 1), ctx.createRadialGradient(0, 0, 1, 0, 0, 2), ctx.createConicGradient(0, 5, 5)]
        \\  .map((g) => g instanceof CanvasGradient).join(',')
    , "true,true,true");
    // createRadialGradient: "If either of r0 or r1 are negative, then an
    // IndexSizeError"; the arguments are restricted doubles (TypeError).
    try expect(browser,
        \\[() => ctx.createRadialGradient(0, 0, -1, 0, 0, 1), () => ctx.createRadialGradient(0, 0, 1, 0, 0, -1),
        \\ () => ctx.createRadialGradient(0, 0, 0, 0, 0, 0), () => ctx.createLinearGradient(NaN, 0, 1, 1),
        \\ () => ctx.createConicGradient(Infinity, 0, 0), () => ctx.createRadialGradient(0, 0, 1, 0, Infinity, 1)]
        \\  .map(throws).join(',')
    , "IndexSizeError,IndexSizeError,none,TypeError,TypeError,TypeError");
    // addColorStop: offset out of [0, 1] (step 1) before the colour (step 3).
    try expect(browser,
        \\const g = ctx.createLinearGradient(0, 0, 10, 0);
        \\[() => g.addColorStop(0, 'red'), () => g.addColorStop(1, '#00ff0080'), () => g.addColorStop(0.5, 'currentcolor'),
        \\ () => g.addColorStop(-0.1, 'red'), () => g.addColorStop(1.1, 'nonsense'), () => g.addColorStop(0.5, 'nonsense'),
        \\ () => g.addColorStop(0.5, ''), () => g.addColorStop(NaN, 'red'), () => g.addColorStop(Infinity, 'red')]
        \\  .map(throws).join(',')
    , "none,none,none,IndexSizeError,IndexSizeError,SyntaxError,SyntaxError,TypeError,TypeError");
}

test "canvas1 styles: the gradient factories and addColorStop check their arguments" {
    try onFreshThread(gradients);
}

fn patterns() !void {
    const browser = try open();
    defer browser.deinit();
    try expect(browser,
        \\['repeat', 'repeat-x', 'repeat-y', 'no-repeat', '', null].map((r) => ctx.createPattern(source, r) instanceof CanvasPattern).join(',')
    , "true,true,true,true,true,true");
    // Step 5: anything else is a SyntaxError - identical, case-sensitive.
    try expect(browser,
        \\['Repeat', 'repeat ', 'round', 'null'].map((r) => throws(() => ctx.createPattern(source, r))).join(',')
    , "SyntaxError,SyntaxError,SyntaxError,SyntaxError");
    // Usability first: a canvas with a zero dimension is an
    // InvalidStateError (step 1), whatever the repetition.
    try expect(browser,
        \\const empty = document.createElement('canvas'); empty.width = 0;
        \\[throws(() => ctx.createPattern(empty, 'repeat')), throws(() => ctx.createPattern(empty, 'bogus'))].join(',')
    , "InvalidStateError,InvalidStateError");
    // An img that is not fully decodable is "bad": null (step 2), before
    // the repetition is looked at; so is an SVG image element, whose image
    // Crane does not load (WPT 2d.pattern.image.nosrc,
    // 2d.pattern.svgimage.zerowidth).
    try expect(browser, "String(ctx.createPattern(new Image(), 'bogus'))", "null");
    try expect(browser, "String(ctx.createPattern(document.createElementNS('http://www.w3.org/2000/svg', 'image'), 'repeat'))", "null");
    // CanvasPattern.setTransform(DOMMatrix2DInit).
    try expect(browser,
        \\const p = ctx.createPattern(source, 'repeat');
        \\[() => p.setTransform(), () => p.setTransform({ a: 2, e: 3 }), () => p.setTransform(new DOMMatrix()),
        \\ () => p.setTransform({ a: 1, m11: 2 }), () => p.setTransform({ e: NaN })].map(throws).join(',')
    , "none,none,none,TypeError,none");
}

test "canvas1 styles: createPattern checks usability, then the repetition" {
    try onFreshThread(patterns);
}

fn identity() !void {
    const browser = try open();
    defer browser.deinit();
    try expect(browser,
        \\const g = ctx.createLinearGradient(0, 0, 1, 1), p = ctx.createPattern(source, 'repeat');
        \\ctx.fillStyle = g; ctx.strokeStyle = p;
        \\const kept = [ctx.fillStyle === g, ctx.strokeStyle === p];
        \\ctx.save(); ctx.fillStyle = 'red'; ctx.strokeStyle = g; kept.push(ctx.fillStyle === '#ff0000', ctx.strokeStyle === g);
        \\ctx.restore(); kept.push(ctx.fillStyle === g, ctx.strokeStyle === p);
        \\// An invalid colour string leaves the gradient in place.
        \\ctx.fillStyle = 'not a colour'; kept.push(ctx.fillStyle === g);
        \\const o = new OffscreenCanvas(1, 1).getContext('2d'); const og = o.createRadialGradient(0, 0, 1, 1, 1, 2);
        \\o.fillStyle = og; kept.push(o.fillStyle === og, og instanceof CanvasGradient);
        \\kept.join(',')
    , "true,true,true,true,true,true,true,true,true");
}

test "canvas1 styles: fillStyle and strokeStyle return the gradient or pattern they hold" {
    try onFreshThread(identity);
}

fn heldAcrossCollections() !void {
    const browser = try open();
    defer browser.deinit();
    // Each style is reachable only from the context's state: script drops
    // its own reference before the collections.
    try expect(browser,
        \\globalThis.make = (mark) => { const g = ctx.createLinearGradient(0, 0, 1, 1); g.mark = mark; return g; };
        \\globalThis.pat = (mark) => { const p = ctx.createPattern(source, 'repeat'); p.mark = mark; return p; };
        \\// Replaced at the current depth: the first goes, the second stays.
        \\ctx.fillStyle = make('replaced'); ctx.fillStyle = make('current');
        \\// Held on the stack through save().
        \\ctx.strokeStyle = pat('saved'); ctx.save(); ctx.strokeStyle = 'blue';
        \\'ok'
    , "ok");
    try collect(browser);
    try expect(browser, "[ctx.fillStyle.mark, ctx.strokeStyle].join(',')", "current,#0000ff");
    try expect(browser, "ctx.restore(); ctx.strokeStyle.mark", "saved");
    // Released on restore and on reset: the context lets them go and keeps
    // working.
    try expect(browser,
        \\ctx.save(); ctx.fillStyle = make('popped'); ctx.restore();
        \\globalThis.other = source.getContext('2d');
        \\other.fillStyle = make('reset-current'); other.save(); other.save(); other.strokeStyle = pat('deep'); other.reset();
        \\[ctx.fillStyle.mark, other.fillStyle, other.strokeStyle].join(',')
    , "current,#000000,#000000");
    try collect(browser);
    try expect(browser, "[ctx.fillStyle.mark, other.fillStyle, other.strokeStyle].join(',')", "current,#000000,#000000");
    // The context itself collected while it holds styles, current and
    // saved: nothing is left behind (std.testing.allocator checks).
    try expect(browser,
        \\(() => { const c = document.createElement('canvas').getContext('2d'); c.fillStyle = make('orphan');
        \\  c.save(); c.strokeStyle = pat('orphan-saved'); c.save(); c.fillStyle = 'red';
        \\  const o = new OffscreenCanvas(1, 1).getContext('2d'); o.fillStyle = o.createConicGradient(0, 0, 0); o.save(); })();
        \\'ok'
    , "ok");
    try collect(browser);
    try expect(browser, "ctx.fillStyle.mark", "current");
}

test "canvas1 styles: a held gradient or pattern survives collections until replaced, popped or reset" {
    try onFreshThread(heldAcrossCollections);
}

fn settings() !void {
    const browser = try open();
    defer browser.deinit();
    const attributes = "(a) => [a.alpha, a.desynchronized, a.colorSpace, a.colorType, a.willReadFrequently].join(',')";
    try expect(browser, "(" ++ attributes ++ ")(ctx.getContextAttributes())", "true,false,srgb,unorm8,false");
    try expect(browser,
        \\const c = document.createElement('canvas');
        \\(
    ++ attributes ++
        \\)(c.getContext('2d', { alpha: false, willReadFrequently: true, colorSpace: 'display-p3', colorType: 'float16' }).getContextAttributes())
    , "false,false,display-p3,float16,true");
    // getContext's step 1: options that are not an object are null - every
    // setting its default, no TypeError (WPT 2d.canvas.context.extraargs.create).
    try expect(browser,
        \\[false, 123, 'test', null, undefined, Symbol.hasInstance].map((o) => {
        \\  const c = document.createElement('canvas').getContext('2d', o);
        \\  return c === null ? 'null' : String(c.getContextAttributes().alpha); }).join(',')
    , "true,true,true,true,true,true");
    // The 2D context creation algorithm's step 1 converts the options: an
    // invalid enum value is a TypeError, and a second getContext returns
    // the first context whatever its options say.
    try expect(browser,
        \\const d = document.createElement('canvas');
        \\[throws(() => d.getContext('2d', { colorSpace: 'bogus' })), String(d.getContext('2d', { alpha: false }).getContextAttributes().alpha),
        \\ String(d.getContext('2d', { alpha: true }).getContextAttributes().alpha)].join(',')
    , "TypeError,false,false");
    try expect(browser,
        \\(
    ++ attributes ++
        \\)(new OffscreenCanvas(1, 1).getContext('2d', { desynchronized: true, willReadFrequently: true }).getContextAttributes())
    , "true,true,srgb,unorm8,true");
}

test "canvas1 styles: getContextAttributes returns the settings the context was made with" {
    try onFreshThread(settings);
}
