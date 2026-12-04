//! HTML "encoding-parse a URL" relative to a document resolves against its
//! document base URL as it is at that moment, though the document keeps the
//! base URL parsed (dom.encoding_parse, `InternalState.parsed_base_url`,
//! queue 177): after a history URL change, a fragment navigation, a base
//! element's insertion, href change and removal, in a clone (its base URL
//! override) and in an initial about:blank frame (its about base URL), a
//! hyperlink's URL - and a reflected URL attribute - is the href parsed
//! against `document.baseURI` read afresh.
const std = @import("std");
const Browser = @import("browser").Browser;

fn exercise(source: []const u8) !void {
    const allocator = std.testing.allocator;
    const browser = try Browser.init(allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    const page_url = "https://small8.test/dir/page.html?q=1";
    try browser.navigateWithOptions(page_url, .window, .{ .skip_load = true });
    const page = browser.current_context orelse return error.NoPage;
    try page.loadHTML("<!doctype html><head></head><body></body>", .{ .base_url = page_url });
    const result = try page.evaluateScriptToString(source, allocator);
    defer allocator.free(result);
    try std.testing.expectEqualStrings("true", result);
}

fn onThread(source: []const u8) !void {
    const Run = struct {
        fn run(script: []const u8, failure: *?anyerror) void {
            exercise(script) catch |err| {
                failure.* = err;
            };
        }
    };
    var failure: ?anyerror = null;
    const thread = try std.Thread.spawn(.{}, Run.run, .{ source, &failure });
    thread.join();
    if (failure) |err| return err;
}

/// `check(doc, expectedBase)`: an anchor and an image of `doc` resolve their
/// relative URLs against `doc.baseURI`, which is `expectedBase`.
const prelude =
    \\function check(doc, expectedBase, step) {
    \\  if (doc.baseURI !== expectedBase) throw Error(step + ': baseURI ' + doc.baseURI);
    \\  const a = doc.createElement('a'), img = doc.createElement('img');
    \\  a.setAttribute('href', 'x/y?s=' + step + '#h');
    \\  img.setAttribute('src', '../i.png');
    \\  doc.body.append(a, img);
    \\  const want = new URL('x/y?s=' + step + '#h', expectedBase);
    \\  if (a.href !== want.href) throw Error(step + ': href ' + a.href);
    \\  if (a.search !== want.search) throw Error(step + ': search ' + a.search);
    \\  if (a.pathname !== want.pathname) throw Error(step + ': pathname ' + a.pathname);
    \\  if (img.src !== new URL('../i.png', expectedBase).href) throw Error(step + ': src ' + img.src);
    \\  a.remove(); img.remove();
    \\}
    \\
;

test "a document's URL changes: history and fragment navigation move the base the next parse uses" {
    try onThread(prelude ++
        \\check(document, 'https://small8.test/dir/page.html?q=1', 'start');
        \\history.pushState(null, '', '/other/deeper/next.html');
        \\check(document, 'https://small8.test/other/deeper/next.html', 'pushState');
        \\history.replaceState(null, '', 'sibling.html?' + 'q'.repeat(200));
        \\check(document, 'https://small8.test/other/deeper/sibling.html?' + 'q'.repeat(200), 'replaceState');
        \\location.hash = 'frag';
        \\check(document, 'https://small8.test/other/deeper/sibling.html?' + 'q'.repeat(200) + '#frag', 'hash');
        \\history.replaceState(null, '', '/dir/page.html?q=1');
        \\check(document, 'https://small8.test/dir/page.html?q=1', 'back');
        \\true
    );
}

test "base elements: insertion, an href change and removal move the base the next parse uses" {
    try onThread(prelude ++
        \\check(document, 'https://small8.test/dir/page.html?q=1', 'start');
        \\const base = document.createElement('base');
        \\base.href = '/based/';
        \\document.head.append(base);
        \\check(document, 'https://small8.test/based/', 'inserted');
        \\base.href = 'https://elsewhere.test/a/b/';
        \\check(document, 'https://elsewhere.test/a/b/', 'href changed');
        \\const first = document.createElement('base');
        \\first.href = '/first/';
        \\document.head.prepend(first);
        \\check(document, 'https://small8.test/first/', 'a new first base');
        \\first.remove();
        \\check(document, 'https://elsewhere.test/a/b/', 'first removed');
        \\base.remove();
        \\check(document, 'https://small8.test/dir/page.html?q=1', 'all removed');
        \\true
    );
}

test "a clone keeps its base URL override while its source's base moves" {
    try onThread(prelude ++
        \\history.pushState(null, '', '/cloned/from.html');
        \\check(document, 'https://small8.test/cloned/from.html', 'source');
        \\const clone = document.cloneNode(true);
        \\history.pushState(null, '', '/moved/on.html');
        \\check(document, 'https://small8.test/moved/on.html', 'source moved');
        \\check(clone, 'https://small8.test/cloned/from.html', 'clone');
        \\check(document, 'https://small8.test/moved/on.html', 'source again');
        \\true
    );
}

test "an initial about:blank frame resolves against its about base URL" {
    try onThread(prelude ++
        \\history.pushState(null, '', '/creator/page.html');
        \\const frame = document.createElement('iframe');
        \\document.body.append(frame);
        \\const doc = frame.contentDocument;
        \\check(doc, document.baseURI, 'frame');
        \\check(document, 'https://small8.test/creator/page.html', 'parent');
        \\check(doc, doc.baseURI, 'frame again');
        \\frame.remove();
        \\true
    );
}
