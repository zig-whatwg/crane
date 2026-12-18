//! Opaque-response blocking (ORB): Fetch 2.11, "the opaque-response-safelist
//! check", as whatwg/fetch#1755 defines it ("Define opaque-response blocking
//! (updated)", open; Chromium and Gecko support it; read at its head
//! dacc8c933b, 2026-11-06 - specs/whatwg/fetch-pr-1755.md, from
//! https://whatpr.org/fetch/1755.html). HTTP fetch step 4.4 runs it on a
//! response whose request's response tainting is "opaque": a no-cors
//! cross-origin response that is unlikely to be CSS, JavaScript, an image or
//! media is blocked - a network error, or for `fetch()` a null body - so it
//! never reaches the requester (http_fetch.zig, `safelistCheckFor`).
//!
//! The check reads, in order, the response's head (steps 1-5), at most the
//! first 8096 bytes of its body (steps 6-14), and only for a response nothing
//! earlier decided, its whole body (step 15: "determine if response is
//! JavaScript and not JSON", which needs a JavaScript parse - the engine's,
//! through `ScriptParser`). Each phase is a function here, so a driver that
//! waits for a body (FetchJob's `.opaque_response` step) resumes the check
//! where it stopped; a body that is all there already runs every phase at
//! once (`checkWhole`).
//!
//! The engines (golden rule 2; [rulings orb1-1, orb1-2]):
//! - Gecko implements the whole check, step 15 with a real parse of the whole
//!   body, off the content process (netwerk/protocol/http/
//!   OpaqueResponseUtils.cpp at abbeff4fd9, OpaqueResponseBlocker::
//!   ValidateJavaScript; dom/ipc/JSValidatorChild.cpp at 646a119f46,
//!   ShouldAllowJS: JS::CompileGlobalScriptToStencil, then JS::IsValidJSON).
//! - Chromium ships "ORB v0.1": CORB's HTML, XML and JSON sniffers over the
//!   first 1024 bytes stand in for step 15, and a response they do not
//!   recognise is allowed (services/network/public/cpp/orb/orb_impl.cc at
//!   e3a817df2a, OpaqueResponseBlockingAnalyzer::Sniff and
//!   HandleEndOfSniffableResponseBody: "Changing step 16 to fail open").
//! - WebKit ships no ORB.
//! Crane does what the PR says, as Gecko does: Chromium's fail-open lets a
//! mislabeled HTML, JSON or text response through ([ruling orb1-2]). Two
//! departures, each stated at its step: step 9 recognises AVIF and JPEG XL
//! as images, as Gecko does, and real font bytes at a font destination;
//! step 15 reads at most `whole_body_cap` bytes;
//! and a driver with no parser (an engine adapter without
//! parseTextAsScript) answers step 15 "allowed".

const std = @import("std");
const Allocator = std.mem.Allocator;
const invariant = @import("invariant");
const mimesniff = @import("mimesniff");
const encoding = @import("encoding");
const internal_request = @import("../internal/request.zig");
const InternalRequest = internal_request.InternalRequest;
const InternalResponse = @import("../internal/response.zig").InternalResponse;
const HeaderList = @import("../internal/header_list.zig").HeaderList;
const mime = @import("../internal/mime.zig");
const mime_blocking = @import("mime_blocking.zig");

/// "Obtain a copy of the first bytes of response" step 5.3: the bytes the
/// sniffing steps read.
pub const first_bytes_limit: usize = 8096;

/// Step 15 reads the whole body - "Partially parsing JavaScript is
/// unfortunately infeasible" - and Crane reads at most this much of it. A
/// body past the cap is blocked unparsed. STATED DEVIATION ([ruling orb1-2];
/// docs/deviations.md): the PR reads any length. Gecko fails such a body
/// closed when it cannot hold it (JSValidatorChild::RecvOnDataAvailable: "To
/// prevent an attacker from flood the validation process, we don't validate
/// here" -> ValidatorResult::Failure, blocked); Chromium never parses. A
/// script served with a type that is not JavaScript's and bigger than this is
/// the only response the cap changes.
pub const whole_body_cap: usize = 16 * 1024 * 1024;

/// What the check needs next.
pub const Next = enum {
    /// The check returned true: the response goes on.
    allowed,
    /// The check returned false: HTTP fetch step 4.4.2 blocks it.
    blocked,
    /// Step 6: "obtain a copy of the first bytes of response" - then
    /// `checkFirstBytes`.
    first_bytes,
    /// Step 15: the whole body - then `checkWholeBody`.
    whole_body,
};

/// ECMAScript ParseText(sourceText, Script) for step 15.11, answered by the
/// engine of the agent whose fetch this is (engine.parseTextAsScript and
/// engine.scriptStream*, which src/fetch cannot import: the agent's owner
/// gives each of its fetches one - AgentFetches.script_parser,
/// FetchOptions.script_parser). `context` is the agent; every step runs on
/// its thread.
pub const ScriptParser = struct {
    context: *anyopaque,
    steps: *const ScriptSteps,
};

pub const ScriptSteps = struct {
    /// `source_text` (UTF-8) parses as a Script: true for a Parse Node, false
    /// for a list of errors. error.NotSupported: the engine cannot say.
    parse: *const fn (context: *anyopaque, source_text: []const u8) error{ NotSupported, OutOfMemory }!bool,
    /// The same parse on a text that arrives in pieces (`WholeBody`); null:
    /// the engine has none, and the whole text is parsed at its end.
    streaming: ?Streaming = null,
};

/// A streaming parse's state (engine.ScriptStreamState).
pub const StreamState = enum {
    /// It waits for more text, or is still parsing what it has.
    parsing,
    /// It stopped before the text's end: a list of errors, which the whole
    /// text has too - final.
    rejected,
    /// It read the end: `finish` answers.
    ended,
};

/// engine.scriptStreamBegin, Push, End, State, Finish and Release; `stream`
/// is the engine's ScriptStream, OWNED from `begin` until `release`.
pub const Streaming = struct {
    /// A new parse. Busy: the process runs as many as it allows - ask again
    /// later. NotSupported: the engine has no streaming parse.
    begin: *const fn (context: *anyopaque) error{ NotSupported, Busy, OutOfMemory }!*anyopaque,
    /// More text (UTF-8, whole code points), copied.
    push: *const fn (context: *anyopaque, stream: *anyopaque, utf8: []const u8) error{OutOfMemory}!void,
    /// The text's end.
    end: *const fn (context: *anyopaque, stream: *anyopaque) void,
    state: *const fn (context: *anyopaque, stream: *anyopaque) StreamState,
    /// Once `.ended`: whether `source_text` - every byte pushed - is a Script.
    finish: *const fn (context: *anyopaque, stream: *anyopaque, source_text: []const u8) error{OutOfMemory}!bool,
    /// Done with it, in any state; never blocks.
    release: *const fn (context: *anyopaque, stream: *anyopaque) void,
};

/// The most text one push hands a streaming parse: a parse cancelled
/// mid-body has at most this much left to read before it stops.
pub const stream_chunk_limit: usize = 64 * 1024;

/// What "extract a MIME type" and "determine nosniff" give for a response.
const Head = struct {
    mime_type: ?mimesniff.MimeType,
    /// The MIME type's essence, lowercase ASCII. OWNED; null for failure.
    essence: ?[]u8,
    nosniff: bool,

    fn of(allocator: Allocator, response: *const InternalResponse) Allocator.Error!Head {
        // 1. Let mimeType be the result of extracting a MIME type from
        //    response's header list.
        var mime_type = mime.extractMimeType(allocator, &response.header_list) catch return error.OutOfMemory;
        errdefer if (mime_type) |*m| m.deinit();
        const essence: ?[]u8 = if (mime_type) |m| mime.essenceBytes(allocator, m) catch return error.OutOfMemory else null;
        errdefer if (essence) |e| allocator.free(e);
        // 2. Let nosniff be the result of determining nosniff given
        //    response's header list.
        const nosniff = mime_blocking.determineNosniff(allocator, &response.header_list) catch return error.OutOfMemory;
        return .{ .mime_type = mime_type, .essence = essence, .nosniff = nosniff };
    }

    fn deinit(self: *Head, allocator: Allocator) void {
        if (self.mime_type) |*m| m.deinit();
        if (self.essence) |e| allocator.free(e);
    }
};

/// The opaque-response-safelist check, steps 1-5: what `response`'s head
/// decides - `.allowed`, `.blocked`, or `.first_bytes` when the body must be
/// read.
pub fn checkHead(allocator: Allocator, request: *const InternalRequest, response: *const InternalResponse) Allocator.Error!Next {
    // 1-2. mimeType and nosniff.
    var head = try Head.of(allocator, response);
    defer head.deinit(allocator);
    // 3. If mimeType is not failure, then:
    if (head.mime_type) |*m| {
        const essence = head.essence.?;
        // 1. If mimeType is an opaque-response-safelisted MIME type, then
        //    return true.
        if (isSafelisted(m, essence)) return .allowed;
        // 2. If mimeType is an opaque-response-blocklisted-never-sniffed MIME
        //    type, then return false.
        if (isBlocklistedNeverSniffed(essence)) return .blocked;
        // 3. If response's status is 206 and mimeType is an
        //    opaque-response-blocklisted MIME type, then return false.
        if (response.status == 206 and isBlocklisted(m)) return .blocked;
        // 4. If nosniff is true and mimeType is an opaque-response-blocklisted
        //    MIME type or its essence is "text/plain", then return false.
        if (head.nosniff and (isBlocklisted(m) or std.mem.eql(u8, essence, "text/plain"))) return .blocked;
    }
    // 4. If request's no-cors media request state is "subsequent", request's
    //    client is non-null, and request's client's fetch group's ORB media
    //    URLs contains a URL that equals response's URL with exclude
    //    fragments set to true, then return true.
    //    TODO(GH #576): no fetch group keeps ORB media
    //    URLs yet. Nothing reads them but this step, for a "subsequent"
    //    request - a media element's range request after its first - and
    //    Crane's media element makes none, so no request reaches here as
    //    "subsequent" with a list to look in.
    _ = request;
    // 5. If response's status is 206 and validate a partial response given 0
    //    and response returns invalid, then return false.
    if (response.status == 206 and !try validatePartialResponse(allocator, 0, response, null)) return .blocked;
    // 6. Let bytes be the result of running obtain a copy of the first bytes
    //    of response given response.
    return .first_bytes;
}

/// Steps 7-14, given step 6's `bytes` - the first `first_bytes_limit` bytes
/// of the body, or all of it when it is shorter; null for failure (the body
/// errored before then). `.allowed`, `.blocked`, or `.whole_body`.
pub fn checkFirstBytes(allocator: Allocator, request: *const InternalRequest, response: *const InternalResponse, bytes: ?[]const u8) Allocator.Error!Next {
    // 7. If bytes is failure, then return false.
    const first = bytes orelse return .blocked;
    return (try firstBytesSteps(allocator, request, response, first, false)).?;
}

/// Steps 7-14 on `prefix`, the bytes of a body still arriving - fewer than
/// `first_bytes_limit`: what the first bytes will answer, once every
/// signature the steps sniff is settled by `prefix` (MIME Sniffing's prefix
/// twins: a match is final at once, no match once no further byte can make
/// one); null while one is not. A body that trickles - one that never ends
/// (web-platform-tests/wpt#66863, fetch/api/abort/general.any.js's endless
/// dots) - is decided as soon as its bytes allow, not after 8096 of them
/// ([rulings orb1-17, orb1-18]).
pub fn checkFirstBytesPrefix(allocator: Allocator, request: *const InternalRequest, response: *const InternalResponse, prefix: []const u8) Allocator.Error!?Next {
    if (prefix.len >= first_bytes_limit) return try checkFirstBytes(allocator, request, response, prefix[0..first_bytes_limit]);
    return firstBytesSteps(allocator, request, response, prefix, true);
}

const Sniff = enum { match, no_match, need_more };

fn sniffOf(said: mimesniff.pattern_matching.PrefixMatch) Sniff {
    return switch (said) {
        .match => .match,
        .no_match => .no_match,
        .need_more => .need_more,
    };
}

fn sniffExactly(found: bool) Sniff {
    return if (found) .match else .no_match;
}

/// Steps 8-14 over `first`: the whole first bytes, or with `open` a prefix of
/// them (null: more bytes decide).
fn firstBytesSteps(allocator: Allocator, request: *const InternalRequest, response: *const InternalResponse, first: []const u8, open: bool) Allocator.Error!?Next {
    const sniffing = mimesniff.pattern_matching;
    // 8. If the audio or video type pattern matching algorithm given bytes
    //    does not return undefined, then: (Today's MIME Sniffing signatures:
    //    whatwg/mimesniff#219's FLAC, Matroska, ADTS, MPEG-TS and HLS ones,
    //    which this step relies on, are GH #577.)
    const media = if (open) sniffOf(sniffing.matchAudioOrVideoTypePatternPrefix(first, first_bytes_limit)) else sniffExactly(sniffing.matchAudioOrVideoTypePattern(first) != null);
    if (media == .need_more) return null;
    if (media == .match) {
        // 1. If request's no-cors media request state is "initial", then:
        if (request.no_cors_media_request_state == .initial) {
            // 1. If response's status is not 200 or 206, then return false.
            if (response.status != 200 and response.status != 206) return .blocked;
            // 2. If request's client is non-null, then append response's URL
            //    to request's client's fetch group's ORB media URLs.
            //    TODO(GH #576): see step 4 - no fetch
            //    group keeps the list.
        }
        // 2. Return true.
        return .allowed;
    }
    // 9. If the image type pattern matching algorithm given bytes does not
    //    return undefined, then return true.
    //    STATED DEVIATION ([ruling orb1-8], docs/deviations.md): AVIF and
    //    JPEG XL are images here too (`isAvifOrJxl`). MIME Sniffing's image
    //    patterns know neither, so the PR as written blocks every
    //    cross-origin AVIF or JPEG XL image at step 14 - the PR lists it open
    //    (annevk/orb#3, "future image types"). Gecko's image sniffer, which is
    //    its ORB's step 9, recognises both (image/imgLoader.cpp at
    //    804a1eeec5, imgLoader::GetMimeTypeFromContent, through
    //    nsHttpChannel::DisableIsOpaqueResponseAllowedAfterSniffCheck);
    //    Chromium drops step 14 and allows every image/* (orb_impl.cc); WebKit
    //    has no ORB. Image CDNs serve AVIF across origins on real pages.
    //    Reported: https://github.com/annevk/orb/issues/3#issuecomment-7815600501
    const image = if (open) sniffOf(sniffing.matchImageTypePatternPrefix(first, first_bytes_limit)) else sniffExactly(sniffing.matchImageTypePattern(first) != null);
    const avif_or_jxl = if (open) avifOrJxlPrefix(first) else sniffExactly(isAvifOrJxl(first));
    if (image == .match or avif_or_jxl == .match) return .allowed;
    if (image == .need_more or avif_or_jxl == .need_more) return null;
    //    STATED DEVIATION ([ruling orb1-13], docs/deviations.md): a "font"
    //    request whose bytes MIME Sniffing's font type pattern matching
    //    algorithm recognises (TrueType, OpenType, a TrueType collection,
    //    WOFF, WOFF2, EOT) is allowed; anything else at a font destination
    //    keeps the whole check, so HTML or JSON is still blocked. A font is
    //    always fetched with CORS (CSS Fonts 4.8.2), so a no-cors one comes
    //    only from `<link rel=preload as=font>` without crossorigin - and the
    //    PR blocks its font bytes (they are no Script), so the preload fires
    //    error. Chrome lets them load (orb_impl.cc fails open at the end);
    //    Firefox fetches a font preload with CORS whatever the attribute, so
    //    its ORB never sees it; WebKit has no ORB. preload/
    //    preload-font-crossorigin.html, subresource-integrity-font.html and
    //    preload-resource-match.https.html expect the load both give.
    if (request.destination == .font) {
        const font = if (open) sniffOf(sniffing.matchFontTypePatternPrefix(first, first_bytes_limit)) else sniffExactly(sniffing.matchFontTypePattern(first) != null);
        if (font == .match) return .allowed;
        if (font == .need_more) return null;
    }
    // 10. If request's no-cors media request state is not "none", then return
    //     false.
    if (request.no_cors_media_request_state != .none) return .blocked;
    var head = try Head.of(allocator, response);
    defer head.deinit(allocator);
    // 11. If nosniff is true, then return false.
    if (head.nosniff) return .blocked;
    // 12. If response's status is not an ok status, then return false.
    if (response.status < 200 or response.status > 299) return .blocked;
    // 13. If mimeType is failure, then return true.
    const essence = head.essence orelse return .allowed;
    // 14. If mimeType's essence starts with "audio/", "image/", or "video/",
    //     then return false.
    if (std.mem.startsWith(u8, essence, "audio/") or std.mem.startsWith(u8, essence, "image/") or
        std.mem.startsWith(u8, essence, "video/")) return .blocked;
    // 15. Return the result of determining if response is JavaScript and not
    //     JSON given request and response.
    return .whole_body;
}

/// Step 15, "determine if response is JavaScript and not JSON", from its
/// step 6 on, given `body` - the whole body (steps 1-5 read it); null for
/// failure, or a body past `whole_body_cap`, which is blocked unparsed
/// (stated at the cap). True is allowed.
pub fn checkWholeBody(allocator: Allocator, request: *const InternalRequest, response: *const InternalResponse, body: ?[]const u8, parser: ?ScriptParser) Allocator.Error!bool {
    // 6. If responseBodyBytes is failure, then return false.
    // 7. Assert: responseBodyBytes is a byte sequence.
    const bytes = body orelse return false;
    // 8-9. potentialMIMETypeForEncoding, and the encoding.
    const chosen = try stepFifteenEncoding(allocator, request, response);
    // 10. Let sourceText be the result of decoding responseBodyBytes given
    //     encoding.
    const source_text = try decode(allocator, bytes, chosen);
    defer allocator.free(source_text);
    return answerSourceText(allocator, source_text, parser);
}

/// Step 15's steps 8-9: "Let potentialMIMETypeForEncoding be the result of
/// extracting a MIME type given response's header list", and "Let encoding
/// be the result of legacy extract an encoding given
/// potentialMIMETypeForEncoding and request's no-cors JavaScript fallback
/// encoding".
fn stepFifteenEncoding(allocator: Allocator, request: *const InternalRequest, response: *const InternalResponse) Allocator.Error!*const encoding.Encoding {
    var potential = mime.extractMimeType(allocator, &response.header_list) catch return error.OutOfMemory;
    defer if (potential) |*m| m.deinit();
    return legacyExtractAnEncoding(if (potential) |*m| m else null, request.no_cors_javascript_fallback_encoding);
}

/// Step 15's steps 11-13 over the whole sourceText, parsed at once.
fn answerSourceText(allocator: Allocator, source_text: []const u8, parser: ?ScriptParser) Allocator.Error!bool {
    // 11. If ParseText(sourceText, Script) is a list of errors, then return
    //     false.
    //     STATED DEVIATION ([ruling orb1-1]): with no parser - an engine
    //     adapter without parseTextAsScript (NotSupported), a fetch whose
    //     agent gave none - the answer is "allowed", as Chromium's last step
    //     always is (orb_impl.cc HandleEndOfSniffableResponseBody); a
    //     fallback only, never the V8 build's path.
    const p = parser orelse return true;
    const parses = p.steps.parse(p.context, source_text) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        error.NotSupported => return true,
    };
    if (!parses) return false;
    // 12. If sourceText is a valid JSON text, then return false. [ECMA-404]
    if (try isValidJsonText(allocator, source_text)) return false;
    // 13. Return true.
    return true;
}

/// The whole check over a body that is all there: `body` is it (null: a
/// null body, which step 6 reads as the empty byte sequence). True is
/// allowed.
pub fn checkWhole(allocator: Allocator, request: *const InternalRequest, response: *const InternalResponse, body: ?[]const u8, parser: ?ScriptParser) Allocator.Error!bool {
    switch (try checkHead(allocator, request, response)) {
        .allowed => return true,
        .blocked => return false,
        .first_bytes, .whole_body => {},
    }
    // "Obtain a copy of the first bytes of response" step 1: a null body is
    // the empty byte sequence; otherwise its first `first_bytes_limit` bytes.
    const bytes = body orelse "";
    switch (try checkFirstBytes(allocator, request, response, bytes[0..@min(bytes.len, first_bytes_limit)])) {
        .allowed => return true,
        .blocked => return false,
        .first_bytes, .whole_body => {},
    }
    // Step 15, its steps 1-5: a null body is the empty byte sequence.
    return checkWholeBody(allocator, request, response, if (bytes.len > whole_body_cap) null else bytes, parser);
}

/// Step 15 - "determine if response is JavaScript and not JSON" - over a body
/// that is still arriving: `feed` it the bytes as they come, `endOfBody` or
/// `failed` at its end, and ask `answer` (once a turn) until it is known.
/// The answer is `checkWholeBody`'s for the same body; with a streaming parse
/// (ScriptSteps.streaming) it comes as early as the text allows - a syntax
/// error as soon as the parser reaches it, the body's end never needed
/// ([rulings orb1-17, orb1-18]). The whole-body read the PR's steps 1-5 make
/// never answers a body that never ends: fetch/api/abort/general.any.js's
/// endless no-cors dots hang there in Firefox, whose JSValidator parses at
/// the end (https://github.com/web-platform-tests/wpt/issues/66863; Crane's
/// note on the PR:
/// https://github.com/whatwg/fetch/pull/1755#issuecomment-7824812435).
///
/// The text is decoded as it comes - the same text `decode` makes of the
/// whole body - and handed to the parse in pieces of at most
/// `stream_chunk_limit` bytes. Past the process's bound on streaming parses
/// (Busy) the text waits and is handed over when a parse is free; with none
/// by the body's end, or with no streaming parse at all, the whole text is
/// parsed then, as `checkWholeBody` does. Past `whole_body_cap` bytes the
/// body is blocked unparsed (stated at the cap).
pub const WholeBody = struct {
    allocator: Allocator,
    parser: ?ScriptParser,
    /// Every byte so far ("set response's body to the body of the result of
    /// safely extracting bytes" - the body the response goes on with).
    raw: std.ArrayListUnmanaged(u8) = .empty,
    /// Step 15.10's sourceText so far (UTF-8).
    text: std.ArrayListUnmanaged(u8) = .empty,
    /// The encoding (steps 8-9), until a byte order mark replaces it.
    chosen: *const encoding.Encoding,
    /// Made once BOM sniffing has its bytes.
    decoder: ?encoding.Decoder = null,
    /// Bytes of `raw` the decoder has taken.
    decoded: usize = 0,
    pending_high: ?u16 = null,
    /// Bytes of `text` the parse has.
    pushed: usize = 0,
    stream: ?*anyopaque = null,
    /// The engine has no streaming parse.
    no_stream: bool = false,
    end_sent: bool = false,
    ended: bool = false,
    body_failed: bool = false,
    over_cap: bool = false,
    result: ?bool = null,

    pub fn init(allocator: Allocator, request: *const InternalRequest, response: *const InternalResponse, parser: ?ScriptParser) Allocator.Error!WholeBody {
        return .{ .allocator = allocator, .parser = parser, .chosen = try stepFifteenEncoding(allocator, request, response) };
    }

    pub fn deinit(self: *WholeBody) void {
        self.releaseStream();
        self.raw.deinit(self.allocator);
        self.text.deinit(self.allocator);
    }

    /// The body's bytes so far: all of it once it ended.
    pub fn bytes(self: *const WholeBody) []const u8 {
        return self.raw.items;
    }

    /// The body's next bytes.
    pub fn feed(self: *WholeBody, chunk: []const u8) Allocator.Error!void {
        if (self.result != null or self.over_cap or chunk.len == 0) return;
        if (self.raw.items.len + chunk.len > whole_body_cap) {
            // Past the cap the check needs no more: it blocks.
            self.over_cap = true;
            return;
        }
        try self.raw.appendSlice(self.allocator, chunk);
        try self.decodeMore(false);
    }

    /// The body ended: what it brought is all of it.
    pub fn endOfBody(self: *WholeBody) Allocator.Error!void {
        if (self.ended) return;
        self.ended = true;
        if (self.result == null and !self.over_cap) try self.decodeMore(true);
    }

    /// The body errored: steps 3 and 6, failure - blocked.
    pub fn failed(self: *WholeBody) void {
        self.body_failed = true;
    }

    /// The answer - true is allowed - once known; null while the text so far
    /// leaves it open. Asks the parse; never blocks.
    pub fn answer(self: *WholeBody) Allocator.Error!?bool {
        if (self.result) |known| return known;
        // 6. If responseBodyBytes is failure, then return false.
        if (self.body_failed or self.over_cap) return self.settle(false);
        if (self.streaming()) |s| {
            const p = self.parser.?;
            if (self.stream == null and !self.no_stream) {
                if (s.begin(p.context)) |stream| {
                    self.stream = stream;
                } else |err| switch (err) {
                    // The process runs as many parses as it allows: the
                    // text waits for one.
                    error.Busy => {},
                    error.NotSupported => self.no_stream = true,
                    error.OutOfMemory => return error.OutOfMemory,
                }
            }
            if (self.stream) |stream| {
                try self.pushText(s, p.context, stream);
                if (self.ended and !self.end_sent) {
                    s.end(p.context, stream);
                    self.end_sent = true;
                }
                switch (s.state(p.context, stream)) {
                    .parsing => return null,
                    // 11. ParseText is a list of errors - found before the
                    //     text's end, the same list the whole text gives.
                    .rejected => return self.settle(false),
                    .ended => {
                        // 11. On the whole text, which the parse has read.
                        if (!try s.finish(p.context, stream, self.text.items)) return self.settle(false);
                        // 12. If sourceText is a valid JSON text, then return
                        //     false. 13. Return true.
                        return self.settle(!try isValidJsonText(self.allocator, self.text.items));
                    },
                }
            }
        }
        // No streaming parse: the whole text, at the body's end.
        if (!self.ended) return null;
        return self.settle(try answerSourceText(self.allocator, self.text.items, self.parser));
    }

    fn streaming(self: *const WholeBody) ?Streaming {
        // RED (the state before [ruling orb1-17]): the streaming parse
        // unhooked - step 15 waits for the whole body. Reverted by the next
        // commit.
        _ = self;
        return null;
    }

    fn settle(self: *WholeBody, allowed: bool) bool {
        self.result = allowed;
        self.releaseStream();
        // The text has served; the bytes stay for the response's body.
        self.text.clearAndFree(self.allocator);
        return allowed;
    }

    fn releaseStream(self: *WholeBody) void {
        const stream = self.stream orelse return;
        self.stream = null;
        const s = self.streaming().?;
        s.release(self.parser.?.context, stream);
    }

    /// The text the parse has not had, in pieces of at most
    /// `stream_chunk_limit` bytes, each whole code points.
    fn pushText(self: *WholeBody, s: Streaming, context: *anyopaque, stream: *anyopaque) Allocator.Error!void {
        const text = self.text.items;
        while (self.pushed < text.len) {
            var end = @min(text.len, self.pushed + stream_chunk_limit);
            // Back to the start of a code point (UTF-8 continuation bytes are
            // 10xxxxxx).
            while (end < text.len and end > self.pushed and text[end] & 0xC0 == 0x80) end -= 1;
            try s.push(context, stream, text[self.pushed..end]);
            self.pushed = end;
        }
    }

    /// Step 15.10, "decode", on the bytes so far: BOM sniffing once it has
    /// its bytes (or the body ended), then the decoder, its state carried from
    /// one piece to the next - the text `decode` makes of the whole body.
    fn decodeMore(self: *WholeBody, last: bool) Allocator.Error!void {
        const raw = self.raw.items;
        if (self.decoder == null) {
            // BOM sniffing reads 3 bytes: wait for them while the bytes so
            // far could still start a byte order mark.
            if (!last and couldStartBom(raw)) return;
            if (encoding.bom.sniff(raw)) |found| {
                self.chosen = switch (found) {
                    .utf8 => encoding.UTF_8,
                    .utf16be => &encoding.encoding.UTF_16BE,
                    .utf16le => &encoding.encoding.UTF_16LE,
                };
                self.decoded = encoding.bom.length(found);
            }
            self.decoder = self.chosen.newDecoder();
        }
        var units: [4096]u16 = undefined;
        while (true) {
            const result = self.decoder.?.decodeReplacement(raw[self.decoded..], &units, last);
            self.decoded += result.bytes_consumed;
            try appendUtf16(self.allocator, &self.text, units[0..result.code_units_written], &self.pending_high);
            switch (result.status) {
                .output_full => continue,
                .input_empty, .malformed => break,
            }
        }
        if (last and self.pending_high != null) {
            self.pending_high = null;
            try self.text.appendSlice(self.allocator, "\u{FFFD}");
        }
    }
};

/// Whether `bytes` - fewer than BOM sniffing reads - could still start a byte
/// order mark.
fn couldStartBom(bytes: []const u8) bool {
    if (bytes.len >= 3) return false;
    if (std.mem.startsWith(u8, "\xEF\xBB\xBF", bytes)) return true;
    if (bytes.len < 2 and (std.mem.startsWith(u8, "\xFE\xFF", bytes) or std.mem.startsWith(u8, "\xFF\xFE", bytes))) return true;
    return false;
}

/// Gecko's AVIF and JPEG XL image signatures (image/imgLoader.cpp
/// GetMimeTypeFromContent, reproduced): an ISO BMFF `ftyp` box whose major
/// brand or one of its compatible brands is "avif" or "avis" (its
/// nsMediaSniffer MatchesMP4 answering image/avif); a JPEG XL codestream (FF
/// 0A) or the JPEG XL container's 12-byte signature box.
fn isAvifOrJxl(bytes: []const u8) bool {
    if (std.mem.startsWith(u8, bytes, "\xff\x0a")) return true;
    if (std.mem.startsWith(u8, bytes, "\x00\x00\x00\x0cJXL \x0d\x0a\x87\x0a")) return true;
    // The ftyp box: its size (big-endian), "ftyp", the major brand, the minor
    // version, then compatible brands to the box's end.
    if (bytes.len < 16 or !std.mem.eql(u8, bytes[4..8], "ftyp")) return false;
    const box_size = std.mem.readInt(u32, bytes[0..4], .big);
    if (box_size < 16 or box_size > bytes.len or box_size % 4 != 0) return false;
    if (isAvifBrand(bytes[8..12])) return true;
    var at: usize = 16;
    while (at + 4 <= box_size) : (at += 4) {
        if (isAvifBrand(bytes[at..][0..4])) return true;
    }
    return false;
}

/// `isAvifOrJxl` on a prefix of the first bytes (see MIME Sniffing's prefix
/// twins): a match is final; no match once no further byte can make one.
fn avifOrJxlPrefix(prefix: []const u8) Sniff {
    if (isAvifOrJxl(prefix)) return .match;
    const codestream = "\xff\x0a";
    const container = "\x00\x00\x00\x0cJXL \x0d\x0a\x87\x0a";
    // A signature the bytes so far still start.
    if (std.mem.startsWith(u8, codestream, prefix[0..@min(prefix.len, codestream.len)])) return .need_more;
    if (std.mem.startsWith(u8, container, prefix[0..@min(prefix.len, container.len)])) return .need_more;
    // The ftyp box: its size, "ftyp", and - once the box is whole - its
    // brands, which isAvifOrJxl found none of.
    if (prefix.len < 4) return .need_more;
    const box_size = std.mem.readInt(u32, prefix[0..4], .big);
    if (box_size < 16 or box_size % 4 != 0 or box_size > first_bytes_limit) return .no_match;
    if (prefix.len >= 8 and !std.mem.eql(u8, prefix[4..8], "ftyp")) return .no_match;
    if (prefix.len >= box_size) return .no_match;
    return .need_more;
}

fn isAvifBrand(brand: []const u8) bool {
    return std.mem.eql(u8, brand, "avif") or std.mem.eql(u8, brand, "avis");
}

// =============================================================================
// Opaque-response MIME type sets (2.11.2)
// =============================================================================

/// An opaque-response-safelisted MIME type: a JavaScript MIME type, or one
/// of these essences. "The audio, playlist, manifest, text track, and
/// multipart MIME types are allowed without sniffing as their responses
/// cannot always be sniffed."
fn isSafelisted(m: *const mimesniff.MimeType, essence: []const u8) bool {
    if (mimesniff.predicates.isJavaScriptMimeType(m)) return true;
    const essences = [_][]const u8{
        "application/dash+xml", "application/vnd.apple.mpegurl", "audio/aac",     "audio/aacp",
        "audio/mpeg",           "audio/mpegurl",                 "image/svg+xml", "multipart/x-mixed-replace",
        "text/css",             "text/vtt",
    };
    for (essences) |e| if (std.mem.eql(u8, essence, e)) return true;
    return false;
}

/// An opaque-response-blocklisted MIME type: an HTML, JSON or XML MIME type.
fn isBlocklisted(m: *const mimesniff.MimeType) bool {
    return mimesniff.predicates.isHtmlMimeType(m) or mimesniff.predicates.isJsonMimeType(m) or
        mimesniff.predicates.isXmlMimeType(m);
}

/// An opaque-response-blocklisted-never-sniffed MIME type.
fn isBlocklistedNeverSniffed(essence: []const u8) bool {
    const essences = [_][]const u8{
        "application/gzip",
        "application/msexcel",
        "application/mspowerpoint",
        "application/msword",
        "application/msword-template",
        "application/pdf",
        "application/vnd.ces-quickpoint",
        "application/vnd.ces-quicksheet",
        "application/vnd.ces-quickword",
        "application/vnd.ms-excel",
        "application/vnd.ms-excel.sheet.macroenabled.12",
        "application/vnd.ms-powerpoint",
        "application/vnd.ms-powerpoint.presentation.macroenabled.12",
        "application/vnd.ms-word",
        "application/vnd.ms-word.document.12",
        "application/vnd.ms-word.document.macroenabled.12",
        "application/vnd.msword",
        "application/vnd.openxmlformats-officedocument.presentationml.presentation",
        "application/vnd.openxmlformats-officedocument.presentationml.template",
        "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
        "application/vnd.openxmlformats-officedocument.spreadsheetml.template",
        "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
        "application/vnd.openxmlformats-officedocument.wordprocessingml.template",
        "application/vnd.presentation-openxml",
        "application/vnd.presentation-openxmlm",
        "application/vnd.spreadsheet-openxml",
        "application/vnd.wordprocessing-openxml",
        "application/x-gzip",
        "application/x-protobuf",
        "application/x-protobuffer",
        "application/zip",
        "multipart/byteranges",
        "multipart/signed",
        "text/csv",
    };
    for (essences) |e| if (std.mem.eql(u8, essence, e)) return true;
    return false;
}

// =============================================================================
// Content-Range (2.11.1, 2.2.4's "parse a single byte content-range value")
// =============================================================================

/// What "parse a single byte content-range value" gives.
pub const ContentRange = struct {
    first_byte_pos: u64,
    last_byte_pos: u64,
    /// Null for "*".
    complete_length: ?u64,
};

/// "Parse a single byte content-range value" from `value`: a single byte
/// range with no whitespace, or null for failure. (The PR asks whether
/// "bytes" should match ASCII case-insensitively, its Q1; as written it is
/// case-sensitive.) A position too large for 64 bits is failure: no response
/// has a byte there.
pub fn parseSingleByteContentRange(value: []const u8) ?ContentRange {
    // 1. Let data be the isomorphic decoding of value. (Bytes: one code
    //    point each.)
    const data = value;
    // 2. If data does not start with "bytes ", then return failure.
    if (!std.mem.startsWith(u8, data, "bytes ")) return null;
    // 3. Let position be a position variable for data, initially pointing at
    //    the 7th code point of data.
    var position: usize = 6;
    // 4. Let firstBytePos be the result of collecting a sequence of code
    //    points that are ASCII digits, from data given position.
    const first = collectDigits(data, &position);
    // 5. If firstBytePos is the empty string, then return failure.
    if (first.len == 0) return null;
    // 6. If the code point at position within data is not U+002D (-), then
    //    return failure.
    if (position >= data.len or data[position] != '-') return null;
    // 7. Advance position by 1.
    position += 1;
    // 8. Let lastBytePos be the result of collecting a sequence of code
    //    points that are ASCII digits, from data given position.
    const last = collectDigits(data, &position);
    // 9. If lastBytePos is the empty string, then return failure.
    if (last.len == 0) return null;
    // 10. If the code point at position within data is not U+002F (/), then
    //     return failure.
    if (position >= data.len or data[position] != '/') return null;
    // 11. Advance position by 1.
    position += 1;
    // 12. Let completeLengthValue be null.
    var complete_length: ?u64 = null;
    // 13. If the code point at position within data is U+002A (*), then
    //     advance position by 1.
    if (position < data.len and data[position] == '*') {
        position += 1;
    } else {
        // 14. Otherwise:
        // 1. Let completeLength be the result of collecting a sequence of
        //    code points that are ASCII digits, from data given position.
        const complete = collectDigits(data, &position);
        // 2. If completeLength is the empty string, then return failure.
        if (complete.len == 0) return null;
        // 3. Set completeLengthValue to completeLength, interpreted as
        //    decimal number.
        complete_length = std.fmt.parseInt(u64, complete, 10) catch return null;
    }
    // 15. If position is not past the end of data, then return failure.
    if (position < data.len) return null;
    // 16-17. firstBytePosValue and lastBytePosValue, interpreted as decimal
    //        numbers.
    const first_value = std.fmt.parseInt(u64, first, 10) catch return null;
    const last_value = std.fmt.parseInt(u64, last, 10) catch return null;
    // 18. If firstBytePosValue is greater than lastBytePosValue, then return
    //     failure.
    if (first_value > last_value) return null;
    // 19. If completeLengthValue is non-null and lastBytePosValue is greater
    //     than or equal to completeLengthValue, then return failure.
    if (complete_length) |length| if (last_value >= length) return null;
    // 20. Return (firstBytePosValue, lastBytePosValue, completeLengthValue).
    return .{ .first_byte_pos = first_value, .last_byte_pos = last_value, .complete_length = complete_length };
}

fn collectDigits(data: []const u8, position: *usize) []const u8 {
    const start = position.*;
    while (position.* < data.len and std.ascii.isDigit(data[position.*])) position.* += 1;
    return data[start..position.*];
}

/// "Extract content-range values" given `response`: null for failure.
pub fn extractContentRangeValues(allocator: Allocator, response: *const InternalResponse) Allocator.Error!?ContentRange {
    // 1. Let value be the result of getting `Content-Range` from response's
    //    header list.
    const value = (response.header_list.get(allocator, "Content-Range") catch return error.OutOfMemory) orelse {
        // 2. If value is null, then return failure.
        return null;
    };
    defer allocator.free(value);
    // 3. Return the result of parsing a single byte content-range value from
    //    value.
    return parseSingleByteContentRange(value);
}

/// "Validate a partial response" given `expected_range_start`,
/// `partial_response` and `previous_response`: true for valid.
pub fn validatePartialResponse(allocator: Allocator, expected_range_start: u64, partial_response: *const InternalResponse, previous_response: ?*const InternalResponse) Allocator.Error!bool {
    // 1. Assert: partialResponse's status is 206.
    invariant.assert(partial_response.status == 206, @src());
    // 2. Let contentRangeValues be the result of extracting content-range
    //    values from partialResponse.
    // 3. If contentRangeValues is failure, then return invalid.
    // 4. Let (responseFirstBytePos, responseLastBytePos,
    //    responseCompleteLength) be contentRangeValues.
    const values = (try extractContentRangeValues(allocator, partial_response)) orelse return false;
    // 5. If responseFirstBytePos does not equal expectedRangeStart, then
    //    return invalid.
    if (values.first_byte_pos != expected_range_start) return false;
    // 6. If previousResponse is not null, then:
    if (previous_response) |previous| {
        // 1. For each headerName of « `ETag`, `Last-Modified` »: if
        //    previousResponse's header list contains headerName and the
        //    result of getting headerName from it does not equal the result
        //    of getting it from partialResponse's, then return invalid.
        for ([_][]const u8{ "ETag", "Last-Modified" }) |name| {
            if (!previous.header_list.contains(name)) continue;
            const before = (previous.header_list.get(allocator, name) catch return error.OutOfMemory).?;
            defer allocator.free(before);
            const now = partial_response.header_list.get(allocator, name) catch return error.OutOfMemory;
            defer if (now) |n| allocator.free(n);
            if (now == null or !std.mem.eql(u8, before, now.?)) return false;
        }
        // 2. If previousResponse's status is 206, then:
        if (previous.status == 206) {
            // 1-3. previousContentRangeValues, failure is invalid.
            const earlier = (try extractContentRangeValues(allocator, previous)) orelse return false;
            // 4. If previousResponseCompleteLength is not null and
            //    responseCompleteLength does not equal it, then return
            //    invalid.
            if (earlier.complete_length) |length| {
                if (values.complete_length == null or values.complete_length.? != length) return false;
            }
        }
    }
    // 7. Return valid.
    return true;
}

// =============================================================================
// Step 15's encoding, decoding and JSON
// =============================================================================

/// Encoding "get an encoding" from `label`: null for failure.
pub fn getAnEncoding(label: []const u8) ?*const encoding.Encoding {
    return encoding.getEncoding(label);
}

/// Fetch "legacy extract an encoding" given `mime_type` (null: failure) and
/// `fallback`.
pub fn legacyExtractAnEncoding(mime_type: ?*const mimesniff.MimeType, fallback: *const encoding.Encoding) *const encoding.Encoding {
    // 1. If mimeType is failure, then return fallbackEncoding.
    const m = mime_type orelse return fallback;
    // 2. If mimeType["charset"] does not exist, then return fallbackEncoding.
    const index = mime.parameterIndex(m.*, "charset") orelse return fallback;
    const value = m.parameters.entries.items()[index].value;
    // 3. Let tentativeEncoding be the result of getting an encoding from
    //    mimeType["charset"]. (A label is ASCII; one that is not names no
    //    encoding.)
    var label: [64]u8 = undefined;
    if (value.len > label.len) return fallback;
    for (value, 0..) |unit, i| {
        if (unit > 0x7F) return fallback;
        label[i] = @intCast(unit);
    }
    // 4. If tentativeEncoding is failure, then return fallbackEncoding.
    // 5. Return tentativeEncoding.
    return encoding.getEncoding(label[0..value.len]) orelse fallback;
}

/// Encoding "decode" of `bytes` with `fallback`, to UTF-8 (OWNED): a byte
/// order mark chooses the encoding and is removed, errors become U+FFFD.
pub fn decode(allocator: Allocator, bytes: []const u8, fallback: *const encoding.Encoding) Allocator.Error![]u8 {
    var chosen = fallback;
    var input = bytes;
    // 1-2. BOM sniffing: a BOM's encoding, its bytes read.
    if (encoding.bom.sniff(bytes)) |found| {
        chosen = switch (found) {
            .utf8 => encoding.UTF_8,
            .utf16be => &encoding.encoding.UTF_16BE,
            .utf16le => &encoding.encoding.UTF_16LE,
        };
        input = bytes[encoding.bom.length(found)..];
    }
    // Valid UTF-8 decodes to itself.
    if (chosen == encoding.UTF_8 and std.unicode.utf8ValidateSlice(input)) return allocator.dupe(u8, input);
    // 3. Process a queue with encoding's decoder, ioQueue, output and
    //    "replacement".
    var out: std.ArrayListUnmanaged(u8) = .empty;
    errdefer out.deinit(allocator);
    try out.ensureTotalCapacity(allocator, input.len + input.len / 2);
    var decoder = chosen.newDecoder();
    var units: [4096]u16 = undefined;
    var pending_high: ?u16 = null;
    var position: usize = 0;
    while (true) {
        const result = decoder.decodeReplacement(input[position..], &units, true);
        position += result.bytes_consumed;
        try appendUtf16(allocator, &out, units[0..result.code_units_written], &pending_high);
        switch (result.status) {
            .input_empty => break,
            .output_full => continue,
            // decodeReplacement reports malformed only when it cannot make
            // progress; what it decoded so far stands.
            .malformed => break,
        }
    }
    if (pending_high != null) try out.appendSlice(allocator, "\u{FFFD}");
    return out.toOwnedSlice(allocator);
}

/// Append UTF-16 `units` to `out` as UTF-8, joining surrogate pairs (across
/// calls too, through `pending_high`); a lone surrogate is U+FFFD.
fn appendUtf16(allocator: Allocator, out: *std.ArrayListUnmanaged(u8), units: []const u16, pending_high: *?u16) Allocator.Error!void {
    for (units) |unit| {
        var cp: u21 = unit;
        if (pending_high.*) |high| {
            pending_high.* = null;
            if (unit >= 0xDC00 and unit <= 0xDFFF) {
                cp = 0x10000 + ((@as(u21, high) - 0xD800) << 10) + (unit - 0xDC00);
            } else {
                try out.appendSlice(allocator, "\u{FFFD}");
            }
        }
        if (cp >= 0xD800 and cp <= 0xDBFF) {
            pending_high.* = unit;
            continue;
        }
        if (cp >= 0xDC00 and cp <= 0xDFFF) cp = 0xFFFD;
        var buf: [4]u8 = undefined;
        const n = std.unicode.utf8Encode(cp, &buf) catch |err| invariant.unexpected(err, @src());
        try out.appendSlice(allocator, buf[0..n]);
    }
}

/// Whether `text` (UTF-8) is a valid JSON text (ECMA-404): what
/// `JSON.parse()` accepts, checked with no realm.
pub fn isValidJsonText(allocator: Allocator, text: []const u8) Allocator.Error!bool {
    return std.json.Scanner.validate(allocator, text);
}
