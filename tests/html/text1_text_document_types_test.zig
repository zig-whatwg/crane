//! Lane text1 (GH #527, [ruling text1-1]): a navigation to a text/* response
//! that HTML's "load a document" step 2 does not list - Markdown, source
//! files, an unknown text type - commits a text document (one `pre` holding
//! the response's text, no markup significant), as Chrome, Firefox and Safari
//! do; the data types Chrome and Firefox download (calendar, vcard, csv, ...)
//! and text/xsl are still handed off to external software, so the frame
//! keeps its document. A departure from the spec: docs/deviations.md.
//!
//! Each case navigates an iframe to a blob: URL of the type (a same-origin
//! response whose Content-Type is the blob's type) and reads what the frame
//! committed. Each test runs a Browser on a thread of its own, on
//! std.testing.allocator (a leak fails it).
const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const helpers = @import("edges_node_holders_helpers.zig");
const onFreshThread = helpers.onFreshThread;
const settle = @import("loop_settle.zig").settle;

fn open() !*browser_mod.Browser {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    errdefer browser.deinit();
    try browser.navigate("about:blank", .window);
    const page = browser.current_context orelse return error.NoPage;
    try page.loadHTML("<!doctype html><body>", .{ .base_url = "http://text1.test/top" });
    return browser;
}

/// `source`'s completion, as a string, equals `expected`.
fn expectValue(browser: *browser_mod.Browser, source: []const u8, expected: []const u8) !void {
    const page = browser.current_context orelse return error.NoPage;
    const got = try page.evaluateScriptToString(source, testing.allocator);
    defer testing.allocator.free(got);
    if (std.mem.eql(u8, got, expected)) return;
    std.debug.print("{s}\n  expected: {s}\n  got:      {s}\n", .{ source, expected, got });
    return error.TestUnexpectedResult;
}

/// Navigate a new iframe to a blob: URL of `blob_type` holding `body`, and
/// return, once the loop settles, what the frame shows: "<contentType>
/// <first element of body> <body text>", or "kept" when the frame still has
/// its initial about:blank document.
fn navigateFrame(browser: *browser_mod.Browser, comptime blob_type: []const u8, expected: []const u8) !void {
    const page = browser.current_context orelse return error.NoPage;
    try page.runScript(
        \\globalThis.frame = document.createElement('iframe');
        \\document.body.append(frame);
        \\frame.src = URL.createObjectURL(new Blob(['# Notes\nhello <b>bold</b> & text\n'], { type: '
    ++ blob_type ++
        \\' }));
    );
    try settle(browser);
    try expectValue(browser,
        \\(() => {
        \\  const d = frame.contentDocument;
        \\  if (d.URL === 'about:blank') return 'kept';
        \\  const first = d.body.firstElementChild;
        \\  return [d.contentType, d.compatMode, first.localName, d.getElementsByTagName('b').length, JSON.stringify(first.textContent)].join(' ');
        \\})()
    , expected);
}

const text_document = " CSS1Compat pre 0 \"# Notes\\nhello <b>bold</b> & text\\n\"";

fn showsAsText(comptime blob_type: []const u8, comptime content_type: []const u8) !void {
    const browser = try open();
    defer browser.deinit();
    try navigateFrame(browser, blob_type, content_type ++ text_document);
}

fn handedOff(comptime blob_type: []const u8) !void {
    const browser = try open();
    defer browser.deinit();
    try navigateFrame(browser, blob_type, "kept");
}

test "text/markdown commits a text document" {
    try onFreshThread(struct {
        fn f() !void {
            try showsAsText("text/markdown", "text/markdown");
        }
    }.f);
}

test "text/markdown with a charset commits a text document of the essence's type" {
    try onFreshThread(struct {
        fn f() !void {
            try showsAsText("text/markdown;charset=utf-8", "text/markdown");
        }
    }.f);
}

test "a source file's type (text/x-python) commits a text document" {
    try onFreshThread(struct {
        fn f() !void {
            try showsAsText("text/x-python", "text/x-python");
        }
    }.f);
}

test "an unknown text type (text/x-foo) commits a text document" {
    try onFreshThread(struct {
        fn f() !void {
            try showsAsText("text/x-foo", "text/x-foo");
        }
    }.f);
}

test "text/plain is a text document as before" {
    try onFreshThread(struct {
        fn f() !void {
            try showsAsText("text/plain", "text/plain");
        }
    }.f);
}

test "text/csv, a data type Chrome and Firefox download, is handed off: the frame keeps its document" {
    try onFreshThread(struct {
        fn f() !void {
            try handedOff("text/csv");
        }
    }.f);
}

test "text/calendar is handed off" {
    try onFreshThread(struct {
        fn f() !void {
            try handedOff("text/calendar");
        }
    }.f);
}

test "text/xsl is handed off, as the spec and Firefox have it" {
    try onFreshThread(struct {
        fn f() !void {
            try handedOff("text/xsl");
        }
    }.f);
}

test "a non-text type no step lists (application/yaml) is still handed off" {
    try onFreshThread(struct {
        fn f() !void {
            try handedOff("application/yaml");
        }
    }.f);
}
