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
