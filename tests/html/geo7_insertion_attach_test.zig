//! One child inserted or removed through Crane (GitHub #584): DOM insert and
//! remove reach the platform's layout as `.inserted` / `.removed` with the
//! child (refcount.linkChild / unlinkChild, dom.layout_source.childChanged;
//! protocol 6.9 invalidateLayout), and the layout generates the child's
//! boxes alone - box generation reads no sibling (`layoutVisits`), the
//! whole-document count (`layoutFullPasses`) stays where it was, and in this
//! Debug build every incremental layout was compared with a whole-document
//! one of the same tree (`layoutVerifications`; a difference panics).
//! And what the layout relies on besides: an element inserted or moved under
//! a connected parent is reported `.style` by the style invalidation (its
//! new place may restyle it), the elements under it are not.
const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const html = @import("html");
const platform = @import("platform");
const dom = @import("dom");
const engine = @import("engine");
const runtime = @import("runtime");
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
    verified: u64,
    visits: u64,

    fn of(bp: *platform.BrowserPlatform) Counts {
        return .{
            .passes = platform.adapter.layoutPasses(bp),
            .full = platform.adapter.layoutFullPasses(bp),
            .verified = platform.adapter.layoutVerifications(bp),
            .visits = platform.adapter.layoutVisits(bp),
        };
    }
};

/// 300 blocks in a section, a host beside it (style-recalc.html's
/// insert row: text appended to one parent between reads).
const page =
    \\<!doctype html>
    \\<style>body { font: 14px sans-serif; } .row { margin: 2px; padding: 1px; } .meta span { color: gray; }</style>
    \\<body><div id=host></div>
    \\<script>
    \\let markup = '<div class="section">';
    \\for (let i = 0; i < 300; i++) markup += '<div class="row"><p class="meta"><span>by</span> <time>today</time></p></div>';
    \\document.getElementById('host').innerHTML = markup + '</div>';
    \\globalThis.rows = Array.from(document.querySelectorAll('.row'));
    \\globalThis.section = rows[0].parentNode;
    \\</script>
;

fn open() !*Browser {
    const browser = try Browser.init(testing.allocator, .{});
    errdefer browser.deinit();
    try browser.current_context.?.loadHTML(page, .{ .base_url = "https://geo7.test/" });
    // The first read lays the whole document out.
    try expectAnswer(browser, "String(rows[0].clientHeight > 0)", "true");
    return browser;
}

test "empty Text nodes, comments and white space appended between reads generate no box and read no sibling" {
    if (comptime !std.mem.eql(u8, platform.name, "testing")) return error.SkipZigTest;
    const browser = try open();
    defer browser.deinit();
    const bp = try browserPlatformOf(browser);
    const before = Counts.of(bp);
    try expectAnswer(browser,
        \\const host = document.getElementById('host');
        \\let ok = true;
        \\const tall = rows[299].offsetTop;
        \\for (let i = 0; i < 20; i++) {
        \\  host.append('');
        \\  section.append(document.createComment('c'));
        \\  section.append('\n  ');
        \\  ok = ok && rows[(i * 7) % 300].clientHeight > 0 && rows[299].offsetTop === tall;
        \\}
        \\String(ok)
    , "true");
    const after = Counts.of(bp);
    try testing.expectEqual(before.full, after.full);
    try testing.expectEqual(before.visits, after.visits);
    try testing.expect(after.verified >= before.verified + 20);
}

test "a block prepended to 300 and removed, and a span inserted into a line, generate themselves alone" {
    if (comptime !std.mem.eql(u8, platform.name, "testing")) return error.SkipZigTest;
    const browser = try open();
    defer browser.deinit();
    const bp = try browserPlatformOf(browser);
    var before = Counts.of(bp);
    try expectAnswer(browser,
        \\const last = rows[299];
        \\const was = last.offsetTop;
        \\const spare = document.createElement('div');
        \\spare.className = 'row';
        \\spare.textContent = 'new';
        \\section.prepend(spare);
        \\const moved = last.offsetTop;
        \\spare.remove();
        \\String(moved > was && last.offsetTop === was)
    , "true");
    var after = Counts.of(bp);
    try testing.expectEqual(before.full, after.full);
    // The div and its text.
    try testing.expectEqual(before.visits + 2, after.visits);
    before = after;
    try expectAnswer(browser,
        \\const meta = rows[5].querySelector('.meta');
        \\const span = document.createElement('span');
        \\span.textContent = 'x';
        \\meta.append(span);
        \\const wide = span.getBoundingClientRect().width > 0;
        \\span.remove();
        \\String(wide && rows[5].clientHeight > 0)
    , "true");
    after = Counts.of(bp);
    try testing.expectEqual(before.full, after.full);
    try testing.expectEqual(before.visits + 2, after.visits);
}

/// The platform object `source` evaluates to; script keeps it alive.
fn instanceIn(browser: *Browser, source: []const u8) !*runtime.Instance {
    const held = try browser.evaluateScript(source);
    defer held.release();
    const realm = browser.getRealm() orelse return error.NoRealm;
    return engine.convertToPlatformObject(realm, held.borrow()) orelse error.NotAPlatformObject;
}

/// The layout's id of the node `source` evaluates to.
fn idOf(browser: *Browser, source: []const u8) !u64 {
    return dom.layout_source.nodeId(try instanceIn(browser, source)).id;
}

/// The changes reported since the last layout, read before the next takes
/// them (the testing platform's `layoutPendingReports`).
const Pending = struct {
    bp: *platform.BrowserPlatform,
    document: platform.LayoutNode,

    /// Whether a report is `reason` naming `node` (and `child`, for an
    /// insertion or a removal).
    fn has(self: Pending, reason: platform.InvalidationReason, node: u64, child: u64) bool {
        for (platform.adapter.layoutPendingReports(self.bp, self.document)) |report| {
            if (report.reason == reason and report.node.id == node and report.child.id == child) return true;
        }
        return false;
    }

    fn restyled(self: Pending, node: u64) bool {
        return self.has(.style, node, 0);
    }
};

test "an element inserted or moved under a connected parent is reported .style - under a display: contents parent and one whose display changes in the same batch too; the elements inserted under it before it are not" {
    if (comptime !std.mem.eql(u8, platform.name, "testing")) return error.SkipZigTest;
    const browser = try open();
    defer browser.deinit();
    const bp = try browserPlatformOf(browser);
    const pending: Pending = .{ .bp = bp, .document = dom.layout_source.nodeId(try instanceIn(browser, "document")) };
    const full = platform.adapter.layoutFullPasses(bp);
    // A subtree built out of the document, then inserted: the element
    // inserted is reported .style (style/invalidation.zig markInserted); the
    // elements under it, inserted while it was out of the document, get no
    // report of their own - their boxes are generated with it, and a moved
    // box's descendants hear through its resolution (`.inherited`).
    try expectAnswer(browser,
        \\globalThis.fresh = document.createElement('div');
        \\fresh.innerHTML = '<span><b>x</b></span>';
        \\globalThis.inner = fresh.firstChild;
        \\globalThis.deep = inner.firstChild;
        \\section.append(fresh);
        \\'ok'
    , "ok");
    const fresh = try idOf(browser, "fresh");
    try testing.expect(pending.has(.inserted, try idOf(browser, "section"), fresh));
    try testing.expect(pending.restyled(fresh));
    try testing.expect(!pending.restyled(try idOf(browser, "inner")));
    try testing.expect(!pending.restyled(try idOf(browser, "deep")));
    try expectAnswer(browser, "String(fresh.clientHeight >= 0)", "true");
    // A connected element moved to another parent.
    try expectAnswer(browser,
        \\globalThis.meta7 = rows[7].querySelector('.meta');
        \\rows[5].append(meta7);
        \\'ok'
    , "ok");
    const meta = try idOf(browser, "meta7");
    try testing.expect(pending.has(.removed, try idOf(browser, "rows[7]"), meta));
    try testing.expect(pending.has(.inserted, try idOf(browser, "rows[5]"), meta));
    try testing.expect(pending.restyled(meta));
    try expectAnswer(browser, "String(meta7.clientHeight >= 0)", "true");
    // Under a display: contents parent.
    try expectAnswer(browser,
        \\globalThis.box = document.createElement('div');
        \\box.style.display = 'contents';
        \\host.append(box);
        \\String(box.clientHeight === 0)
    , "true");
    try expectAnswer(browser,
        \\globalThis.kid = document.createElement('p');
        \\kid.textContent = 'k';
        \\box.append(kid);
        \\'ok'
    , "ok");
    const box = try idOf(browser, "box");
    const kid = try idOf(browser, "kid");
    try testing.expect(pending.has(.inserted, box, kid));
    try testing.expect(pending.restyled(kid));
    try expectAnswer(browser, "String(kid.clientHeight > 0)", "true");
    // Under a parent whose display changes in the same batch: contents to
    // block, and none and back.
    try expectAnswer(browser,
        \\box.style.display = 'block';
        \\globalThis.kid2 = document.createElement('p');
        \\box.append(kid2);
        \\host.style.display = 'none';
        \\globalThis.kid3 = document.createElement('p');
        \\host.append(kid3);
        \\host.style.display = '';
        \\'ok'
    , "ok");
    try testing.expect(pending.restyled(box));
    try testing.expect(pending.restyled(try idOf(browser, "kid2")));
    try testing.expect(pending.restyled(try idOf(browser, "kid3")));
    try expectAnswer(browser, "String(kid2.clientHeight >= 0 && kid3.clientHeight >= 0)", "true");
    // Every read above laid out what was reported, not the whole document.
    try testing.expectEqual(full, platform.adapter.layoutFullPasses(bp));
}
