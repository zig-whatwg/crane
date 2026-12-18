//! One child inserted or removed through Crane (GitHub #584): DOM insert and
//! remove reach the platform's layout as `.inserted` / `.removed` with the
//! child (refcount.linkChild / unlinkChild, dom.layout_source.childChanged;
//! protocol 6.9 invalidateLayout), and the layout generates the child's
//! boxes alone - box generation reads no sibling (`layoutVisits`), the
//! whole-document count (`layoutFullPasses`) stays where it was, and in this
//! Debug build every incremental layout was compared with a whole-document
//! one of the same tree (`layoutVerifications`; a difference panics).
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
