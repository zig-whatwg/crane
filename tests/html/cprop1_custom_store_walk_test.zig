//! GH #426: a page that declares many custom properties on every element
//! (nytimes.com: one `:root, :where(:root *)` rule gives each element 180,
//! 72 of them with var(); Tailwind does the same on `*`) resolves them once
//! per (parent records, custom-declaring blocks), not once per element - the
//! custom-property store cache (css/custom_store_cache.zig; Ladybird's
//! StoreCache design) - and every element still computes what the full
//! cascade computes.
//!
//! The rows here carry style attributes of their own (no custom property in
//! them), so each row misses the matched-properties cache and runs the
//! cascade, as ~644 nytimes.com elements do per style walk; the custom
//! property block is the same for every row and so is the parent's record.
const std = @import("std");
const testing = std.testing;
const dom = @import("dom");
const css = dom.style.css;
const helpers = @import("edges_node_holders_helpers.zig");

const StoreCache = css.custom_store_cache.StoreCache;

fn storeOf(page: helpers.Page) !*StoreCache {
    const document = page.browser.current_context.?.document_instance.?;
    const engine = dom.style.engine.engineOf(document) orelse return error.NoEngine;
    const cache = engine.matched_properties orelse return error.NoMatchedPropertiesCache;
    return &cache.custom_store;
}

/// 180 custom properties on every element: 10 plain lengths, 72 var()
/// values over them, 98 plain idents - the nytimes.com rule's shape.
const big_rule_script =
    \\const decls = [];
    \\for (let i = 0; i < 10; i++) decls.push('--b' + i + ': ' + i + 'px');
    \\for (let j = 0; j < 72; j++) decls.push('--v' + j + ': calc(var(--b' + (j % 10) + ') + ' + j + 'px)');
    \\for (let j = 0; j < 98; j++) decls.push('--t' + j + ': t' + j);
    \\globalThis.cprop1BigRule = ':root, :where(:root *) { ' + decls.join('; ') + ' }';
;

fn manyRowsResolveOnce() !void {
    const page = try helpers.Page.open();
    defer page.close();
    try page.run(big_rule_script);
    try page.run(
        \\document.head.insertAdjacentHTML('beforeend', '<style>' + cprop1BigRule + ' #list > div { padding-left: var(--v5); }</style>');
        \\document.body.innerHTML = '<div id="list"></div>';
        \\const list = document.getElementById('list');
        \\for (let i = 0; i < 200; i++) {
        \\  const e = document.createElement('div');
        \\  e.setAttribute('style', 'margin-left: ' + i + 'px');
        \\  list.append(e);
        \\}
        \\const got = [...list.children].map((e) => getComputedStyle(e).paddingLeft + '|' + getComputedStyle(e).getPropertyValue('--v71') + '|' + getComputedStyle(e).marginLeft);
        \\const bad = got.filter((g, i) => g !== '10px|calc(1px + 71px)|' + i + 'px');
        \\if (bad.length) throw new Error(bad.length + ' rows wrong: ' + bad.slice(0, 3).join());
    );
    const store = try storeOf(page);
    std.debug.print("\nCPROP1 200 rows: lookups {d} hits {d} added {d} resolved {d} restated {d}\n", .{ store.lookups, store.hits, store.added, store.resolved, store.restated });
    // The root resolves its 180; the first element under it resolves the
    // var() ones (its plain values restate the root's); every element after
    // takes the records: the rows, #list, and the head's elements.
    try testing.expect(store.hits >= 200);
    try testing.expect(store.resolved <= 3 * 180);
}

test "200 rows that each run the cascade, under one rule giving every element 180 custom properties, resolve them once, not once per row" {
    try helpers.onFreshThread(manyRowsResolveOnce);
}

fn rowsPage(page: helpers.Page, css_text: []const u8, row_count: usize, row_attributes: []const u8) !void {
    var buffer: [4096]u8 = undefined;
    const script = try std.fmt.bufPrint(&buffer,
        \\document.head.insertAdjacentHTML('beforeend', '<style>' + {f} + '</style>');
        \\document.body.innerHTML = '<div id="list"></div>';
        \\{{
        \\  const list = document.getElementById('list');
        \\  for (let i = 0; i < {d}; i++) {{
        \\    const e = document.createElement('div');
        \\    e.className = 'row';
        \\    const attrs = {f}.replace(/N/g, String(i));
        \\    for (const pair of attrs.split('|')) if (pair) e.setAttribute(pair.slice(0, pair.indexOf('=')), pair.slice(pair.indexOf('=') + 1));
        \\    list.append(e);
        \\  }}
        \\}}
    , .{ std.json.fmt(css_text, .{}), row_count, std.json.fmt(row_attributes, .{}) });
    try page.run(script);
}

fn typedRowsComputeTheirOwn() !void {
    const page = try helpers.Page.open();
    defer page.close();
    // A registered <length> computes against each row's own font size: rows
    // with different font sizes never share a record (a hit would hand the
    // second row the first one's px).
    try page.run("CSS.registerProperty({ name: '--len', syntax: '<length>', inherits: true, initialValue: '0px' });");
    try rowsPage(page, ".row { --len: 2em; --plain: p; padding-left: var(--len); }", 10, "style=font-size: 1Npx; margin-left: Npx");
    try page.run(
        \\const rows = [...document.getElementById('list').children];
        \\const got = rows.map((e) => getComputedStyle(e).getPropertyValue('--len') + '|' + getComputedStyle(e).paddingLeft);
        \\const want = rows.map((e, i) => (2 * (10 + i)) + 'px|' + (2 * (10 + i)) + 'px');
        \\if (got.join() !== want.join()) throw new Error(got.join() + ' vs ' + want.join());
    );
    const store = try storeOf(page);
    try testing.expectEqual(@as(u32, 0), store.added);
}

test "rows whose registered <length> custom property computes against their own font size never share a record" {
    try helpers.onFreshThread(typedRowsComputeTheirOwn);
}

fn attrRowsComputeTheirOwn() !void {
    const page = try helpers.Page.open();
    defer page.close();
    // attr() reads the element's attribute: every row its own value.
    try rowsPage(page, ".row { --a: attr(data-v); --b: plain; }", 10, "data-v=vN|style=margin-left: Npx");
    try page.run(
        \\const rows = [...document.getElementById('list').children];
        \\const got = rows.map((e) => getComputedStyle(e).getPropertyValue('--a'));
        \\const bad = got.filter((g, i) => !g.includes('v' + i));
        \\if (bad.length) throw new Error(got.join());
    );
    const store = try storeOf(page);
    try testing.expectEqual(@as(u32, 0), store.added);
}

test "rows whose custom property reads attr() never share a record" {
    try helpers.onFreshThread(attrRowsComputeTheirOwn);
}

fn ownBlocksComputeTheirOwn() !void {
    const page = try helpers.Page.open();
    defer page.close();
    // A style attribute's custom declarations are the element's own: never
    // looked up, and a rewrite in place is read again.
    try rowsPage(page, ".row { --d: calc(var(--i) * 2); }", 8, "style=--i: N");
    try page.run(
        \\const rows = [...document.getElementById('list').children];
        \\const read = () => rows.map((e) => getComputedStyle(e).getPropertyValue('--d')).join();
        \\const want = rows.map((e, i) => 'calc(' + i + ' * 2)').join();
        \\if (read() !== want) throw new Error(read());
        \\rows[3].setAttribute('style', '--i: 99');
        \\const after = read();
        \\if (after !== want.replace('calc(3 * 2)', 'calc(99 * 2)')) throw new Error(after);
    );
}

test "rows whose custom properties come from their own style attributes compute their own, also after a rewrite in place" {
    try helpers.onFreshThread(ownBlocksComputeTheirOwn);
}

fn ruleRewriteInPlace() !void {
    const page = try helpers.Page.open();
    defer page.close();
    // A CSSOM write to the rule rewrites its block at the same address; the
    // rules epoch it moves clears the store before any lookup.
    try rowsPage(page, ".row { --w: 3px; --x: calc(var(--w) + 1px); padding-left: var(--x); }", 20, "style=margin-left: Npx");
    try page.run(
        \\const rows = [...document.getElementById('list').children];
        \\const pads = () => rows.map((e) => getComputedStyle(e).getPropertyValue('--x')).join();
        \\if (pads() !== rows.map(() => 'calc(3px + 1px)').join()) throw new Error(pads());
        \\const sheet = document.styleSheets[document.styleSheets.length - 1];
        \\sheet.cssRules[0].style.setProperty('--w', '7px');
        \\if (pads() !== rows.map(() => 'calc(7px + 1px)').join()) throw new Error('after: ' + pads());
    );
    const store = try storeOf(page);
    try testing.expect(store.hits >= 19);
}

test "a CSSOM write to the rule declaring the custom properties is read by every row" {
    try helpers.onFreshThread(ruleRewriteInPlace);
}

fn nonInheritedInherit() !void {
    const page = try helpers.Page.open();
    defer page.close();
    // `inherit` of an inherits: false property reads the parent's own
    // record: a hit records that read too, so a change of the parent's value
    // reaches every row.
    try page.run("CSS.registerProperty({ name: '--n', syntax: '*', inherits: false, initialValue: 'init' });");
    try rowsPage(page, "#list { --n: P; } .row { --n: inherit; --m: 1; }", 10, "style=margin-left: Npx");
    try page.run(
        \\const list = document.getElementById('list');
        \\const rows = [...list.children];
        \\const read = () => rows.map((e) => getComputedStyle(e).getPropertyValue('--n').trim()).join();
        \\if (read() !== rows.map(() => 'P').join()) throw new Error(read());
        \\list.style.setProperty('--n', 'Q');
        \\if (read() !== rows.map(() => 'Q').join()) throw new Error('after: ' + read());
    );
    const store = try storeOf(page);
    try testing.expect(store.hits >= 9);
}

test "rows that inherit an inherits: false property from their parent follow the parent's change" {
    try helpers.onFreshThread(nonInheritedInherit);
}

fn freedParentsNeverAnswer() !void {
    const page = try helpers.Page.open();
    defer page.close();
    // Containers with records of their own come and go: an entry holds its
    // parent's record, so a later container never takes a freed one's
    // address and an entry made under it.
    try page.run(
        \\document.head.insertAdjacentHTML('beforeend', '<style>.k { --d: calc(var(--c) * 2); }</style>');
        \\for (let i = 0; i < 60; i++) {
        \\  const box = document.createElement('div');
        \\  box.setAttribute('style', '--c: ' + i);
        \\  box.innerHTML = '<span class="k"></span><span class="k"></span>';
        \\  document.body.append(box);
        \\  const got = [...box.children].map((e) => getComputedStyle(e).getPropertyValue('--d')).join();
        \\  if (got !== 'calc(' + i + ' * 2),calc(' + i + ' * 2)') throw new Error(i + ': ' + got);
        \\  box.remove();
        \\  if (i % 10 === 9) TestUtils.gc();
        \\}
    );
}

test "a record whose holders are gone is never reused under an entry: containers with their own values come and go" {
    try helpers.onFreshThread(freedParentsNeverAnswer);
}

fn registrationChange() !void {
    const page = try helpers.Page.open();
    defer page.close();
    try rowsPage(page, ".row { --own: 1px; padding-left: var(--later, 3px); }", 10, "style=margin-left: Npx");
    try page.run(
        \\const rows = [...document.getElementById('list').children];
        \\const read = () => rows.map((e) => getComputedStyle(e).paddingLeft).join();
        \\if (read() !== rows.map(() => '3px').join()) throw new Error(read());
        \\CSS.registerProperty({ name: '--later', syntax: '<length>', inherits: true, initialValue: '7px' });
        \\if (read() !== rows.map(() => '7px').join()) throw new Error('after: ' + read());
    );
}

test "a registration made after the rows resolved is read by every row" {
    try helpers.onFreshThread(registrationChange);
}

fn deadEntriesDoNotPileUp() !void {
    const page = try helpers.Page.open();
    defer page.close();
    try page.run(big_rule_script);
    // Each change of a custom property on the root makes a new root record:
    // the entry keyed by the previous one can serve no element any more, and
    // its result is that record. Kept until least-recently-used order
    // reached it, every walk's entry held a dead root record (style.custom-
    // shared-3000: 260 walks, ~1 MB).
    try page.run(
        \\document.head.insertAdjacentHTML('beforeend', '<style>' + cprop1BigRule + ' #list > div { padding-left: var(--v5); transition: opacity 1s; }</style>');
        \\document.body.innerHTML = '<div id="list"></div>';
        \\const list = document.getElementById('list');
        \\for (let i = 0; i < 50; i++) {
        \\  const e = document.createElement('div');
        \\  e.setAttribute('style', 'margin-left: ' + i + 'px');
        \\  list.append(e);
        \\}
        \\// The page declares a transition: each geometry read is a whole-
        \\// document style update (as the perf row and the saved-page walks).
        \\for (let w = 0; w < 30; w++) {
        \\  document.documentElement.style.setProperty('--x', String(w));
        \\  list.lastChild.clientHeight;
        \\  if (getComputedStyle(list.lastChild).getPropertyValue('--v71') !== 'calc(1px + 71px)') throw new Error('walk ' + w);
        \\}
    );
    const store = try storeOf(page);
    std.debug.print("\nCPROP1 30 root changes: live {d} added {d} evictions {d} hits {d}\n", .{ store.live, store.added, store.evictions, store.hits });
    try testing.expect(store.added >= 30);
    try testing.expect(store.live <= 4);
}

test "30 changes of a custom property on the root leave the store holding the live walk's entries, not one dead entry per walk" {
    try helpers.onFreshThread(deadEntriesDoNotPileUp);
}
