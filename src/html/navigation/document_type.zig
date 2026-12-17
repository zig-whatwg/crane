//! Navigation Document Type Selection - HTML Standard §7.4.6
//!
//! Implements the branch table at the head of "load a document", which decides
//! what kind of `Document` a navigation response becomes:
//!
//! > Let type be the computed type of navigationParams's response. [...] if the
//! > type is one of the following types:
//! >
//! > - an HTML MIME type -> loading an HTML document
//! > - an XML MIME type that is not an explicitly supported XML MIME type
//! >   -> loading an XML document
//! > - a JavaScript MIME type / a JSON MIME type that is not an explicitly
//! >   supported JSON MIME type / "text/css" / "text/plain" / "text/vtt"
//! >   -> loading a text document
//! > - "multipart/x-mixed-replace" -> loading a multipart/x-mixed-replace document
//! > - a supported image, video, or audio type -> loading a media document
//! > - "application/pdf" / "text/pdf" -> inline content with no DOM, if the
//! >   user agent's PDF viewer supported is true (Crane's: its platform's
//! >   pdf_viewer capability, html_core.navigator.pdf_viewer)
//! >
//! > Otherwise, proceed onward.
//!
//! Crane departs from that list in one place (GH #527, whatwg/html#13464,
//! docs/deviations.md):
//! every other text/* type is a text document too, except the data types
//! Chrome and Firefox hand off (`handed_off_text_types`) - see
//! `classifyWith`.
//!
//! Spec: https://html.spec.whatwg.org/multipage/browsing-the-web.html#loading-a-document
//!
//! ## Why the MIME predicates are restated here
//!
//! `src/mimesniff/predicates.zig` already defines "HTML MIME type", "XML MIME
//! type", "JavaScript MIME type" and "JSON MIME type" over a parsed
//! `MimeType`. That module is not in `html_core`'s import set, so the same
//! definitions are restated below over an essence string. They are kept
//! deliberately literal against mimesniff so a reader can diff them.
//!
//! TODO: collapse these onto `mimesniff.predicates` once `html_core` can import
//! the `mimesniff` module.

const std = @import("std");
const pdf_viewer = @import("../navigator/pdf_viewer.zig");

/// The kind of Document a response's computed MIME type calls for.
pub const DocumentClass = enum {
    /// "loading an HTML document" - parse the body with the HTML parser.
    html,
    /// "loading an XML document" - parse the body with an XML parser.
    xml,
    /// "loading a text document" - the body becomes the text of a single
    /// `pre` element; no markup in it is significant.
    text,
    /// "loading a media document" - the body is not parsed at all; the
    /// document hosts an `img`, `video` or `audio` element pointing at the
    /// resource's address.
    media,
    /// "loading a multipart/x-mixed-replace document".
    multipart,
    /// "application/pdf" / "text/pdf" with the user agent's PDF viewer
    /// supported true: "create a document to display a user agent page or PDF
    /// viewer inline" (HTML 7.5.7) - a document of a new opaque origin that
    /// shows the PDF; Crane never parses the PDF, and drawing it is the
    /// renderer's.
    pdf_viewer,
    /// None of the above: the spec's "otherwise, proceed onward", which ends in
    /// handing the resource off to external software (a download). No Document
    /// is produced and the navigation does not commit.
    external,
};

/// The element a media document hosts, per the table in "loading a media
/// document": Image -> `img`, Video -> `video`, Audio -> `audio`. The
/// appropriate attribute is `src` in all three rows.
pub const MediaHostElement = enum {
    img,
    video,
    audio,

    pub fn tagName(self: MediaHostElement) []const u8 {
        return switch (self) {
            .img => "img",
            .video => "video",
            .audio => "audio",
        };
    }
};

/// The "essence" of a MIME type: its type, U+002F (/), and its subtype, with
/// parameters stripped and the whole lowercased.
///
/// mimesniff defines essence over a parsed MIME type record. A full parse is
/// not needed to select a document class, so this takes the shortcut the
/// definition permits: everything before the first U+003B (;), trimmed of HTTP
/// whitespace, ASCII-lowercased.
///
/// Caller owns the returned slice.
///
/// Spec: https://mimesniff.spec.whatwg.org/#mime-type-essence
pub fn essence(allocator: std.mem.Allocator, content_type: []const u8) ![]u8 {
    const before_params = if (std.mem.indexOfScalar(u8, content_type, ';')) |i|
        content_type[0..i]
    else
        content_type;

    const trimmed = std.mem.trim(u8, before_params, " \t\n\r");

    const out = try allocator.alloc(u8, trimmed.len);
    for (trimmed, 0..) |c, i| out[i] = std.ascii.toLower(c);
    return out;
}

/// An HTML MIME type is any MIME type whose essence is "text/html".
///
/// Spec: https://mimesniff.spec.whatwg.org/#html-mime-type
pub fn isHtml(mime_essence: []const u8) bool {
    return std.mem.eql(u8, mime_essence, "text/html");
}

/// An XML MIME type is any MIME type whose subtype ends in "+xml", or whose
/// essence is "text/xml" or "application/xml".
///
/// Spec: https://mimesniff.spec.whatwg.org/#xml-mime-type
pub fn isXml(mime_essence: []const u8) bool {
    if (std.mem.eql(u8, mime_essence, "text/xml")) return true;
    if (std.mem.eql(u8, mime_essence, "application/xml")) return true;
    return std.mem.endsWith(u8, mime_essence, "+xml");
}

/// The JavaScript MIME type essence strings, verbatim from mimesniff.
///
/// Spec: https://mimesniff.spec.whatwg.org/#javascript-mime-type-essence-match
const javascript_essences = [_][]const u8{
    "application/ecmascript",
    "application/javascript",
    "application/x-ecmascript",
    "application/x-javascript",
    "text/ecmascript",
    "text/javascript",
    "text/javascript1.0",
    "text/javascript1.1",
    "text/javascript1.2",
    "text/javascript1.3",
    "text/javascript1.4",
    "text/javascript1.5",
    "text/jscript",
    "text/livescript",
    "text/x-ecmascript",
    "text/x-javascript",
};

/// A JavaScript MIME type is any MIME type whose essence is a JavaScript MIME
/// type essence match.
pub fn isJavaScript(mime_essence: []const u8) bool {
    for (javascript_essences) |candidate| {
        if (std.mem.eql(u8, mime_essence, candidate)) return true;
    }
    return false;
}

/// A JSON MIME type is any MIME type whose subtype ends in "+json", or whose
/// essence is "application/json" or "text/json".
///
/// Spec: https://mimesniff.spec.whatwg.org/#json-mime-type
pub fn isJson(mime_essence: []const u8) bool {
    if (std.mem.eql(u8, mime_essence, "application/json")) return true;
    if (std.mem.eql(u8, mime_essence, "text/json")) return true;
    return std.mem.endsWith(u8, mime_essence, "+json");
}

/// Does this essence have `prefix` as its *type* (the part before the slash)?
fn hasType(mime_essence: []const u8, comptime prefix: []const u8) bool {
    return std.mem.startsWith(u8, mime_essence, prefix ++ "/");
}

/// Select the document class for a computed MIME type.
///
/// `mime_essence` must already be an essence - lowercase, no parameters. Pass
/// the result of `essence()`.
///
/// ## On "a *supported* image, video, or audio type"
///
/// Crane decodes no media: layout and painting are the host's job
/// (`src/platform/layout_backend.zig`). What the engine has to supply for an
/// `image/png` navigation is a Document whose content type is "image/png" and
/// whose body hosts an `img` pointing at the resource - and it can do that for
/// every image, video and audio type equally. So "supported" is taken to be
/// mimesniff's type-prefix test rather than a decoder allowlist; narrowing it
/// to a hand-written list of formats would only turn types nobody thought of
/// into failed navigations.
/// What the classification depends on besides the type.
pub const Options = struct {
    /// The user agent's PDF viewer supported (html_core.navigator.pdf_viewer).
    pdf_viewer_supported: bool,
};

/// The branch table for `mime_essence`, with the user agent's PDF viewer
/// supported as its platform has it.
pub fn classify(mime_essence: []const u8) DocumentClass {
    return classifyWith(mime_essence, .{ .pdf_viewer_supported = pdf_viewer.supported() });
}

/// The branch table for `mime_essence` (see `classify`).
pub fn classifyWith(mime_essence: []const u8, options: Options) DocumentClass {
    // The order below is the spec's order, and it matters: image/svg+xml is
    // both an XML MIME type and an image type, and must be an XML document.
    if (isHtml(mime_essence)) return .html;
    if (isXml(mime_essence)) return .xml;
    if (isJavaScript(mime_essence)) return .text;
    if (isJson(mime_essence)) return .text;
    if (std.mem.eql(u8, mime_essence, "text/css")) return .text;
    if (std.mem.eql(u8, mime_essence, "text/plain")) return .text;
    if (std.mem.eql(u8, mime_essence, "text/vtt")) return .text;
    if (std.mem.eql(u8, mime_essence, "multipart/x-mixed-replace")) return .multipart;
    if (hasType(mime_essence, "image")) return .media;
    if (hasType(mime_essence, "video")) return .media;
    if (hasType(mime_essence, "audio")) return .media;

    // "application/pdf" / "text/pdf": "If the user agent's PDF viewer
    // supported is true, return the result of creating a document for inline
    // content that doesn't have a DOM [...]. Otherwise, proceed onward."
    if (std.mem.eql(u8, mime_essence, "application/pdf") or std.mem.eql(u8, mime_essence, "text/pdf")) {
        if (options.pdf_viewer_supported) return .pdf_viewer;
        return .external;
    }

    // DEPARTURE FROM THE SPEC (GH #527, whatwg/html#13464, [ruling text1-1],
    // docs/deviations.md).
    // Step 2 lists only JavaScript, JSON, text/css, text/plain and text/vtt
    // for "loading a text document"; every other text/* type proceeds onward
    // to step 4, a hand-off to external software (a download). Crane makes a
    // text document of every text/* type no earlier branch took, except the
    // data types in `handed_off_text_types`:
    // - Chrome: blink IsSupportedNonImageMimeType
    //   (third_party/blink/common/mime_util/mime_util.cc, chromium
    //   7a2c083dd): text/* minus kUnsupportedTextTypes (23 types);
    // - Firefox: nsContentUtils::IsPlainTextType (dom/base/nsContentUtils.cpp,
    //   gecko c137d449b): text/* minus IsNonPlainTextType - the same 23 plus
    //   html, xml and xsl;
    // - Safari: MIMETypeRegistry::canShowMIMEType
    //   (Source/WebCore/platform/MIMETypeRegistry.cpp, WebKit e29a329bd):
    //   text/* minus a narrower list (csv, tsv, ofx and x-ms-* shown inline).
    // Probed 2026-12-16 (Chrome 159, Firefox 161, Safari 27.3): text/markdown,
    // text/x-python, text/x-foo commit a `pre` text document in all three.
    // Better for Crane: agents and crawlers navigate to Markdown (llms.txt,
    // .md alternates) and source files, and get their text through the
    // document APIs; the blocklisted data types (calendar, vCard, CSV, ...)
    // stay downloads as in Chrome, which CDP clients' download flows rely on;
    // and nothing new runs - this is text/plain's path, no script, no markup.
    if (hasType(mime_essence, "text") and mime_essence.len > "text/".len and !isHandedOffTextType(mime_essence)) return .text;
    return .external;
}

/// The text/* types handed off to external software rather than shown as a
/// text document (see `classifyWith`): Chrome's kUnsupportedTextTypes, which
/// Firefox's IsNonPlainTextType repeats, and Firefox's text/xsl (the spec
/// does not list it either; Chrome and Safari parse it as XML, which is not
/// Crane's choice here). text/html and text/xml never reach this list: an
/// earlier branch takes them.
const handed_off_text_types = [_][]const u8{
    "text/calendar",
    "text/x-calendar",
    "text/x-vcalendar",
    "text/vcalendar",
    "text/vcard",
    "text/x-vcard",
    "text/directory",
    "text/ldif",
    "text/qif",
    "text/x-qif",
    "text/x-csv",
    "text/x-vcf",
    "text/rtf",
    "text/comma-separated-values",
    "text/csv",
    "text/tab-separated-values",
    "text/tsv",
    "text/ofx",
    "text/vnd.sun.j2me.app-descriptor",
    "text/x-ms-iqy",
    "text/x-ms-odc",
    "text/x-ms-rqy",
    "text/x-ms-contact",
    "text/xsl",
};

fn isHandedOffTextType(mime_essence: []const u8) bool {
    for (handed_off_text_types) |candidate| {
        if (std.mem.eql(u8, mime_essence, candidate)) return true;
    }
    return false;
}

/// The host element for a media document of this type.
pub fn mediaHostElement(mime_essence: []const u8) MediaHostElement {
    if (hasType(mime_essence, "video")) return .video;
    if (hasType(mime_essence, "audio")) return .audio;
    return .img;
}

/// The markup `a text document` feeds the HTML parser.
///
/// Only U+0026 and U+003C are escaped. That is deliberate and it is the
/// whole point: those two are the only bytes the tokenizer acts on inside
/// RCDATA-like content, so escaping them and nothing else leaves every
/// other byte - including U+003E and quotes - exactly as it appeared in the
/// response, which is what PLAINTEXT would have done.
///
/// The LF immediately after `<pre>` is dropped by the parser's own
/// "ignore a newline right after pre" rule, so it costs nothing and keeps
/// the shape the spec describes.
pub fn textDocumentMarkup(allocator: std.mem.Allocator, text: []const u8) ![]u8 {
    var out: std.ArrayListUnmanaged(u8) = .empty;
    errdefer out.deinit(allocator);

    try out.appendSlice(allocator, "<pre>\n");
    for (text) |byte| {
        switch (byte) {
            '&' => try out.appendSlice(allocator, "&amp;"),
            '<' => try out.appendSlice(allocator, "&lt;"),
            else => try out.append(allocator, byte),
        }
    }
    try out.appendSlice(allocator, "</pre>");

    return out.toOwnedSlice(allocator);
}

/// The markup `a media document` feeds the HTML parser.
///
/// The address goes into an attribute, so U+0026 and U+0022 have to be
/// escaped or a query string with `&` or a quote would end the attribute
/// early and change which resource is requested.
pub fn mediaDocumentMarkup(
    allocator: std.mem.Allocator,
    address: []const u8,
    host_element: MediaHostElement,
) ![]u8 {
    var out: std.ArrayListUnmanaged(u8) = .empty;
    errdefer out.deinit(allocator);

    const tag = host_element.tagName();
    try out.appendSlice(allocator, "<");
    try out.appendSlice(allocator, tag);
    try out.appendSlice(allocator, " src=\"");
    for (address) |byte| {
        switch (byte) {
            '&' => try out.appendSlice(allocator, "&amp;"),
            '"' => try out.appendSlice(allocator, "&quot;"),
            else => try out.append(allocator, byte),
        }
    }
    try out.appendSlice(allocator, "\"");

    // img is void; video and audio need a close tag or the parser keeps the
    // rest of the document inside them.
    switch (host_element) {
        .img => try out.appendSlice(allocator, ">"),
        .video, .audio => {
            try out.appendSlice(allocator, " controls></");
            try out.appendSlice(allocator, tag);
            try out.appendSlice(allocator, ">");
        },
    }

    return out.toOwnedSlice(allocator);
}

// ============================================================================
// Tests
// ============================================================================

test "essence strips parameters, whitespace and case" {
    const allocator = std.testing.allocator;

    const cases = [_]struct { in: []const u8, want: []const u8 }{
        .{ .in = "text/html", .want = "text/html" },
        .{ .in = "text/html; charset=utf-8", .want = "text/html" },
        .{ .in = "TEXT/HTML;CHARSET=UTF-8", .want = "text/html" },
        .{ .in = "  text/css  ", .want = "text/css" },
        .{ .in = "text/plain;charset=US-ASCII", .want = "text/plain" },
        .{ .in = "", .want = "" },
    };

    for (cases) |c| {
        const got = try essence(allocator, c.in);
        defer allocator.free(got);
        try std.testing.expectEqualStrings(c.want, got);
    }
}

test "classify routes XML MIME types to an XML document" {
    try std.testing.expectEqual(DocumentClass.xml, classify("text/xml"));
    try std.testing.expectEqual(DocumentClass.xml, classify("application/xml"));
    try std.testing.expectEqual(DocumentClass.xml, classify("application/rss+xml"));
    // image/svg+xml is an image type too; XML wins because the spec tests it first.
    try std.testing.expectEqual(DocumentClass.xml, classify("image/svg+xml"));
}

test "classify routes script, JSON, css, plain and vtt to a text document" {
    try std.testing.expectEqual(DocumentClass.text, classify("text/javascript"));
    try std.testing.expectEqual(DocumentClass.text, classify("application/ecmascript"));
    try std.testing.expectEqual(DocumentClass.text, classify("text/javascript1.5"));
    try std.testing.expectEqual(DocumentClass.text, classify("application/json"));
    try std.testing.expectEqual(DocumentClass.text, classify("application/ld+json"));
    try std.testing.expectEqual(DocumentClass.text, classify("text/css"));
    try std.testing.expectEqual(DocumentClass.text, classify("text/plain"));
    try std.testing.expectEqual(DocumentClass.text, classify("text/vtt"));
}

test "a PDF is the inline PDF viewer's when PDF viewer supported is true, else external software's" {
    try std.testing.expectEqual(DocumentClass.pdf_viewer, classifyWith("application/pdf", .{ .pdf_viewer_supported = true }));
    try std.testing.expectEqual(DocumentClass.pdf_viewer, classifyWith("text/pdf", .{ .pdf_viewer_supported = true }));
    try std.testing.expectEqual(DocumentClass.external, classifyWith("application/pdf", .{ .pdf_viewer_supported = false }));
    try std.testing.expectEqual(DocumentClass.external, classifyWith("text/pdf", .{ .pdf_viewer_supported = false }));
    // Nothing else changes with it.
    try std.testing.expectEqual(DocumentClass.html, classifyWith("text/html", .{ .pdf_viewer_supported = false }));
    try std.testing.expectEqual(DocumentClass.external, classifyWith("application/x-pdf", .{ .pdf_viewer_supported = true }));
    // The default platforms support it (their pdf_viewer capability).
    try std.testing.expectEqual(DocumentClass.pdf_viewer, classify("application/pdf"));
}

test "classify makes a text document of every other text/* type (GH #527, docs/deviations.md)" {
    // Markdown, source files, an unknown text type: shown as text, as
    // Chrome, Firefox and Safari do, not handed off as a download.
    try std.testing.expectEqual(DocumentClass.text, classify("text/markdown"));
    try std.testing.expectEqual(DocumentClass.text, classify("text/x-markdown"));
    try std.testing.expectEqual(DocumentClass.text, classify("text/x-python"));
    try std.testing.expectEqual(DocumentClass.text, classify("text/x-rust"));
    try std.testing.expectEqual(DocumentClass.text, classify("text/x-c"));
    try std.testing.expectEqual(DocumentClass.text, classify("text/yaml"));
    try std.testing.expectEqual(DocumentClass.text, classify("text/x-foo"));
    try std.testing.expectEqual(DocumentClass.text, classify("text/xml-external-parsed-entity"));
    // The earlier branches still win: text/html and text/xml are not text
    // documents, and text/pdf stays the PDF viewer's.
    try std.testing.expectEqual(DocumentClass.html, classify("text/html"));
    try std.testing.expectEqual(DocumentClass.xml, classify("text/xml"));
    try std.testing.expectEqual(DocumentClass.pdf_viewer, classifyWith("text/pdf", .{ .pdf_viewer_supported = true }));
    // With no PDF viewer, text/pdf is handed off as before, not shown as text.
    try std.testing.expectEqual(DocumentClass.external, classifyWith("text/pdf", .{ .pdf_viewer_supported = false }));
    // Not a text type: unchanged.
    try std.testing.expectEqual(DocumentClass.external, classify("application/yaml"));
    try std.testing.expectEqual(DocumentClass.external, classify("application/toml"));
    // A type with nothing after the slash is no MIME type at all.
    try std.testing.expectEqual(DocumentClass.external, classify("text/"));
}

test "classify still hands the data types Chrome and Firefox download to external software" {
    // blink mime_util.cc kUnsupportedTextTypes = Gecko nsContentUtils.cpp
    // IsNonPlainTextType, plus text/xsl (Gecko's list).
    const blocked = [_][]const u8{
        "text/calendar", "text/x-calendar",             "text/x-vcalendar",                 "text/vcalendar",
        "text/vcard",    "text/x-vcard",                "text/directory",                   "text/ldif",
        "text/qif",      "text/x-qif",                  "text/x-csv",                       "text/x-vcf",
        "text/rtf",      "text/comma-separated-values", "text/csv",                         "text/tab-separated-values",
        "text/tsv",      "text/ofx",                    "text/vnd.sun.j2me.app-descriptor", "text/x-ms-iqy",
        "text/x-ms-odc", "text/x-ms-rqy",               "text/x-ms-contact",                "text/xsl",
    };
    try std.testing.expectEqual(@as(usize, 24), blocked.len);
    for (blocked) |type_essence| {
        std.testing.expectEqual(DocumentClass.external, classify(type_essence)) catch |err| {
            std.debug.print("{s} was not handed off\n", .{type_essence});
            return err;
        };
    }
}

test "classify leaves everything else to external software" {
    try std.testing.expectEqual(DocumentClass.external, classify("application/octet-stream"));
    try std.testing.expectEqual(DocumentClass.external, classify("application/zip"));
    // An empty or absent Content-Type is the caller's problem, not a document
    // class: callers substitute a computed type before classifying.
    try std.testing.expectEqual(DocumentClass.external, classify(""));
}

test "classify recognises multipart/x-mixed-replace" {
    try std.testing.expectEqual(DocumentClass.multipart, classify("multipart/x-mixed-replace"));
}

test "mediaHostElement follows the table in loading a media document" {
    try std.testing.expectEqual(MediaHostElement.img, mediaHostElement("image/png"));
    try std.testing.expectEqual(MediaHostElement.video, mediaHostElement("video/webm"));
    try std.testing.expectEqual(MediaHostElement.audio, mediaHostElement("audio/ogg"));
    try std.testing.expectEqualStrings("img", MediaHostElement.img.tagName());
    try std.testing.expectEqualStrings("video", MediaHostElement.video.tagName());
    try std.testing.expectEqualStrings("audio", MediaHostElement.audio.tagName());
}
