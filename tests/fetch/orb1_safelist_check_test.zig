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

    fn hook(self: *Parser) orb.ScriptParser {
        return .{ .context = self, .parse = parse };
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
