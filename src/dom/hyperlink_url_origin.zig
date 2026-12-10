//! A hyperlink's url keeps the origin of its blob URL entry (GitHub #251).
//!
//! HTML "set the url" (HTMLHyperlinkElementUtils, which HTML's a and area
//! and SVG's a include) encoding-parses the href attribute with the URL
//! PARSER, and the URL parser sets the URL's blob URL entry (URL Standard
//! 4.4, "URL parser" step 4: "resolving the blob URL"). The url's origin is
//! then the entry's environment's origin (URL Standard "origin", blob
//! step 1) - the creator's, an opaque one included - and the url keeps the
//! entry after the URL is revoked: "reinitialize url" step 1 leaves a blob
//! URL with an opaque path as it was, and nothing else resets it until the
//! href changes.
//!
//! Crane parses a hyperlink's url afresh on every access, so it keeps the
//! one thing of the entry that a fresh parse cannot recover: its
//! environment's origin, with an opaque origin's identity imported
//! (`OriginRecord.importOpaqueNonce`) - never the Blob, whose bytes the url
//! never reads (following the hyperlink parses its href again). It lives in
//! the element's rare block (`node_rare_data.Field.hyperlink_url_origin`):
//! a reference of the element's own, taken by "set the url" and released
//! when the url changes (the next "set the url") and at the element's
//! teardown (node_rare_data's `releaseField`) - the hold and the step that
//! ends it, as every browser hold Crane copies needs (lesson: a browser's
//! strong hold comes with the step that ends it).
//!
//! GOLDEN RULE 2 ([ruling reach1-2], 2026-12-10): Chrome 157 and Safari 27
//! do not keep the entry. They look a live blob URL up in a store when its
//! origin is extracted - for an Origin.from of a string, a URL object and a
//! link alike - and give a new opaque origin to all three once the URL is
//! revoked (tmp/reach1/probe, 2026-12-10; Blink's BlobURLNullOriginMap,
//! platform/blob/blob_url_null_origin_map.h, consulted by
//! SecurityOrigin::CreateWithReferenceOrigin). Firefox ships no Origin
//! interface. Crane keeps the spec, under the 2026-12-02 rule (Crane follows
//! the spec and no browser rejects it): the entry model is whatwg/url#371
//! (merged 2019-01-14), written by a Chrome engineer to replace the store
//! lookup whatwg/url#127 described; Mozilla bug 1282504, to return to the
//! store, was closed INVALID (2022-01-03); whatwg/html#11846 (2025-12-04) and
//! whatwg/url#892 (2026-01-13) define Origin.from with the basic URL parser
//! for strings and URL objects. No upstream WPT pins either answer
//! (wpt.fyi aligned stable 4b24294e92: html/browsers/origin/api/
//! origin-from-hyperlinkelementutils.window.html Chrome 159 104/129,
//! Safari 27.2 104/129, Firefox 162 0/129 - no blob URL in a store there;
//! origin-from-string and origin-from-url 27/27, 27/27, 0/27); Crane's own
//! crane/og-origin-opaque-blob.html does.
const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const rare_data = @import("node_rare_data.zig");
const origin_record = @import("origin_record.zig");
const OriginRecord = origin_record.OriginRecord;
const encoding_parse = @import("encoding_parse.zig");
const extract_origin = @import("extract_origin.zig");
const global_settings = @import("global_settings.zig");
const document_internals = @import("document_internals.zig");

/// HTML "set the url", for what Crane keeps of the url: `href` is the
/// element's href content attribute's value after a change, null when it is
/// absent. The element's previous capture is released first (step 1, "set
/// this element's url to null"); a new one is taken when the url is a blob
/// URL the store still has. Attribute change steps return nothing: a failed
/// allocation leaves no capture, the answer a revoked URL gives.
pub fn setTheUrl(element: *runtime.Instance, href: ?[]const u8) void {
    const access = rare_data.access(element) orelse return;
    // 1. Set this element's url to null.
    if (rare_data.get(access.holder.*, .hyperlink_url_origin)) |old| {
        rare_data.clear(access.holder, .hyperlink_url_origin);
        old.release();
    }
    // 2. If this element's href content attribute is absent, then return.
    const value = href orelse return;
    // Only a blob URL has a blob URL entry. The URL parser can make one of
    // nothing but a "blob:" scheme or a fragment against a blob base URL
    // (any other relative URL against a base with an opaque path fails), so
    // every other href is answered without parsing it.
    if (!mayNameBlobURL(element, value)) return;
    // 3. Let url be the result of encoding-parsing a URL given this element's
    // href content attribute's value, relative to this element's node
    // document.
    const allocator = element.ctx.allocator;
    const url = (encoding_parse.encodingParseAndSerialize(element, value) catch return) orelse return;
    defer allocator.free(url);
    // 4. If url is not failure, then set this element's url to url - whose
    // blob URL entry the URL parser resolved: a reference of the store's
    // entry, held here only long enough to read its environment's origin.
    if (!std.ascii.startsWithIgnoreCase(url, "blob:")) return;
    const entry = global_settings.captureBlobURL(element.ctx, url) orelse return;
    defer entry.release();
    const record = OriginRecord.create(allocator, entry.origin) catch return;
    if (record.isOpaque()) if (entry.origin_nonce) |nonce| record.importOpaqueNonce(nonce);
    rare_data.put(rare_data.contextOf(element), access.holder, .hyperlink_url_origin, record) catch record.release();
}

/// The hyperlink "extract an origin" steps, given the href the element's url
/// comes from (null: absent). OWNED by the caller.
/// 1. If this's url is null, then return null.
/// 2. Return this's url's origin: the captured entry's environment's origin
///    for a blob URL that had an entry, else the URL Standard's (a new opaque
///    origin for every other opaque one).
pub fn extract(element: *runtime.Instance, href: ?[]const u8) !?*OriginRecord {
    const value = href orelse return null;
    const allocator = element.ctx.allocator;
    const url = (try encoding_parse.encodingParseAndSerialize(element, value)) orelse return null;
    defer allocator.free(url);
    if (std.ascii.startsWithIgnoreCase(url, "blob:")) {
        if (rare_data.get(rare_data.of(element), .hyperlink_url_origin)) |captured| return captured.retain();
    }
    return extract_origin.ownedRecordForUrl(allocator, url);
}

/// Whether `href` can parse to a blob URL: after what the URL parser strips
/// (leading C0 controls and spaces, every ASCII tab or newline), it starts
/// with "blob:" in any case, or it is a fragment and the element's node
/// document's base URL is a blob URL.
fn mayNameBlobURL(element: *runtime.Instance, href: []const u8) bool {
    return switch (blobCandidate(href)) {
        .no => false,
        .blob => true,
        .fragment => baseIsBlob(element),
    };
}

const Candidate = enum { no, blob, fragment };

/// What `href` can parse to, read from its start alone.
fn blobCandidate(href: []const u8) Candidate {
    var i: usize = 0;
    while (i < href.len and href[i] <= 0x20) i += 1;
    const scheme = "blob:";
    var matched: usize = 0;
    while (i < href.len and matched < scheme.len) : (i += 1) {
        const c = href[i];
        if (c == '\t' or c == '\n' or c == '\r') continue;
        if (matched == 0 and c == '#') return .fragment;
        if (std.ascii.toLower(c) != scheme[matched]) return .no;
        matched += 1;
    }
    return if (matched == scheme.len) .blob else .no;
}

fn baseIsBlob(element: *runtime.Instance) bool {
    const document = (interfaces.Node.get_ownerDocument(element) catch null) orelse return false;
    const base = document_internals.documentBaseURL(document) orelse return false;
    return std.ascii.startsWithIgnoreCase(base, "blob:");
}

test "blobCandidate strips what the URL parser strips before the scheme" {
    try std.testing.expectEqual(Candidate.blob, blobCandidate("blob:null/1"));
    try std.testing.expectEqual(Candidate.blob, blobCandidate("  BLOB:https://a/1"));
    try std.testing.expectEqual(Candidate.blob, blobCandidate("\x01b\tl\no\rb:x"));
    try std.testing.expectEqual(Candidate.fragment, blobCandidate(" #top"));
    try std.testing.expectEqual(Candidate.no, blobCandidate("https://a/"));
    try std.testing.expectEqual(Candidate.no, blobCandidate("blo"));
    try std.testing.expectEqual(Candidate.no, blobCandidate("page.html"));
    try std.testing.expectEqual(Candidate.no, blobCandidate(""));
}
