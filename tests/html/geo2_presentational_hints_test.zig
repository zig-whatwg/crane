//! HTML's attribute presentational hints (HTML 15 "Rendering"; GitHub #522,
//! #238): the body's 8px default margins and its margin attributes, and the
//! attributes that map to the dimension, pixel length and aspect-ratio
//! properties, read through getComputedStyle as in Chrome, Firefox and
//! Safari. Each hint is compared with the same value set in CSS, so the
//! test pins the mapping, not a serialization.
//!
//! RED before #522 (main c850e01ad): the body's margins compute to 0px and
//! no width, height, hspace, cellpadding, cellspacing, border, size or
//! frameborder attribute reaches computed style.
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

    fn run(self: Page, source: []const u8) !void {
        const page = self.browser.current_context orelse return error.NoPage;
        try page.runScript(source);
    }

    fn expect(self: Page, source: []const u8, expected: []const u8) !void {
        const page = self.browser.current_context orelse return error.NoPage;
        const got = try page.evaluateScriptToString(source, testing.allocator);
        defer testing.allocator.free(got);
        if (!std.mem.eql(u8, got, expected)) std.debug.print("{s}\n  expected: {s}\n  got:      {s}\n", .{ source, expected, got });
        try testing.expectEqualStrings(expected, got);
    }
};

const cs = "const cs = (id, p) => getComputedStyle(document.getElementById(id))[p];";

test "the body's margins default to 8px; its margin attributes are pixel-length hints, the first that exists (HTML 15.3.2)" {
    {
        const page = try Page.open("<!doctype html><body>x</body>");
        defer page.close();
        try page.expect("const s = getComputedStyle(document.body); [s.marginTop, s.marginRight, s.marginBottom, s.marginLeft].join()", "8px,8px,8px,8px");
    }
    {
        const page = try Page.open("<!doctype html><body marginwidth=20 topmargin=3 bottommargin=x leftmargin=99>x</body>");
        defer page.close();
        // marginwidth exists, so leftmargin is never read; bottommargin's
        // value does not parse: the 8px default.
        try page.expect("const s = getComputedStyle(document.body); [s.marginTop, s.marginRight, s.marginBottom, s.marginLeft].join()", "3px,20px,8px,20px");
    }
    {
        const page = try Page.open("<!doctype html><style>body { margin: 2px }</style><body marginheight=30>x</body>");
        defer page.close();
        // A hint is author-level with zero specificity: an author rule wins.
        try page.expect("getComputedStyle(document.body).marginTop", "2px");
    }
}

test "embedded content: width, height, hspace, vspace and border map to the dimension, pixel length and border properties (HTML 15.4.3)" {
    const page = try Page.open(
        \\<!doctype html><body>
        \\<img id=i width=100 height=50.5 hspace=4 vspace=6% border=2>
        \\<div id=ri style="margin: 6% 4px; border: 2px solid"></div>
        \\<img id=p width=40% height=20>
        \\<iframe id=f frameborder=0></iframe><iframe id=g frameborder=1></iframe>
        \\<canvas id=c width=200 height=100></canvas>
        \\<video id=v width=320 height=240></video>
        \\<embed id=e width=10 height=12 hspace=3>
    );
    defer page.close();
    try page.run(cs);
    try page.expect("[cs('i','marginLeft') === cs('ri','marginLeft'), cs('i','marginTop') === cs('ri','marginTop'), cs('i','borderTopWidth'), cs('i','borderLeftStyle')].join()", "true,true,2px,solid");
    try page.expect("cs('i','aspectRatio')", "auto 100 / 50.5");
    // A percentage gives no aspect ratio (using dimension rules).
    try page.expect("cs('p','aspectRatio')", "auto");
    try page.expect("[cs('f','borderTopWidth'), cs('g','borderTopWidth') === '0px'].join()", "0px,false");
    try page.expect("cs('c','aspectRatio')", "auto 200 / 100");
    try page.expect("cs('v','aspectRatio')", "auto 320 / 240");
    try page.expect("cs('e','marginLeft')", "3px");
}

test "tables: cellpadding pads the table's cells, cellspacing is border-spacing, and both follow a change (HTML 15.3.8, GitHub #238)" {
    const page = try Page.open(
        \\<!doctype html><body>
        \\<table id=t cellpadding=7 cellspacing=3><tbody><tr><td id=c>x</td><th id=h>y</th></tr></tbody></table>
        \\<table id=u><tr><td id=d>x</td></tr></table>
        \\<div id=rs style="border-spacing: 3px"></div><div id=rs9 style="border-spacing: 9px"></div>
    );
    defer page.close();
    try page.run(cs);
    try page.expect("[cs('c','paddingTop'), cs('c','paddingLeft'), cs('h','paddingBottom'), cs('d','paddingTop')].join()", "7px,7px,7px,1px");
    try page.expect("cs('t','borderSpacing') === cs('rs','borderSpacing')", "true");
    try page.run("const t = document.getElementById('t'); t.setAttribute('cellpadding', '2'); t.setAttribute('cellspacing', '9');");
    try page.expect("[cs('c','paddingTop'), cs('t','borderSpacing') === cs('rs9','borderSpacing')].join()", "2px,true");
    try page.run("document.getElementById('t').removeAttribute('cellpadding');");
    try page.expect("cs('c','paddingTop')", "1px");
}

test "two elements with the same background hint and different dimension hints keep their own styles (the matched-properties cache keys every hint)" {
    const page = try Page.open(
        \\<!doctype html><body>
        \\<table id=a background="https://example.test/bg.png" cellspacing=2><tr><td>x</td></tr></table>
        \\<table id=b background="https://example.test/bg.png" cellspacing=5><tr><td>x</td></tr></table>
        \\<div id=r2 style="border-spacing: 2px"></div><div id=r5 style="border-spacing: 5px"></div>
    );
    defer page.close();
    try page.run(cs);
    try page.expect("[cs('a','borderSpacing') === cs('r2','borderSpacing'), cs('b','borderSpacing') === cs('r5','borderSpacing'), cs('a','backgroundImage') === cs('b','backgroundImage'), cs('a','backgroundImage') !== 'none'].join()", "true,true,true,true");
}

test "hr size and width (HTML 15.3.11)" {
    const page = try Page.open("<!doctype html><body><hr id=a size=1><hr id=b size=5 width=50%><div id=r style='width: 50%'></div>");
    defer page.close();
    try page.run(cs);
    try page.expect("[cs('a','borderBottomWidth'), cs('b','height')].join()", "0px,3px");
}
