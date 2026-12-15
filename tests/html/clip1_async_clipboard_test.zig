//! Lane clip1 (GitHub #125): the Async Clipboard API (specs/w3c/clipboard-apis.md
//! 7 and 9; src/html/async_clipboard.zig) - navigator.clipboard, Clipboard's
//! read/readText/write/writeText and ClipboardItem - reaching the clipboard
//! only through the platform protocol's readClipboard / writeClipboard
//! (docs/platform-protocol.md 6.10.6), the testing platform's
//! kit/memory_clipboard here, as an embedder's adapter would be reached.
//!
//! Before: Navigator's `clipboard` getter was the codegen stub answering
//! NotImplemented (src/webidl/impls/Navigator.zig), which a getter's binding
//! reads as undefined (binding_plumbing.getterFailed): `navigator.clipboard`
//! was undefined in every secure context, and github.com's
//! navigator-clipboard.js threw 10,000+ "Cannot read properties of undefined
//! (reading 'read')". Clipboard and ClipboardItem were stubs behind it.
//!
//! The browsers' behaviour each case pins is [ruling clip1-1] (golden rule 2
//! per mechanism): transient activation required for every read and write,
//! never consumed (Firefox and Safari); data written by another origin is not
//! read without a prompt, which headless cannot show (Firefox and Safari read
//! same-origin data without one); readText of a clipboard with no text
//! resolves "" (all three).
//!
//! Every Browser here runs on the testing platform's virtual clock (GH #462):
//! a transient activation lasts 5 s of the Browser's own time
//! (dom.user_activation_state.currentTime), so a host that stalls between
//! the activation and the clipboard call - the first script of a process
//! paging its code in from a disk held in fsync - cannot expire it; the
//! expiry itself is pinned by moving the clock past 5,000 ms.
const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const html = @import("html");
const platform = @import("platform");
const permissions = @import("permissions");
const loop_settle = @import("loop_settle.zig");

const Browser = browser_mod.Browser;

const secure_url = "https://web-platform.test:8443/clip1/a.html";
const other_origin_url = "https://www1.web-platform.test:8443/clip1/b.html";

/// A Browser on the virtual clock, showing an empty page at `url`.
fn open(url: []const u8) !*Browser {
    const browser = try Browser.init(testing.allocator, .{ .platform = .{ .virtual_clock = true } });
    errdefer browser.deinit();
    try show(browser, url);
    return browser;
}

/// Show an empty page at `url` in `browser`'s tab.
fn show(browser: *Browser, url: []const u8) !void {
    const page = browser.current_context orelse return error.NoPage;
    try page.loadHTML("<!doctype html><body>", .{ .base_url = url });
    try loop_settle.settle(browser);
}

fn expectAnswer(browser: *Browser, script: []const u8, expected: []const u8) !void {
    const page = browser.current_context orelse return error.NoPage;
    const result = try page.evaluateScriptToString(script, testing.allocator);
    defer testing.allocator.free(result);
    try testing.expectEqualStrings(expected, result);
}

fn run(browser: *Browser, script: []const u8) !void {
    const page = browser.current_context orelse return error.NoPage;
    page.runScript(script) catch |err| {
        std.debug.print("script failed: {s}\n", .{script});
        return err;
    };
}

/// The user's activation of the page (HTML 6.4.3 "activation notification"),
/// as a click on it gives.
fn activate(browser: *Browser) void {
    const document = browser.current_context.?.document_instance.?;
    html.user_activation.notifyActivation(document);
}

/// Move the Browser's virtual clock `ms` on (the testing platform's
/// advanceClock: nothing runs until the loop turns).
fn advance(browser: *Browser, ms: u64) !void {
    const state = browser.scope.existing(html.platform_state.PlatformState) orelse return error.NoPlatformState;
    const browser_platform = state.browser orelse return error.NoPlatformState;
    platform.adapter.advanceClock(browser_platform, ms * std.time.ns_per_ms);
}

/// Run `script`, whose promise chain sets `globalThis.result`, turn the event
/// loop until it is idle, and expect `expected` there.
fn expectSettled(browser: *Browser, script: []const u8, expected: []const u8) !void {
    try run(browser, "globalThis.result = 'pending';");
    try run(browser, script);
    try loop_settle.settle(browser);
    try expectAnswer(browser, "String(globalThis.result)", expected);
}

// ---------------------------------------------------------------------------
// The platform's side, read as an embedder would.
// ---------------------------------------------------------------------------

const embedder: platform.Requester = .{ .request_id = 1, .tab = 0, .frame = 0, .origin = .{}, .top_level_origin = .{}, .secure_context = true, .transient_activation = true };

/// What one read of the platform's clipboard delivered: `want`'s data,
/// copied. (The origin and change count a read carries are pinned by
/// tests/platform/protocol_conformance_test.zig.)
const ReadBack = struct {
    want: []const u8,
    found: [256]u8 = undefined,
    len: ?usize = null,
    answered: bool = false,

    fn deliver(context: *anyopaque, value: *const platform.ClipboardItems) callconv(.c) void {
        const self: *ReadBack = @ptrCast(@alignCast(context));
        self.answered = true;
        for (value.ptr[0..value.len]) |entry| for (entry.ptr[0..entry.len]) |representation| {
            if (!std.mem.eql(u8, representation.mime_type.slice(), self.want)) continue;
            const data = representation.data.slice();
            const kept = @min(data.len, self.found.len);
            @memcpy(self.found[0..kept], data[0..kept]);
            self.len = kept;
        };
    }

    fn drop(context: *anyopaque) callconv(.c) void {
        const self: *ReadBack = @ptrCast(@alignCast(context));
        self.answered = true;
    }

    fn text(self: *const ReadBack) ?[]const u8 {
        return if (self.len) |n| self.found[0..n] else null;
    }
};

fn platformRead(browser: *Browser, mime_type: []const u8) !ReadBack {
    var back: ReadBack = .{ .want = mime_type };
    const document = browser.current_context.?.document_instance.?;
    const browser_platform = html.platform_state.of(document.ctx) orelse return error.NoPlatform;
    if (platform.capabilities.clipboard != .unsupported) {
        platform.readClipboard(browser_platform, &embedder, &.{}, .{ .context = &back, .deliver = ReadBack.deliver, .drop = ReadBack.drop });
    }
    try testing.expect(back.answered);
    return back;
}

// ---------------------------------------------------------------------------
// navigator.clipboard
// ---------------------------------------------------------------------------

test "navigator.clipboard is the Navigator's one Clipboard, an EventTarget, in a secure context" {
    const browser = try open(secure_url);
    defer browser.deinit();
    try expectAnswer(browser,
        \\[typeof navigator.clipboard, navigator.clipboard instanceof Clipboard,
        \\ navigator.clipboard === navigator.clipboard,
        \\ navigator.clipboard instanceof EventTarget,
        \\ Object.getPrototypeOf(navigator.clipboard) === Clipboard.prototype].join()
    , "object,true,true,true,true");
}

test "an insecure context has no navigator.clipboard, Clipboard or ClipboardItem" {
    const browser = try open("http://web-platform.test:8000/clip1/a.html");
    defer browser.deinit();
    try expectAnswer(browser, "['clipboard' in navigator, typeof Clipboard, typeof ClipboardItem].join()", "false,undefined,undefined");
}

// ---------------------------------------------------------------------------
// writeText and readText
// ---------------------------------------------------------------------------

test "readText after writeText, with the user's activation, reads what was written" {
    const browser = try open(secure_url);
    defer browser.deinit();
    activate(browser);
    try expectSettled(browser,
        \\navigator.clipboard.writeText('h\u00e9llo \u30c7\u30fc\u30bf')
        \\  .then(() => navigator.clipboard.readText())
        \\  .then(text => globalThis.result = text, e => globalThis.result = e.name);
    , "h\u{e9}llo \u{30c7}\u{30fc}\u{30bf}");
}

test "without the user's activation writeText and readText reject NotAllowedError" {
    const browser = try open(secure_url);
    defer browser.deinit();
    try expectSettled(browser,
        \\Promise.allSettled([navigator.clipboard.writeText('x'), navigator.clipboard.readText(),
        \\                    navigator.clipboard.write([]), navigator.clipboard.read()])
        \\  .then(r => globalThis.result = r.map(s => s.status + ':' + (s.reason && s.reason.name)).join());
    , "rejected:NotAllowedError,rejected:NotAllowedError,rejected:NotAllowedError,rejected:NotAllowedError");
}

test "writeText puts text/plain on the platform's clipboard" {
    const browser = try open(secure_url);
    defer browser.deinit();
    activate(browser);
    try expectSettled(browser, "navigator.clipboard.writeText('copied').then(() => globalThis.result = 'done', e => globalThis.result = e.name);", "done");
    const back = try platformRead(browser, "text/plain");
    try testing.expectEqualStrings("copied", back.text().?);
}

test "an activation lasts five seconds of the page's time: writeText resolves within them and rejects NotAllowedError after" {
    const browser = try open(secure_url);
    defer browser.deinit();
    activate(browser);
    const write = "navigator.clipboard.writeText('copied').then(() => globalThis.result = 'done', e => globalThis.result = e.name);";
    // HTML 6.4.1: transient while now < last activation + the duration
    // (5,000 ms, user_activation.transient_activation_duration_ms); writeText
    // does not consume it ([ruling clip1-1]).
    try advance(browser, 4_999);
    try expectSettled(browser, write, "done");
    try advance(browser, 1);
    try expectSettled(browser, write, "NotAllowedError");
    // A new activation starts it again.
    activate(browser);
    try expectSettled(browser, write, "done");
}

test "readText of this origin's data with no text/plain resolves the empty string" {
    const browser = try open(secure_url);
    defer browser.deinit();
    activate(browser);
    try expectSettled(browser,
        \\navigator.clipboard.write([new ClipboardItem({'text/html': '<b>no text</b>'})])
        \\  .then(() => navigator.clipboard.readText())
        \\  .then(t => globalThis.result = '[' + t + ']', e => globalThis.result = e.name);
    , "[]");
}

const read_both =
    \\Promise.allSettled([navigator.clipboard.readText(), navigator.clipboard.read()])
    \\  .then(r => globalThis.result = r.map(s => s.status + ':' + (s.status === 'rejected' ? s.reason.name :
    \\    Array.isArray(s.value) ? s.value.length : '[' + s.value + ']')).join());
;

test "an empty clipboard is no origin's data: refused, unless the clipboard-read permission grants the read" {
    const browser = try open(secure_url);
    defer browser.deinit();
    activate(browser);
    // Firefox and Safari ask before reading data no document of the reader's
    // origin wrote - none here - and headless cannot ask.
    try expectSettled(browser, read_both, "rejected:NotAllowedError,rejected:NotAllowedError");
    // A granted clipboard-read permission reads it: no text, no items.
    const store = try browser.scope.of(permissions.BrowserStore);
    const granted = try store.set("https://web-platform.test:8443", permissions.PermissionDescriptor.simple(.clipboard_read), .granted);
    granted.release();
    try expectSettled(browser, read_both, "fulfilled:[],fulfilled:0");
}

test "a denied clipboard-read permission refuses even this origin's data" {
    const browser = try open(secure_url);
    defer browser.deinit();
    activate(browser);
    try expectSettled(browser, "navigator.clipboard.writeText('mine').then(() => globalThis.result = 'done', e => globalThis.result = e.name);", "done");
    const store = try browser.scope.of(permissions.BrowserStore);
    const denied = try store.set("https://web-platform.test:8443", permissions.PermissionDescriptor.simple(.clipboard_read), .denied);
    denied.release();
    try expectSettled(browser, read_both, "rejected:NotAllowedError,rejected:NotAllowedError");
}

test "another origin's clipboard data is not read; the writer's own origin reads it" {
    const browser = try open(secure_url);
    defer browser.deinit();
    activate(browser);
    try expectSettled(browser, "navigator.clipboard.writeText('secret').then(() => globalThis.result = 'done', e => globalThis.result = e.name);", "done");
    // Another origin, with the user's activation: the paste prompt Firefox
    // and Safari show for it has no headless UI - refused.
    try show(browser, other_origin_url);
    activate(browser);
    try expectSettled(browser, "navigator.clipboard.readText().then(t => globalThis.result = t, e => globalThis.result = e.name);", "NotAllowedError");
    try expectSettled(browser, "navigator.clipboard.read().then(t => globalThis.result = t.length, e => globalThis.result = e.name);", "NotAllowedError");
    // Back at the writer's origin it reads.
    try show(browser, secure_url);
    activate(browser);
    try expectSettled(browser, "navigator.clipboard.readText().then(t => globalThis.result = t, e => globalThis.result = e.name);", "secret");
}

// ---------------------------------------------------------------------------
// write and read
// ---------------------------------------------------------------------------

test "write then read: one ClipboardItem whose getType gives each representation" {
    const browser = try open(secure_url);
    defer browser.deinit();
    activate(browser);
    try expectSettled(browser,
        \\navigator.clipboard.write([new ClipboardItem({
        \\    'text/plain': new Blob(['plain'], {type: 'text/plain'}),
        \\    'text/html': Promise.resolve('<b>bold</b>')})])
        \\  .then(() => navigator.clipboard.read())
        \\  .then(async items => {
        \\    const item = items[0];
        \\    const plain = await item.getType('text/plain');
        \\    const markup = await item.getType('text/html');
        \\    // Sanitized markup is a whole document, as Gecko's nsIParserUtils
        \\    // gives it: the bold survives.
        \\    globalThis.result = [items.length, item instanceof ClipboardItem, item.types.join(' '),
        \\      plain.type, await plain.text(), markup.type, (await markup.text()).includes('<b>bold</b>')].join('|');
        \\  }).catch(e => globalThis.result = e.name + ': ' + e.message);
    , "1|true|text/plain text/html|text/plain|plain|text/html|true");
}

test "getType of a read item rejects InvalidStateError once the clipboard changed" {
    const browser = try open(secure_url);
    defer browser.deinit();
    activate(browser);
    try expectSettled(browser,
        \\navigator.clipboard.writeText('first')
        \\  .then(() => navigator.clipboard.read())
        \\  .then(async items => {
        \\    await navigator.clipboard.writeText('second');
        \\    return items[0].getType('text/plain');
        \\  })
        \\  .then(b => globalThis.result = 'resolved', e => globalThis.result = e.name);
    , "InvalidStateError");
}

test "write rejects more than one item, and a type no browser writes" {
    const browser = try open(secure_url);
    defer browser.deinit();
    activate(browser);
    try expectSettled(browser,
        \\Promise.allSettled([
        \\  navigator.clipboard.write([new ClipboardItem({'text/plain': 'a'}), new ClipboardItem({'text/plain': 'b'})]),
        \\  navigator.clipboard.write([new ClipboardItem({'application/abc': 'x'})]),
        \\  navigator.clipboard.write([])])
        \\  .then(r => globalThis.result = r.map(s => s.status + ':' + (s.reason && s.reason.name)).join());
    , "rejected:NotAllowedError,rejected:NotAllowedError,fulfilled:undefined");
}

test "text/html loses its scripts and handlers on the way through the clipboard, and keeps its images" {
    const browser = try open(secure_url);
    defer browser.deinit();
    activate(browser);
    try expectSettled(browser,
        \\navigator.clipboard.write([new ClipboardItem({'text/html': '<p>kept</p><script>evil()</scr' + 'ipt><img src=x onerror=evil()>'})])
        \\  .then(() => navigator.clipboard.read())
        \\  .then(items => items[0].getType('text/html'))
        \\  .then(b => b.text())
        \\  .then(t => globalThis.result = [t.includes('kept'), t.includes('script'), t.includes('onerror'), t.includes('<img src="x">')].join(), e => globalThis.result = e.name);
    , "true,false,false,true");
}

test "markup that mutates on a reparse is sanitized until it does not: no handler survives the page's own parse" {
    // async-navigator-clipboard-read-sanitize.https.html's mutation XSS: the
    // img is text inside <xmp> in the first parse and a real img with an
    // onerror once its serialization is parsed again.
    const browser = try open(secure_url);
    defer browser.deinit();
    activate(browser);
    try expectSettled(browser,
        \\navigator.clipboard.write([new ClipboardItem({'text/html':
        \\    '<form><math><mtext></form><form><mglyph><xmp></math><img src=invalid onerror=fail()></xmp>'})])
        \\  .then(() => navigator.clipboard.read()).then(items => items[0].getType('text/html')).then(b => b.text())
        \\  .then(t => { const div = document.createElement('div'); div.innerHTML = t;
        \\    globalThis.result = String(div.querySelector('[onerror]') === null); }, e => globalThis.result = e.name);
    , "true");
}

test "markup that never settles gives back the empty string, as Blink's sanitizer loop does past its last iteration" {
    // serialization.cc CreateStrictlyProcessedMarkupWithContext returns the
    // empty string when the markup still changes at its last iteration
    // (kMaxSanitizationIterations); the mutation-XSS markup changes on its
    // first pass, so a loop of one iteration never sees it settle, while the
    // full loop does.
    const browser = try open(secure_url);
    defer browser.deinit();
    const realm = browser.current_context.?.document_instance.?.ctx;
    const mutating = "<form><math><mtext></form><form><mglyph><xmp></math><img src=invalid onerror=fail()></xmp>";
    const unsettled = try html.async_clipboard.strictlyProcessedMarkup(realm, testing.allocator, mutating, 1);
    defer testing.allocator.free(unsettled);
    try testing.expectEqualStrings("", unsettled);
    const settled = try html.async_clipboard.strictlyProcessedMarkup(realm, testing.allocator, mutating, 16);
    defer testing.allocator.free(settled);
    try testing.expect(settled.len > 0);
    try testing.expect(std.mem.indexOf(u8, settled, "onerror") == null);
    // Markup whose serialization parses into the same tree settles on the
    // second iteration (the first serializes the parsed document).
    const plain = try html.async_clipboard.strictlyProcessedMarkup(realm, testing.allocator, "<p>plain</p>", 2);
    defer testing.allocator.free(plain);
    try testing.expectEqualStrings("<html><head></head><body><p>plain</p></body></html>", plain);
}

// ---------------------------------------------------------------------------
// ClipboardItem
// ---------------------------------------------------------------------------

test "a constructed ClipboardItem: types, presentationStyle, getType and supports" {
    const browser = try open(secure_url);
    defer browser.deinit();
    try expectSettled(browser,
        \\(async () => {
        \\  const item = new ClipboardItem({'text/plain': 'abc', 'web text/csv': new Blob(['a,b'])}, {presentationStyle: 'attachment'});
        \\  const plain = await item.getType('text/plain');
        \\  let missing;
        \\  try { await item.getType('text/html'); } catch (e) { missing = e.name; }
        \\  let empty;
        \\  try { new ClipboardItem({}); } catch (e) { empty = e.name; }
        \\  return [item.types.join(' '), Object.isFrozen(item.types), item.types === item.types,
        \\    item.presentationStyle, new ClipboardItem({'text/plain': 'x'}).presentationStyle,
        \\    plain.type, await plain.text(), missing, empty,
        \\    ClipboardItem.supports('image/png'), ClipboardItem.supports('text/uri-list'),
        \\    ClipboardItem.supports('web foo/bar'), ClipboardItem.supports('foo/bar')].join('|');
        \\})().then(r => globalThis.result = r, e => globalThis.result = e.name + ': ' + e.message);
    , "text/plain web text/csv|true|true|attachment|unspecified|text/plain|abc|NotFoundError|TypeError|true|true|true|false");
}
