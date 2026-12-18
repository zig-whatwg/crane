//! Lane gebn1 (GitHub #595): document.getElementsByName's live NodeList
//! answers HTML 3.1.3's steps - "all the HTML elements in that document that
//! have a name attribute whose value is identical to the elementName
//! argument, in tree order" - on every read path, now that its walk finds
//! the root's tree node and its Browser's tables only on its first step.
//!
//! A read that walks from the kept cursor calls the walk's `next` before any
//! `first` (live_collections.IndexCache.item): these read items forward and
//! backward with no count before them, after each kind of change, and pin the
//! value rules - case-sensitive, the HTML namespace only, the light tree of
//! the document only (no shadow tree, no template contents).
const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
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

fn open(html: []const u8) !*browser_mod.Browser {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    errdefer browser.deinit();
    try browser.navigate("about:blank", .window);
    const context = browser.current_context orelse return error.NoPage;
    try context.loadHTML(html, .{ .base_url = "about:blank" });
    return browser;
}

fn run(browser: *browser_mod.Browser, source: []const u8) !void {
    const held = try browser.evaluateScript(source);
    held.release();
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
    \\<form id=f><input id=a1 name=f1><input id=b1 name=F1><input id=a2 name=f1></form>
    \\<div id=host></div>
    \\<svg><rect id=s1 name=f1 /></svg><math><mi id=m1 name=f1>x</mi></math>
    \\<template><input id=t1 name=f1></template>
    \\<p id=a3 name=f1>p</p><img id=a4 name=f1><input id=a5 name=f1>
    \\</body>
;

/// `ids(list, order)`: the ids `list` reads at the indexes of `order`, with
/// no `.length` before them.
const helpers =
    \\globalThis.ids = (list, order) => order.map((i) => (list[i] ? list[i].id : '-')).join();
    \\const shadow = host.attachShadow({ mode: 'open' });
    \\shadow.innerHTML = '<input id=sh1 name=f1>';
    \\0
;

fn readsFromTheCursorBeforeAnyCount() !void {
    const browser = try open(page_html);
    defer browser.deinit();
    try run(browser, helpers);
    // Forward from the cursor, past the end, then backward: each read is a
    // walk of its own, the first of them from the kept item.
    try expectTrue(browser, "(() => { const l = document.getElementsByName('f1'); return ids(l, [0, 2, 4, 5, 3, 1, 0]) === 'a1,a3,a5,-,a4,a2,a1' && l.length === 5; })()");
    // item() takes the same paths.
    try expectTrue(browser, "(() => { const l = document.getElementsByName('f1'); const r = [l.item(1), l.item(3), l.item(9)]; return r[0].id === 'a2' && r[1].id === 'a4' && r[2] === null; })()");
}

test "getElementsByName's list reads items from its cursor before any count, in tree order" {
    try onFreshThread(readsFromTheCursorBeforeAnyCount);
}

fn valueRules() !void {
    const browser = try open(page_html);
    defer browser.deinit();
    try run(browser, helpers);
    // Identical: case matters.
    try expectTrue(browser, "document.getElementsByName('F1').length === 1 && document.getElementsByName('F1')[0].id === 'b1' && document.getElementsByName('f').length === 0");
    // The HTML namespace only; no shadow tree, no template contents.
    try expectTrue(browser, "Array.from(document.getElementsByName('f1')).map((e) => e.id).join() === 'a1,a2,a3,a4,a5'");
    // Still none after a shadow tree or a template gains another.
    try expectTrue(browser, "(() => { const l = document.getElementsByName('f1'); l.length; shadow.append(Object.assign(document.createElement('input'), { name: 'f1' })); document.querySelector('template').content.append(Object.assign(document.createElement('input'), { name: 'f1' })); return l.length === 5 && ids(l, [4, 0]) === 'a5,a1'; })()");
}

test "getElementsByName's list is case-sensitive, HTML elements only, and the document's light tree only" {
    try onFreshThread(valueRules);
}

fn readsAfterChangesWithNoCount() !void {
    const browser = try open(page_html);
    defer browser.deinit();
    try run(browser, helpers);
    try run(browser, "globalThis.kept = document.getElementsByName('f1'); ids(kept, [0, 3]); 0");
    // A name changed, then read from the cursor with no count.
    try expectTrue(browser, "(a2.setAttribute('name', 'zz'), ids(kept, [0, 1, 3]) === 'a1,a3,a5')");
    try expectTrue(browser, "(b1.name = 'f1', ids(kept, [2, 1, 0]) === 'a3,b1,a1')");
    // Removed and inserted.
    try expectTrue(browser, "(a3.remove(), ids(kept, [0, 2, 1]) === 'a1,a4,b1')");
    try expectTrue(browser, "(() => { const e = document.createElement('input'); e.name = 'f1'; e.id = 'n1'; document.body.prepend(e); return ids(kept, [1, 0, 4]) === 'a1,n1,a5' && kept.length === 5; })()");
    // Moved into a shadow tree: gone from the list.
    try expectTrue(browser, "(shadow.append(a5), ids(kept, [3, 4]) === 'a4,-' && kept.length === 4)");
}

test "getElementsByName's list reads from its cursor after name changes, removals, insertions and moves" {
    try onFreshThread(readsAfterChangesWithNoCount);
}
