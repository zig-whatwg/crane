//! document.adoptedStyleSheets and a shadow root's - an
//! ObservableArray<CSSStyleSheet> (CSSOM 6.2.3) - through every proxy trap
//! WebIDL 3.10 defines, the Array.prototype methods that go through them,
//! and the attribute setter's order (lane oarray2; queue 67).
//!
//! Without a `has` trap, `adoptedStyleSheets.map(...)` skipped every sheet
//! and reverse/sort/splice threw a TypeError (wpt.fyi: css/cssom/
//! adoptedstylesheets-observablearray.html "should allow mutation in-place"
//! passes in Chrome 158, Firefox 161 and Safari 27.2; Crane 2 of 5). The
//! setter emptied the array before it converted each value, so a value that
//! is no CSSStyleSheet left the sheets before it adopted (WebIDL 4.5.10.10:
//! the conversion to sequence<T> comes first, then "set the length" to 0;
//! Blink's PerformAttributeSet does the same).
//!
//! Each test runs on a thread of its own: it starts a Browser, and tests/html
//! is one process.
const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");

fn onFreshThread(comptime body: fn () anyerror!void) !void {
    const Run = struct {
        failure: ?anyerror = null,
        fn thread(self: *@This()) void {
            body() catch |err| {
                self.failure = err;
            };
        }
    };
    var run: Run = .{};
    const thread = try std.Thread.spawn(.{}, Run.thread, .{&run});
    thread.join();
    if (run.failure) |err| {
        std.debug.print("failed with {s}\n", .{@errorName(err)});
        return err;
    }
}

/// A Browser on a page with three constructed sheets (`s0`..`s2`, each
/// making #t a color), a non-constructed one (`plain`), a shadow root
/// (`root`) and a helper `color()` reading #t's computed color.
fn openPage() !*browser_mod.Browser {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    errdefer browser.deinit();
    try browser.navigate("about:blank", .window);
    const page = browser.current_context orelse return error.NoPage;
    try page.loadHTML(
        \\<!doctype html><title>oarray2</title><style id=plain>#t { color: rgb(9, 9, 9); }</style><div id=t></div><div id=host></div>
        \\<script>
        \\  globalThis.s = [0, 1, 2].map((i) => { const x = new CSSStyleSheet(); x.replaceSync('#t { color: rgb(' + i + ', 0, 0) !important; }'); return x; });
        \\  globalThis.plain = document.getElementById('plain').sheet;
        \\  globalThis.root = document.getElementById('host').attachShadow({ mode: 'open' });
        \\  globalThis.color = () => getComputedStyle(document.getElementById('t')).color;
        \\  globalThis.ids = (a) => { const r = []; for (let i = 0; i < a.length; i++) r.push(s.indexOf(a[i])); return r.join(); };
        \\</script>
    , .{ .base_url = "http://example.test/oarray2" });
    return browser;
}

fn expectEval(browser: *browser_mod.Browser, source: []const u8, expected: []const u8) !void {
    const page = browser.current_context orelse return error.NoPage;
    const result = try page.evaluateScriptToString(source, testing.allocator);
    defer testing.allocator.free(result);
    if (!std.mem.eql(u8, expected, result)) std.debug.print("script: {s}\n", .{source});
    try testing.expectEqualStrings(expected, result);
}

test "adoptedStyleSheets: Array.prototype methods see every sheet, and what they change is what the cascade reads" {
    try onFreshThread(struct {
        fn body() !void {
            const browser = try openPage();
            defer browser.deinit();
            try expectEval(browser, "{ const a = document.adoptedStyleSheets; a.push(s[0], s[1], s[2]); [a.map((x) => s.indexOf(x)).join(), a.filter((x) => x !== s[1]).length, a.indexOf(s[2]), a.includes(s[1]), 1 in a, 3 in a, color()].join('|') }", "0,1,2|2|2|true|true|false|rgb(2, 0, 0)");
            try expectEval(browser, "{ const a = document.adoptedStyleSheets; a.reverse(); const r = [ids(a), color()]; a.sort((x, y) => s.indexOf(x) - s.indexOf(y)); r.push(ids(a), color()); a.splice(1, 1); r.push(ids(a), color()); a.splice(0, 1, s[1]); r.push(ids(a), color()); r.join('|') }", "2,1,0|rgb(0, 0, 0)|0,1,2|rgb(2, 0, 0)|0,2|rgb(2, 0, 0)|1,2|rgb(2, 0, 0)");
            try expectEval(browser, "{ const a = document.adoptedStyleSheets; a.length = 1; const r = [ids(a), color()]; a.unshift(s[2]); r.push(ids(a), color(), Array.isArray(a), JSON.stringify(Object.keys(a))); r.join('|') }", "1|rgb(1, 0, 0)|2,1|rgb(1, 0, 0)|true|[\"0\",\"1\"]");
        }
    }.body);
}

test "adoptedStyleSheets: each trap converts to CSSStyleSheet and runs the set steps; descriptors keep their shape" {
    try onFreshThread(struct {
        fn body() !void {
            const browser = try openPage();
            defer browser.deinit();
            // defineProperty (3.10.1): an index's [[Value]] is "set the indexed
            // value" - converted (TypeError) and the owner's set steps
            // (NotAllowedError for a sheet not constructed).
            try expectEval(browser, "{ const a = root.adoptedStyleSheets; Object.defineProperty(a, 0, { value: s[0] }); const r = [ids(a)]; for (const v of [{}, plain]) { try { Object.defineProperty(a, 1, { value: v }); r.push('no throw'); } catch (e) { r.push(e.name); } } r.push(ids(a), Reflect.defineProperty(a, 0, { value: s[1], enumerable: false }), ids(a)); r.join('|') }", "0|TypeError|NotAllowedError|0|false|0");
            // The set trap the same way, and preventExtensions refuses.
            try expectEval(browser, "{ const a = root.adoptedStyleSheets; const r = []; for (const v of [null, 'x', plain]) { try { a[1] = v; r.push('no throw'); } catch (e) { r.push(e.name); } } try { Object.preventExtensions(a); r.push('no throw'); } catch (e) { r.push(e.name); } r.push(Object.isExtensible(a), ids(a)); r.join('|') }", "TypeError|TypeError|NotAllowedError|TypeError|true|0");
            // getOwnPropertyDescriptor (3.10.4) and Object.keys, which threw.
            try expectEval(browser, "{ const a = root.adoptedStyleSheets; const l = Object.getOwnPropertyDescriptor(a, 'length'); const i = Object.getOwnPropertyDescriptor(a, 0); [l.configurable, l.enumerable, l.writable, l.value, i.value === s[0], i.configurable, Object.keys(a).join(), a.hasOwnProperty('push')].join() }", "false,false,true,1,true,true,0,false");
        }
    }.body);
}

test "adoptedStyleSheets setter: the whole sequence converts to CSSStyleSheet before the array changes" {
    try onFreshThread(struct {
        fn body() !void {
            const browser = try openPage();
            defer browser.deinit();
            // WebIDL 4.5.10.10: 1. newValues = V converted to sequence<T> (a
            // TypeError here leaves the backing list as it was); 3. set the
            // length to 0; 5. each set step, then append (a NotAllowedError
            // there stops with the sheets before it adopted).
            try expectEval(browser, "{ document.adoptedStyleSheets = [s[0]]; const r = []; try { document.adoptedStyleSheets = [s[1], {}]; r.push('no throw'); } catch (e) { r.push(e.name); } r.push(ids(document.adoptedStyleSheets), color()); try { document.adoptedStyleSheets = [s[2], plain, s[1]]; r.push('no throw'); } catch (e) { r.push(e.name); } r.push(ids(document.adoptedStyleSheets), color()); r.join('|') }", "TypeError|0|rgb(0, 0, 0)|NotAllowedError|2|rgb(2, 0, 0)");
            // A set step that throws partway, from a longer list: every old
            // value goes (the length set to 0), then the values before the
            // throw are the list - in place of three sheets, one.
            try expectEval(browser, "{ root.adoptedStyleSheets = [s[0], s[1], s[2]]; let r; try { root.adoptedStyleSheets = [s[2], plain, s[1]]; r = 'no throw'; } catch (e) { r = e.name; } [r, ids(root.adoptedStyleSheets), root.adoptedStyleSheets.length, root.adoptedStyleSheets[1] === undefined, Object.keys(root.adoptedStyleSheets).join()].join('|') }", "NotAllowedError|2|1|true|0");
            // And the shorter list replaces the longer one whole.
            try expectEval(browser, "{ root.adoptedStyleSheets = [s[0], s[1], s[2]]; root.adoptedStyleSheets = [s[1]]; [ids(root.adoptedStyleSheets), root.adoptedStyleSheets.length].join('|') }", "1|1");
        }
    }.body);
}
