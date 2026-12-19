//! GitHub #637: what a geometry read after a change costs the layout, on the
//! performance suite's 3,000-element cards (tests/perf/workloads/
//! style-recalc.html, hydration.html, style-custom.html).
//!
//! THE REACH (characterization, passing since #584's one-child attach and
//! detach): a read after one insertion, prepend or text change lays out the
//! boxes the change reaches and generates the inserted nodes alone - counted
//! with kit/html_layout's Tree.layouts (a box laid out, not answered from its
//! cache), Tree.visits (source nodes box generation read) and the whole-
//! document passes, in this Debug build with every incremental layout
//! compared to a whole one (`layoutVerifications`; a difference panics).
//!
//! THE STYLE CHECKS: a style change the style engine reaches is reported to
//! the layout (`.style`), which must find whether any value a box reads
//! changed. Read in full, that is about six style reads per element - its
//! style, which pseudo-elements it has, theirs, their generated text - and
//! hydration.html's batch row (25 class changes that recolour borders and
//! titles) spent 300 of them, 1.79 M of its 5.30 M instructions, to lay out
//! nothing (lane relay1's measurement, wpt-results/lanes/relay1/measure).
//! Blink (LayoutObject::SetStyle: ComputedStyle::VisualInvalidationDiff),
//! Gecko (ComputedStyle::CalcStyleDifference) and WebKit
//! (RenderElement::setStyle: Style::difference) decide it once, when the
//! style is computed; Crane's style engine records it at the resolution and
//! the layout asks first (LayoutSource.styleChanged): `layoutStyleRechecks`
//! counts the checks read in full and the ones the answer skipped.
const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const html = @import("html");
const platform = @import("platform");
const Browser = browser_mod.Browser;

fn browserPlatformOf(browser: *Browser) !*platform.BrowserPlatform {
    const realm = browser.getRealm() orelse return error.NoRealm;
    return html.platform_state.of(realm) orelse error.NoBrowserPlatform;
}

fn expectAnswer(browser: *Browser, script: []const u8, want: []const u8) !void {
    const ctx = browser.current_context orelse return error.NoContext;
    const got = try ctx.evaluateScriptToString(script, testing.allocator);
    defer testing.allocator.free(got);
    try testing.expectEqualStrings(want, got);
}

const Counts = struct {
    passes: u64,
    full: u64,
    layouts: u64,
    visits: u64,
    verified: u64,
    rechecks_full: u64,
    rechecks_skipped: u64,

    fn of(bp: *platform.BrowserPlatform) Counts {
        const rechecks = platform.adapter.layoutStyleRechecks(bp);
        return .{
            .passes = platform.adapter.layoutPasses(bp),
            .full = platform.adapter.layoutFullPasses(bp),
            .layouts = platform.adapter.layoutBoxLayouts(bp),
            .visits = platform.adapter.layoutVisits(bp),
            .verified = platform.adapter.layoutVerifications(bp),
            .rechecks_full = rechecks.full,
            .rechecks_skipped = rechecks.skipped,
        };
    }
};

/// style-recalc.html's sheet and cards: 250 cards of 12 elements (and three
/// rules of this test's own, which no workload row uses).
const recalc_page =
    \\<!doctype html>
    \\<style>
    \\body { font: 14px sans-serif; }
    \\.section { margin: 0; }
    \\.section .card:first-child { margin-top: 0; }
    \\.card { margin: 4px; padding: 2px; border: 1px solid rgb(200, 200, 200); transition: opacity 0.2s; }
    \\.card.active { border-color: rgb(0, 0, 200); }
    \\.card.active .title { color: rgb(200, 0, 0); }
    \\.card .title { font-weight: bold; color: rgb(10, 20, 30); }
    \\.card .title::before { content: "> "; }
    \\.card .meta { color: rgb(100, 100, 100); }
    \\.card .meta::after { content: " *"; color: rgb(120, 120, 120); }
    \\.card .meta time { font-style: italic; }
    \\[data-kind="promo"] .title { color: rgb(0, 128, 0); }
    \\.list > li { list-style: none; padding: 1px; }
    \\.list > li:nth-child(2n) { background: rgb(240, 240, 240); }
    \\.list > li + li { border-top: 1px solid rgb(230, 230, 230); }
    \\.btn { display: inline-block; padding: 0 2px; }
    \\.btn::before { content: ""; display: inline-block; width: 4px; }
    \\.btn:hover { text-decoration: underline; }
    \\nav ul li a { padding: 1px; }
    \\.hidden { display: none; }
    \\.card.wide { width: 300px; }
    \\.card.loud .title::before { content: ">>> "; }
    \\.card.marked .meta time::after { content: "!!"; }
    \\</style>
    \\<body><div id="host"></div>
    \\<script>
++ cards_script ++
    \\</script>
;

/// hydration.html's sheet over the same cards.
const hydration_page =
    \\<!doctype html>
    \\<style>
    \\body { font: 14px sans-serif; }
    \\.section { margin: 0; }
    \\.card * { box-sizing: border-box; }
    \\.card .title::before { content: "> "; }
    \\.card { margin: 4px; padding: 2px; border: 1px solid rgb(200, 200, 200); transition: opacity 0.2s; }
    \\.card.hl { border-color: rgb(0, 0, 200); }
    \\.card.hl .title { color: rgb(200, 0, 0); }
    \\.card .title { font-weight: bold; color: rgb(10, 20, 30); }
    \\.card .meta { color: rgb(100, 100, 100); }
    \\.card .meta time { font-style: italic; }
    \\[data-kind="promo"] .title { color: rgb(0, 128, 0); }
    \\.list > li { list-style: none; padding: 1px; }
    \\.list > li + li { border-top: 1px solid rgb(230, 230, 230); }
    \\.btn { display: inline-block; padding: 0 2px; }
    \\.btn:hover { text-decoration: underline; }
    \\nav ul li a { padding: 1px; }
    \\.hidden { display: none; }
    \\</style>
    \\<body><div id="host"></div>
    \\<script>
++ cards_script ++
    \\</script>
;

const cards_script =
    \\function card(i) {
    \\  return '<div class="card" data-kind="' + (i % 7 === 0 ? 'promo' : 'news') + '">' +
    \\    '<h3 class="title"><a href="#a' + i + '">Headline ' + i + '</a></h3>' +
    \\    '<p class="meta"><span>by someone</span> <time>today</time></p>' +
    \\    '<ul class="list"><li><a class="btn">a</a></li><li><a class="btn">b</a></li><li><a class="btn">c</a></li></ul>' +
    \\    '</div>';
    \\}
    \\let markup = '<div class="section">';
    \\for (let i = 0; i < 250; i++) markup += card(i);
    \\globalThis.host = document.getElementById('host');
    \\host.innerHTML = markup + '</div>';
    \\globalThis.cards = Array.from(host.querySelectorAll('.card'));
    \\globalThis.section = cards[0].parentNode;
    \\globalThis.text = cards[5].querySelector('time').firstChild;
    \\globalThis.spare = cards[249].cloneNode(true);
    \\globalThis.w = 0;
    \\
;

/// style-custom.html's custom-one row: one span whose padding reads its
/// parent's custom property.
const custom_page =
    \\<!doctype html>
    \\<style>
    \\body { font: 14px sans-serif; }
    \\.c, .k { transition: opacity 0.2s; }
    \\.k { --d: calc(var(--i) * 2); --e: var(--d); padding-left: var(--d); }
    \\</style>
    \\<body><div id="host"><div id="p" style="--i: 0px"><span class="k"></span></div></div>
    \\<script>
    \\globalThis.parent = document.getElementById('p');
    \\globalThis.child = parent.firstChild;
    \\</script>
;

fn open(page: []const u8) !*Browser {
    const browser = try Browser.init(testing.allocator, .{});
    errdefer browser.deinit();
    try browser.current_context.?.loadHTML(page, .{ .base_url = "https://relay1.test/" });
    // The first read lays the whole document out.
    try expectAnswer(browser, "String(document.body.clientWidth > 0)", "true");
    return browser;
}

const ops = 10;

/// `ops` times `step` (`i` the op's number), counted around.
fn repeat(browser: *Browser, bp: *platform.BrowserPlatform, step: []const u8) !struct { Counts, Counts } {
    const before = Counts.of(bp);
    var script: std.ArrayList(u8) = .empty;
    defer script.deinit(testing.allocator);
    try script.print(testing.allocator, "for (let i = 0; i < {d}; i++) {{ {s} }} 'ok'", .{ ops, step });
    try expectAnswer(browser, script.items, "ok");
    return .{ before, Counts.of(bp) };
}

// ---------------------------------------------------------------------------
// The reach: the boxes laid out are the boxes the change reaches
// ---------------------------------------------------------------------------

test "the reach: an empty Text node appended between reads lays out nothing and generates nothing" {
    if (comptime !std.mem.eql(u8, platform.name, "testing")) return error.SkipZigTest;
    const browser = try open(recalc_page);
    defer browser.deinit();
    const bp = try browserPlatformOf(browser);
    const before, const after = try repeat(browser, bp, "host.append(''); cards[(i * 7) % cards.length].clientHeight;");
    try testing.expectEqual(before.passes + ops, after.passes);
    try testing.expectEqual(before.full, after.full);
    try testing.expectEqual(before.layouts, after.layouts);
    try testing.expectEqual(before.visits, after.visits);
    try testing.expect(after.verified >= before.verified + ops);
}

test "the reach: a Text node's data changed between reads lays out its line's block alone" {
    if (comptime !std.mem.eql(u8, platform.name, "testing")) return error.SkipZigTest;
    const browser = try open(recalc_page);
    defer browser.deinit();
    const bp = try browserPlatformOf(browser);
    const before, const after = try repeat(browser, bp, "text.data = (i & 1) ? 'today' : 'now'; cards[(i * 7) % cards.length].clientHeight;");
    try testing.expectEqual(before.full, after.full);
    // The <p> whose line holds the text: one box a read.
    try testing.expectEqual(before.layouts + ops, after.layouts);
    try testing.expectEqual(before.visits, after.visits);
}

test "the reach: a card prepended to 250 and removed generates the card alone and lays out what it reaches" {
    if (comptime !std.mem.eql(u8, platform.name, "testing")) return error.SkipZigTest;
    const browser = try open(recalc_page);
    defer browser.deinit();
    const bp = try browserPlatformOf(browser);
    const before, const after = try repeat(browser, bp,
        \\section.prepend(spare); cards[(i * 7) % cards.length].clientHeight;
        \\spare.remove(); cards[(i * 11) % cards.length].clientHeight;
    );
    try testing.expectEqual(before.full, after.full);
    // The card's 13 elements and 12 Text nodes, once per insertion: no
    // sibling of the 250 is read.
    try testing.expectEqual(before.visits + 25 * ops, after.visits);
    // The card's boxes, the old first card's (its :first-child margin, twice)
    // and the chain up to the root: 37 an op at main e49531fca - never a
    // sibling's subtree (250 cards of 13 boxes each).
    try testing.expect(after.layouts - before.layouts <= 37 * ops);
}

// ---------------------------------------------------------------------------
// The style checks: a change that reaches no box value reads no style in full
// ---------------------------------------------------------------------------

test "hydration batch: 25 class changes that recolour borders and titles, then a read, read no style in full and lay out nothing" {
    if (comptime !std.mem.eql(u8, platform.name, "testing")) return error.SkipZigTest;
    const browser = try open(hydration_page);
    defer browser.deinit();
    const bp = try browserPlatformOf(browser);
    const before, const after = try repeat(browser, bp,
        \\for (let j = 0; j < 25; j++) cards[(w++) % cards.length].classList.toggle('hl');
        \\cards[(i * 7) % cards.length].clientHeight;
    );
    try testing.expectEqual(before.full, after.full);
    try testing.expectEqual(before.layouts, after.layouts);
    // Each card and its title is reported (50 an op); none is read again in
    // full, and the answer that nothing changed engaged for each.
    try testing.expectEqual(before.rechecks_full, after.rechecks_full);
    try testing.expect(after.rechecks_skipped >= before.rechecks_skipped + 50 * ops);
}

test "toggle: one card's colour-only class change, then a read, reads no style in full" {
    if (comptime !std.mem.eql(u8, platform.name, "testing")) return error.SkipZigTest;
    const browser = try open(recalc_page);
    defer browser.deinit();
    const bp = try browserPlatformOf(browser);
    const before, const after = try repeat(browser, bp, "cards[0].classList.toggle('active'); cards[(i * 7) % cards.length].clientHeight;");
    try testing.expectEqual(before.layouts, after.layouts);
    try testing.expectEqual(before.rechecks_full, after.rechecks_full);
    try testing.expect(after.rechecks_skipped > before.rechecks_skipped);
}

// ---------------------------------------------------------------------------
// ... and every change that reaches one is read again and laid out
// ---------------------------------------------------------------------------

test "a width change is read again and laid out: the card takes the new width, and its old one back" {
    if (comptime !std.mem.eql(u8, platform.name, "testing")) return error.SkipZigTest;
    const browser = try open(recalc_page);
    defer browser.deinit();
    const bp = try browserPlatformOf(browser);
    try expectAnswer(browser, "globalThis.was = cards[3].getBoundingClientRect().width; String(was > 306)", "true");
    const before = Counts.of(bp);
    // 300 px of content, 2 px of padding and 1 px of border a side.
    try expectAnswer(browser, "cards[3].classList.add('wide'); String(cards[3].getBoundingClientRect().width)", "306");
    const after = Counts.of(bp);
    try testing.expect(after.rechecks_full > before.rechecks_full);
    try testing.expect(after.layouts > before.layouts);
    try expectAnswer(browser, "cards[3].classList.remove('wide'); String(cards[3].getBoundingClientRect().width === was)", "true");
}

test "a pseudo-element's generated text that changes with its element's class is read again: what follows it on the line moves" {
    if (comptime !std.mem.eql(u8, platform.name, "testing")) return error.SkipZigTest;
    const browser = try open(recalc_page);
    defer browser.deinit();
    try expectAnswer(browser,
        \\globalThis.link = cards[4].querySelector('.title a');
        \\globalThis.at = link.getBoundingClientRect().left;
        \\cards[4].classList.add('loud');
        \\String(link.getBoundingClientRect().left > at)
    , "true");
    try expectAnswer(browser, "cards[4].classList.remove('loud'); String(link.getBoundingClientRect().left === at)", "true");
}

test "a pseudo-element a class change makes appear generates its box; taken away, it goes" {
    if (comptime !std.mem.eql(u8, platform.name, "testing")) return error.SkipZigTest;
    const browser = try open(recalc_page);
    defer browser.deinit();
    try expectAnswer(browser,
        \\globalThis.time = cards[6].querySelector('time');
        \\globalThis.narrow = time.getBoundingClientRect().width;
        \\cards[6].classList.add('marked');
        \\String(time.getBoundingClientRect().width > narrow)
    , "true");
    try expectAnswer(browser, "cards[6].classList.remove('marked'); String(time.getBoundingClientRect().width === narrow)", "true");
}

test "custom-one: a span's padding follows its parent's custom property at every read" {
    if (comptime !std.mem.eql(u8, platform.name, "testing")) return error.SkipZigTest;
    const browser = try open(custom_page);
    defer browser.deinit();
    try expectAnswer(browser, "String(child.getBoundingClientRect().width)", "0");
    try expectAnswer(browser,
        \\let widths = [];
        \\for (let i = 1; i < 6; i++) {
        \\  parent.style.setProperty('--i', i + 'px');
        \\  widths.push(child.getBoundingClientRect().width);
        \\}
        \\widths.join(',')
    , "2,4,6,8,10");
}

test "an empty element made an editing host gets a line, and loses it with the attribute" {
    if (comptime !std.mem.eql(u8, platform.name, "testing")) return error.SkipZigTest;
    const browser = try open(
        \\<!doctype html><style>body { font: 14px sans-serif; } #e { transition: opacity 0.2s; }</style>
        \\<body><div id="e"></div><p>after</p>
    );
    defer browser.deinit();
    try expectAnswer(browser,
        \\globalThis.e = document.getElementById('e');
        \\const empty = e.clientHeight;
        \\e.contentEditable = 'true';
        \\const host = e.clientHeight;
        \\e.removeAttribute('contenteditable');
        \\[empty, host > 0, e.clientHeight].join(',')
    , "0,true,0");
}

// ---------------------------------------------------------------------------
// The editing host's line, without walking every element's ancestors
// ([ruling relay1-b])
// ---------------------------------------------------------------------------

/// The :read-write tests the Browser's layout source made for an editing
/// host's line (dom.layout_source Source.read_write_tests).
fn readWriteTests(browser: *Browser) !u64 {
    const realm = browser.getRealm() orelse return error.NoRealm;
    const scope = realm.browserScope() orelse return error.NoScope;
    const state = scope.existing(html.platform_state.PlatformState) orelse return error.NoPlatformState;
    const source = state.layout_source orelse return error.NoLayoutSource;
    return source.read_write_tests;
}

test "a whole layout of 3,000 elements, none of them editable, asks :read-write of the document element alone" {
    if (comptime !std.mem.eql(u8, platform.name, "testing")) return error.SkipZigTest;
    const browser = try Browser.init(testing.allocator, .{});
    defer browser.deinit();
    try browser.current_context.?.loadHTML(recalc_page, .{ .base_url = "https://relay1.test/" });
    const before = try readWriteTests(browser);
    try expectAnswer(browser, "String(document.body.clientWidth > 0)", "true");
    // The document element is a Document's child, which design mode makes
    // an editing host (HTML 6.8.4): it alone takes the full test.
    try testing.expectEqual(before + 1, try readWriteTests(browser));
}

/// An editing host's empty line: an element whose box would have no line
/// box keeps one, the strut's (Blink LayoutBlock::HasLineIfEmpty), when it
/// is the root of an editable region.
const editing_page =
    \\<!doctype html><style>body { font: 14px sans-serif; } div { transition: opacity 0.2s; }</style>
    \\<body>
    \\<div id="host" contenteditable><div id="nested" contenteditable></div><div id="plain"></div><div id="off" contenteditable="false"><div id="inner" contenteditable></div><div id="dead"></div></div></div>
    \\<div id="text" contenteditable="plaintext-only"></div>
    \\<div id="none"></div>
    \\</body>
;

test "an editing host's empty line: a contenteditable child of a host, contenteditable=false inside one, plaintext-only" {
    if (comptime !std.mem.eql(u8, platform.name, "testing")) return error.SkipZigTest;
    const browser = try open(editing_page);
    defer browser.deinit();
    // nested: editable, its parent too - no root, no line; plain: the same;
    // off: not editable - none; inner: editable under a parent that is not -
    // a root, a line; dead: under contenteditable=false - none; text:
    // plaintext-only is a host - a line; none: not editable - none.
    try expectAnswer(browser,
        \\['nested', 'plain', 'inner', 'dead', 'text', 'none'].map((id) => id + ':' + (document.getElementById(id).getBoundingClientRect().height > 0)).join(',')
    , "nested:false,plain:false,inner:true,dead:false,text:true,none:false");
}

test "design mode makes the document element an editing host with a style read between: its empty line comes and goes" {
    if (comptime !std.mem.eql(u8, platform.name, "testing")) return error.SkipZigTest;
    const browser = try open("<!doctype html><style>html { font: 14px sans-serif; transition: opacity 0.2s; }</style><body>x</body>");
    defer browser.deinit();
    try expectAnswer(browser,
        \\const root = document.documentElement;
        \\root.replaceChildren();
        \\const empty = root.getBoundingClientRect().height;
        \\document.designMode = 'on';
        \\getComputedStyle(root).color;
        \\const on = root.getBoundingClientRect().height;
        \\document.designMode = 'off';
        \\getComputedStyle(root).color;
        \\[empty, on > 0, root.getBoundingClientRect().height].join(',')
    , "0,true,0");
}
