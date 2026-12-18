//! The opaque-response-safelist check (whatwg/fetch#1755 at dacc8c933b, Fetch
//! 2.11; GitHub #569, lane orb1): its decision table, step by step, over the
//! response's head, its first bytes and - for step 15 only - its whole body,
//! with the engine's ParseText(sourceText, Script) stood in for by a parser
//! that answers as told and counts its calls. Content-Range parsing and
//! "validate a partial response", step 15's encoding and decoding, and its
//! JSON check are pinned beside it.
const std = @import("std");
const testing = std.testing;
const fetch = @import("fetch");
const orb = fetch.algorithms.orb;
const InternalRequest = fetch.internal.InternalRequest;
const InternalResponse = fetch.internal.InternalResponse;

const allocator = testing.allocator;

const png = "\x89PNG\r\n\x1a\n\x00\x00\x00\x0dIHDR\x00\x00\x00\x01\x00\x00\x00\x01\x08\x06\x00\x00\x00\x1f\x15\xc4\x89";
const jpeg = "\xff\xd8\xff\xe0\x00\x10JFIF\x00\x01";
const mp3_id3 = "ID3\x03\x00\x00\x00\x00\x00\x0a";
const html = "<!DOCTYPE html><html><body>secret</body></html>";

/// Stands in for the engine's ParseText(sourceText, Script): answers as
/// told, counting calls and keeping the last source text it was given.
const Parser = struct {
    answer: error{ NotSupported, OutOfMemory }!bool = true,
    calls: usize = 0,
    last: ?[]u8 = null,

    fn parse(context: *anyopaque, source_text: []const u8) error{ NotSupported, OutOfMemory }!bool {
        const self: *Parser = @ptrCast(@alignCast(context));
        self.calls += 1;
        if (self.last) |l| allocator.free(l);
        self.last = try allocator.dupe(u8, source_text);
        return self.answer;
    }

    const steps: orb.ScriptSteps = .{ .parse = parse };

    fn hook(self: *Parser) orb.ScriptParser {
        return .{ .context = self, .steps = &steps };
    }

    fn deinit(self: *Parser) void {
        if (self.last) |l| allocator.free(l);
    }
};

const Field = struct { []const u8, []const u8 };

const Case = struct {
    request: *InternalRequest,
    response: *InternalResponse,

    fn init(status: u16, fields: []const Field) !Case {
        const request = try InternalRequest.init(allocator, "http://b.test/r");
        errdefer request.deinit();
        try request.setOrigin("http://a.test");
        request.mode = .no_cors;
        request.response_tainting = .@"opaque";
        const response = try InternalResponse.init(allocator);
        errdefer response.deinit();
        response.status = status;
        try response.addUrl("http://b.test/r");
        for (fields) |f| try response.header_list.append(f[0], f[1]);
        return .{ .request = request, .response = response };
    }

    fn deinit(self: *Case) void {
        self.response.deinit();
        self.request.deinit();
    }

    fn whole(self: *Case, body: ?[]const u8, parser: ?orb.ScriptParser) !bool {
        return orb.checkWhole(allocator, self.request, self.response, body, parser);
    }
};

/// The whole check over `body`: allowed (true) or blocked, and how many
/// times step 15's parse ran.
fn expectWhole(status: u16, fields: []const Field, body: ?[]const u8, parses: bool, allowed: bool, parse_calls: usize) !void {
    var case = try Case.init(status, fields);
    defer case.deinit();
    var parser: Parser = .{ .answer = parses };
    defer parser.deinit();
    const got = try case.whole(body, parser.hook());
    if (got != allowed or parser.calls != parse_calls) {
        std.debug.print("status {d} fields {any} body {?s}: allowed {} (want {}), parses {d} (want {d})\n", .{ status, fields, body, got, allowed, parser.calls, parse_calls });
        return error.TestUnexpectedResult;
    }
}

test "orb1 safelist step 3.1: safelisted MIME types are allowed on their head - JavaScript, CSS, SVG, media playlists, text tracks, multipart" {
    const types = [_][]const u8{
        "text/javascript",                       "application/javascript; charset=utf-8", "text/ecmascript",      "application/x-javascript",
        "text/css",                              "image/svg+xml",                         "application/dash+xml", "application/vnd.apple.mpegurl",
        "audio/aac",                             "audio/aacp",                            "audio/mpeg",           "audio/mpegurl",
        "multipart/x-mixed-replace; boundary=b", "text/vtt",
    };
    for (types) |t| {
        // Even with nosniff, even as an HTML body: the head decides.
        try expectWhole(200, &.{ .{ "Content-Type", t }, .{ "X-Content-Type-Options", "nosniff" } }, html, false, true, 0);
        var case = try Case.init(200, &.{.{ "Content-Type", t }});
        defer case.deinit();
        try testing.expectEqual(orb.Next.allowed, try orb.checkHead(allocator, case.request, case.response));
    }
}

test "orb1 safelist step 3.2: opaque-response-blocklisted-never-sniffed types are blocked, even as images" {
    const types = [_][]const u8{
        "application/pdf",    "application/zip",                                                         "application/gzip",                               "application/x-gzip",
        "text/csv",           "multipart/byteranges",                                                    "multipart/signed",                               "application/x-protobuf",
        "application/msword", "application/vnd.openxmlformats-officedocument.wordprocessingml.document", "application/vnd.ms-excel.sheet.macroenabled.12",
    };
    for (types) |t| try expectWhole(200, &.{.{ "Content-Type", t }}, png, true, false, 0);
}

test "orb1 safelist step 3.3: a 206 of an HTML, JSON or XML type is blocked" {
    const types = [_][]const u8{ "text/html", "application/json", "text/json", "application/ld+json", "text/xml", "application/xml", "image/foo+xml" };
    for (types) |t| try expectWhole(206, &.{ .{ "Content-Type", t }, .{ "Content-Range", "bytes 0-9/100" } }, png, true, false, 0);
}

test "orb1 safelist step 3.4: nosniff blocks an HTML, JSON, XML or text/plain type on its head" {
    const types = [_][]const u8{ "text/html", "application/json", "text/xml", "text/plain", "text/plain; charset=utf-8" };
    for (types) |t| {
        var case = try Case.init(200, &.{ .{ "Content-Type", t }, .{ "X-Content-Type-Options", "nosniff" } });
        defer case.deinit();
        try testing.expectEqual(orb.Next.blocked, try orb.checkHead(allocator, case.request, case.response));
    }
    // Without nosniff the head does not decide.
    var case = try Case.init(200, &.{.{ "Content-Type", "text/html" }});
    defer case.deinit();
    try testing.expectEqual(orb.Next.first_bytes, try orb.checkHead(allocator, case.request, case.response));
}

test "orb1 safelist step 5: a 206 must be valid from byte 0 - else blocked, whatever its bytes" {
    // From byte 0, an image: allowed.
    try expectWhole(206, &.{ .{ "Content-Type", "application/octet-stream" }, .{ "Content-Range", "bytes 0-9/100" } }, png, true, true, 0);
    // The middle of a resource, or no Content-Range at all: blocked.
    try expectWhole(206, &.{ .{ "Content-Type", "application/octet-stream" }, .{ "Content-Range", "bytes 10-19/100" } }, png, true, false, 0);
    try expectWhole(206, &.{.{ "Content-Type", "application/octet-stream" }}, png, true, false, 0);
}

test "orb1 safelist step 7: a body that failed before its first bytes is blocked" {
    var case = try Case.init(200, &.{.{ "Content-Type", "application/octet-stream" }});
    defer case.deinit();
    try testing.expectEqual(orb.Next.blocked, try orb.checkFirstBytes(allocator, case.request, case.response, null));
}

test "orb1 safelist steps 8-9: sniffed audio, video and images are allowed whatever their label - a PNG labeled HTML included" {
    try expectWhole(200, &.{.{ "Content-Type", "text/html" }}, png, false, true, 0);
    try expectWhole(200, &.{.{ "Content-Type", "application/json" }}, jpeg, false, true, 0);
    try expectWhole(200, &.{}, png, false, true, 0);
    try expectWhole(200, &.{.{ "Content-Type", "text/plain" }}, mp3_id3, false, true, 0);
    // nosniff does not stop image sniffing (step 11 is after it): "images
    // and media are always sniffed".
    try expectWhole(200, &.{.{ "X-Content-Type-Options", "nosniff" }}, png, false, true, 0);
    // A non-ok image is still an image.
    try expectWhole(404, &.{.{ "Content-Type", "text/html" }}, png, false, true, 0);
}

test "orb1 safelist step 9 (stated deviation): AVIF and JPEG XL images sniff as images, as Gecko's image sniffer has them" {
    // An ftyp box whose major or a compatible brand is avif or avis.
    const avif_major = "\x00\x00\x00\x1cftypavif\x00\x00\x00\x00avifmif1miaf";
    const avif_compatible = "\x00\x00\x00\x1cftypmif1\x00\x00\x00\x00mif1avismiaf";
    // JPEG XL: a bare codestream, and the container.
    const jxl_codestream = "\xff\x0a\xfa\x7f";
    const jxl_container = "\x00\x00\x00\x0cJXL \x0d\x0a\x87\x0a\x00\x00\x00\x14ftypjxl ";
    for ([_][]const u8{ avif_major, avif_compatible, jxl_codestream, jxl_container }) |bytes| {
        try expectWhole(200, &.{.{ "Content-Type", "image/avif" }}, bytes, false, true, 0);
        try expectWhole(200, &.{.{ "Content-Type", "text/html" }}, bytes, false, true, 0);
    }
    // An HTML or JSON body labeled image/avif is still blocked.
    try expectWhole(200, &.{.{ "Content-Type", "image/avif" }}, html, false, false, 0);
    try expectWhole(200, &.{.{ "Content-Type", "image/avif" }}, "{\"a\": 1}", false, false, 0);
    // An MP4 that is not AVIF is no image (and labeled image/*, blocked).
    const mp4_not_avif = "\x00\x00\x00\x18ftypisom\x00\x00\x00\x00isomiso2";
    try expectWhole(200, &.{.{ "Content-Type", "image/avif" }}, mp4_not_avif ++ "", false, false, 0);
    // A box size past the bytes, or one too small, is no AVIF. (Not 0x100 or
    // 0x200: 00 00 01 00 and 00 00 02 00 are ICO's and CUR's signatures.)
    try expectWhole(200, &.{.{ "Content-Type", "image/avif" }}, "\x00\x00\x03\x00ftypavif", false, false, 0);
    try expectWhole(200, &.{.{ "Content-Type", "image/avif" }}, "\x00\x00\x00\x04ftypavif", false, false, 0);
}

test "orb1 safelist step 9 (stated deviation): at a font destination, font bytes are allowed and anything else keeps the whole check" {
    const ttf = "\x00\x01\x00\x00\x00\x0f\x00\x80\x00\x03\x00\x70BASE";
    const woff2 = "wOF2\x00\x01\x00\x00\x00\x00\x04\x00";
    const woff = "wOFF\x00\x01\x00\x00\x00\x00\x04\x00";
    const otf = "OTTO\x00\x0a\x00\x80";
    for ([_][]const u8{ ttf, woff2, woff, otf }) |bytes| {
        var case = try Case.init(200, &.{.{ "Content-Type", "font/woff2" }});
        defer case.deinit();
        case.request.destination = .font;
        var parser: Parser = .{ .answer = false };
        defer parser.deinit();
        try testing.expect(try case.whole(bytes, parser.hook()));
        try testing.expectEqual(@as(usize, 0), parser.calls);
    }
    // HTML or JSON at a font destination: the whole check, blocked.
    for ([_][]const u8{ html, "{\"secret\": 1}" }) |bytes| {
        var case = try Case.init(200, &.{.{ "Content-Type", "font/woff2" }});
        defer case.deinit();
        case.request.destination = .font;
        var parser: Parser = .{ .answer = false };
        defer parser.deinit();
        try testing.expect(!try case.whole(bytes, parser.hook()));
    }
    // Font bytes at any other destination (fetch/orb's "should block opaque
    // font/ttf" for img, script and fetch()): the whole check, blocked.
    for ([_]fetch.internal.Destination{ .image, .script, .empty }) |destination| {
        var case = try Case.init(200, &.{.{ "Content-Type", "font/ttf" }});
        defer case.deinit();
        case.request.destination = destination;
        var parser: Parser = .{ .answer = false };
        defer parser.deinit();
        try testing.expect(!try case.whole(ttf, parser.hook()));
    }
}

test "orb1 safelist step 8.1: a media element's first request must answer 200 or 206 to be allowed as media" {
    var case = try Case.init(404, &.{.{ "Content-Type", "application/octet-stream" }});
    defer case.deinit();
    case.request.no_cors_media_request_state = .initial;
    try testing.expect(!try case.whole(mp3_id3, null));
    case.response.status = 200;
    try testing.expect(try case.whole(mp3_id3, null));
}

test "orb1 safelist step 10: a media request whose body sniffs as no image, audio or video is blocked" {
    var case = try Case.init(200, &.{.{ "Content-Type", "text/plain" }});
    defer case.deinit();
    case.request.no_cors_media_request_state = .initial;
    var parser: Parser = .{};
    defer parser.deinit();
    try testing.expect(!try case.whole("var a = 1;", parser.hook()));
    try testing.expectEqual(@as(usize, 0), parser.calls);
}

test "orb1 safelist step 11: nosniff blocks what did not sniff as an image or media" {
    // No Content-Type and nosniff (fetch/orb nosniff.sub: "empty
    // Content-Type and nosniff").
    try expectWhole(200, &.{.{ "X-Content-Type-Options", "nosniff" }}, "{\"a\":1}", true, false, 0);
    try expectWhole(200, &.{ .{ "Content-Type", "application/octet-stream" }, .{ "X-Content-Type-Options", "nosniff" } }, "var a;", true, false, 0);
}

test "orb1 safelist step 12: a response that is not ok is blocked" {
    try expectWhole(404, &.{.{ "Content-Type", "text/plain" }}, "var a;", true, false, 0);
    try expectWhole(500, &.{}, "var a;", true, false, 0);
}

test "orb1 safelist step 13: no MIME type is allowed without a parse" {
    try expectWhole(200, &.{}, html, false, true, 0);
    try expectWhole(200, &.{.{ "Content-Type", "not a mime type" }}, html, false, true, 0);
}

test "orb1 safelist step 14: an audio, image or video type that sniffed as none is blocked" {
    try expectWhole(200, &.{.{ "Content-Type", "image/png" }}, html, true, false, 0);
    try expectWhole(200, &.{.{ "Content-Type", "audio/ogg" }}, "var a;", true, false, 0);
    try expectWhole(200, &.{.{ "Content-Type", "video/mp4" }}, "var a;", true, false, 0);
}

test "orb1 safelist step 15: what parses as JavaScript and not as JSON is allowed; HTML, JSON and text that is not script are blocked" {
    // HTML does not parse as a Script.
    try expectWhole(200, &.{.{ "Content-Type", "text/html" }}, html, false, false, 1);
    // An object literal does not parse as a Script; an array parses, and is
    // JSON.
    try expectWhole(200, &.{.{ "Content-Type", "application/json" }}, "{\"a\":1}", false, false, 1);
    try expectWhole(200, &.{.{ "Content-Type", "application/json" }}, "[1, 2, 3]", true, false, 1);
    try expectWhole(200, &.{.{ "Content-Type", "text/plain" }}, "\"a string\"", true, false, 1);
    // A script served as text/plain or JSON: allowed.
    try expectWhole(200, &.{.{ "Content-Type", "text/plain" }}, "var a = 1; f(a);", true, true, 1);
    try expectWhole(200, &.{.{ "Content-Type", "application/json" }}, "window.x = [1];", true, true, 1);
    // The empty body parses as a Script and is no JSON text.
    try expectWhole(200, &.{.{ "Content-Type", "application/json" }}, "", true, true, 1);
    try expectWhole(200, &.{.{ "Content-Type", "application/json" }}, null, true, true, 1);
}

test "orb1 safelist step 15 is never reached by images, labeled scripts or CSS - their checks parse nothing" {
    const Shape = struct { content_type: ?[]const u8, body: []const u8 };
    const shapes = [_]Shape{
        .{ .content_type = "image/png", .body = png },
        .{ .content_type = "image/jpeg", .body = jpeg },
        .{ .content_type = null, .body = png },
        .{ .content_type = "text/html", .body = jpeg },
        .{ .content_type = "text/javascript", .body = html },
        .{ .content_type = "application/javascript", .body = "{\"a\":1}" },
        .{ .content_type = "text/css", .body = html },
        .{ .content_type = "image/svg+xml", .body = "<svg/>" },
    };
    for (shapes) |shape| {
        const fields: []const Field = if (shape.content_type) |t| &.{.{ "Content-Type", t }} else &.{};
        var case = try Case.init(200, fields);
        defer case.deinit();
        var parser: Parser = .{ .answer = false };
        defer parser.deinit();
        try testing.expect(try case.whole(shape.body, parser.hook()));
        try testing.expectEqual(@as(usize, 0), parser.calls);
    }
}

test "orb1 safelist step 15 past the 16 MiB cap is blocked unparsed (stated deviation)" {
    const big = try allocator.alloc(u8, orb.whole_body_cap + 1);
    defer allocator.free(big);
    @memset(big, ' ');
    try expectWhole(200, &.{.{ "Content-Type", "text/plain" }}, big, true, false, 0);
    // At the cap exactly: parsed.
    try expectWhole(200, &.{.{ "Content-Type", "text/plain" }}, big[0..orb.whole_body_cap], true, true, 1);
}

test "orb1 safelist step 15 with no parser, or one that cannot answer, allows (the fallback)" {
    var case = try Case.init(200, &.{.{ "Content-Type", "text/html" }});
    defer case.deinit();
    try testing.expect(try case.whole(html, null));
    var parser: Parser = .{ .answer = error.NotSupported };
    defer parser.deinit();
    try testing.expect(try case.whole(html, parser.hook()));
    try testing.expectEqual(@as(usize, 1), parser.calls);
}

test "orb1 safelist step 15 decodes with the response's charset, else the request's fallback encoding, a BOM first" {
    // UTF-16LE without a BOM, named by the charset (fetch/orb
    // script-utf16-without-bom.js).
    {
        var case = try Case.init(200, &.{.{ "Content-Type", "application/json; charset=utf-16" }});
        defer case.deinit();
        var parser: Parser = .{};
        defer parser.deinit();
        _ = try case.whole("v\x00a\x00r\x00 \x00a\x00;\x00", parser.hook());
        try testing.expectEqualStrings("var a;", parser.last.?);
    }
    // UTF-16BE with its BOM, whatever the charset says.
    {
        var case = try Case.init(200, &.{.{ "Content-Type", "application/json; charset=iso-8859-1" }});
        defer case.deinit();
        var parser: Parser = .{};
        defer parser.deinit();
        _ = try case.whole("\xfe\xff\x00v\x00a\x00r", parser.hook());
        try testing.expectEqualStrings("var", parser.last.?);
    }
    // No charset: the request's no-cors JavaScript fallback encoding (HTML
    // gives a classic script its charset attribute's or document's).
    {
        var case = try Case.init(200, &.{.{ "Content-Type", "application/json" }});
        defer case.deinit();
        case.request.no_cors_javascript_fallback_encoding = orb.getAnEncoding("windows-1252").?;
        var parser: Parser = .{};
        defer parser.deinit();
        _ = try case.whole("// caf\xe9", parser.hook());
        try testing.expectEqualStrings("// caf\u{e9}", parser.last.?);
    }
    // Neither: UTF-8, an invalid byte replaced.
    {
        var case = try Case.init(200, &.{.{ "Content-Type", "application/json" }});
        defer case.deinit();
        var parser: Parser = .{};
        defer parser.deinit();
        _ = try case.whole("// caf\xe9", parser.hook());
        try testing.expectEqualStrings("// caf\u{fffd}", parser.last.?);
    }
}

test "orb1 safelist step 15.12: valid JSON texts (ECMA-404), and what is not one" {
    const valid = [_][]const u8{ "[1, 2]", "\"s\"", "1", "-0.5e3", "true", "null", " {} ", "{\"a\":[{}]}\n" };
    for (valid) |text| try testing.expect(try orb.isValidJsonText(allocator, text));
    const invalid = [_][]const u8{ "", "[1,]", "01", "{'a':1}", "var a", "[1] x", "\"unterminated", "\x0c1" };
    for (invalid) |text| try testing.expect(!try orb.isValidJsonText(allocator, text));
}

test "orb1 safelist: parse a single byte content-range value" {
    const Good = struct { []const u8, u64, u64, ?u64 };
    const good = [_]Good{
        .{ "bytes 0-9/100", 0, 9, 100 },
        .{ "bytes 10-19/*", 10, 19, null },
        .{ "bytes 0-0/1", 0, 0, 1 },
    };
    for (good) |g| {
        const r = orb.parseSingleByteContentRange(g[0]).?;
        try testing.expectEqual(g[1], r.first_byte_pos);
        try testing.expectEqual(g[2], r.last_byte_pos);
        try testing.expectEqual(g[3], r.complete_length);
    }
    const bad = [_][]const u8{
        "Bytes 0-9/100", "bytes  0-9/100",  "bytes 0 -9/100", "bytes -9/100",   "bytes 0-/100",  "bytes 0-9",   "bytes 0-9/",
        "bytes 9-0/100", "bytes 0-100/100", "bytes 0-9/100 ", "bytes 0-9/100,", "items 0-9/100", "bytes */100", "bytes 0-99999999999999999999/*",
    };
    for (bad) |b| try testing.expect(orb.parseSingleByteContentRange(b) == null);
}

test "orb1 safelist: validate a partial response - its start, and its validators and length against the previous one" {
    var case = try Case.init(206, &.{ .{ "Content-Range", "bytes 10-19/100" }, .{ "ETag", "\"v1\"" } });
    defer case.deinit();
    try testing.expect(try orb.validatePartialResponse(allocator, 10, case.response, null));
    try testing.expect(!try orb.validatePartialResponse(allocator, 0, case.response, null));

    const previous = try InternalResponse.init(allocator);
    defer previous.deinit();
    previous.status = 206;
    try previous.header_list.append("Content-Range", "bytes 0-9/100");
    try previous.header_list.append("ETag", "\"v1\"");
    try testing.expect(try orb.validatePartialResponse(allocator, 10, case.response, previous));
    // Another ETag: invalid.
    try previous.header_list.set("ETag", "\"v2\"");
    try testing.expect(!try orb.validatePartialResponse(allocator, 10, case.response, previous));
    try previous.header_list.set("ETag", "\"v1\"");
    // Another complete length: invalid.
    try previous.header_list.set("Content-Range", "bytes 0-9/200");
    try testing.expect(!try orb.validatePartialResponse(allocator, 10, case.response, previous));
    // Last-Modified only on the previous: the partial one must carry it too.
    try previous.header_list.set("Content-Range", "bytes 0-9/100");
    try previous.header_list.append("Last-Modified", "Tue, 15 Nov 1994 12:45:26 GMT");
    try testing.expect(!try orb.validatePartialResponse(allocator, 10, case.response, previous));
}

// =============================================================================
// Steps 6-14 on the bytes so far, and step 15 as the body arrives (#569,
// [rulings orb1-17, orb1-18]): a body that trickles - one that never ends
// (web-platform-tests/wpt#66863) - is decided as early as its bytes allow.
// =============================================================================

const avif = "\x00\x00\x00\x1cftypavif\x00\x00\x00\x00avifmif1miaf";
const dots_2k: [2048]u8 = @splat('.');
const dots_64: [64]u8 = @splat('.');

test "orb1 safelist steps 6-14 on a prefix: bytes that settle every signature decide at once, the rest wait" {
    {
        var case = try Case.init(200, &.{.{ "Content-Type", "text/plain" }});
        defer case.deinit();
        try testing.expectEqual(@as(?orb.Next, .whole_body), try orb.checkFirstBytesPrefix(allocator, case.request, case.response, &dots_64));
        try testing.expectEqual(@as(?orb.Next, .whole_body), try orb.checkFirstBytesPrefix(allocator, case.request, case.response, html));
    }
    {
        var case = try Case.init(200, &.{.{ "Content-Type", "text/html" }});
        defer case.deinit();
        try testing.expectEqual(@as(?orb.Next, .allowed), try orb.checkFirstBytesPrefix(allocator, case.request, case.response, png[0..8]));
        try testing.expectEqual(@as(?orb.Next, null), try orb.checkFirstBytesPrefix(allocator, case.request, case.response, png[0..3]));
        try testing.expectEqual(@as(?orb.Next, null), try orb.checkFirstBytesPrefix(allocator, case.request, case.response, ""));
        // AVIF: the ftyp box must be whole before it is an image.
        try testing.expectEqual(@as(?orb.Next, null), try orb.checkFirstBytesPrefix(allocator, case.request, case.response, avif[0..20]));
        try testing.expectEqual(@as(?orb.Next, .allowed), try orb.checkFirstBytesPrefix(allocator, case.request, case.response, avif));
    }
    {
        // A media element's first request: its audio is media at "ID3".
        var case = try Case.init(200, &.{.{ "Content-Type", "text/plain" }});
        defer case.deinit();
        case.request.no_cors_media_request_state = .initial;
        try testing.expectEqual(@as(?orb.Next, .allowed), try orb.checkFirstBytesPrefix(allocator, case.request, case.response, "ID3"));
        // Text at a media request: blocked once nothing can sniff as media.
        try testing.expectEqual(@as(?orb.Next, .blocked), try orb.checkFirstBytesPrefix(allocator, case.request, case.response, &dots_64));
    }
}

test "orb1 safelist steps 6-14 on a prefix answer what the whole first bytes answer" {
    const Vector = struct { fields: []const Field, body: []const u8, font: bool = false };
    var long_text: [9000]u8 = undefined;
    @memset(&long_text, 'a');
    const vectors = [_]Vector{
        .{ .fields = &.{.{ "Content-Type", "text/plain" }}, .body = &dots_2k },
        .{ .fields = &.{.{ "Content-Type", "text/plain" }}, .body = &long_text },
        .{ .fields = &.{}, .body = html },
        .{ .fields = &.{.{ "Content-Type", "text/html" }}, .body = png },
        .{ .fields = &.{.{ "Content-Type", "application/json" }}, .body = jpeg },
        .{ .fields = &.{.{ "Content-Type", "image/avif" }}, .body = avif },
        .{ .fields = &.{.{ "Content-Type", "image/avif" }}, .body = "{\"a\": 1}" },
        .{ .fields = &.{.{ "Content-Type", "video/mp4" }}, .body = "var a;" },
        .{ .fields = &.{.{ "Content-Type", "text/plain" }}, .body = mp3_id3 },
        .{ .fields = &.{.{ "Content-Type", "text/plain" }}, .body = "\x00\x00\x00\x18ftypmp42\x00\x00\x00\x00isommp42" },
        .{ .fields = &.{.{ "Content-Type", "font/woff2" }}, .body = "wOF2\x00\x01\x00\x00\x00\x00\x04\x00", .font = true },
        .{ .fields = &.{.{ "Content-Type", "font/woff2" }}, .body = html, .font = true },
        .{ .fields = &.{ .{ "Content-Type", "text/plain" }, .{ "X-Content-Type-Options", "nosniff" } }, .body = "var a = 1;" },
    };
    for (vectors) |v| {
        var case = try Case.init(200, v.fields);
        defer case.deinit();
        if (v.font) case.request.destination = .font;
        const final = v.body[0..@min(v.body.len, orb.first_bytes_limit)];
        const want = try orb.checkFirstBytes(allocator, case.request, case.response, final);
        var n: usize = 0;
        while (n < final.len) : (n += 1) {
            const said = try orb.checkFirstBytesPrefix(allocator, case.request, case.response, final[0..n]) orelse continue;
            if (said != want) {
                std.debug.print("{any} at {d} bytes: the prefix said {s}, the first bytes {s}\n", .{ v.fields, n, @tagName(said), @tagName(want) });
                return error.TestUnexpectedResult;
            }
        }
    }
}

/// Stands in for the engine's streaming parse (engine.scriptStream*): each
/// stream keeps the text pushed to it. It is rejected - its parser stopped on
/// an error before the input's end - as soon as its text starts with a byte
/// of `rejects`, and at its end it parses unless `isScript` says no. At most
/// `capacity` streams at once; past them, Busy.
const Streamer = struct {
    capacity: usize = 4,
    not_supported: bool = false,
    rejects: []const u8 = ".<{",
    live: usize = 0,
    most_live: usize = 0,
    begun: usize = 0,
    released: usize = 0,
    finished: usize = 0,
    whole_parses: usize = 0,
    largest_push: usize = 0,
    /// A finish handed a source text other than what was pushed.
    finish_mismatch: bool = false,
    /// The text of the last stream finished.
    last_text: ?[]u8 = null,

    const Stream = struct {
        text: std.ArrayListUnmanaged(u8) = .empty,
        ended: bool = false,
    };

    fn of(context: *anyopaque) *Streamer {
        return @ptrCast(@alignCast(context));
    }

    fn streamOf(stream: *anyopaque) *Stream {
        return @ptrCast(@alignCast(stream));
    }

    /// What the engine would say of a whole text: HTML, an object literal
    /// and a run of dots are no Script.
    fn isScript(text: []const u8) bool {
        return !(text.len > 0 and (text[0] == '<' or text[0] == '{' or text[0] == '.'));
    }

    fn parse(context: *anyopaque, source_text: []const u8) error{ NotSupported, OutOfMemory }!bool {
        of(context).whole_parses += 1;
        return isScript(source_text);
    }

    fn begin(context: *anyopaque) error{ NotSupported, Busy, OutOfMemory }!*anyopaque {
        const self = of(context);
        if (self.not_supported) return error.NotSupported;
        if (self.live >= self.capacity) return error.Busy;
        const stream = try allocator.create(Stream);
        stream.* = .{};
        self.live += 1;
        self.most_live = @max(self.most_live, self.live);
        self.begun += 1;
        return stream;
    }

    fn push(context: *anyopaque, stream: *anyopaque, utf8: []const u8) error{OutOfMemory}!void {
        const self = of(context);
        const s = streamOf(stream);
        if (s.ended) self.finish_mismatch = true;
        self.largest_push = @max(self.largest_push, utf8.len);
        try s.text.appendSlice(allocator, utf8);
    }

    fn end(_: *anyopaque, stream: *anyopaque) void {
        streamOf(stream).ended = true;
    }

    fn state(context: *anyopaque, stream: *anyopaque) orb.StreamState {
        const self = of(context);
        const s = streamOf(stream);
        if (s.text.items.len > 0 and std.mem.indexOfScalar(u8, self.rejects, s.text.items[0]) != null) return .rejected;
        return if (s.ended) .ended else .parsing;
    }

    fn finish(context: *anyopaque, stream: *anyopaque, source_text: []const u8) error{OutOfMemory}!bool {
        const self = of(context);
        const s = streamOf(stream);
        self.finished += 1;
        if (!s.ended or !std.mem.eql(u8, source_text, s.text.items)) self.finish_mismatch = true;
        if (self.last_text) |t| allocator.free(t);
        self.last_text = try allocator.dupe(u8, s.text.items);
        return isScript(s.text.items);
    }

    fn release(context: *anyopaque, stream: *anyopaque) void {
        const self = of(context);
        const s = streamOf(stream);
        s.text.deinit(allocator);
        allocator.destroy(s);
        self.live -= 1;
        self.released += 1;
    }

    const steps: orb.ScriptSteps = .{ .parse = parse, .streaming = .{
        .begin = begin,
        .push = push,
        .end = end,
        .state = state,
        .finish = finish,
        .release = release,
    } };

    fn hook(self: *Streamer) orb.ScriptParser {
        return .{ .context = self, .steps = &steps };
    }

    fn deinit(self: *Streamer) void {
        if (self.last_text) |t| allocator.free(t);
    }
};

test "orb1 safelist step 15 streaming: a body of dots is blocked on its first chunk - the body never has to end" {
    var case = try Case.init(200, &.{.{ "Content-Type", "text/plain" }});
    defer case.deinit();
    var streamer: Streamer = .{};
    defer streamer.deinit();
    {
        var check = try orb.WholeBody.init(allocator, case.request, case.response, streamer.hook());
        defer check.deinit();
        try check.feed(&dots_2k);
        try testing.expectEqual(@as(?bool, false), try check.answer());
        try testing.expectEqual(@as(usize, 1), streamer.begun);
    }
    // The stream goes with the check.
    try testing.expectEqual(@as(usize, 1), streamer.released);
    try testing.expectEqual(@as(usize, 0), streamer.live);
}

test "orb1 safelist step 15 streaming: a large script trickling in is allowed at its end, parsed as it came and never whole" {
    var case = try Case.init(200, &.{.{ "Content-Type", "text/plain" }});
    defer case.deinit();
    var streamer: Streamer = .{};
    defer streamer.deinit();
    var check = try orb.WholeBody.init(allocator, case.request, case.response, streamer.hook());
    defer check.deinit();
    const line = "var a = 1; function f(x) { return x * 2; }\n";
    var fed: usize = 0;
    while (fed < 300_000) : (fed += line.len) {
        try check.feed(line);
        try testing.expectEqual(@as(?bool, null), try check.answer());
    }
    try check.endOfBody();
    try testing.expectEqual(@as(?bool, true), try check.answer());
    try testing.expectEqual(@as(usize, 1), streamer.finished);
    try testing.expectEqual(@as(usize, 0), streamer.whole_parses);
    try testing.expect(!streamer.finish_mismatch);
    try testing.expect(streamer.largest_push <= orb.stream_chunk_limit);
    try testing.expectEqual(fed, check.bytes().len);
}

test "orb1 safelist step 15 streaming: a Script that is a JSON text is blocked at its end" {
    var case = try Case.init(200, &.{.{ "Content-Type", "text/plain" }});
    defer case.deinit();
    var streamer: Streamer = .{};
    defer streamer.deinit();
    var check = try orb.WholeBody.init(allocator, case.request, case.response, streamer.hook());
    defer check.deinit();
    try check.feed("[1, 2");
    try testing.expectEqual(@as(?bool, null), try check.answer());
    try check.feed(", 3]");
    try check.endOfBody();
    try testing.expectEqual(@as(?bool, false), try check.answer());
    try testing.expectEqual(@as(usize, 1), streamer.finished);
}

test "orb1 safelist step 15 streaming: past the bound a body waits with its bytes for a stream, and with none by its end is parsed whole" {
    var case = try Case.init(200, &.{.{ "Content-Type", "text/plain" }});
    defer case.deinit();
    var streamer: Streamer = .{ .capacity = 0 };
    defer streamer.deinit();
    {
        var check = try orb.WholeBody.init(allocator, case.request, case.response, streamer.hook());
        defer check.deinit();
        try check.feed("var a = 1;");
        try testing.expectEqual(@as(?bool, null), try check.answer());
        try testing.expectEqual(@as(usize, 0), streamer.begun);
        // A slot frees: what came so far is pushed at once.
        streamer.capacity = 1;
        try check.feed(" f(a);");
        try testing.expectEqual(@as(?bool, null), try check.answer());
        try testing.expectEqual(@as(usize, 1), streamer.begun);
        try check.endOfBody();
        try testing.expectEqual(@as(?bool, true), try check.answer());
        try testing.expectEqualStrings("var a = 1; f(a);", streamer.last_text.?);
    }
    streamer.capacity = 0;
    {
        var check = try orb.WholeBody.init(allocator, case.request, case.response, streamer.hook());
        defer check.deinit();
        try check.feed("var a = 1;");
        try testing.expectEqual(@as(?bool, null), try check.answer());
        try check.endOfBody();
        try testing.expectEqual(@as(?bool, true), try check.answer());
        try testing.expectEqual(@as(usize, 1), streamer.whole_parses);
    }
}

test "orb1 safelist step 15 streaming: twenty bodies at once - never more streams than the bound, every one answered" {
    var case = try Case.init(200, &.{.{ "Content-Type", "text/plain" }});
    defer case.deinit();
    var streamer: Streamer = .{ .capacity = 4 };
    defer streamer.deinit();
    var checks: [20]orb.WholeBody = undefined;
    for (&checks) |*c| c.* = try orb.WholeBody.init(allocator, case.request, case.response, streamer.hook());
    defer for (&checks) |*c| c.deinit();
    // Every body trickles: half scripts, half dots.
    var round: usize = 0;
    while (round < 10) : (round += 1) {
        for (&checks, 0..) |*c, i| {
            if (try c.answer() != null) continue;
            try c.feed(if (i % 2 == 0) "var a = 1;\n" else "..........\n");
            _ = try c.answer();
        }
    }
    // Then they end, one after another.
    for (&checks) |*c| {
        if (try c.answer() == null) try c.endOfBody();
    }
    var settled = false;
    var turns: usize = 0;
    while (!settled and turns < 100) : (turns += 1) {
        settled = true;
        for (&checks) |*c| {
            if (try c.answer() == null) settled = false;
        }
    }
    for (&checks, 0..) |*c, i| try testing.expectEqual(@as(?bool, i % 2 == 0), try c.answer());
    try testing.expect(streamer.most_live <= 4);
}

test "orb1 safelist step 15 streaming: an engine with no streaming parse parses the whole body at its end" {
    var case = try Case.init(200, &.{.{ "Content-Type", "text/plain" }});
    defer case.deinit();
    var streamer: Streamer = .{ .not_supported = true };
    defer streamer.deinit();
    var check = try orb.WholeBody.init(allocator, case.request, case.response, streamer.hook());
    defer check.deinit();
    try check.feed("var a = 1;");
    try testing.expectEqual(@as(?bool, null), try check.answer());
    try check.feed(" f(a);");
    try testing.expectEqual(@as(?bool, null), try check.answer());
    try check.endOfBody();
    try testing.expectEqual(@as(?bool, true), try check.answer());
    try testing.expectEqual(@as(usize, 1), streamer.whole_parses);
    try testing.expectEqual(@as(usize, 0), streamer.begun);
}

test "orb1 safelist step 15 streaming: past the cap the body is blocked and its stream released; a body that fails is blocked" {
    var case = try Case.init(200, &.{.{ "Content-Type", "text/plain" }});
    defer case.deinit();
    var streamer: Streamer = .{};
    defer streamer.deinit();
    {
        var check = try orb.WholeBody.init(allocator, case.request, case.response, streamer.hook());
        defer check.deinit();
        const chunk = try allocator.alloc(u8, 1024 * 1024);
        defer allocator.free(chunk);
        @memset(chunk, ' ');
        var i: usize = 0;
        while (i < 16) : (i += 1) try check.feed(chunk);
        try testing.expectEqual(@as(?bool, null), try check.answer());
        try check.feed(" ");
        try testing.expectEqual(@as(?bool, false), try check.answer());
        try testing.expectEqual(@as(usize, 1), streamer.released);
        // A megabyte fed at once reached the parse in bounded chunks.
        try testing.expect(streamer.largest_push <= orb.stream_chunk_limit);
    }
    {
        var check = try orb.WholeBody.init(allocator, case.request, case.response, streamer.hook());
        defer check.deinit();
        try check.feed("var a");
        try testing.expectEqual(@as(?bool, null), try check.answer());
        check.failed();
        try testing.expectEqual(@as(?bool, false), try check.answer());
    }
    try testing.expectEqual(@as(usize, 0), streamer.live);
}

test "orb1 safelist step 15 streaming: decoding as the bytes come is decoding the whole body, chunk boundaries anywhere" {
    const Vector = struct { fields: []const Field, body: []const u8, fallback: ?[]const u8 = null };
    const vectors = [_]Vector{
        .{ .fields = &.{.{ "Content-Type", "text/plain" }}, .body = "var s = \"caf\u{e9} \u{20ac} \u{1f600}\";" },
        .{ .fields = &.{.{ "Content-Type", "text/plain" }}, .body = "// bad \xe9\xff\xc3 bytes\xe2\x82" },
        .{ .fields = &.{.{ "Content-Type", "text/plain; charset=utf-16" }}, .body = "v\x00a\x00r\x00 \x00a\x00;\x00=\xd8\x00\xde" },
        .{ .fields = &.{.{ "Content-Type", "text/plain; charset=iso-8859-1" }}, .body = "\xfe\xff\x00v\x00a\x00r\xd8\x3d\xde\x00" },
        .{ .fields = &.{.{ "Content-Type", "text/plain" }}, .body = "\xef\xbb\xbfvar a;" },
        .{ .fields = &.{.{ "Content-Type", "text/plain" }}, .body = "// caf\xe9", .fallback = "windows-1252" },
        .{ .fields = &.{.{ "Content-Type", "text/plain" }}, .body = "// \x82\xa0\x88\x9f", .fallback = "shift_jis" },
        .{ .fields = &.{.{ "Content-Type", "text/plain" }}, .body = "\xef\xbb" },
    };
    for (vectors) |v| {
        var case = try Case.init(200, v.fields);
        defer case.deinit();
        if (v.fallback) |label| case.request.no_cors_javascript_fallback_encoding = orb.getAnEncoding(label).?;
        // What the whole-body parse is given.
        var whole_parser: Parser = .{};
        defer whole_parser.deinit();
        _ = try case.whole(v.body, whole_parser.hook());
        const want = whole_parser.last.?;
        var streamer: Streamer = .{ .rejects = "" };
        defer streamer.deinit();
        var check = try orb.WholeBody.init(allocator, case.request, case.response, streamer.hook());
        defer check.deinit();
        for (0..v.body.len) |i| {
            try check.feed(v.body[i .. i + 1]);
            _ = try check.answer();
        }
        try check.endOfBody();
        _ = try check.answer();
        try testing.expectEqualStrings(want, streamer.last_text.?);
    }
}
