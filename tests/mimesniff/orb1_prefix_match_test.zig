//! The image, audio-or-video and font type pattern matching algorithms on a
//! PREFIX of the bytes they will be given (lane orb1, GitHub #569): ORB's
//! first bytes (whatwg/fetch#1755, "obtain a copy of the first bytes of
//! response") wait for 8096 bytes or the body's end, and a body that trickles
//! never gets there (web-platform-tests/wpt#66863). Each twin answers what
//! more bytes cannot change - a match, or no match - or that it needs more.
//!
//! The property pinned here: for every prefix of every sequence, a twin's
//! match is the algorithm's own answer on the whole sequence (the same MIME
//! type), and its no-match is the algorithm finding none - for the sequence
//! and for other continuations of the same prefix.
const std = @import("std");
const testing = std.testing;
const mimesniff = @import("mimesniff");
const pm = mimesniff.pattern_matching;
const MimeType = mimesniff.MimeType;

/// ORB's first-bytes limit: the most a twin's sequence will hold.
const limit: usize = 8096;

const Algorithm = enum { image, audio_video, font };

fn exact(algorithm: Algorithm, bytes: []const u8) ?MimeType {
    return switch (algorithm) {
        .image => pm.matchImageTypePattern(bytes),
        .audio_video => pm.matchAudioOrVideoTypePattern(bytes),
        .font => pm.matchFontTypePattern(bytes),
    };
}

fn twin(algorithm: Algorithm, prefix: []const u8) pm.PrefixMatch {
    return switch (algorithm) {
        .image => pm.matchImageTypePatternPrefix(prefix, limit),
        .audio_video => pm.matchAudioOrVideoTypePatternPrefix(prefix, limit),
        .font => pm.matchFontTypePatternPrefix(prefix, limit),
    };
}

fn sameType(a: MimeType, b: MimeType) bool {
    return std.mem.eql(u16, a.type, b.type) and std.mem.eql(u16, a.subtype, b.subtype);
}

/// Every prefix of `sequence` (shorter than the limit), against the whole
/// sequence and against the prefix followed by each of `tails`.
fn expectSound(algorithm: Algorithm, sequence: []const u8, tails: []const []const u8) !void {
    var buffer: std.ArrayListUnmanaged(u8) = .empty;
    defer buffer.deinit(testing.allocator);
    const whole = sequence[0..@min(sequence.len, limit)];
    const whole_answer = exact(algorithm, whole);
    var n: usize = 0;
    while (n < whole.len) : (n += 1) {
        const prefix = whole[0..n];
        const said = twin(algorithm, prefix);
        if (said == .need_more) continue;
        // Against the sequence itself.
        try expectAgrees(algorithm, said, whole_answer, sequence, n);
        // Against other continuations of the same prefix.
        for (tails) |tail| {
            buffer.clearRetainingCapacity();
            try buffer.appendSlice(testing.allocator, prefix);
            try buffer.appendSlice(testing.allocator, tail);
            const other = buffer.items[0..@min(buffer.items.len, limit)];
            try expectAgrees(algorithm, said, exact(algorithm, other), other, n);
        }
    }
}

fn expectAgrees(algorithm: Algorithm, said: pm.PrefixMatch, answer: ?MimeType, sequence: []const u8, n: usize) !void {
    const ok = switch (said) {
        .need_more => true,
        .no_match => answer == null,
        .match => |m| answer != null and sameType(m, answer.?),
    };
    if (!ok) {
        std.debug.print("{s}: the twin said {s} at {d} bytes of {any}, the algorithm {s}\n", .{
            @tagName(algorithm),                           @tagName(said), n, sequence[0..@min(sequence.len, 48)],
            if (answer == null) "no match" else "a match",
        });
        return error.TestUnexpectedResult;
    }
}

/// A deterministic run of bytes.
fn noise(buffer: []u8, seed: u64) []u8 {
    var prng = std.Random.DefaultPrng.init(seed);
    prng.random().bytes(buffer);
    return buffer;
}

/// The signature of each pattern of a table, with `after` behind it.
fn tableSignatures(comptime patterns: []const pm.Pattern, after: []const u8, out: *std.ArrayListUnmanaged([]u8)) !void {
    for (patterns) |pattern| {
        const bytes = try testing.allocator.alloc(u8, pattern.pattern.len + after.len);
        for (pattern.pattern, pattern.mask, 0..) |p, m, i| bytes[i] = if (m == 0) 0x41 else p;
        @memcpy(bytes[pattern.pattern.len..], after);
        try out.append(testing.allocator, bytes);
    }
}

fn freeAll(list: *std.ArrayListUnmanaged([]u8)) void {
    for (list.items) |bytes| testing.allocator.free(bytes);
    list.deinit(testing.allocator);
}

/// An MP4 ftyp box of `size` bytes declaring `size_field`, its major brand
/// and its compatible brands, then `after`.
fn mp4Box(size_field: u32, size: usize, major: *const [4]u8, compatible: []const *const [4]u8, after: []const u8) ![]u8 {
    const bytes = try testing.allocator.alloc(u8, size + after.len);
    @memset(bytes, 0);
    std.mem.writeInt(u32, bytes[0..4], size_field, .big);
    @memcpy(bytes[4..8], "ftyp");
    @memcpy(bytes[8..12], major);
    var at: usize = 16;
    for (compatible) |brand| {
        if (at + 4 > size) break;
        @memcpy(bytes[at..][0..4], brand);
        at += 4;
    }
    @memcpy(bytes[size..], after);
    return bytes;
}

/// Two MPEG-1 Layer III frames (128 kbit/s, 44.1 kHz: 417 bytes each) - or
/// one, and then `second`.
fn mp3Frames(second: *const [4]u8, after: []const u8) ![]u8 {
    const frame = 417;
    const bytes = try testing.allocator.alloc(u8, frame + 4 + after.len);
    @memset(bytes, 0x55);
    @memcpy(bytes[0..4], "\xff\xfb\x90\x64");
    @memcpy(bytes[frame..][0..4], second);
    @memcpy(bytes[frame + 4 ..], after);
    return bytes;
}

test "orb1 prefix twins: a match on a prefix is the algorithm's answer, and no match stays none - every prefix of every signature" {
    var noise_buffer: [600]u8 = undefined;
    var zeros: [600]u8 = undefined;
    @memset(&zeros, 0);
    var ones: [600]u8 = undefined;
    @memset(&ones, 0xff);
    const tails = [_][]const u8{ "", &zeros, &ones, noise(&noise_buffer, 0x0f0b1) };

    var sequences: std.ArrayListUnmanaged([]u8) = .empty;
    defer freeAll(&sequences);
    try tableSignatures(&pm.IMAGE_PATTERNS, "\x00\x01\x02\x03", &sequences);
    try tableSignatures(&pm.AUDIO_VIDEO_PATTERNS, "\x00\x01\x02\x03", &sequences);
    try tableSignatures(&pm.FONT_PATTERNS, "\x00\x01\x02\x03", &sequences);
    // A signature that goes wrong at its last byte.
    for (pm.IMAGE_PATTERNS) |pattern| {
        const bytes = try testing.allocator.alloc(u8, pattern.pattern.len);
        for (pattern.pattern, pattern.mask, 0..) |p, m, i| bytes[i] = if (m == 0) 0x41 else p;
        bytes[bytes.len - 1] ^= 0x01;
        try sequences.append(testing.allocator, bytes);
    }
    // MP4: an mp4 major brand, an mp4 compatible brand deep in the box, no
    // mp4 brand, a box size that is not a multiple of 4, one bigger than the
    // bytes, one bigger than the limit.
    try sequences.append(testing.allocator, try mp4Box(24, 24, "mp42", &.{"isom"}, "\x00\x00\x00\x08free"));
    try sequences.append(testing.allocator, try mp4Box(40, 40, "isom", &.{ "iso2", "avc1", "dash", "mp41" }, "\x00\x00"));
    try sequences.append(testing.allocator, try mp4Box(32, 32, "qt  ", &.{ "qt  ", "isom" }, "\x00\x00\x00\x00"));
    try sequences.append(testing.allocator, try mp4Box(30, 32, "isom", &.{"mp41"}, "\x00\x00"));
    try sequences.append(testing.allocator, try mp4Box(64, 32, "isom", &.{"mp41"}, ""));
    try sequences.append(testing.allocator, try mp4Box(9000, 32, "isom", &.{"mp41"}, "\x00\x00"));
    try sequences.append(testing.allocator, try mp4Box(12, 12, "mp4x", &.{}, "\x00\x00\x00\x00"));
    // WebM: an EBML header whose DocType is webm, and one whose is not.
    try sequences.append(testing.allocator, try testing.allocator.dupe(u8, "\x1a\x45\xdf\xa3\x9f\x42\x86\x81\x01\x42\xf7\x81\x01\x42\xf2\x81\x04\x42\xf3\x81\x08\x42\x82\x84webm\x42\x87\x81\x02"));
    try sequences.append(testing.allocator, try testing.allocator.dupe(u8, "\x1a\x45\xdf\xa3\x9f\x42\x86\x81\x01\x42\xf7\x81\x01\x42\xf2\x81\x04\x42\xf3\x81\x08\x42\x82\x88matroska\x42\x87\x81\x02"));
    try sequences.append(testing.allocator, try testing.allocator.dupe(u8, "\x1a\x45\xdf\xa3" ++ @as([70]u8, @splat(0))));
    // MP3 without ID3: two frames; a second header that is wrong; a first
    // frame whose second header is past the bytes.
    try sequences.append(testing.allocator, try mp3Frames("\xff\xfb\x90\x64", "\x00\x00\x00\x00"));
    try sequences.append(testing.allocator, try mp3Frames("\xff\x00\x90\x64", "\x00\x00\x00\x00"));
    try sequences.append(testing.allocator, try mp3Frames("\xff\xfb\x90\x64", ""));
    // Text, markup and noise.
    try sequences.append(testing.allocator, try testing.allocator.dupe(u8, &@as([300]u8, @splat('.'))));
    try sequences.append(testing.allocator, try testing.allocator.dupe(u8, "<!DOCTYPE html><html><body>secret</body></html>"));
    try sequences.append(testing.allocator, try testing.allocator.dupe(u8, "{\"a\": [1, 2, 3]}"));
    try sequences.append(testing.allocator, try testing.allocator.dupe(u8, "var a = 1; function f() { return a; }"));
    var more_noise: [300]u8 = undefined;
    try sequences.append(testing.allocator, try testing.allocator.dupe(u8, noise(&more_noise, 0x0f0b2)));

    for (sequences.items) |sequence| {
        try expectSound(.image, sequence, &tails);
        try expectSound(.audio_video, sequence, &tails);
        try expectSound(.font, sequence, &tails);
    }
}

test "orb1 prefix twins: text settles at its first bytes - dots are no image, audio or video by their fourth byte, and no font by the 36th" {
    const dots = "....";
    try testing.expectEqual(pm.PrefixMatch.no_match, pm.matchImageTypePatternPrefix(dots, limit));
    try testing.expectEqual(pm.PrefixMatch.no_match, pm.matchAudioOrVideoTypePatternPrefix(dots, limit));
    // Embedded OpenType's signature is 34 bytes of anything, then "LP": a
    // font is settled only once those two bytes are in.
    try testing.expectEqual(pm.PrefixMatch.need_more, pm.matchFontTypePatternPrefix(dots, limit));
    const dots_36: [36]u8 = @splat('.');
    try testing.expectEqual(pm.PrefixMatch.no_match, pm.matchFontTypePatternPrefix(&dots_36, limit));
    const markup = "<!DOCTYPE html><html><head><title>secret</title>";
    try testing.expectEqual(pm.PrefixMatch.no_match, pm.matchImageTypePatternPrefix(markup, limit));
    try testing.expectEqual(pm.PrefixMatch.no_match, pm.matchAudioOrVideoTypePatternPrefix(markup, limit));
    try testing.expectEqual(pm.PrefixMatch.no_match, pm.matchFontTypePatternPrefix(markup, limit));
}

test "orb1 prefix twins: nothing yet, or the start of a signature, needs more; a whole signature matches at once" {
    try testing.expectEqual(pm.PrefixMatch.need_more, pm.matchImageTypePatternPrefix("", limit));
    try testing.expectEqual(pm.PrefixMatch.need_more, pm.matchAudioOrVideoTypePatternPrefix("", limit));
    try testing.expectEqual(pm.PrefixMatch.need_more, pm.matchFontTypePatternPrefix("", limit));
    try testing.expectEqual(pm.PrefixMatch.need_more, pm.matchImageTypePatternPrefix("\x89PN", limit));
    const png = pm.matchImageTypePatternPrefix("\x89PNG\r\n\x1a\n", limit);
    try testing.expect(png == .match);
    try testing.expect(sameType(png.match, pm.matchImageTypePattern("\x89PNG\r\n\x1a\n").?));
    // ID3 is an audio signature of three bytes.
    try testing.expect(pm.matchAudioOrVideoTypePatternPrefix("ID3", limit) == .match);
}

test "orb1 prefix twins: what the limit rules out is settled - an MP4 box or an MP3 frame longer than the bytes can ever be" {
    // A box declaring more than the limit can never be read whole: settled
    // at its size field.
    try testing.expectEqual(pm.PrefixMatch.no_match, pm.matchAudioOrVideoTypePatternPrefix("\x00\x00\x30\x00ftyp", limit));
    try testing.expectEqual(pm.PrefixMatch.need_more, pm.matchAudioOrVideoTypePatternPrefix("\x00\x00\x00\x20ftypis", limit));
    // An MPEG-1 Layer III header of a 417-byte frame: the second header is
    // past a 400-byte limit.
    try testing.expectEqual(pm.PrefixMatch.no_match, pm.matchAudioOrVideoTypePatternPrefix("\xff\xfb\x90\x64", 400));
    try testing.expectEqual(pm.PrefixMatch.need_more, pm.matchAudioOrVideoTypePatternPrefix("\xff\xfb\x90\x64", limit));
}
