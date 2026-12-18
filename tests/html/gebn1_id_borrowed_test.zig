//! Lane gebn1 (GitHub #595): Element.id hands its caller the id attribute's
//! own bytes, BORROWED (`DOMString.interned`), not a heap copy.
//!
//! The copy was most of an `el.id` read: a block on the general allocator,
//! ReleaseSafe's fill of it at the allocation and again at the free, and the
//! copy itself - about 780 of the read's 1,200 instructions (Linux, main
//! e23fab0d3) - before V8 copied the bytes once more into its own string.
//! Blink, WebKit and Gecko copy no attribute value to answer a read: each
//! hands script a string made once from the attribute's shared buffer
//! (Blink's StringCache::V8ExternalString, WebKit's jsStringWithCache,
//! Gecko's XPCStringConvert string buffers).
//!
//! A borrowed value lives as long as the element's attributes are unchanged
//! and the element lives. The binding copies it into a V8 string before
//! anything else runs (v8_FunctionCallbackInfo_SetReturnString:
//! String::NewFromOneByte / NewFromUtf8; the adapter makes no external string
//! of a DOM string), and every native caller reads it before any change.
//! These pin both halves: the value is the element's own bytes, and a string
//! script read survives the attribute's change, its removal, the element's
//! removal and the reuse of the value's storage.
const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const engine = @import("engine");
const runtime = @import("runtime");
const interfaces = @import("interfaces");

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

fn open(html: []const u8) !*browser_mod.Browser {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    errdefer browser.deinit();
    try browser.navigate("about:blank", .window);
    const context = browser.current_context orelse return error.NoPage;
    try context.loadHTML(html, .{ .base_url = "about:blank" });
    return browser;
}

fn expectTrue(browser: *browser_mod.Browser, source: []const u8) !void {
    const held = try browser.evaluateScript(source);
    defer held.release();
    const realm = browser.getRealm() orelse return error.NoRealm;
    if (!engine.toBoolean(realm, held.borrow())) {
        std.debug.print("expected true: {s}\n", .{source});
        return error.TestExpectedTrue;
    }
}

const page_html =
    \\<!doctype html><body>
    \\<div id=card-seven class=c>a</div>
    \\<p id="caf&#233;-&#8364;">utf-8</p>
    \\<span>no id</span>
    \\</body>
;

fn idIsTheElementsOwnBytes() !void {
    const browser = try open(page_html);
    defer browser.deinit();
    const context = browser.current_context orelse return error.NoPage;
    const document = context.document_instance orelse return error.NoDocument;
    const element = (try interfaces.Document.call_getElementById(document, runtime.DOMString.initInterned("card-seven"))) orelse return error.NoSuchElement;

    var first = try interfaces.Element.get_id(element);
    defer first.deinit(element.ctx.allocator);
    var second = try interfaces.Element.get_id(element);
    defer second.deinit(element.ctx.allocator);
    // Borrowed, not copied: the same bytes, the attribute's, on each read.
    try testing.expect(first == .interned);
    try testing.expectEqualStrings("card-seven", first.asSlice());
    try testing.expectEqual(first.asSlice().ptr, second.asSlice().ptr);
}

test "Element.id answers the id attribute's own bytes, borrowed, with no copy" {
    try onFreshThread(idIsTheElementsOwnBytes);
}

fn scriptStringsOutliveTheValue() !void {
    const browser = try open(page_html);
    defer browser.deinit();
    // Read, then change the attribute in every way, then reuse its storage:
    // the strings script holds are its own.
    try expectTrue(browser,
        \\(() => {
        \\  const e = document.getElementById('card-seven');
        \\  const s = e.id;
        \\  e.id = 'a-much-longer-replacement-value-that-moves-storage';
        \\  const t = e.id;
        \\  e.setAttribute('id', 'x');
        \\  e.removeAttribute('id');
        \\  e.remove();
        \\  for (let i = 0; i < 200; i++) { const d = document.createElement('div'); d.id = 'filler-' + i; document.body.append(d); d.remove(); }
        \\  return s === 'card-seven' && s.length === 10 && t === 'a-much-longer-replacement-value-that-moves-storage' && e.id === '';
        \\})()
    );
    // Many reads kept, then every element changed and dropped.
    try expectTrue(browser,
        \\(() => {
        \\  const els = [];
        \\  for (let i = 0; i < 64; i++) { const d = document.createElement('div'); d.id = 'kept-' + i; document.body.append(d); els.push(d); }
        \\  const ids = els.map((d) => d.id);
        \\  els.forEach((d, i) => { d.id = 'zz' + i; d.remove(); });
        \\  return ids.every((s, i) => s === 'kept-' + i);
        \\})()
    );
    // Non-ASCII ids take the binding's UTF-8 and WTF-16 paths.
    try expectTrue(browser,
        \\(() => {
        \\  const p = document.querySelector('p');
        \\  const s = p.id;
        \\  p.id = 'ascii';
        \\  const lone = document.createElement('i');
        \\  lone.id = 'a\uD800b';
        \\  const l = lone.id;
        \\  lone.id = 'cccc';
        \\  return s === 'caf\u00e9-\u20ac' && l === 'a\uD800b' && l.length === 3 && document.querySelector('span').id === '';
        \\})()
    );
}

test "a string script read from Element.id outlives the attribute's change, its removal and the element" {
    try onFreshThread(scriptStringsOutliveTheValue);
}
