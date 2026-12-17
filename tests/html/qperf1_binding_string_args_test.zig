//! Lane qperf1 (GitHub #551): an operation's DOMString argument that fits
//! the binding's buffer reaches the impl BORROWED from the binding's frame -
//! no heap copy (interface.convertArgAtBorrowing, conversions.
//! borrowedArgument; Gecko's FakeString). That is sound only because no impl
//! keeps an argument's bytes past the call: the binding has always freed
//! every owned argument when the operation returned
//! (interface.freeConvertedArg), so an impl that keeps a string copies it.
//!
//! These hold every storing operation they call to that rule, the way a
//! dangling borrow would fail: each stores a value through an operation, then
//! makes the SAME call again with a different value of the same length - the
//! same binding path, so the same frame and buffer, overwritten - and only
//! then reads the first value back. A kept borrow would read the second.
const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const engine = @import("engine");

fn onFreshThread(comptime exercise: fn () anyerror!void) !void {
    const Run = struct {
        fn run(failure: *?anyerror) void {
            exercise() catch |err| {
                failure.* = err;
            };
        }
    };
    var failure: ?anyerror = null;
    const thread = try std.Thread.spawn(.{}, Run.run, .{&failure});
    thread.join();
    if (failure) |err| return err;
}

fn open(html: []const u8) !*browser_mod.Browser {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    errdefer browser.deinit();
    try browser.navigate("about:blank", .window);
    const context = browser.current_context orelse return error.NoPage;
    try context.loadHTML(html, .{ .base_url = "about:blank" });
    return browser;
}

fn expectTrue(browser: *browser_mod.Browser, source: []const u8) !void {
    const held = try browser.evaluateScript(source);
    defer held.release();
    const realm = browser.getRealm() orelse return error.NoRealm;
    if (!engine.toBoolean(realm, held.borrow())) {
        std.debug.print("expected true: {s}\n", .{source});
        return error.TestExpectedTrue;
    }
}

const page_html =
    \\<!doctype html><body><div id=host><span class=s1>a</span><b name=n1>b</b><span class=s2>c</span></div>
;

/// Each case: store through an operation, call it again with another value
/// of the same length, read the first back.
const cases = [_][]const u8{
    // Element attributes: the name and the value.
    "(() => { const e = document.createElement('div'); e.setAttribute('data-k1', 'value-aaaa'); e.setAttribute('data-k2', 'value-bbbb'); return e.getAttribute('data-k1') === 'value-aaaa' && e.getAttribute('data-k2') === 'value-bbbb'; })()",
    "(() => { const e = document.createElement('div'); e.setAttributeNS(null, 'data-n1', 'nnnn-1111'); e.setAttributeNS(null, 'data-n2', 'nnnn-2222'); return e.getAttributeNS(null, 'data-n1') === 'nnnn-1111'; })()",
    "(() => { const e = document.createElement('div'); e.toggleAttribute('data-t1'); e.toggleAttribute('data-t2'); return e.hasAttribute('data-t1') && e.getAttributeNames().join() === 'data-t1,data-t2'; })()",
    // A made node keeps its name or its data.
    "(() => { const a = document.createElement('x-first-name'); const b = document.createElement('x-other-name'); return a.localName === 'x-first-name' && b.localName === 'x-other-name'; })()",
    "(() => { const a = document.createElementNS('urn:a', 'p:first'); const b = document.createElementNS('urn:b', 'q:other'); return a.namespaceURI === 'urn:a' && a.prefix === 'p' && a.localName === 'first'; })()",
    "(() => { const a = document.createTextNode('text-data-one'); const b = document.createTextNode('text-data-two'); return a.data === 'text-data-one' && b.data === 'text-data-two'; })()",
    "(() => { const a = document.createComment('comment-one'); const b = document.createComment('comment-two'); return a.data === 'comment-one'; })()",
    "(() => { const t = document.createTextNode(''); t.appendData('chunk-1'); t.appendData('chunk-2'); t.insertData(0, 'head-1'); t.replaceData(0, 0, 'zzzz-'); return t.data === 'zzzz-head-1chunk-1chunk-2'; })()",
    // Token lists.
    "(() => { const e = document.createElement('div'); e.classList.add('class-one'); e.classList.add('class-two'); e.classList.replace('class-two', 'class-new'); e.classList.toggle('class-tog'); return e.className === 'class-one class-new class-tog'; })()",
    // Collections keep their filter.
    "(() => { const a = host.getElementsByTagName('span'); const b = host.getElementsByTagName('abbr'); return a.length === 2 && b.length === 0; })()",
    "(() => { const a = host.getElementsByClassName('s1'); const b = host.getElementsByClassName('zz'); return a.length === 1 && a[0].textContent === 'a' && b.length === 0; })()",
    "(() => { const a = document.getElementsByName('n1'); const b = document.getElementsByName('n9'); return a.length === 1 && b.length === 0; })()",
    "(() => { const a = document.getElementsByTagNameNS('http://www.w3.org/1999/xhtml', 'span'); const b = document.getElementsByTagNameNS('http://www.w3.org/1999/xhtml', 'abbr'); return a.length === 2 && b.length === 0; })()",
    // The document's selector cache keeps its key.
    "(() => { const a = document.querySelector('span.s1'); document.querySelector('abbr.s9'); return document.querySelector('span.s1') === a && document.querySelectorAll('span.s1').length === 1; })()",
    "(() => { const s = host.firstElementChild; const a = s.matches('span.s1'); s.matches('abbr.zz'); return a && s.matches('span.s1') && s.closest('#host') === host; })()",
    // Listeners keep their type.
    "(() => { let n = 0; const e = document.createElement('div'); e.addEventListener('evt-one', () => n++); e.addEventListener('evt-two', () => n += 10); e.dispatchEvent(new Event('evt-one')); return n === 1; })()",
    // Storage, URL search params, styles, history.
    "(() => { const p = new URLSearchParams(); p.append('key-1', 'val-1'); p.append('key-2', 'val-2'); p.set('key-3', 'val-3'); return p.toString() === 'key-1=val-1&key-2=val-2&key-3=val-3'; })()",
    "(() => { const e = document.createElement('div'); e.style.setProperty('--custom-one', 'aaaa'); e.style.setProperty('--custom-two', 'bbbb'); return e.style.getPropertyValue('--custom-one') === 'aaaa'; })()",
    "(() => { const e = document.createElement('div'); e.insertAdjacentHTML('beforeend', '<i>one</i>'); e.insertAdjacentHTML('beforeend', '<i>two</i>'); return e.innerHTML === '<i>one</i><i>two</i>'; })()",
    "(() => { const r = document.createRange(); const f = r.createContextualFragment('<b>frag-one</b>'); r.createContextualFragment('<b>frag-two</b>'); return f.textContent === 'frag-one'; })()",
    "(() => { const d = new DOMParser(); const a = d.parseFromString('<p>doc-one</p>', 'text/html'); d.parseFromString('<p>doc-two</p>', 'text/html'); return a.body.textContent === 'doc-one'; })()",
    // A string argument longer than the buffer, and an empty one.
    "(() => { const long = 'x'.repeat(300); const e = document.createElement('div'); e.setAttribute('data-long', long); e.setAttribute('data-empty', ''); return e.getAttribute('data-long') === long && e.getAttribute('data-empty') === ''; })()",
    // Non-ASCII: the buffer holds WTF-8 bytes.
    "(() => { const e = document.createElement('div'); e.setAttribute('data-u', '\\u00e9\\u4e2d\\ud83d\\ude00'); e.setAttribute('data-v', 'aaaaaaaaa'); return e.getAttribute('data-u') === '\\u00e9\\u4e2d\\ud83d\\ude00'; })()",
};

fn storedArgumentsAreCopies() !void {
    const browser = try open(page_html);
    defer browser.deinit();
    for (cases) |case| try expectTrue(browser, case);
    // Every case again, in one script: the frames are reused across them.
    var joined: std.ArrayList(u8) = .empty;
    defer joined.deinit(testing.allocator);
    try joined.appendSlice(testing.allocator, "[");
    for (cases, 0..) |case, i| {
        if (i > 0) try joined.appendSlice(testing.allocator, ",");
        try joined.appendSlice(testing.allocator, case);
    }
    try joined.appendSlice(testing.allocator, "].every((ok) => ok)");
    try expectTrue(browser, joined.items);
}

test "an operation that keeps a string argument copies it: the next call's argument does not change it" {
    try onFreshThread(storedArgumentsAreCopies);
}
