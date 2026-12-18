//! Lane qperf1 (GitHub #552): document.getElementsByName's live NodeList,
//! read in any order and after every kind of tree change, answers what HTML's
//! getElementsByName steps answer at that moment - "all the HTML elements in
//! that document that have a name attribute whose value is identical to the
//! elementName argument, in tree order" (HTML 3.1.3).
//!
//! The list keeps the items it counted (Blink's CollectionItemsCache, WebKit's
//! CollectionIndexCache m_cachedList, Gecko's nsContentList mElements) and
//! walks the tree in place, so these pin that a kept list is never read across
//! a change: each check reads the length and every item, backwards, forwards
//! and out of order, against the elements querySelectorAll finds with the same
//! name in the HTML namespace.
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
    \\<div id=first><input id=a1 name=a><p id=a2 name=a>x</p></div>
    \\<section id=mid><span id=b1 name=b></span><div><div><input id=a3 name=a></div></div>
    \\<svg id=svgroot><rect id=s1 name=a /></svg><input id=a4 name=a></section>
    \\<template id=tpl><input id=t1 name=a></template>
    \\<div id=host></div><input id=a5 name=a><input id=e1 name="">
    \\</body>
;

/// `check(name)`: whether the list for `name` reads, in every order, the
/// elements querySelectorAll finds with that name in the HTML namespace -
/// the list's length first or last, and indexes past the end read nothing.
const helpers =
    \\globalThis.expected = (name) => Array.from(document.querySelectorAll('[name]'))
    \\  .filter((e) => e.namespaceURI === 'http://www.w3.org/1999/xhtml' && e.getAttribute('name') === name);
    \\globalThis.check = (name) => {
    \\  const want = expected(name);
    \\  const list = document.getElementsByName(name);
    \\  const n = want.length;
    \\  for (let i = n - 1; i >= 0; i--) if (list[i] !== want[i]) return false;
    \\  if (list.length !== n) return false;
    \\  for (let i = 0; i < n; i++) if (list.item(i) !== want[i]) return false;
    \\  for (let k = 0; k < 3 * n; k++) { const i = (k * 7) % (n || 1); if (n && list[i] !== want[i]) return false; }
    \\  if (list[n] !== undefined || list.item(n) !== null || list.item(n + 5) !== null) return false;
    \\  return list.length === n;
    \\};
    \\0
;

fn readsInAnyOrder() !void {
    const browser = try open(page_html);
    defer browser.deinit();
    try run(browser, helpers);
    try expectTrue(browser, "check('a') && expected('a').map((e) => e.id).join() === 'a1,a2,a3,a4,a5'");
    try expectTrue(browser, "check('b') && check('') && check('nothing')");
    // The list once counted, read again with no change between: the same
    // object, the same items.
    try expectTrue(browser, "(() => { const l = document.getElementsByName('a'); l.length; return l === document.getElementsByName('a') && l[4].id === 'a5' && l[0].id === 'a1' && l[2].id === 'a3'; })()");
}

test "getElementsByName's list reads in any order as tree order, HTML elements only" {
    try onFreshThread(readsInAnyOrder);
}

fn readsAfterEveryChange() !void {
    const browser = try open(page_html);
    defer browser.deinit();
    try run(browser, helpers);
    try run(browser, "globalThis.kept = document.getElementsByName('a'); kept.length; kept[3]; 0");
    // Inserted at the end, at the start, and inside a subtree.
    try expectTrue(browser, "(() => { const e = document.createElement('input'); e.name = 'a'; e.id = 'n1'; document.body.append(e); return check('a') && kept.length === 6 && kept[5] === e; })()");
    try expectTrue(browser, "(() => { const e = document.createElement('img'); e.setAttribute('name', 'a'); first.prepend(e); return check('a') && kept[0] === e; })()");
    try expectTrue(browser, "(() => { const d = document.createElement('div'); d.innerHTML = '<b><i name=a id=deep></i></b>'; mid.firstChild.after(d); return check('a') && kept.length === 8; })()");
    // Removed: the middle, the first, a subtree holding one.
    try expectTrue(browser, "(a3.remove(), check('a') && kept.length === 7)");
    try expectTrue(browser, "(kept[0].remove(), check('a') && kept[0].id === 'a1')");
    try expectTrue(browser, "(document.getElementById('deep').parentNode.parentNode.remove(), check('a') && kept.length === 5)");
    // The name changed, removed, set on another element, made empty.
    try expectTrue(browser, "(a2.setAttribute('name', 'b'), check('a') && check('b') && kept.length === 4)");
    try expectTrue(browser, "(b1.setAttribute('name', 'a'), check('a') && check('b') && kept.length === 5)");
    try expectTrue(browser, "(a4.removeAttribute('name'), check('a') && check(''))");
    try expectTrue(browser, "(a1.name = '', check('a') && check(''))");
    // Moved: the same elements in a new order.
    try expectTrue(browser, "(first.before(a5), check('a') && kept[0] === a5)");
    try expectTrue(browser, "(document.body.append(first), check('a'))");
    // Elements the list never has: in another namespace, a template's
    // contents, a shadow tree, a detached tree.
    try expectTrue(browser, "(() => { const n = kept.length; s1.setAttribute('name', 'a'); const r = document.createElementNS('http://www.w3.org/2000/svg', 'rect'); r.setAttribute('name', 'a'); svgroot.append(r); return check('a') && kept.length === n; })()");
    try expectTrue(browser, "(() => { const n = kept.length; tpl.content.append(Object.assign(document.createElement('input'), { name: 'a' })); return check('a') && kept.length === n; })()");
    try expectTrue(browser, "(() => { const n = kept.length; const root = host.attachShadow({ mode: 'open' }); root.innerHTML = '<input name=a>'; return check('a') && kept.length === n; })()");
    try expectTrue(browser, "(() => { const n = kept.length; const d = document.createElement('div'); d.innerHTML = '<input name=a>'; return check('a') && kept.length === n; })()");
    // Cleared, then filled again.
    try expectTrue(browser, "(document.body.textContent = '', check('a') && kept.length === 0 && kept[0] === undefined)");
    try expectTrue(browser, "(document.body.innerHTML = '<input name=a id=x1><form><input name=a id=x2></form>', check('a') && kept.length === 2 && kept[1].id === 'x2' && kept[0].id === 'x1')");
}

test "a getElementsByName list read after each kind of tree change answers the changed tree" {
    try onFreshThread(readsAfterEveryChange);
}

fn interleavedLists() !void {
    const browser = try open(page_html);
    defer browser.deinit();
    try run(browser, helpers);
    // Several lists read in turn with indexes that go down as well as up,
    // as a script reading l[i % 20] of five names does, with a change every
    // few reads.
    try run(browser,
        \\const holder = document.createElement('div');
        \\document.body.append(holder);
        \\for (let i = 0; i < 60; i++) { const e = document.createElement(i % 3 ? 'input' : 'select'); e.name = 'f' + (i % 5); e.id = 'f-' + i; holder.append(e); }
        \\globalThis.ok = true;
        \\for (let i = 0; i < 400; i++) {
        \\  const name = 'f' + (i % 5);
        \\  const l = document.getElementsByName(name);
        \\  const want = expected(name);
        \\  if (l.length !== want.length || l[i % 12] !== want[i % 12]) { ok = false; break; }
        \\  if (i % 37 === 0) holder.append(holder.firstElementChild);
        \\  if (i % 53 === 0) holder.firstElementChild.name = 'f' + ((i + 1) % 5);
        \\}
        \\0
    );
    try expectTrue(browser, "ok");
}

test "getElementsByName lists read in turn, indexes up and down, with changes between, stay exact" {
    try onFreshThread(interleavedLists);
}
