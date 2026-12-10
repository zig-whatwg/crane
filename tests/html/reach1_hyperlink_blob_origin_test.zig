//! A hyperlink's url keeps the origin of its blob URL entry (GitHub #251).
//!
//! HTML "set the url" encoding-parses the href with the URL parser, which
//! sets the URL's blob URL entry (URL Standard 4.4 step 4); the URL's origin
//! is then that entry's environment's origin (URL Standard "origin", blob
//! step 1) - the creator's, even an opaque one, and still after the URL is
//! revoked. Crane keeps the origin alone (never the Blob) in the element's
//! rare block from "set the url" until its url changes or the element goes.
//! A URL object and a string are basic-parsed: no entry, a new opaque origin.
//!
//! The page is an opaque-origin document (about:blank loaded from HTML), so
//! every blob URL here is "blob:null/<uuid>" and only the entry carries the
//! creator's identity.
const std = @import("std");
const runtime = @import("runtime");
const dom = @import("dom");
const engine = @import("engine");
const h = @import("refcount_holders_helpers.zig");
const OriginRecord = dom.origin_record.OriginRecord;

fn expectScript(page: h.Page, source: []const u8) !void {
    const held = try page.browser.evaluateScript(source);
    defer held.release();
    if (!engine.toBoolean(page.browser.getRealm().?, held.borrow())) {
        std.debug.print("expected true: {s}\n", .{source});
        return error.TestExpectedTrue;
    }
}

fn object(page: h.Page, source: []const u8) !*runtime.Instance {
    const held = try page.browser.evaluateScript(source);
    defer held.release();
    return engine.convertToPlatformObject(page.browser.getRealm().?, held.borrow()) orelse error.NotAnObject;
}

const setup =
    \\globalThis.svgNS = 'http://www.w3.org/2000/svg';
    \\globalThis.creator = Origin.from(self);
    \\globalThis.blobURL = URL.createObjectURL(new Blob(['opaque creator']));
    \\globalThis.same = value => creator.isSameOrigin(Origin.from(value));
;

fn revokedHyperlinks() !void {
    const page = try h.Page.open();
    defer page.close();
    try page.run(setup);
    try page.run(
        \\globalThis.a = document.createElement('a'); a.href = blobURL;
        \\globalThis.area = document.createElement('area'); area.href = blobURL;
        \\globalThis.svgA = document.createElementNS(svgNS, 'a'); svgA.setAttribute('href', blobURL);
        \\globalThis.xlinkA = document.createElementNS(svgNS, 'a');
        \\xlinkA.setAttributeNS('http://www.w3.org/1999/xlink', 'xlink:href', blobURL);
        \\globalThis.parsed = document.createElement('div');
        \\parsed.innerHTML = '<a href="' + blobURL + '">parsed</a><area href="' + blobURL + '">';
        \\globalThis.cloned = a.cloneNode();
    );
    try expectScript(page, "creator.opaque && blobURL.startsWith('blob:null/')");
    // Before the revoke: the entry's environment's origin, the creator's.
    try expectScript(page, "same(a) && same(area) && same(svgA) && same(xlinkA)");
    try expectScript(page, "same(parsed.firstChild) && same(parsed.lastChild) && same(cloned)");
    try page.run("URL.revokeObjectURL(blobURL);");
    // After it: each url kept its entry, so its origin is still the creator's.
    try expectScript(page, "same(a) && same(area) && same(svgA) && same(xlinkA)");
    try expectScript(page, "same(parsed.firstChild) && same(parsed.lastChild) && same(cloned)");
    // An element whose url is set after the revoke has no entry: a new
    // opaque origin, another on each extraction.
    try page.run("globalThis.late = document.createElement('a'); late.href = blobURL;");
    try expectScript(page, "!same(late) && Origin.from(late).opaque && !Origin.from(late).isSameOrigin(Origin.from(late))");
}

test "a hyperlink's blob URL keeps its creator's opaque origin after the URL is revoked" {
    try h.onFreshThread(revokedHyperlinks);
}

fn basicParsed() !void {
    const page = try h.Page.open();
    defer page.close();
    try page.run(setup);
    // URL Standard: the API URL parser and HTML's Origin.from(string) run the
    // BASIC URL parser, which sets no blob URL entry: "blob:null/<uuid>"'s
    // path does not parse, so its origin is a new opaque origin.
    try expectScript(page, "!same(new URL(blobURL)) && !same(blobURL) && Origin.from(new URL(blobURL)).opaque && Origin.from(blobURL).opaque");
}

test "a URL object and a string of a live blob URL extract a new opaque origin" {
    try h.onFreshThread(basicParsed);
}

fn hrefChanges() !void {
    const page = try h.Page.open();
    defer page.close();
    try page.run(setup);
    // Each change of the href is "set the url": the captured origin goes
    // with the url that had it. The page's leak-checking allocator fails the
    // test if a replaced capture is not released.
    try page.run(
        \\globalThis.a = document.createElement('a');
        \\a.href = blobURL;
        \\globalThis.kept = Origin.from(a);
        \\a.href = 'https://example.com/';
        \\globalThis.tupleAfter = Origin.from(a);
        \\a.href = blobURL;
        \\globalThis.second = URL.createObjectURL(new Blob(['second']));
        \\a.setAttribute('href', second);
        \\a.removeAttribute('href');
        \\a.href = blobURL;
        \\URL.revokeObjectURL(blobURL);
    );
    try expectScript(page, "creator.isSameOrigin(kept) && !tupleAfter.opaque && same(a)");
    // Changed after the revoke: the new url has no entry.
    try page.run("a.href = blobURL + '#later';");
    try expectScript(page, "!same(a) && Origin.from(a).opaque");
}

test "a hyperlink's captured origin is released each time its href changes" {
    try h.onFreshThread(hrefChanges);
}

fn collected() !void {
    const page = try h.Page.open();
    defer page.close();
    try page.run(setup);
    try page.run(
        \\globalThis.a = document.createElement('a');
        \\a.href = blobURL;
        \\URL.revokeObjectURL(blobURL);
    );
    // The url's origin, as the extraction steps give it: one reference of
    // ours beside the element's.
    const anchor = try object(page, "a");
    const record: *OriginRecord = (try dom.extract_origin.extract(anchor)) orelse return error.NoOrigin;
    var ours = true;
    defer if (ours) record.release();
    try std.testing.expect(record.isOpaque());
    try std.testing.expectEqual(@as(u32, 2), record.refs);
    // Dropped and collected, the element releases its capture at its
    // teardown (freed in slices from the event loop).
    try page.run("a = null;");
    var turns: usize = 0;
    while (record.refs != 1 and turns < 20) : (turns += 1) try page.collect();
    try std.testing.expectEqual(@as(u32, 1), record.refs);
    ours = false;
    record.release();
}

test "a collected hyperlink releases its captured origin at its teardown" {
    try h.onFreshThread(collected);
}
