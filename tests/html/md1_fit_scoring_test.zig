//! Lane md1 batch 2 (GitHub #465 "Fit mode only", its scoring): after the
//! chrome elements and roles, fit mode scores blocks on link density, tag
//! weight and class/id words and drops the low ones - a sidebar, a menu with
//! no landmark, a cookie banner, Wikipedia's edit-section links - and never
//! a block that holds most of the page's text.

const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const Browser = browser_mod.Browser;
const page_dump = browser_mod.page_dump;

const base_url = "https://md.test/article.html";

fn markdownOf(browser: *Browser, markup: []const u8, mode: page_dump.document_dump.markdown.Mode) ![]u8 {
    const context = browser.current_context orelse return error.NoContext;
    try context.loadHTML(markup, .{ .base_url = base_url });
    const dump = try page_dump.dumpTraversable(browser, browser.hostTraversableId().?, testing.allocator, .{ .format = .markdown, .markdown = .{ .mode = mode } });
    try testing.expect(!dump.fell_back_to_raw);
    return dump.text;
}

const article_page =
    \\<!doctype html><body><div class="layout-with-sidebar">
    \\<div class="site-sidebar"><p>Sidebar intro</p><a href="/1">One</a> <a href="/2">Two</a> <a href="/3">Three</a></div>
    \\<div class="article-body">
    \\<h1>Main title</h1>
    \\<p>The first paragraph of the article carries the story itself, and it runs on for long enough that no reader mistakes it for a menu, a banner or a widget: several sentences of plain prose, the way an article opens.</p>
    \\<ul><li><a href="/a">Alpha</a></li><li><a href="/b">Beta</a></li><li><a href="/c">Gamma</a></li><li><a href="/d">Delta</a></li></ul>
    \\<p>The second paragraph keeps going with <a href="/inline">one link</a> inside a good deal of text, which is how a link sits in prose: a few words of it among many more that are not.</p>
    \\<h2>Section<span class="mw-editsection">[<a href="/edit">edit</a>]</span></h2>
    \\<div class="cookie-consent">We use cookies. <a href="/ok">OK</a></div>
    \\<div class="teasers"><p><a href="/t1">First teaser</a> A summary of the first story, long enough to read as a description of it rather than a label.</p><p><a href="/t2">Second teaser</a> A summary of the second story, also written out as a sentence or two of text a reader takes in.</p></div>
    \\</div></div></body>
;

test "fit mode scoring: a sidebar, a bare link list, edit-section links and a cookie banner go; the article and its teasers stay" {
    const browser = try Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try browser.navigateWithOptions(base_url, .window, .{ .skip_load = true });

    const fit = try markdownOf(browser, article_page, .fit);
    defer testing.allocator.free(fit);
    try testing.expectEqualStrings(
        \\# Main title
        \\
        \\The first paragraph of the article carries the story itself, and it runs on for long enough that no reader mistakes it for a menu, a banner or a widget: several sentences of plain prose, the way an article opens.
        \\
        \\The second paragraph keeps going with [one link](https://md.test/inline) inside a good deal of text, which is how a link sits in prose: a few words of it among many more that are not.
        \\
        \\## Section
        \\
        \\[First teaser](https://md.test/t1) A summary of the first story, long enough to read as a description of it rather than a label.
        \\
        \\[Second teaser](https://md.test/t2) A summary of the second story, also written out as a sentence or two of text a reader takes in.
        \\
    , fit);

    // Raw keeps all of it.
    const raw = try markdownOf(browser, article_page, .raw);
    defer testing.allocator.free(raw);
    for ([_][]const u8{ "Sidebar intro", "[Alpha](https://md.test/a)", "[edit](https://md.test/edit)", "We use cookies." }) |kept| {
        try testing.expect(std.mem.indexOf(u8, raw, kept) != null);
    }
}

test "fit mode scoring never drops the block that holds most of the page's text, whatever its class says" {
    const browser = try Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try browser.navigateWithOptions(base_url, .window, .{ .skip_load = true });
    const fit = try markdownOf(browser,
        \\<!doctype html><body><div class="menu-wrapper"><p>All of the page's text lives in a block whose class reads like chrome, which a class pattern alone would drop; the scoring keeps it because it holds most of the text.</p><p><a href="/x">x</a></p></div><div class="share-bar"><a href="/s">Share this page</a></div></body>
    , .fit);
    defer testing.allocator.free(fit);
    try testing.expectEqualStrings(
        \\All of the page's text lives in a block whose class reads like chrome, which a class pattern alone would drop; the scoring keeps it because it holds most of the text.
        \\
        \\[x](https://md.test/x)
        \\
    , fit);
}
