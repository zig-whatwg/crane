//! CSSOM View's geometry reads answer the HTML headless renderer's boxes
//! (GitHub #511: the consumers switched on). Every read goes through the
//! platform's layout protocol (html.layout_reads -> platform 6.9 ->
//! kit/html_layout): offset* and offsetParent, client*, getClientRects and
//! getBoundingClientRect, elementFromPoint and elementsFromPoint. The page
//! sets its text in Ahem (every glyph 1 em), so each number is CSS's, not a
//! font's.
//!
//! RED before #511's second batch (main c850e01ad): with no renderer every
//! element has no box - offsetWidth 0, getBoundingClientRect zeros,
//! elementFromPoint null.
const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");

const Page = struct {
    browser: *browser_mod.Browser,

    fn open(html: []const u8) !Page {
        const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
        errdefer browser.deinit();
        try browser.navigate("about:blank", .window);
        const page = browser.current_context orelse return error.NoPage;
        try page.loadHTML(html, .{ .base_url = "about:blank" });
        return .{ .browser = browser };
    }

    fn close(self: Page) void {
        self.browser.deinit();
    }

    fn expect(self: Page, source: []const u8, expected: []const u8) !void {
        const page = self.browser.current_context orelse return error.NoPage;
        const got = try page.evaluateScriptToString(source, testing.allocator);
        defer testing.allocator.free(got);
        if (!std.mem.eql(u8, got, expected)) std.debug.print("{s}\n  expected: {s}\n  got:      {s}\n", .{ source, expected, got });
        try testing.expectEqualStrings(expected, got);
    }
};

const page_html =
    \\<!doctype html><style>
    \\body { margin: 8px; font: 10px/10px Ahem; }
    \\#outer { position: relative; margin: 10px 0 0 10px; border: 3px solid; width: 200px; }
    \\#inner { margin: 5px; height: 20px; }
    \\#line { width: 100px; }
    \\#hidden { display: none; }
    \\</style><body><div id=outer><div id=inner></div><p id=line>XX <span id=s>XXXX XXXX</span></p></div><div id=hidden></div></body>
;

test "offset* and offsetParent: the border edge from the offsetParent's padding edge (CSSOM View 7)" {
    const page = try Page.open(page_html);
    defer page.close();
    try page.expect("const o = document.getElementById('outer'); [o.offsetLeft, o.offsetTop, o.offsetWidth, o.offsetHeight, o.offsetParent.localName].join()", "18,10,206,71,body");
    try page.expect("const i = document.getElementById('inner'); [i.offsetLeft, i.offsetTop, i.offsetWidth, i.offsetHeight, i.offsetParent.id].join()", "5,5,190,20,outer");
    try page.expect("[document.body.offsetTop, document.body.offsetParent, document.getElementById('hidden').offsetWidth, document.getElementById('hidden').offsetParent].join()", "0,,0,");
}

test "client* and getBoundingClientRect: the padding box, and the border box in viewport coordinates" {
    const page = try Page.open(page_html);
    defer page.close();
    try page.expect("const o = document.getElementById('outer'); [o.clientLeft, o.clientTop, o.clientWidth, o.clientHeight].join()", "3,3,200,65");
    try page.expect("const r = document.getElementById('outer').getBoundingClientRect(); [r.x, r.y, r.width, r.height].join()", "18,10,206,71");
    // The root's client size is the viewport's (CSSOM View 6, no quirks).
    try page.expect("document.documentElement.clientWidth > 0", "true");
}

test "getClientRects: an inline box has a rect per line; an element with no box has none" {
    const page = try Page.open(page_html);
    defer page.close();
    // #line's 100px: "XX XXXX" (the span's first word) fills 70px, its
    // second word wraps - two fragments; p's content box starts at x 21.
    try page.expect("const l = document.getElementById('s').getClientRects(); [l.length, l[0].x, l[0].width, l[1].x, l[1].width].join()", "2,51,40,21,40");
    try page.expect("document.getElementById('hidden').getClientRects().length", "0");
    try page.expect("document.getElementById('s').getClientRects().item(5)", "null");
}

test "elementFromPoint and elementsFromPoint hit the topmost box, and the root where none is (CSSOM View 5)" {
    const page = try Page.open(page_html);
    defer page.close();
    try page.expect("document.elementFromPoint(30, 20).id", "inner");
    try page.expect("document.elementsFromPoint(30, 20).map((e) => e.localName + (e.id ? '#' + e.id : '')).join()", "div#inner,div#outer,body,html");
    try page.expect("document.elementFromPoint(600, 500).localName", "html");
    try page.expect("document.elementFromPoint(-1, 5)", "null");
}
