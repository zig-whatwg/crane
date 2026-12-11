//! GitHub #315: a geometry read on a page of atomic CSS (Airbnb's shape) cost
//! half a second after one inserted element, and about 1.2 ms per element on
//! a full update. A profile of Airbnb's load (2,225 forced reads) put 78% of
//! the CPU in the class test of selector matching: the style engine's
//! matcher compared bytes - `classListHas`, a substring search of the
//! element's whole class attribute for every class selector it tried, on
//! the element and on every ancestor a descendant combinator walks - while
//! a DOM query compared the interned tokens of the class value (lane nd2
//! batch 3, dom.attribute_values' ClassNames).
//!
//! A browser compares atoms in both: Blink's SelectorChecker::CheckOne tests
//! a class selector as `element.ClassNames().Contains(selector.Value())`, an
//! AtomicString compare over the element's SpaceSplitString vector
//! (core/css/selector_checker.cc, core/dom/space_split_string.h, Chromium
//! 157.0.8103.51, read for the design; LGPL, nothing copied). So the style
//! engine's class checks read the element's token list too, and these tests
//! count the passes over class values' bytes (attribute_values.Table.
//! class_scans, debug builds): a class value is split once, on its first
//! class read, and a later read of a style scans nothing.
//!
//! The page: `cards` cards of nested divs, each element carrying many
//! atomic class names; a sheet of one-class rules and of descendant rules
//! between them; a transition, so a geometry read updates the document's
//! style (dom.style.engine.updateStyleForRead).
const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const dom = @import("dom");
const helpers = @import("edges_node_holders_helpers.zig");

fn documentOf(page: helpers.Page) *runtime.Instance {
    return page.browser.current_context.?.document_instance.?;
}

/// The passes over class values' bytes the Browser's class reads made so far.
fn classScans(page: helpers.Page) usize {
    const scope = documentOf(page).ctx.browser_scope orelse return 0;
    const table = dom.attribute_values.tableOf(scope) orelse return 0;
    return table.class_scans;
}

/// The page: atomic class rules (`.a<i>`), descendant rules between them
/// (`.a<i> .a<j>`), a transition on `.card`, and `cards` cards of 4 nested
/// divs whose every element has 12 atomic classes - Airbnb's shape, small.
fn openAtomic(cards: usize) !helpers.Page {
    const page = try helpers.Page.open();
    errdefer page.close();
    var buffer: [256]u8 = undefined;
    const build = try std.fmt.bufPrint(&buffer, "build({d});", .{cards});
    try page.run(
        \\{
        \\  let css = '.card { transition: opacity 0.2s; }\n';
        \\  for (let i = 0; i < 300; i++) css += '.a' + i + ' { margin-left: ' + (i % 9) + 'px; }\n';
        \\  for (let i = 0; i < 120; i++) css += '.a' + i + ' .a' + (i + 7) + ' { color: rgb(' + i + ', 0, 0); }\n';
        \\  css += '.a1 { padding-left: 9px; }\n';
        \\  document.head.innerHTML = '<style>' + css + '</style>';
        \\}
        \\globalThis.classes = (seed) => { let s = 'card'; for (let k = 0; k < 12; k++) s += ' a' + ((seed * 7 + k * 13) % 300); return s; };
        \\globalThis.build = (n) => {
        \\  let html = '';
        \\  for (let i = 0; i < n; i++) {
        \\    html += '<div id="c' + i + '" class="' + classes(i) + '"><div class="' + classes(i + 1) + '"><div class="' + classes(i + 2) + '"><span class="' + classes(i + 3) + '">x</span></div></div></div>';
        \\  }
        \\  document.body.innerHTML = html;
        \\};
    );
    try page.run(build);
    return page;
}

fn classScansDuring(page: helpers.Page, source: []const u8) !usize {
    const before = classScans(page);
    try page.run(source);
    return classScans(page) - before;
}

fn forcedReadScansNoClassBytes() !void {
    const page = try openAtomic(60);
    defer page.close();
    // The first read resolves the document: each multi-token class value
    // is split once there (its token list), at most once per value.
    const first = try classScansDuring(page, "document.getElementById('c3').getBoundingClientRect();");
    // 60 cards x 4 elements, each a value of its own or shared: no more
    // splits than elements.
    if (first > 240) std.debug.print("the first read made {d} passes over class values' bytes\n", .{first});
    try std.testing.expect(first <= 240);
    // One element inserted, then a read: the update matches the rules
    // again where the insertion reaches, with the token lists already made.
    const before = classScans(page);
    const elapsed = try page.evaluate(
        \\{ const d = document.createElement('div'); d.className = 'a5 a12'; document.body.appendChild(d); }
        \\const t0 = performance.now(); document.getElementById('c7').getBoundingClientRect(); String(performance.now() - t0);
    );
    defer std.testing.allocator.free(elapsed);
    const after_insert = classScans(page) - before;
    if (after_insert > 1) std.debug.print("a read after one insertion made {d} passes over class values' bytes ({s} ms)\n", .{ after_insert, elapsed });
    // The inserted element's value is the one new split.
    try std.testing.expect(after_insert <= 1);
}

test "a forced read's class checks read the class value's tokens: no pass over its bytes after the first split" {
    try helpers.onFreshThread(forcedReadScansNoClassBytes);
}

fn tokensMatchAsBytesDid() !void {
    const page = try openAtomic(12);
    defer page.close();
    // The values the rules give are the ones the byte compare gave: a
    // one-class rule, a descendant rule between atomic classes, a class no
    // rule names, a class that is a prefix of another (`a1` in `a12`), and
    // a class change read back.
    try page.run(
        \\const c0 = document.getElementById('c0');
        \\const cs = (e) => getComputedStyle(e);
        \\const outer = document.createElement('div'); outer.className = 'a3 unrelated';
        \\const inner = document.createElement('div'); inner.className = 'a10 a12';
        \\outer.appendChild(inner); document.body.appendChild(outer);
        \\outer.getBoundingClientRect();
        \\if (cs(outer).marginLeft !== '3px') throw new Error('a3: ' + cs(outer).marginLeft);
        \\if (cs(inner).color !== 'rgb(3, 0, 0)') throw new Error('.a3 .a10: ' + cs(inner).color);
        \\const prefix = document.createElement('div'); prefix.className = 'a12'; document.body.appendChild(prefix);
        \\prefix.getBoundingClientRect();
        \\if (cs(prefix).paddingLeft !== '0px') throw new Error('a12 is not a1: ' + cs(prefix).paddingLeft);
        \\inner.className = 'a11'; inner.getBoundingClientRect();
        \\if (cs(inner).color !== 'rgb(0, 0, 0)') throw new Error('.a4 .a11 must not match under a3; got ' + cs(inner).color);
        \\outer.className = 'a4'; inner.getBoundingClientRect();
        \\if (cs(inner).color !== 'rgb(4, 0, 0)') throw new Error('.a4 .a11: ' + cs(inner).color);
    );
}

test "atomic class rules give the same values through the tokens: one-class, descendant, a prefix name, a class change" {
    try helpers.onFreshThread(tokensMatchAsBytesDid);
}

/// The values table's records, the parked included (attribute_values.Table.count).
fn recordCount(page: helpers.Page) usize {
    const scope = documentOf(page).ctx.browser_scope orelse return 0;
    const table = dom.attribute_values.tableOf(scope) orelse return 0;
    return table.count();
}

fn lookupsInternNothing() !void {
    const page = try openAtomic(12);
    defer page.close();
    // Names no element carries, tried on every ancestor of an element with
    // `a5` (the rule's subject is `.a5`, so it is a candidate there).
    try page.run(
        \\{
        \\  let css = '';
        \\  for (let i = 0; i < 50; i++) css += '.ghost' + i + ' .a5 { padding-top: ' + i + 'px; }\n';
        \\  const style = document.createElement('style'); style.textContent = css; document.head.appendChild(style);
        \\}
        \\document.getElementById('c1').getBoundingClientRect();
    );
    const before = recordCount(page);
    // A new element with a value the table holds already (no new record for
    // it, its token list made): matching it tries every ghost name on its
    // ancestors - looked up, never interned.
    try page.run(
        \\{ const d = document.createElement('div'); d.className = document.getElementById('c2').className; document.getElementById('c4').appendChild(d); }
        \\document.getElementById('c1').getBoundingClientRect();
    );
    const after = recordCount(page);
    if (after != before) std.debug.print("matching changed the values table's records: {d} -> {d}\n", .{ before, after });
    try std.testing.expectEqual(before, after);
}

test "the style engine's class look-ups intern nothing: matching names no element has leaves the table's record count as it was" {
    try helpers.onFreshThread(lookupsInternNothing);
}

/// The values table's look-ups of a value by its bytes so far
/// (attribute_values.Table.finds, debug builds).
fn tableFinds(page: helpers.Page) usize {
    const scope = documentOf(page).ctx.browser_scope orelse return 0;
    const table = dom.attribute_values.tableOf(scope) orelse return 0;
    return table.finds;
}

fn fullUpdateLooksUpEachNameOnce() !void {
    const page = try openAtomic(60);
    defer page.close();
    // Descendant rules whose ancestor class no element has: an element with
    // the subject class walks every ancestor trying the name, and the walk
    // never stops early.
    try page.run(
        \\{
        \\  let css = '';
        \\  for (let i = 0; i < 300; i++) css += '.ghost' + i + ' .a' + i + ' { padding-top: 1px; }\n';
        \\  const style = document.createElement('style'); style.textContent = css; document.head.appendChild(style);
        \\}
        \\document.getElementById('c3').getBoundingClientRect();
    );
    const before = tableFinds(page);
    // Every ghost name on body: each element's ghost rules now match at
    // body, so every element under it is matched again.
    try page.run(
        \\{ let names = ''; for (let i = 0; i < 300; i++) names += ' ghost' + i; document.body.className = names; }
        \\document.getElementById('c7').getBoundingClientRect();
        \\if (getComputedStyle(document.getElementById('c7')).paddingTop !== '1px') throw new Error('ghost rules did not match: ' + getComputedStyle(document.getElementById('c7')).paddingTop);
    );
    const made = tableFinds(page) - before;
    // The sheets' selectors hold 1,143 class names (the atomic sheet's 543,
    // the ghost sheet's 600): each looked up at most once in the update, by
    // the selector's own bytes, whatever the number of checks (GitHub #315,
    // [ruling mtq1-12]). Before, every class check was a look-up: 15,558 in
    // this update (every element's 12 ghost rules walking up to body).
    if (made > 1500) std.debug.print("a style update made {d} look-ups of class names\n", .{made});
    try std.testing.expect(made <= 1500);
}

test "a style update looks up each selector class name once, not once per check" {
    try helpers.onFreshThread(fullUpdateLooksUpEachNameOnce);
}
