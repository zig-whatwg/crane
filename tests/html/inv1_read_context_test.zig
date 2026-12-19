//! GitHub #586: a class, id or attribute change on an ancestor of 3,000
//! elements, then a geometry read. The invalidation already restyles only
//! what the change reaches (invalidation.zig's descendant sets: the toggled
//! section, its 250 titles, their ::before and the links under them, whose
//! parent's style moved - 751 styles, as a browser's recalc reaches them).
//! What it cost was the READS around those resolutions: each read prepared
//! its inputs again (the active sheets - twice -, the media values, the
//! singletons, the registered properties) and walked its element's lineage
//! from the root, validating every ancestor - about 3,750 reads a toggle, a
//! third the step-16 update's and two thirds the layout's re-reads, 6.3
//! lineage entries each (lane inv1's measurement, wpt-results/lanes/inv1/
//! measure).
//!
//! The browsers resolve a style update top-down with one context (Blink's
//! StyleRecalcContext and StyleRecalcChange, WebKit's Style::TreeResolver
//! with its parent stack, Stylo's traversal with its StyleContext), and lay
//! out from the styles the update left (Blink and Gecko read the
//! ComputedStyle a layout object or frame holds; no read validates a
//! lineage). Crane resolves lazily, so the update walk, and the layout pass,
//! each read through one TreeStyleReader (engine.zig): its inputs prepared
//! once, each read starting at its parent's lineage entry.
//!
//! Counted with the style engine's Debug counters (Rare.prepares,
//! lineage_entries, style_reads, update_walk_visits, active_checks,
//! reader_opens) and the realm's style serial counter (every resolution takes
//! one). The oracle at the end is the exactness proof: random changes on
//! ancestors - class, id and attribute rules of descendant, child, sibling,
//! :nth-child(), :not(), :has(), inherited values, a shadow tree's :host(),
//! ::slotted() and ::part() - each followed by a geometry read, and every
//! element's computed values compared with a resolution from scratch.
const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const dom = @import("dom");
const html = @import("html");
const platform = @import("platform");
const helpers = @import("edges_node_holders_helpers.zig");

fn documentOf(page: helpers.Page) *runtime.Instance {
    return page.browser.current_context.?.document_instance.?;
}

fn element(page: helpers.Page, id: []const u8) !*runtime.Instance {
    return (try interfaces.Document.call_getElementById(documentOf(page), runtime.DOMString.initInterned(id))) orelse error.NoElement;
}

const Counts = struct {
    resolutions: u64 = 0,
    walk_visits: u64 = 0,
    style_reads: u64 = 0,
    lineage_entries: u64 = 0,
    prepares: u64 = 0,
    active_checks: u64 = 0,
    reader_opens: u64 = 0,

    fn of(page: helpers.Page) !Counts {
        const document = documentOf(page);
        const engine = dom.style.hooks.engineOf(document) orelse return error.NoStyleEngine;
        const rare = engine.rare orelse return error.NoRareState;
        return .{
            .resolutions = dom.animations.effect_stack.nextStyleSerial(document.ctx),
            .walk_visits = rare.update_walk_visits,
            .style_reads = rare.style_reads,
            .lineage_entries = rare.lineage_entries,
            .prepares = rare.prepares,
            .active_checks = rare.active_checks,
            .reader_opens = rare.reader_opens,
        };
    }

    /// What happened between `before` and `self` (the serial counter's own
    /// read takes one serial).
    fn since(self: Counts, before: Counts) Counts {
        return .{
            .resolutions = self.resolutions - before.resolutions - 1,
            .walk_visits = self.walk_visits - before.walk_visits,
            .style_reads = self.style_reads - before.style_reads,
            .lineage_entries = self.lineage_entries - before.lineage_entries,
            .prepares = self.prepares - before.prepares,
            .active_checks = self.active_checks - before.active_checks,
            .reader_opens = self.reader_opens - before.reader_opens,
        };
    }

    fn print(self: Counts, what: []const u8) void {
        std.debug.print("{s}: resolutions={d} walk_visits={d} style_reads={d} lineage_entries={d} prepares={d} active_checks={d} reader_opens={d}\n", .{
            what, self.resolutions, self.walk_visits, self.style_reads, self.lineage_entries, self.prepares, self.active_checks, self.reader_opens,
        });
    }
};

/// tests/perf/workloads/style-recalc.html's sheet and cards (12 elements
/// each, a transition so every geometry read updates style first), `cards`
/// of them under `<div class="section" id="section">`, with `rules` added.
fn openCards(cards: usize, rules: []const u8) !helpers.Page {
    const page = try helpers.Page.open();
    errdefer page.close();
    var buffer: [4096]u8 = undefined;
    try page.run(try std.fmt.bufPrint(&buffer,
        \\document.head.innerHTML = `<style>
        \\body {{ font: 14px sans-serif; }}
        \\.section {{ margin: 0; }}
        \\.section .card:first-child {{ margin-top: 0; }}
        \\.card {{ margin: 4px; padding: 2px; border: 1px solid rgb(200, 200, 200); transition: opacity 0.2s; }}
        \\.card.active {{ border-color: rgb(0, 0, 200); }}
        \\.card.active .title {{ color: rgb(200, 0, 0); }}
        \\.card .title {{ font-weight: bold; color: rgb(10, 20, 30); }}
        \\.card .title::before {{ content: "> "; }}
        \\.card .meta {{ color: rgb(100, 100, 100); }}
        \\.card .meta::after {{ content: " *"; color: rgb(120, 120, 120); }}
        \\.card .meta time {{ font-style: italic; }}
        \\[data-kind="promo"] .title {{ color: rgb(0, 128, 0); }}
        \\.list > li {{ list-style: none; padding: 1px; }}
        \\.list > li:nth-child(2n) {{ background: rgb(240, 240, 240); }}
        \\.list > li + li {{ border-top: 1px solid rgb(230, 230, 230); }}
        \\.btn {{ display: inline-block; padding: 0 2px; }}
        \\.btn::before {{ content: ""; display: inline-block; width: 4px; }}
        \\.hidden {{ display: none; }}
        \\{s}
        \\</style>`;
        \\globalThis.$ = (id) => document.getElementById(id);
        \\let html = '<div class="section" id="section">';
        \\for (let i = 0; i < {d}; i++) {{
        \\  html += '<div class="card" id="card' + i + '" data-kind="' + (i % 7 === 0 ? 'promo' : 'news') + '">' +
        \\    '<h3 class="title" id="title' + i + '"><a href="#a' + i + '">Headline ' + i + '</a></h3>' +
        \\    '<p class="meta"><span>by someone</span> <time>today</time></p>' +
        \\    '<ul class="list"><li><a class="btn">a</a></li><li><a class="btn">b</a></li><li><a class="btn">c</a></li></ul>' +
        \\    '</div>';
        \\}}
        \\document.body.innerHTML = html + '</div>';
        \\globalThis.cards = Array.from(document.querySelectorAll('.card'));
        \\cards[0].clientHeight;
    , .{ rules, cards }));
    return page;
}

const row_rules = ".section.zone .title { color: rgb(0, 120, 0); } .zone3 > .card:nth-child(odd) .title { color: rgb(0, 123, 0); }";

// ---------------------------------------------------------------------------
// The step-16 update walks each element it resolves once.
// ---------------------------------------------------------------------------

/// The update walked an invalidated element, then walked its subtree from the
/// element again when its serial moved (engine.updateInvalidated): each of
/// the 250 titles twice.
fn updateWalksEachElementOnce() !void {
    const page = try openCards(250, row_rules);
    defer page.close();
    // The invalidation's features are built at the first change.
    try page.run("$('section').classList.toggle('zone'); cards[3].clientHeight;");
    // The row: the section (keeping its serial), the 250 titles (each with
    // its ::before) and the 250 links under them, resolved again because
    // their parent's style moved (each keeps the user agent's link color).
    var before = try Counts.of(page);
    try page.run("$('section').classList.toggle('zone'); cards[7].clientHeight;");
    var d = (try Counts.of(page)).since(before);
    if (d.resolutions != 751 or d.walk_visits != 501) d.print("the row's toggle");
    try std.testing.expectEqual(@as(u64, 751), d.resolutions);
    try std.testing.expectEqual(@as(u64, 501), d.walk_visits);
    // :nth-child(odd) in the descendant set's rules: all 250 titles are
    // reached, the 125 that change take a new serial and their links are
    // resolved again, the other 125 keep theirs: 1 + 250 + 125 elements
    // walked.
    before = try Counts.of(page);
    try page.run("$('section').classList.toggle('zone3'); cards[7].clientHeight;");
    d = (try Counts.of(page)).since(before);
    if (d.resolutions != 626 or d.walk_visits != 376) d.print("the nth toggle");
    try std.testing.expectEqual(@as(u64, 626), d.resolutions);
    try std.testing.expectEqual(@as(u64, 376), d.walk_visits);
    try page.run(
        \\if (getComputedStyle($('title2')).color !== 'rgb(0, 123, 0)') throw new Error('title2: ' + getComputedStyle($('title2')).color);
        \\if (getComputedStyle($('title1')).color === 'rgb(0, 123, 0)') throw new Error('title1 matched');
    );
}

test "an ancestor's class change walks each element the update resolves once" {
    try helpers.onFreshThread(updateWalksEachElementOnce);
}

// ---------------------------------------------------------------------------
// The update's reads, and the layout pass's, prepare once and start at the
// parent's lineage entry.
// ---------------------------------------------------------------------------

/// The style update alone - the forced read's half before any layout
/// (engine.updateStyleForRead) - after the row's toggle, after a toggle
/// whose rule reaches the whole subtree, and after a change every style is
/// keyed on (a full update).
fn updatePreparesItsReadsOnce() !void {
    const page = try openCards(250, row_rules ++ " .section.zone2 * { background-color: rgb(36, 37, 38); }");
    defer page.close();
    const section = try element(page, "section");
    try page.run("$('section').classList.toggle('zone'); cards[3].clientHeight;");
    const changes = [_]struct { what: []const u8, script: ?[]const u8 }{
        .{ .what = "the row's toggle", .script = "$('section').classList.toggle('zone');" },
        .{ .what = "a whole-subtree toggle", .script = "$('section').classList.toggle('zone2');" },
        .{ .what = "a full update", .script = null },
    };
    for (changes) |change| {
        if (change.script) |script| try page.run(script) else {
            const engine = dom.style.hooks.engineOf(documentOf(page)) orelse return error.NoStyleEngine;
            engine.environmentChanged();
        }
        const before = try Counts.of(page);
        dom.style.engine.updateStyleForRead(section);
        const d = (try Counts.of(page)).since(before);
        // One setup for the update; each read walks its element and, at
        // most, the parent's entry it starts below.
        if (d.prepares > 1 or d.lineage_entries > 2 * d.style_reads or d.resolutions < 700) d.print(change.what);
        try std.testing.expect(d.resolutions >= 700);
        try std.testing.expect(d.prepares <= 1);
        try std.testing.expect(d.lineage_entries <= 2 * d.style_reads);
    }
}

test "a style update prepares its reads once and starts each at its parent" {
    try helpers.onFreshThread(updatePreparesItsReadsOnce);
}

/// The layout pass alone: the row's toggle, its style update made first
/// (engine.updateStyleForRead), then the geometry read lays out what the
/// update reported. The Debug build's verification lays out the whole
/// document in the same pass (kit html_layout verify.zig), reading every
/// element's style: the pass's reads are thousands, its setup one.
fn layoutPassPreparesItsReadsOnce() !void {
    const page = try openCards(250, row_rules);
    defer page.close();
    const section = try element(page, "section");
    try page.run("$('section').classList.toggle('zone'); cards[3].clientHeight;");
    try page.run("$('section').classList.toggle('zone');");
    dom.style.engine.updateStyleForRead(section);
    const before = try Counts.of(page);
    try page.run("cards[7].clientHeight;");
    const d = (try Counts.of(page)).since(before);
    if (d.prepares > 1 or d.reader_opens != 1 or d.lineage_entries > 2 * d.style_reads or d.resolutions != 0) d.print("the layout pass");
    // The update resolved everything already.
    try std.testing.expectEqual(@as(u64, 0), d.resolutions);
    try std.testing.expect(d.style_reads > 500);
    try std.testing.expectEqual(@as(u64, 1), d.reader_opens);
    try std.testing.expect(d.prepares <= 1);
    try std.testing.expect(d.lineage_entries <= 2 * d.style_reads);
    try page.run(
        \\if (getComputedStyle($('title9')).color !== 'rgb(10, 20, 30)') throw new Error('title9: ' + getComputedStyle($('title9')).color);
    );
}

test "a layout pass reads its styles through one reader, prepared once" {
    try helpers.onFreshThread(layoutPassPreparesItsReadsOnce);
}

/// A geometry read with nothing changed since the last: no layout pass, so
/// no reader scope and no read (the clean read's cost: tests/perf's
/// style.geometry-read).
fn cleanReadOpensNoScope() !void {
    const page = try openCards(50, row_rules);
    defer page.close();
    try page.run("$('section').classList.toggle('zone'); cards[3].clientHeight;");
    const before = try Counts.of(page);
    try page.run("cards[7].clientHeight; cards[9].getBoundingClientRect(); cards[11].offsetWidth; $('title4').clientWidth;");
    const d = (try Counts.of(page)).since(before);
    if (d.reader_opens != 0 or d.prepares != 0 or d.style_reads != 0) d.print("clean geometry reads");
    try std.testing.expectEqual(@as(u64, 0), d.reader_opens);
    try std.testing.expectEqual(@as(u64, 0), d.prepares);
    try std.testing.expectEqual(@as(u64, 0), d.style_reads);
}

test "a geometry read with nothing changed opens no reader scope and reads no style" {
    try helpers.onFreshThread(cleanReadOpensNoScope);
}

fn browserPlatformOf(page: helpers.Page) !*platform.BrowserPlatform {
    const realm = page.browser.getRealm() orelse return error.NoRealm;
    return html.platform_state.of(realm) orelse error.NoBrowserPlatform;
}

/// A layout pass that reads no style - a card's class set to the value it
/// has (an attribute no box reads: kit html_layout's `.attribute` report),
/// then a geometry read - opens no reader scope: a pass's scope opens at its
/// first style read (dom.layout_source `openPassScope`). The first cut
/// opened one at every pass, and tests/perf's
/// style.geometry-read-same-class-3000 paid it on every read (Linux
/// instructions 1.044). The Debug verification's whole-document layout
/// reads every style inside the pass, so it is off for those reads, and on
/// again for the pass that does read: one scope, its reads through it.
fn passReadingNoStyleOpensNoScope() !void {
    const page = try openCards(50, row_rules);
    defer page.close();
    const bp = try browserPlatformOf(page);
    try page.run("$('section').classList.toggle('zone'); cards[3].clientHeight;");
    {
        const was = platform.adapter.setLayoutVerification(bp, false);
        defer _ = platform.adapter.setLayoutVerification(bp, was);
        const passes = platform.adapter.layoutPasses(bp);
        const before = try Counts.of(page);
        try page.run("for (let i = 0; i < 5; i++) { cards[5].className = cards[5].className; cards[7 + i].clientHeight; }");
        const d = (try Counts.of(page)).since(before);
        const laid_out = platform.adapter.layoutPasses(bp) - passes;
        if (laid_out != 5 or d.reader_opens != 0 or d.style_reads != 0) {
            d.print("five passes that read no style");
            std.debug.print("layout passes: {d}\n", .{laid_out});
        }
        try std.testing.expectEqual(@as(u64, 5), laid_out);
        try std.testing.expectEqual(@as(u64, 0), d.style_reads);
        try std.testing.expectEqual(@as(u64, 0), d.reader_opens);
    }
    // With the verification on: the row's toggle reads styles in its pass.
    const before = try Counts.of(page);
    try page.run("$('section').classList.toggle('zone'); cards[9].clientHeight;");
    const d = (try Counts.of(page)).since(before);
    if (d.reader_opens != 1) d.print("a pass that reads");
    try std.testing.expectEqual(@as(u64, 1), d.reader_opens);
    try std.testing.expect(d.lineage_entries <= 2 * d.style_reads);
}

test "a layout pass that reads no style opens no reader scope" {
    try helpers.onFreshThread(passReadingNoStyleOpensNoScope);
}

/// The layout source keeps each pass slot's reader, and its lineage buffer,
/// from pass to pass (dom.layout_source `Pass`), reset at each pass's end:
/// nothing a pass read may stand for the next. A title moved to another
/// container, and an ancestor's class changed, between two geometry reads:
/// each read's layout reads the moved or restyled element's new style - its
/// box's height, which only the new rules give - with the Debug
/// verification's whole-document layout in the same pass agreeing.
fn keptReaderReadsEachPassAfresh() !void {
    const page = try openCards(30, row_rules ++
        \\ .other .title { display: block; height: 37px; }
        \\ .section.tall .title { display: block; height: 23px; }
    );
    defer page.close();
    const bp = try browserPlatformOf(page);
    try page.run("document.body.insertAdjacentHTML('beforeend', '<div class=\"other\" id=\"other\"></div>'); cards[3].clientHeight;");
    const opens = (try Counts.of(page)).reader_opens;
    try page.run(
        \\{
        \\  const h = (i) => $('title' + i).clientHeight;
        \\  const before = h(5);
        \\  if (before === 37) throw new Error('title5 is 37px before it moved');
        \\  $('other').append($('title5'));
        \\  if (h(5) !== 37) throw new Error('title5 under .other: ' + h(5));
        \\  $('card5').append($('title5'));
        \\  if (h(5) !== before) throw new Error('title5 back in its card: ' + h(5) + ', was ' + before);
        \\  $('section').classList.add('tall');
        \\  for (const i of [0, 5, 29]) if (h(i) !== 23) throw new Error('title' + i + ' under .section.tall: ' + h(i));
        \\  $('section').classList.remove('tall');
        \\  for (const i of [0, 5, 29]) if (h(i) !== before) throw new Error('title' + i + ' after .tall went: ' + h(i));
        \\}
    );
    // Each of those reads laid out a pass that read styles, through a scope.
    try std.testing.expect((try Counts.of(page)).reader_opens >= opens + 4);
    try std.testing.expect(platform.adapter.layoutVerifications(bp) > 0);
}

test "a layout pass's kept reader reads each pass afresh: a moved element and a restyled ancestor read their new styles" {
    try helpers.onFreshThread(keptReaderReadsEachPassAfresh);
}

/// A read outside any walk - getComputedStyle of an element whose cached
/// style is stale - checks the active sheets once: its setup took them, and
/// the registered properties it reads are those sheets' (prepare,
/// registeredSnapshot).
fn readChecksActiveSheetsOnce() !void {
    const page = try openCards(20, ".loud { color: rgb(9, 8, 7); }");
    defer page.close();
    for ([_][]const u8{ "card5", "card6" }) |id| {
        var buffer: [128]u8 = undefined;
        try page.run(try std.fmt.bufPrint(&buffer, "$('{s}').classList.toggle('loud');", .{id}));
        const before = try Counts.of(page);
        try page.run(try std.fmt.bufPrint(&buffer, "if (getComputedStyle($('{s}')).color !== 'rgb(9, 8, 7)') throw new Error('{s}');", .{ id, id }));
        const d = (try Counts.of(page)).since(before);
        if (d.prepares == 0 or d.active_checks != d.prepares) d.print("a getComputedStyle read");
        try std.testing.expect(d.prepares >= 1);
        try std.testing.expectEqual(d.prepares, d.active_checks);
    }
}

test "a style read outside a walk checks the active sheets once" {
    try helpers.onFreshThread(readChecksActiveSheetsOnce);
}

// ---------------------------------------------------------------------------
// :nth-child(An+B of S) in an ancestor position: the changed element is one
// of the elements S counts, and the one the compound matches.
// ---------------------------------------------------------------------------

/// `.card:nth-child(1 of .active) .meta`: a card that takes .active becomes
/// the first of its siblings matching .active, so its own .meta matches - the
/// change reaches the element's subtree, not only its siblings' (found by the
/// oracle below at main 9177faac7: the card kept its serial, its .meta its
/// stale style). The rule names nothing else of .active, so no other
/// relation of the class covers the subtree (lesson testing-a-drop-one-probe-
/// passes-when-another-invalidation-class-covers-the-same-fixture).
fn nthOfReachesTheChangedElementsSubtree() !void {
    const page = try openCards(12, ".section > .card:nth-child(1 of .active) .meta { outline-color: rgb(1, 123, 0); } .section > .card:nth-last-child(2 of .active) time { padding-left: 3px; }");
    defer page.close();
    try page.run("$('card4').classList.add('active'); cards[1].clientHeight;");
    try page.run(
        \\{
        \\  const meta = (i) => getComputedStyle($('card' + i).querySelector('.meta')).outlineColor;
        \\  if (meta(4) !== 'rgb(1, 123, 0)') throw new Error('card4 .meta, first of .active: ' + meta(4));
        \\}
    );
    // card2 takes .active: it is first now (its own subtree), and card4 is no
    // longer (a sibling's); card4 becomes the second from the last.
    try page.run("$('card2').classList.add('active'); cards[1].clientHeight;");
    try page.run(
        \\{
        \\  const meta = (i) => getComputedStyle($('card' + i).querySelector('.meta')).outlineColor;
        \\  const time = (i) => getComputedStyle($('card' + i).querySelector('time')).paddingLeft;
        \\  if (meta(2) !== 'rgb(1, 123, 0)') throw new Error('card2 .meta, first of .active: ' + meta(2));
        \\  if (meta(4) === 'rgb(1, 123, 0)') throw new Error('card4 .meta still matched');
        \\  if (time(2) !== '3px') throw new Error('card2 time, second of .active from the last: ' + time(2));
        \\}
    );
    // And back.
    try page.run("$('card2').classList.remove('active'); cards[1].clientHeight;");
    try page.run(
        \\{
        \\  const meta = (i) => getComputedStyle($('card' + i).querySelector('.meta')).outlineColor;
        \\  const time = (i) => getComputedStyle($('card' + i).querySelector('time')).paddingLeft;
        \\  if (meta(2) === 'rgb(1, 123, 0)') throw new Error('card2 .meta still matched');
        \\  if (time(2) !== '0px') throw new Error('card2 time still matched');
        \\  if (meta(4) !== 'rgb(1, 123, 0)') throw new Error('card4 .meta, first of .active again: ' + meta(4));
        \\}
    );
}

test "a class in :nth-child(of S) left of a combinator reaches the changed element's own subtree" {
    try helpers.onFreshThread(nthOfReachesTheChangedElementsSubtree);
}

// ---------------------------------------------------------------------------
// The exactness oracle.
// ---------------------------------------------------------------------------

/// Cards of the row's page under rules that reach them from an ancestor by
/// every relation the invalidation models, some cards holding a shadow host
/// whose tree has :host(), ::slotted() and ::part() rules, and the changes
/// that toggle each rule's condition (`oracleApply`). `oracleSnapshot` reads
/// every element's values, the shadow trees' too, and each title's ::before.
const oracle_setup =
    \\document.head.innerHTML = `<style>
    \\.card { margin: 2px; border: 1px solid rgb(200, 200, 200); transition: opacity 0.2s; }
    \\.card .title { color: rgb(10, 20, 30); }
    \\.card .title::before { content: "> "; color: rgb(11, 21, 31); }
    \\.card .meta::after { content: " *"; }
    \\.card.active .title { color: rgb(200, 0, 0); }
    \\.section.zone .title { color: rgb(0, 120, 0); }
    \\.section.zone .title::before { color: rgb(1, 120, 0); }
    \\#zid .meta { color: rgb(0, 121, 0); }
    \\.section[data-z] time { font-style: italic; color: rgb(0, 122, 0); }
    \\.zn > .card:nth-child(3n) .title { background-color: rgb(0, 123, 0); }
    \\.zn > .card:nth-last-child(2n of .active) .meta { outline-color: rgb(1, 123, 0); }
    \\.section:has(.flag) .btn { color: rgb(0, 124, 0); }
    \\.card:has(> .meta .flag) .title { border-top-color: rgb(1, 124, 0); }
    \\.zq .card:not(.promo) .meta { border-top-color: rgb(0, 125, 0); }
    \\.sib + .card .title { outline-color: rgb(0, 126, 0); }
    \\.sib ~ .card time { padding-left: 3px; }
    \\.loud { color: rgb(9, 8, 7); }
    \\.big { font-size: 20px; }
    \\.lead { margin-top: 1px; }
    \\.zone .lead a { color: rgb(2, 120, 0); }
    \\.zp x-host::part(p) { color: rgb(0, 127, 0); }
    \\.zs x-host > .s { background-color: rgb(1, 127, 0); }
    \\.list > li:nth-child(2n) { background-color: rgb(240, 240, 240); }
    \\</style>`;
    \\let html = '<div class="section" id="section">';
    \\for (let i = 0; i < 24; i++) {
    \\  html += '<div class="card' + (i % 7 === 0 ? ' promo' : '') + '" id="card' + i + '">' +
    \\    '<h3 class="title" id="title' + i + '"><a href="#a' + i + '">Headline ' + i + '</a></h3>' +
    \\    '<p class="meta"><span>by someone</span> <time>today</time></p>' +
    \\    (i % 5 === 0 ? '<x-host><span class="s">slotted</span><span>plain</span></x-host>' : '') +
    \\    '<ul class="list"><li><a class="btn">a</a></li><li><a class="btn">b</a></li></ul>' +
    \\    '</div>';
    \\}
    \\document.body.innerHTML = html + '</div>';
    \\globalThis.oracleHosts = [...document.querySelectorAll('x-host')];
    \\for (const host of oracleHosts) {
    \\  const root = host.attachShadow({ mode: 'open' });
    \\  root.innerHTML = '<style>:host(.hot) .x { color: rgb(1, 2, 3); } :host(.hot) { padding-left: 2px; } ::slotted(.s) { color: rgb(4, 5, 6); } ::slotted(.s.t) { font-size: 18px; } .x { padding-left: 1px; }</style><span class="x" part="p">x</span><div class="in"><slot></slot></div>';
    \\}
    \\const sec = document.getElementById('section');
    \\const oracleCards = [...document.querySelectorAll('.card')];
    \\const oracleSpans = [...document.querySelectorAll('.meta span')];
    \\const oracleSlotted = [...document.querySelectorAll('x-host > span')];
    \\const oracleTitles = [...document.querySelectorAll('.title')];
    \\const ops = [
    \\  () => sec.classList.toggle('zone'),
    \\  () => { sec.id = sec.id === 'zid' ? 'section' : 'zid'; },
    \\  () => sec.toggleAttribute('data-z'),
    \\  () => sec.classList.toggle('zn'),
    \\  () => sec.classList.toggle('zq'),
    \\  () => sec.classList.toggle('loud'),
    \\  () => sec.classList.toggle('big'),
    \\  () => sec.classList.toggle('zp'),
    \\  () => sec.classList.toggle('zs'),
    \\  (r) => oracleCards[r % oracleCards.length].classList.toggle('sib'),
    \\  (r) => oracleCards[r % oracleCards.length].classList.toggle('active'),
    \\  (r) => oracleCards[r % oracleCards.length].classList.toggle('promo'),
    \\  (r) => oracleCards[r % oracleCards.length].classList.toggle('loud'),
    \\  (r) => oracleSpans[r % oracleSpans.length].classList.toggle('flag'),
    \\  (r) => oracleHosts[r % oracleHosts.length].classList.toggle('hot'),
    \\  (r) => oracleHosts[r % oracleHosts.length].classList.toggle('big'),
    \\  (r) => oracleSlotted[r % oracleSlotted.length].classList.toggle('s'),
    \\  (r) => oracleSlotted[r % oracleSlotted.length].classList.toggle('t'),
    \\  (r) => oracleTitles[r % oracleTitles.length].classList.toggle('lead'),
    \\];
    \\globalThis.oracleApply = (r) => ops[r % ops.length](r >>> 5);
    \\globalThis.oracleRead = (r) => oracleCards[r % oracleCards.length].clientHeight;
    \\const props = ['display', 'color', 'fontSize', 'fontStyle', 'backgroundColor', 'borderTopColor', 'outlineColor', 'paddingLeft', 'marginTop'];
    \\const all = () => {
    \\  const out = [];
    \\  const visit = (root) => { for (const e of root.querySelectorAll('*')) { out.push(e); if (e.shadowRoot) visit(e.shadowRoot); } };
    \\  visit(document);
    \\  return out;
    \\};
    \\globalThis.oracleSnapshot = () => all().map((e, n) => {
    \\  const s = getComputedStyle(e);
    \\  let line = n + ' ' + e.localName + '.' + e.className + ': ' + props.map((p) => s[p]).join('|');
    \\  if (e.classList.contains('title')) line += ' ::before ' + getComputedStyle(e, '::before').color;
    \\  return line;
    \\}).join('\n');
;

fn oracle(seed: u64) !void {
    const page = try helpers.Page.open();
    defer page.close();
    try page.run(oracle_setup);
    const document = documentOf(page);
    const engine = dom.style.hooks.engineOf(document) orelse return error.NoStyleEngine;
    const warm = try page.evaluate("oracleRead(0); String(oracleSnapshot().length)");
    std.testing.allocator.free(warm);
    var prng = std.Random.DefaultPrng.init(seed);
    const random = prng.random();
    var stale: usize = 0;
    var step: usize = 0;
    while (step < 60) : (step += 1) {
        var source: [160]u8 = undefined;
        // One to three changes, then a geometry read: the update walk and the
        // layout pass, through their readers.
        const changes = 1 + random.uintLessThan(u32, 3);
        var c: u32 = 0;
        while (c < changes) : (c += 1) try page.run(try std.fmt.bufPrint(&source, "oracleApply({d});", .{random.int(u32)}));
        try page.run(try std.fmt.bufPrint(&source, "oracleRead({d});", .{random.int(u32)}));
        const cached = try page.evaluate("oracleSnapshot()");
        defer std.testing.allocator.free(cached);
        engine.environmentChanged();
        const scratch = try page.evaluate("oracleSnapshot()");
        defer std.testing.allocator.free(scratch);
        if (!std.mem.eql(u8, cached, scratch)) {
            var cached_lines = std.mem.splitScalar(u8, cached, '\n');
            var scratch_lines = std.mem.splitScalar(u8, scratch, '\n');
            while (cached_lines.next()) |a| {
                const b = scratch_lines.next() orelse "";
                if (std.mem.eql(u8, a, b)) continue;
                std.debug.print("inv1 oracle (seed {d}) step {d}: a style after a geometry read differs from a full recompute\n  cached:  {s}\n  scratch: {s}\n", .{ seed, step, a, b });
                break;
            }
            stale += 1;
        }
    }
    if (stale != 0) return error.StaleStyle;
}

fn oracle1() !void {
    try oracle(std.testing.random_seed);
}

fn oracle2() !void {
    try oracle(std.testing.random_seed +% 0x9e3779b9);
}

test "ancestor oracle 1 of 2: changes on ancestors, each followed by a geometry read, leave every style equal to a full recompute" {
    try helpers.onFreshThread(oracle1);
}

test "ancestor oracle 2 of 2: the same, from another seed" {
    try helpers.onFreshThread(oracle2);
}

/// The seed whose step 43 found GitHub #623 at main 9177faac7 (the card
/// that took .active kept its serial, its .meta its stale outline-color
/// under `:nth-last-child(2n of .active)`), replayed.
fn oracleReplay623() !void {
    try oracle(662139911);
}

test "ancestor oracle replay: the seed that found a stale style under :nth-last-child(of S)" {
    try helpers.onFreshThread(oracleReplay623);
}

fn oracleLong() bool {
    const value = std.testing.environ.getPosix("CRANE_ORACLE_LONG") orelse return false;
    return std.mem.eql(u8, value, "1");
}

/// Forty more seeds, run on request (CRANE_ORACLE_LONG=1), ten a test so
/// each stays well inside the launcher's per-test time: a stale style this
/// deep in the relations may have neighbours (40 seeds passed at 74ea18a61).
fn oracleLongRun(comptime part: u64) fn () anyerror!void {
    return struct {
        fn run() anyerror!void {
            var n: u64 = part * 10;
            while (n < part * 10 + 10) : (n += 1) try oracle(std.testing.random_seed +% (n + 2) *% 0x9e3779b97f4a7c15);
        }
    }.run;
}

test "ancestor oracle, long 1 of 4 (CRANE_ORACLE_LONG=1): ten more seeds" {
    if (!oracleLong()) return error.SkipZigTest;
    try helpers.onFreshThread(oracleLongRun(0));
}

test "ancestor oracle, long 2 of 4 (CRANE_ORACLE_LONG=1): ten more seeds" {
    if (!oracleLong()) return error.SkipZigTest;
    try helpers.onFreshThread(oracleLongRun(1));
}

test "ancestor oracle, long 3 of 4 (CRANE_ORACLE_LONG=1): ten more seeds" {
    if (!oracleLong()) return error.SkipZigTest;
    try helpers.onFreshThread(oracleLongRun(2));
}

test "ancestor oracle, long 4 of 4 (CRANE_ORACLE_LONG=1): ten more seeds" {
    if (!oracleLong()) return error.SkipZigTest;
    try helpers.onFreshThread(oracleLongRun(3));
}
