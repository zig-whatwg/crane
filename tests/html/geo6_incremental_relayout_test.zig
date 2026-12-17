//! Incremental relayout through Crane (GitHub #547): a laid-out document's
//! mutations and style changes are reported to the platform's layout as
//! they happen (dom.layout_source.changed; protocol 6.9 invalidateLayout),
//! and the next geometry read lays out what they reach - not the whole
//! document. Each test reads the testing platform's counts: the whole-
//! document layouts (`layoutFullPasses`) stay where they were, and in this
//! Debug build every incremental layout was compared with a whole-document
//! one of the same tree (`layoutVerifications`; a difference panics:
//! kit/html_layout verify.zig).
const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const html = @import("html");
const dom = @import("dom");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const platform = @import("platform");
const Browser = browser_mod.Browser;

fn browserPlatformOf(browser: *Browser) !*platform.BrowserPlatform {
    const realm = browser.getRealm() orelse return error.NoRealm;
    return html.platform_state.of(realm) orelse error.NoBrowserPlatform;
}

fn evaluateString(browser: *Browser, script: []const u8) ![]u8 {
    const ctx = browser.current_context orelse return error.NoContext;
    return ctx.evaluateScriptToString(script, testing.allocator);
}

fn expectAnswer(browser: *Browser, script: []const u8, want: []const u8) !void {
    const got = try evaluateString(browser, script);
    defer testing.allocator.free(got);
    try testing.expectEqualStrings(want, got);
}

const Counts = struct {
    passes: u64,
    full: u64,
    verified: u64,
    boxes: u64,

    fn of(bp: *platform.BrowserPlatform) Counts {
        return .{
            .passes = platform.adapter.layoutPasses(bp),
            .full = platform.adapter.layoutFullPasses(bp),
            .verified = platform.adapter.layoutVerifications(bp),
            .boxes = platform.adapter.layoutBoxLayouts(bp),
        };
    }
};

/// style-recalc.html's card page (tests/perf/workloads/style-recalc.html):
/// 250 cards of 12 elements.
const cards_page =
    \\<!doctype html>
    \\<style>
    \\body { font: 14px sans-serif; }
    \\.card { margin: 4px; padding: 2px; border: 1px solid rgb(200, 200, 200); }
    \\.card.active { border-color: rgb(0, 0, 200); }
    \\.card.active .title { color: rgb(200, 0, 0); }
    \\.card.narrow { width: 40px; }
    \\.card .title { font-weight: bold; }
    \\.card .title::before { content: "> "; }
    \\.card .meta::after { content: " *"; }
    \\.list > li { list-style: none; padding: 1px; }
    \\.btn { display: inline-block; padding: 0 2px; }
    \\.float { float: left; width: 40px; height: 20px; }
    \\</style>
    \\<body><div id=host></div>
    \\<script>
    \\function card(i) {
    \\  return '<div class="card"><h3 class="title"><a href="#a' + i + '">Headline ' + i + '</a></h3>' +
    \\    '<p class="meta"><span>by someone</span> <time>today</time></p>' +
    \\    '<ul class="list"><li><a class="btn">a</a></li><li><a class="btn">b</a></li><li><a class="btn">c</a></li></ul></div>';
    \\}
    \\let html = '<div class="section">';
    \\for (let i = 0; i < 250; i++) html += card(i);
    \\document.getElementById('host').innerHTML = html + '</div>';
    \\globalThis.cards = Array.from(document.querySelectorAll('.card'));
    \\</script>
;

fn openCards() !*Browser {
    const browser = try Browser.init(testing.allocator, .{});
    errdefer browser.deinit();
    try browser.current_context.?.loadHTML(cards_page, .{ .base_url = "https://geo6.test/" });
    // The first read lays the whole document out.
    try expectAnswer(browser, "String(cards[0].clientHeight > 0)", "true");
    return browser;
}

test "a text change in one of 250 cards lays out its line boxes' paragraph, not the document" {
    if (comptime !std.mem.eql(u8, platform.name, "testing")) return error.SkipZigTest;
    const browser = try openCards();
    defer browser.deinit();
    const bp = try browserPlatformOf(browser);
    const before = Counts.of(bp);
    try expectAnswer(browser,
        \\const time = cards[5].querySelector('time');
        \\let heights = [];
        \\for (let i = 0; i < 5; i++) { time.firstChild.data = (i & 1) ? 'today' : 'now'; heights.push(cards[(i * 7) % 250].clientHeight); }
        \\String(heights.every(h => h > 0))
    , "true");
    const after = Counts.of(bp);
    try testing.expectEqual(before.full, after.full);
    try testing.expectEqual(before.passes + 5, after.passes);
    try testing.expectEqual(before.verified + 5, after.verified);
    // A paragraph a read: its height did not change, nothing above it lays
    // out again.
    try testing.expect(after.boxes - before.boxes <= 5);
}

test "a class toggle that changes a width lays out the card and moves what follows; one that changes a colour lays nothing out" {
    if (comptime !std.mem.eql(u8, platform.name, "testing")) return error.SkipZigTest;
    const browser = try openCards();
    defer browser.deinit();
    const bp = try browserPlatformOf(browser);
    var before = Counts.of(bp);
    try expectAnswer(browser, "cards[0].classList.toggle('active'); String(cards[0].offsetWidth > 300)", "true");
    var after = Counts.of(bp);
    try testing.expectEqual(before.full, after.full);
    try testing.expectEqual(before.boxes, after.boxes);
    before = after;
    try expectAnswer(browser, "const tall = cards[1].offsetTop; cards[0].classList.toggle('narrow'); String(cards[0].offsetWidth === 46 && cards[1].offsetTop > tall)", "true");
    after = Counts.of(bp);
    try testing.expectEqual(before.full, after.full);
    try testing.expect(after.verified > before.verified);
}

test "a card inserted before 250 others, and removed again, lays out the card and its parent, not the others" {
    if (comptime !std.mem.eql(u8, platform.name, "testing")) return error.SkipZigTest;
    const browser = try openCards();
    defer browser.deinit();
    const bp = try browserPlatformOf(browser);
    const before = Counts.of(bp);
    try expectAnswer(browser,
        \\const section = cards[0].parentNode;
        \\const last = cards[249];
        \\const was = last.offsetTop;
        \\const spare = cards[3].cloneNode(true);
        \\section.prepend(spare);
        \\const moved = last.offsetTop;
        \\spare.remove();
        \\String(moved > was && last.offsetTop === was)
    , "true");
    const after = Counts.of(bp);
    try testing.expectEqual(before.full, after.full);
    // Each read: the new card's boxes, the section, the ancestors whose size
    // changed - never the 250 cards.
    try testing.expect(after.boxes - before.boxes < 100);
}

test "a float's width change lays out its formatting context: the lines beside it move" {
    if (comptime !std.mem.eql(u8, platform.name, "testing")) return error.SkipZigTest;
    const browser = try Browser.init(testing.allocator, .{});
    defer browser.deinit();
    try browser.current_context.?.loadHTML(
        \\<!doctype html><style>body { margin: 0; font: 10px sans-serif } #ctx { overflow: hidden; width: 300px } #f { float: left; width: 50px; height: 30px }</style>
        \\<div id=ctx><div id=f></div><p id=p><span id=s>some words beside a float</span></p></div><div id=after>after</div>
    , .{ .base_url = "https://geo6.test/" });
    const bp = try browserPlatformOf(browser);
    try expectAnswer(browser, "String(document.getElementById('s').getBoundingClientRect().left)", "50");
    const before = Counts.of(bp);
    try expectAnswer(browser, "document.getElementById('f').style.width = '80px'; String(document.getElementById('s').getBoundingClientRect().left)", "80");
    const after = Counts.of(bp);
    try testing.expectEqual(before.full, after.full);
}

test "display: none, block, contents and none again: each a box tree the whole document's layout would make" {
    if (comptime !std.mem.eql(u8, platform.name, "testing")) return error.SkipZigTest;
    const browser = try Browser.init(testing.allocator, .{});
    defer browser.deinit();
    try browser.current_context.?.loadHTML(
        \\<!doctype html><body><div id=a style="display:none"><span>one</span> <b>two</b><div>block</div></div><div id=b>after</div>
    , .{ .base_url = "https://geo6.test/" });
    const bp = try browserPlatformOf(browser);
    try expectAnswer(browser, "String(document.getElementById('b').offsetTop)", "8");
    const before = Counts.of(bp);
    try expectAnswer(browser,
        \\const a = document.getElementById('a'), b = document.getElementById('b');
        \\const seen = [];
        \\for (const d of ['block', 'contents', 'inline', 'none', 'contents']) { a.style.display = d; seen.push(b.offsetTop); }
        \\String(seen.join(','))
    , "44,44,44,8,44");
    const after = Counts.of(bp);
    try testing.expectEqual(before.full, after.full);
    try testing.expectEqual(before.verified + 5, after.verified);
}

test "a custom property changed on the root: every element's style moves, no box does" {
    if (comptime !std.mem.eql(u8, platform.name, "testing")) return error.SkipZigTest;
    const browser = try Browser.init(testing.allocator, .{});
    defer browser.deinit();
    try browser.current_context.?.loadHTML(
        \\<!doctype html><style>.k { padding-left: var(--d, 0px); }</style>
        \\<body><div id=p><span class=k id=k>x</span></div><div id=q>q</div>
    , .{ .base_url = "https://geo6.test/" });
    const bp = try browserPlatformOf(browser);
    try expectAnswer(browser, "String(document.getElementById('k').offsetWidth > 0)", "true");
    var before = Counts.of(bp);
    // A custom property nothing reads: no box lays out.
    try expectAnswer(browser, "document.documentElement.style.setProperty('--x', '1'); String(document.getElementById('q').offsetTop > 0)", "true");
    var after = Counts.of(bp);
    try testing.expectEqual(before.full, after.full);
    try testing.expectEqual(before.boxes, after.boxes);
    // One the span reads through its parent: the span's line lays out.
    before = after;
    try expectAnswer(browser, "const w = document.getElementById('k').offsetWidth; document.getElementById('p').style.setProperty('--d', '30px'); String(document.getElementById('k').offsetWidth - w)", "30");
    after = Counts.of(bp);
    try testing.expectEqual(before.full, after.full);
    try testing.expect(after.boxes > before.boxes);
}

test "a style change inside a display: none subtree resolves no style there before a read ([ruling geo6-1] condition 3)" {
    if (comptime !std.mem.eql(u8, platform.name, "testing")) return error.SkipZigTest;
    const browser = try Browser.init(testing.allocator, .{});
    defer browser.deinit();
    try browser.current_context.?.loadHTML(
        \\<!doctype html><style>.w { width: 50px }</style>
        \\<body><div id=hidden style="display:none"><span id=inner>x</span></div><div id=shown>y</div>
    , .{ .base_url = "https://geo6.test/" });
    try expectAnswer(browser, "getComputedStyle(document.getElementById('inner')).width; String(document.getElementById('shown').offsetHeight > 0)", "true");
    const document = browser.current_context.?.document_instance orelse return error.NoDocument;
    const inner = (try interfaces.Document.call_getElementById(document, runtime.DOMString.initInterned("inner"))) orelse return error.NoElement;
    const serial = dom.style.engine.cachedStyleSerialForTest(inner);
    try expectAnswer(browser, "document.getElementById('inner').classList.toggle('w'); String(document.getElementById('shown').offsetHeight > 0)", "true");
    try testing.expectEqual(serial, dom.style.engine.cachedStyleSerialForTest(inner));
}

test "fuzz: random DOM mutations through script, each batch followed by a read: every incremental layout equals the whole document's" {
    if (comptime !std.mem.eql(u8, platform.name, "testing")) return error.SkipZigTest;
    const browser = try Browser.init(testing.allocator, .{});
    defer browser.deinit();
    try browser.current_context.?.loadHTML(
        \\<!doctype html><style>
        \\body { margin: 4px; font: 10px sans-serif }
        \\.w1 { width: 120px } .w2 { width: 37% } .h { height: 13px } .m { margin: 3px 7px }
        \\.p { padding: 2px 5px } .b { border: 2px solid } .fl { float: left; width: 30px } .fr { float: right }
        \\.ab { position: absolute; top: 5px; left: 9px } .rel { position: relative } .fx { position: fixed; bottom: 0 }
        \\.ib { display: inline-block } .in { display: inline } .no { display: none } .ct { display: contents }
        \\.ov { overflow: hidden } .pre { white-space: pre } .big { font-size: 17px } .red { color: red }
        \\.ctr { text-align: center } .bef::before { content: "<>" } .aft::after { content: "[]" }
        \\</style><body><div id=root></div>
    , .{ .base_url = "https://geo6.test/" });
    const bp = try browserPlatformOf(browser);
    var script: std.ArrayList(u8) = .empty;
    defer script.deinit(testing.allocator);
    try script.print(testing.allocator,
        \\let seed = {d};
        \\const rand = () => {{ seed = (seed + 0x6D2B79F5) | 0; let t = Math.imul(seed ^ (seed >>> 15), 1 | seed); t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t; return ((t ^ (t >>> 14)) >>> 0) / 4294967296; }};
        \\const pick = (list) => list[Math.floor(rand() * list.length)];
        \\const classes = ['w1','w2','h','m','p','b','fl','fr','ab','rel','fx','ib','in','no','ct','ov','pre','big','red','ctr','bef','aft'];
        \\const words = ['x', 'two words', 'a longer run of several words', ' ', '', 'w'];
        \\const root = document.getElementById('root');
        \\const nodes = () => [root, ...root.querySelectorAll('*')];
        \\const element = () => {{ const e = document.createElement(pick(['div','span','p','b'])); for (let i = 0; i < 3; i++) if (rand() < 0.4) e.classList.add(pick(classes)); if (rand() < 0.6) e.append(pick(words)); return e; }};
        \\for (let i = 0; i < 40; i++) pick(nodes()).append(rand() < 0.7 ? element() : document.createTextNode(pick(words)));
        \\root.offsetHeight;
        \\let reads = 0;
        \\for (let step = 0; step < 150; step++) {{
        \\  for (let k = 0; k < 1 + Math.floor(rand() * 3); k++) {{
        \\    const all = nodes();
        \\    const target = pick(all);
        \\    const r = rand();
        \\    if (r < 0.3) target.classList.toggle(pick(classes));
        \\    else if (r < 0.45) target.append(rand() < 0.6 ? element() : document.createTextNode(pick(words)));
        \\    else if (r < 0.55 && target !== root) target.remove();
        \\    else if (r < 0.7) {{ const t = [...target.childNodes].find(n => n.nodeType === 3); if (t) t.data = pick(words); }}
        \\    else if (r < 0.8) {{ const dest = pick(all); if (target !== root && !target.contains(dest)) dest.prepend(target); }}
        \\    else if (r < 0.9) target.style.width = rand() < 0.5 ? (Math.floor(rand() * 200) + 'px') : '';
        \\    else target.style.marginTop = Math.floor(rand() * 9 - 3) + 'px';
        \\  }}
        \\  reads += pick(nodes()).offsetHeight >= 0 ? 1 : 0;
        \\}}
        \\String(reads)
    , .{@as(u32, @truncate(testing.random_seed))});
    const before = Counts.of(bp);
    try expectAnswer(browser, script.items, "150");
    const after = Counts.of(bp);
    // Each read after a change was laid out incrementally and compared, or -
    // a change the style engine leaves to the whole document - laid out whole.
    try testing.expectEqual(after.passes - before.passes, (after.verified - before.verified) + (after.full - before.full));
    try testing.expect(after.verified - before.verified > 0);
}
