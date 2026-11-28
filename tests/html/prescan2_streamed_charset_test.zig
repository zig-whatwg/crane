//! Lane prescan2: a navigation body with no encoding named by a BOM or the
//! transport waits, undecoded, until the meta charset scan ends (it finds a
//! meta, its window ends, or the body ends), and is then decoded once, whole,
//! in the encoding the scan chose. That is what Firefox and Safari do and
//! Chrome does not (golden rule 2, browser majority; ruling of main, 12:27 PM
//! ET 2026-11-28):
//! - WebKit TextResourceDecoder::checkForHeadCharset / decode (WebKit
//!   ef4af54523, Source/WebCore/loader/TextResourceDecoder.cpp) buffers and
//!   returns an empty string until the scan decides; Gecko
//!   nsHtml5StreamParser (firefox 0a8b275f07, parser/html/
//!   nsHtml5StreamParser.cpp: SniffStreamBytes, ProcessLookingForMetaCharset,
//!   ContinueAfterScriptsOrEncodingCommitment) keeps its tree ops in a
//!   speculation until the encoding is committed, re-decoding from the start
//!   when the meta disagrees; Blink TextResourceDecoder::Decode (chromium
//!   e256b00939) decodes each chunk at once.
//! - Probes (tmp/plans/prescan2-evidence/, Chrome 157, Firefox 161, Safari 27):
//!   a first chunk's script ran at 6-19 ms in Chrome, at 1506-1542 ms (when
//!   the rest came, 1.5 s later) in Firefox and Safari, and at 6 s after a
//!   6 s gap; a meta in the window decoded the title, a head attribute, and
//!   body text and attributes before it in Firefox and Safari, while Chrome
//!   kept them in the first encoding (re-decoding the title only); a head
//!   that kept arriving (16 script chunks, 200 ms apart) held every script
//!   until the head ended in Firefox and Safari.
//! - HTML 13.2.3.2 step 3 lets the user agent wait; whatwg/html#6962 and its
//!   open PR #7205 describe this ("without exposing the resulting tree").
//!
//! These tests feed a navigation parser from a body pipe the test fills, in
//! a realm with no engine: each `readNetworkInput` call is the networking
//! task the pipe's notification would queue. Scripts are in
//! prescan2_streamed_charset_browser_test.zig.
//!
//! tests/html is one executable: the engine may already be started.
const std = @import("std");
const testing = std.testing;
const html = @import("html");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const dom = @import("dom");
const fetch = @import("fetch");

const DocumentParser = html.scripted_parser.DocumentParser;
const ByteStream = html.scripted_parser.ByteStream;
const PipeSource = fetch.internal.PipeSource;
const StreamedBody = @import("html_core").navigation.fetch_integration.StreamedBody;

const Network = struct {
    source: *PipeSource,
    cancelled: bool = false,

    fn cancel(context: *anyopaque) void {
        const self: *Network = @ptrCast(@alignCast(context));
        self.cancelled = true;
    }

    fn holderAlive(_: *anyopaque) bool {
        return true;
    }

    fn open(self: *Network) !*StreamedBody {
        self.source = try PipeSource.create(testing.allocator);
        self.source.producer = .{ .context = self, .cancel = &cancel };
        const pipe = try self.source.branch();
        return StreamedBody.create(testing.allocator, pipe, .{ .context = self, .alive = &holderAlive });
    }
};

const Realm = struct {
    ctx: runtime.ContextData,

    fn init(self: *Realm) !void {
        interfaces.process_hooks.startHooksForTest();
        runtime.initializeRuntime(testing.allocator);
        self.ctx = try runtime.ContextData.init(testing.allocator, .{});
    }

    fn deinit(self: *Realm) void {
        self.ctx.deinit();
        runtime.deinitializeRuntime();
    }
};

fn streamingDocument(realm: *Realm, pipe: *StreamedBody, stream: ByteStream) !struct { *runtime.Instance, *DocumentParser } {
    const document = try interfaces.Document.initWith(testing.allocator, &realm.ctx, .{ .ready_state = ._loading_ });
    errdefer interfaces.Document.deinit(document);
    const parser = try DocumentParser.createStreaming(testing.allocator, &realm.ctx, document, .{
        .byte_stream = stream,
        .body_stream = pipe,
    });
    try testing.expect(dom.document_lifecycle.associateParser(document, parser));
    parser.release();
    return .{ document, parser };
}

fn elementById(document: *runtime.Instance, id: []const u8) !?*runtime.Instance {
    return interfaces.Document.call_getElementById(document, runtime.DOMString.initInterned(id));
}

fn expectText(document: *runtime.Instance, id: []const u8, expected: ?[]const u8) !void {
    const element = (try elementById(document, id)) orelse {
        try testing.expect(expected == null);
        return;
    };
    try testing.expect(expected != null);
    var content = (try interfaces.Node.get_textContent(element)) orelse return error.TestUnexpectedResult;
    defer content.deinit(element.ctx.allocator);
    try testing.expectEqualStrings(expected.?, content.asSlice());
}

fn expectAttribute(document: *runtime.Instance, id: []const u8, name: []const u8, expected: []const u8) !void {
    const element = (try elementById(document, id)) orelse return error.TestUnexpectedResult;
    var value = (try interfaces.Element.call_getAttribute(element, runtime.DOMString.initInterned(name))) orelse return error.TestUnexpectedResult;
    defer value.deinit(element.ctx.allocator);
    try testing.expectEqualStrings(expected, value.asSlice());
}

fn expectTitle(document: *runtime.Instance, expected: []const u8) !void {
    var title = try interfaces.Document.get_title(document);
    defer title.deinit(document.ctx.allocator);
    try testing.expectEqualStrings(expected, title.asSlice());
}

fn expectCharset(document: *runtime.Instance, expected: []const u8) !void {
    const actual = dom.document_internals.getEncoding(document) orelse "";
    try testing.expectEqualStrings(expected, actual);
}

fn parserOf(document: *runtime.Instance) ?*anyopaque {
    return dom.document_internals.getInternal(document).?.active_parser;
}

test "prescan2: an all-ASCII body under 1024 bytes with no meta is held until it ends, then parsed" {
    var realm: Realm = undefined;
    try realm.init();
    defer realm.deinit();
    var network: Network = .{ .source = undefined };
    const pipe = try network.open();
    const document, const parser = try streamingDocument(&realm, pipe, .{ .content_type = "text/html" });
    defer interfaces.Document.deinit(document);

    // Lane cdpr's /streamed.html first chunk: 60 bytes, no meta, a body tag
    // (the scan reads on to 1024 characters after one).
    network.source.push("<!doctype html><title>streamed</title><p id=first>first</p>");
    parser.readNetworkInput();
    // Nothing is decoded while the scan runs: no element yet.
    try expectTitle(document, "");
    try expectText(document, "first", null);
    try testing.expect(parserOf(document) != null);

    network.source.push("<p id=last>last</p>");
    parser.readNetworkInput();
    try expectText(document, "first", null);

    // The body's end ends the scan (none found): every byte is parsed, in
    // the default encoding.
    network.source.finish();
    parser.readNetworkInput();
    try expectTitle(document, "streamed");
    try expectText(document, "first", "first");
    try expectText(document, "last", "last");
    try expectCharset(document, "windows-1252");
    try testing.expect(parserOf(document) == null);
}

test "prescan2: the held bytes are parsed as soon as the scan ends past 1024 characters after a non-head tag, before the body ends" {
    var realm: Realm = undefined;
    try realm.init();
    defer realm.deinit();
    var network: Network = .{ .source = undefined };
    const pipe = try network.open();
    const document, const parser = try streamingDocument(&realm, pipe, .{ .content_type = "text/html" });
    defer interfaces.Document.deinit(document);

    network.source.push("<!doctype html><head><title>t</title></head><body><p id=a>a</p>");
    parser.readNetworkInput();
    try expectText(document, "a", null);

    // The scan's window ends inside this chunk (Blink's and WebKit's
    // kBytesToCheckUnconditionally): all of it is parsed without the end -
    // as the probes' lpbody case released its held scripts at the 1024th
    // byte in Firefox and Safari.
    var pad: [1100]u8 = undefined;
    @memset(&pad, 'x');
    network.source.push("<p id=pad>");
    network.source.push(&pad);
    network.source.push("</p>");
    parser.readNetworkInput();
    try expectText(document, "a", "a");
    try expectTitle(document, "t");
    try testing.expect(parserOf(document) != null);

    // From here each chunk is parsed as it comes.
    network.source.push("<p id=b>b</p>");
    parser.readNetworkInput();
    try expectText(document, "b", "b");

    network.source.finish();
    parser.readNetworkInput();
    try testing.expect(parserOf(document) == null);
}

test "prescan2: a meta in the scan window decodes every byte before it - title, head attribute, body text and body attribute" {
    var realm: Realm = undefined;
    try realm.init();
    defer realm.deinit();
    var network: Network = .{ .source = undefined };
    const pipe = try network.open();
    const document, const parser = try streamingDocument(&realm, pipe, .{ .content_type = "text/html" });
    defer interfaces.Document.deinit(document);

    // 0xE6 is U+00E6 in windows-1252 and U+0436 in windows-1251.
    network.source.push("<!doctype html><head><title>\xE6</title><meta id=m name=probe content=\"\xE6\"></head>" ++
        "<body><p id=p title=\"\xE6\">\xE6</p>");
    parser.readNetworkInput();
    try expectText(document, "p", null);

    // The meta, in the body but within the first 1024 bytes, is the scan's
    // result: the probes' m2b case.
    network.source.push("<meta charset=\"windows-1251\"><p id=q>\xE6</p>");
    parser.readNetworkInput();
    try expectCharset(document, "windows-1251");
    try expectTitle(document, "\u{436}");
    try expectAttribute(document, "m", "content", "\u{436}");
    try expectText(document, "p", "\u{436}");
    try expectAttribute(document, "p", "title", "\u{436}");
    try expectText(document, "q", "\u{436}");

    network.source.push("<p id=r>\xE6</p>");
    network.source.finish();
    parser.readNetworkInput();
    try expectText(document, "r", "\u{436}");
    try testing.expect(parserOf(document) == null);
}

test "prescan2: a body that stays open inside its head holds every byte, however many arrive, until the head ends" {
    var realm: Realm = undefined;
    try realm.init();
    defer realm.deinit();
    var network: Network = .{ .source = undefined };
    const pipe = try network.open();
    const document, const parser = try streamingDocument(&realm, pipe, .{ .content_type = "text/html" });
    defer interfaces.Document.deinit(document);

    // A long-poll page: script chunks that never leave the head, past the
    // first 1024 bytes. The scan reads on while it has seen only tags that
    // may be in a head (Blink's and WebKit's in_head_section_; Gecko's
    // mTemplatePushedOrHeadPopped), so the body stalls, as the probes'
    // lphead case did in Firefox and Safari for 3.2 s.
    network.source.push("<!doctype html><html><head><title>lp</title>");
    parser.readNetworkInput();
    var pushed: usize = 0;
    while (pushed < 60) : (pushed += 1) {
        network.source.push("<script>poll()</script>");
        parser.readNetworkInput();
    }
    try expectTitle(document, "");
    try testing.expect(parserOf(document) != null);

    // The head ends and a body tag follows: the scan ends with none, and
    // what was held is parsed without waiting for the body's end.
    network.source.push("</head><body><p id=e>end</p>");
    parser.readNetworkInput();
    try expectTitle(document, "lp");
    try expectText(document, "e", "end");
    try expectCharset(document, "windows-1252");
    try testing.expect(parserOf(document) != null);

    network.source.finish();
    parser.readNetworkInput();
    try testing.expect(parserOf(document) == null);
}

test "prescan2: a same-origin parent's encoding is as tentative as the default: the body is held and a meta in the window decides" {
    var realm: Realm = undefined;
    try realm.init();
    defer realm.deinit();
    var network: Network = .{ .source = undefined };
    const pipe = try network.open();
    const document, const parser = try streamingDocument(&realm, pipe, .{
        .content_type = "text/html",
        .parent_encoding = "windows-1251",
    });
    defer interfaces.Document.deinit(document);

    // The probes' framed cases inherited windows-1252 and were held in
    // Firefox and Safari just as the top-level ones were.
    network.source.push("<!doctype html><head><title>caf\xC3\xA9</title>");
    parser.readNetworkInput();
    try expectTitle(document, "");

    network.source.push("<meta charset=utf-8></head><body><p id=a>caf\xC3\xA9</p>");
    network.source.finish();
    parser.readNetworkInput();
    try expectCharset(document, "UTF-8");
    try expectTitle(document, "caf\u{E9}");
    try expectText(document, "a", "caf\u{E9}");
}

test "prescan2: a meta only the tree builder sees, after the scan ended, changes nothing" {
    var realm: Realm = undefined;
    try realm.init();
    defer realm.deinit();
    var network: Network = .{ .source = undefined };
    const pipe = try network.open();
    const document, const parser = try streamingDocument(&realm, pipe, .{ .content_type = "text/html" });
    defer interfaces.Document.deinit(document);

    // The probes' m3 case: the scan ends inside the first chunk (past 1024
    // characters after <body>), so its bytes are parsed at once.
    var pad: [1100]u8 = undefined;
    @memset(&pad, 'x');
    network.source.push("<!doctype html><head><title>m3</title></head><body><p id=p>\xE6</p><p>");
    network.source.push(&pad);
    network.source.push("</p>");
    parser.readNetworkInput();
    try expectText(document, "p", "\u{E6}");

    // All three browsers ignore this meta (HTML 13.2.6.4.4's "change the
    // encoding" is not taken: tree_builder.zig states it).
    network.source.push("<meta charset=\"windows-1251\"><p id=q>\xE6</p>");
    network.source.finish();
    parser.readNetworkInput();
    try expectCharset(document, "windows-1252");
    try expectText(document, "p", "\u{E6}");
    try expectText(document, "q", "\u{E6}");
}
