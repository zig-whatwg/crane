//! T1 text metrics (tmp/plans/geo-design.md section 4): a run's advance is
//! the sum of per-character advances from a table per font face, scaled by
//! the font size, plus letter-spacing and word-spacing. No font data is read
//! at run time and no shaping is done (no kerning, ligatures or combining):
//! T2 (geo5) reads the first available font's own advances instead.
//!
//! The faces are the ones Chrome for Testing on Linux lands on for its
//! default families - its font preferences name Times New Roman (standard
//! and serif), Arial (sans-serif) and the fontconfig alias Monospace, which
//! fontconfig resolves to Liberation Serif, Liberation Sans and DejaVu Sans
//! Mono on the pool's hosts (fc-match, 2026-12-15) - and the faces those
//! hosts answer for a few common named families. The tables are each face's
//! advance widths (hmtx through the Windows Unicode cmap) for U+0020..U+00FF
//! and its hhea ascender, descender and line gap, in units of 1/2048 em,
//! read from the font files (Liberation fonts 2.x: SIL Open Font License
//! 1.1; DejaVu fonts: the Bitstream Vera license) with a script kept in no
//! commit (tmp/geo2/font_metrics.py) - numbers, not font data. `Ahem` is
//! exact: every glyph 1 em, ascent 0.8 em, descent 0.2 em (WPT's own test
//! font), so a page set in it measures with no font error at all.
//!
//! Line height `normal` is Blink's FontMetrics::LineSpacing: the rounded
//! ascent plus the rounded descent plus the rounded line gap
//! (third_party/blink/renderer/platform/fonts/simple_font_data.cc,
//! SimpleFontData::PlatformInit, read for the rule; no code taken). A 16px
//! paragraph in Liberation Serif is 14 + 3 + 1 = 18 px high, as Chrome
//! measured it in the harness's baseline.

const std = @import("std");
const platform = @import("platform");

pub const units_per_em: f64 = 2048;

/// A face's metrics: hhea's ascender, descender (positive) and line gap,
/// and the advances of U+0020..U+00FF, all in 1/2048 em.
pub const Face = struct {
    ascent: u16,
    descent: u16,
    line_gap: u16,
    advances: [224]u16,
    /// Every glyph is 1 em wide (Ahem).
    square: bool = false,
};

/// A face at a size: what a run is measured with.
pub const Font = struct {
    face: *const Face,
    size: f64,
    letter_spacing: f64 = 0,
    word_spacing: f64 = 0,

    /// The face for `style`'s family list, weight and size (the family list
    /// is LayoutStyle.font_family: its names, lowercased, comma-separated):
    /// the first name a table knows, else the generic family.
    pub fn of(style: *const platform.LayoutStyle) Font {
        return .{
            .face = faceFor(style.family(), style.font_generic, style.font_weight >= 600),
            .size = style.font_size,
            .letter_spacing = style.letter_spacing,
            .word_spacing = style.word_spacing,
        };
    }

    pub fn ascent(self: Font) f64 {
        return @round(@as(f64, @floatFromInt(self.face.ascent)) * self.size / units_per_em);
    }

    pub fn descent(self: Font) f64 {
        return @round(@as(f64, @floatFromInt(self.face.descent)) * self.size / units_per_em);
    }

    /// The x-height (CSS Values 4's ex): Ahem's is 0.8 em; the tables
    /// carry no OS/2 sxHeight, so any other face's is taken as 0.5 em, the
    /// figure CSS Values 4 allows where it cannot be read
    /// (APPROXIMATION).
    pub fn xHeight(self: Font) f64 {
        return self.size * (if (self.face.square) @as(f64, 0.8) else 0.5);
    }

    /// `line-height: normal` (Blink's LineSpacing: each part rounded).
    pub fn normalLineHeight(self: Font) f64 {
        const gap = @round(@as(f64, @floatFromInt(self.face.line_gap)) * self.size / units_per_em);
        return self.ascent() + self.descent() + gap;
    }

    /// The advance of one code point, before letter- and word-spacing.
    pub fn advance(self: Font, cp: u21) f64 {
        return @as(f64, @floatFromInt(unitsOf(self.face, cp))) * self.size / units_per_em;
    }

    /// The width of `text` (UTF-8): its code points' advances, with
    /// letter-spacing after each and word-spacing after each space (CSS Text
    /// 3 8.1, 8.2). Bytes that are not UTF-8 count one replacement each.
    pub fn width(self: Font, text: []const u8) f64 {
        var total: f64 = 0;
        var i: usize = 0;
        while (i < text.len) {
            const len = std.unicode.utf8ByteSequenceLength(text[i]) catch 1;
            const cp: u21 = if (i + len <= text.len) (std.unicode.utf8Decode(text[i .. i + len]) catch 0xFFFD) else 0xFFFD;
            i += if (i + len <= text.len) len else 1;
            total += self.advance(cp) + self.letter_spacing;
            if (cp == ' ' or cp == 0xA0) total += self.word_spacing;
        }
        return total;
    }
};

fn unitsOf(face: *const Face, cp: u21) u16 {
    if (face.square) return if (isZeroWidth(cp)) 0 else 2048;
    if (cp >= 0x20 and cp <= 0xFF) return face.advances[cp - 0x20];
    if (isZeroWidth(cp)) return 0;
    if (isWide(cp)) return 2048;
    // Anything else: the face's lowercase 'n', a typical letter.
    return face.advances['n' - 0x20];
}

/// Combining marks and format characters advance nothing.
fn isZeroWidth(cp: u21) bool {
    return (cp >= 0x0300 and cp <= 0x036F) or cp == 0x200B or cp == 0x200C or cp == 0x200D or cp == 0xFEFF or (cp >= 0xFE00 and cp <= 0xFE0F);
}

/// CJK and full-width forms (East Asian Wide/Fullwidth's main blocks): 1 em.
fn isWide(cp: u21) bool {
    return (cp >= 0x1100 and cp <= 0x115F) or (cp >= 0x2E80 and cp <= 0xA4CF) or (cp >= 0xAC00 and cp <= 0xD7A3) or
        (cp >= 0xF900 and cp <= 0xFAFF) or (cp >= 0xFE30 and cp <= 0xFE4F) or (cp >= 0xFF00 and cp <= 0xFF60) or
        (cp >= 0xFFE0 and cp <= 0xFFE6) or (cp >= 0x1F300 and cp <= 0x1FAFF) or (cp >= 0x20000 and cp <= 0x3FFFD);
}

/// The face Chrome on Linux would use: the first family in `families` a
/// table knows, else `generic`'s default, else Times New Roman's.
pub fn faceFor(families: []const u8, generic: platform.LayoutGenericFamily, bold: bool) *const Face {
    var it = std.mem.splitScalar(u8, families, ',');
    while (it.next()) |raw| {
        const name = std.mem.trim(u8, raw, " \"'");
        if (named(name, bold)) |face| return face;
    }
    return switch (generic) {
        .sans_serif, .ui_sans_serif, .system_ui, .ui_rounded => if (bold) &liberation_sans_bold else &liberation_sans,
        .monospace, .ui_monospace => &dejavu_sans_mono,
        .cursive, .fantasy, .emoji, .fangsong => if (bold) &dejavu_sans_bold else &dejavu_sans,
        .none, .serif, .ui_serif, .math => if (bold) &liberation_serif_bold else &liberation_serif,
    };
}

fn named(name: []const u8, bold: bool) ?*const Face {
    const Entry = struct { []const u8, *const Face, *const Face };
    const table = [_]Entry{
        .{ "ahem", &ahem, &ahem },
        .{ "times new roman", &liberation_serif, &liberation_serif_bold },
        .{ "times", &liberation_serif, &liberation_serif_bold },
        .{ "liberation serif", &liberation_serif, &liberation_serif_bold },
        .{ "arial", &liberation_sans, &liberation_sans_bold },
        .{ "helvetica", &liberation_sans, &liberation_sans_bold },
        .{ "liberation sans", &liberation_sans, &liberation_sans_bold },
        .{ "courier new", &liberation_mono, &liberation_mono },
        .{ "courier", &liberation_mono, &liberation_mono },
        .{ "liberation mono", &liberation_mono, &liberation_mono },
        .{ "dejavu serif", &dejavu_serif, &dejavu_serif_bold },
        .{ "dejavu sans", &dejavu_sans, &dejavu_sans_bold },
        .{ "dejavu sans mono", &dejavu_sans_mono, &dejavu_sans_mono },
        .{ "verdana", &dejavu_sans, &dejavu_sans_bold },
    };
    for (table) |entry| {
        if (std.ascii.eqlIgnoreCase(entry[0], name)) return if (bold) entry[2] else entry[1];
    }
    return null;
}

/// WPT's Ahem (tests/wpt/fonts/Ahem.ttf): every glyph a 1 em square,
/// ascent 0.8 em, descent 0.2 em, no line gap.
pub const ahem: Face = .{ .ascent = 1638, .descent = 410, .line_gap = 0, .advances = @splat(2048), .square = true };

pub const liberation_serif: Face = .{
    .ascent = 1825,
    .descent = 443,
    .line_gap = 87,
    .advances = .{
        512,  682,  836,  1024, 1024, 1706, 1593, 369,  682,  682,  1024, 1155, 512,  682,  512,  569,
        1024, 1024, 1024, 1024, 1024, 1024, 1024, 1024, 1024, 1024, 569,  569,  1155, 1155, 1155, 909,
        1886, 1479, 1366, 1366, 1479, 1251, 1139, 1479, 1479, 682,  797,  1479, 1251, 1821, 1479, 1479,
        1139, 1479, 1366, 1139, 1251, 1479, 1479, 1933, 1479, 1479, 1251, 682,  569,  682,  961,  1024,
        682,  909,  1024, 909,  1024, 909,  682,  1024, 1024, 569,  569,  1024, 569,  1593, 1024, 1024,
        1024, 1024, 682,  797,  569,  1024, 1024, 1479, 1024, 1024, 909,  983,  410,  983,  1108, 0,
        0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,
        0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,
        512,  682,  1024, 1024, 1024, 1024, 410,  1024, 682,  1556, 565,  1024, 1155, 682,  1556, 1024,
        819,  1124, 614,  614,  682,  1180, 928,  682,  682,  614,  635,  1024, 1536, 1536, 1536, 909,
        1479, 1479, 1479, 1479, 1479, 1479, 1821, 1366, 1251, 1251, 1251, 1251, 682,  682,  682,  682,
        1479, 1479, 1479, 1479, 1479, 1479, 1479, 1155, 1479, 1479, 1479, 1479, 1479, 1479, 1139, 1024,
        909,  909,  909,  909,  909,  909,  1366, 909,  909,  909,  909,  909,  569,  569,  569,  569,
        1024, 1024, 1024, 1024, 1024, 1024, 1024, 1124, 1024, 1024, 1024, 1024, 1024, 1024, 1024, 1024,
    },
};

pub const liberation_serif_bold: Face = .{
    .ascent = 1825,
    .descent = 443,
    .line_gap = 87,
    .advances = .{
        512,  682,  1137, 1024, 1024, 2048, 1706, 569,  682,  682,  1024, 1167, 512,  682,  512,  569,
        1024, 1024, 1024, 1024, 1024, 1024, 1024, 1024, 1024, 1024, 682,  682,  1167, 1167, 1167, 1024,
        1905, 1479, 1366, 1479, 1479, 1366, 1251, 1593, 1593, 797,  1024, 1593, 1366, 1933, 1479, 1593,
        1251, 1593, 1479, 1139, 1366, 1479, 1479, 2048, 1479, 1479, 1366, 682,  569,  682,  1190, 1024,
        682,  1024, 1139, 909,  1139, 909,  682,  1024, 1139, 569,  682,  1139, 569,  1706, 1139, 1024,
        1139, 1139, 909,  797,  682,  1139, 1024, 1479, 1024, 1024, 909,  807,  451,  807,  1065, 0,
        0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,
        0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,
        512,  682,  1024, 1024, 1024, 1024, 451,  1024, 682,  1530, 614,  1024, 1167, 682,  1530, 1024,
        819,  1124, 614,  614,  682,  1180, 1106, 683,  682,  614,  676,  1024, 1536, 1536, 1536, 1024,
        1479, 1479, 1479, 1479, 1479, 1479, 2048, 1479, 1366, 1366, 1366, 1366, 797,  797,  797,  797,
        1479, 1479, 1593, 1593, 1593, 1593, 1593, 1167, 1593, 1479, 1479, 1479, 1479, 1479, 1251, 1139,
        1024, 1024, 1024, 1024, 1024, 1024, 1479, 909,  909,  909,  909,  909,  569,  569,  569,  569,
        1024, 1139, 1024, 1024, 1024, 1024, 1024, 1124, 1024, 1139, 1139, 1139, 1139, 1024, 1139, 1024,
    },
};

pub const liberation_sans: Face = .{
    .ascent = 1854,
    .descent = 434,
    .line_gap = 67,
    .advances = .{
        569,  569,  727,  1139, 1139, 1821, 1366, 391,  682,  682,  797,  1196, 569,  682,  569,  569,
        1139, 1139, 1139, 1139, 1139, 1139, 1139, 1139, 1139, 1139, 569,  569,  1196, 1196, 1196, 1139,
        2079, 1366, 1366, 1479, 1479, 1366, 1251, 1593, 1479, 569,  1024, 1366, 1139, 1706, 1479, 1593,
        1366, 1593, 1479, 1366, 1251, 1479, 1366, 1933, 1366, 1366, 1251, 569,  569,  569,  961,  1139,
        682,  1139, 1139, 1024, 1139, 1139, 569,  1139, 1139, 455,  455,  1024, 455,  1706, 1139, 1139,
        1139, 1139, 682,  1024, 569,  1139, 1024, 1479, 1024, 1024, 1024, 684,  532,  684,  1196, 0,
        0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,
        0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,
        569,  682,  1139, 1139, 1139, 1139, 532,  1139, 682,  1509, 758,  1139, 1196, 682,  1509, 1131,
        819,  1124, 682,  682,  682,  1180, 1100, 682,  682,  682,  748,  1139, 1708, 1708, 1708, 1251,
        1366, 1366, 1366, 1366, 1366, 1366, 2048, 1479, 1366, 1366, 1366, 1366, 569,  569,  569,  569,
        1479, 1479, 1593, 1593, 1593, 1593, 1593, 1196, 1593, 1479, 1479, 1479, 1479, 1366, 1366, 1251,
        1139, 1139, 1139, 1139, 1139, 1139, 1821, 1024, 1139, 1139, 1139, 1139, 569,  569,  569,  569,
        1139, 1139, 1139, 1139, 1139, 1139, 1139, 1124, 1251, 1139, 1139, 1139, 1139, 1024, 1139, 1024,
    },
};

pub const liberation_sans_bold: Face = .{
    .ascent = 1854,
    .descent = 434,
    .line_gap = 67,
    .advances = .{
        569,  682,  971,  1139, 1139, 1821, 1479, 487,  682,  682,  797,  1196, 569,  682,  569,  569,
        1139, 1139, 1139, 1139, 1139, 1139, 1139, 1139, 1139, 1139, 682,  682,  1196, 1196, 1196, 1251,
        1997, 1479, 1479, 1479, 1479, 1366, 1251, 1593, 1479, 569,  1139, 1479, 1251, 1706, 1479, 1593,
        1366, 1593, 1479, 1366, 1251, 1479, 1366, 1933, 1366, 1366, 1251, 682,  569,  682,  1196, 1139,
        682,  1139, 1251, 1139, 1251, 1139, 682,  1251, 1251, 569,  569,  1139, 569,  1821, 1251, 1251,
        1251, 1251, 797,  1139, 682,  1251, 1139, 1593, 1139, 1139, 1024, 797,  573,  797,  1196, 0,
        0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,
        0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,
        569,  682,  1139, 1139, 1139, 1139, 573,  1139, 682,  1509, 758,  1139, 1196, 682,  1509, 1131,
        819,  1124, 682,  682,  682,  1180, 1139, 682,  682,  682,  748,  1139, 1708, 1708, 1708, 1251,
        1479, 1479, 1479, 1479, 1479, 1479, 2048, 1479, 1366, 1366, 1366, 1366, 569,  569,  569,  569,
        1479, 1479, 1593, 1593, 1593, 1593, 1593, 1196, 1593, 1479, 1479, 1479, 1479, 1366, 1366, 1251,
        1139, 1139, 1139, 1139, 1139, 1139, 1821, 1139, 1139, 1139, 1139, 1139, 569,  569,  569,  569,
        1251, 1251, 1251, 1251, 1251, 1251, 1251, 1124, 1251, 1251, 1251, 1251, 1251, 1139, 1251, 1139,
    },
};

pub const liberation_mono: Face = .{
    .ascent = 1705,
    .descent = 615,
    .line_gap = 0,
    .advances = .{
        1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229,
        1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229,
        1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229,
        1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229,
        1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229,
        1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 0,
        0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,
        0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,
        1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229,
        1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229,
        1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229,
        1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229,
        1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229,
        1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229, 1229,
    },
};

pub const dejavu_serif: Face = .{
    .ascent = 1901,
    .descent = 483,
    .line_gap = 0,
    .advances = .{
        651,  823,  942,  1716, 1303, 1946, 1823, 563,  799,  799,  1024, 1716, 651,  692,  651,  690,
        1303, 1303, 1303, 1303, 1303, 1303, 1303, 1303, 1303, 1303, 690,  690,  1716, 1716, 1716, 1098,
        2048, 1479, 1505, 1567, 1642, 1495, 1421, 1636, 1786, 809,  821,  1530, 1360, 2097, 1792, 1679,
        1378, 1679, 1542, 1403, 1366, 1726, 1479, 2105, 1458, 1352, 1423, 799,  690,  799,  1716, 1024,
        1024, 1221, 1311, 1147, 1311, 1212, 758,  1311, 1319, 655,  635,  1241, 655,  1942, 1319, 1233,
        1311, 1311, 979,  1051, 823,  1319, 1157, 1753, 1155, 1157, 1079, 1303, 690,  1303, 1716, 0,
        0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,
        0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,
        651,  823,  1303, 1303, 1303, 1303, 690,  1024, 1024, 2048, 973,  1253, 1716, 692,  2048, 1024,
        1024, 1716, 821,  821,  1024, 1331, 1303, 651,  1024, 821,  963,  1253, 1985, 1985, 1985, 1098,
        1479, 1479, 1479, 1479, 1479, 1479, 2050, 1567, 1495, 1495, 1495, 1495, 809,  809,  809,  809,
        1653, 1792, 1679, 1679, 1679, 1679, 1679, 1716, 1679, 1726, 1726, 1726, 1726, 1352, 1384, 1368,
        1221, 1221, 1221, 1221, 1221, 1221, 1925, 1147, 1212, 1212, 1212, 1212, 655,  655,  655,  655,
        1233, 1319, 1233, 1233, 1233, 1233, 1233, 1716, 1233, 1319, 1319, 1319, 1319, 1157, 1311, 1157,
    },
};

pub const dejavu_serif_bold: Face = .{
    .ascent = 1923,
    .descent = 483,
    .line_gap = 0,
    .advances = .{
        713,  899,  1067, 1716, 1425, 1946, 1849, 627,  969,  969,  1071, 1716, 713,  850,  713,  748,
        1425, 1425, 1425, 1425, 1425, 1425, 1425, 1425, 1425, 1425, 756,  756,  1716, 1716, 1716, 1200,
        2048, 1589, 1731, 1630, 1776, 1561, 1454, 1749, 1935, 958,  969,  1780, 1440, 2267, 1872, 1784,
        1540, 1784, 1702, 1479, 1524, 1786, 1589, 2300, 1589, 1462, 1495, 969,  748,  969,  1716, 1024,
        1024, 1327, 1432, 1247, 1432, 1303, 881,  1432, 1489, 778,  741,  1419, 778,  2167, 1489, 1366,
        1432, 1432, 1079, 1153, 946,  1489, 1190, 1763, 1221, 1190, 1163, 1317, 745,  1317, 1716, 0,
        0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,
        0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,
        713,  899,  1425, 1425, 1303, 1425, 745,  1071, 1024, 2048, 997,  1280, 1716, 850,  2048, 1024,
        1024, 1716, 897,  897,  1024, 1499, 1303, 713,  1024, 897,  1024, 1280, 2136, 2136, 2136, 1200,
        1589, 1589, 1589, 1589, 1589, 1589, 2118, 1630, 1561, 1561, 1561, 1561, 958,  958,  958,  958,
        1790, 1872, 1784, 1784, 1784, 1784, 1784, 1716, 1784, 1786, 1786, 1786, 1786, 1462, 1550, 1556,
        1327, 1327, 1327, 1327, 1327, 1327, 1997, 1247, 1303, 1303, 1303, 1303, 778,  778,  778,  778,
        1366, 1489, 1366, 1366, 1366, 1366, 1366, 1716, 1366, 1489, 1489, 1489, 1489, 1190, 1432, 1190,
    },
};

pub const dejavu_sans: Face = .{
    .ascent = 1901,
    .descent = 483,
    .line_gap = 0,
    .advances = .{
        651,  821,  942,  1716, 1303, 1946, 1597, 563,  799,  799,  1024, 1716, 651,  739,  651,  690,
        1303, 1303, 1303, 1303, 1303, 1303, 1303, 1303, 1303, 1303, 690,  690,  1716, 1716, 1716, 1087,
        2048, 1401, 1405, 1430, 1577, 1294, 1178, 1587, 1540, 604,  604,  1343, 1141, 1767, 1532, 1612,
        1235, 1612, 1423, 1300, 1251, 1499, 1401, 2025, 1403, 1251, 1403, 799,  690,  799,  1716, 1024,
        1024, 1255, 1300, 1126, 1300, 1260, 721,  1300, 1298, 569,  569,  1186, 569,  1995, 1298, 1253,
        1300, 1300, 842,  1067, 803,  1298, 1212, 1675, 1212, 1212, 1075, 1303, 690,  1303, 1716, 0,
        0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,
        0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,
        651,  821,  1303, 1303, 1303, 1303, 690,  1024, 1024, 2048, 965,  1253, 1716, 739,  2048, 1024,
        1024, 1716, 821,  821,  1024, 1303, 1303, 651,  1024, 821,  965,  1253, 1985, 1985, 1985, 1087,
        1401, 1401, 1401, 1401, 1401, 1401, 1995, 1430, 1294, 1294, 1294, 1294, 604,  604,  604,  604,
        1587, 1532, 1612, 1612, 1612, 1612, 1612, 1716, 1612, 1499, 1499, 1499, 1499, 1251, 1239, 1290,
        1255, 1255, 1255, 1255, 1255, 1255, 2011, 1126, 1260, 1260, 1260, 1260, 569,  569,  569,  569,
        1253, 1298, 1253, 1253, 1253, 1253, 1253, 1716, 1253, 1298, 1298, 1298, 1298, 1212, 1300, 1212,
    },
};

pub const dejavu_sans_bold: Face = .{
    .ascent = 1901,
    .descent = 483,
    .line_gap = 0,
    .advances = .{
        713,  934,  1067, 1716, 1425, 2052, 1786, 627,  936,  936,  1071, 1716, 778,  850,  778,  748,
        1425, 1425, 1425, 1425, 1425, 1425, 1425, 1425, 1425, 1425, 819,  819,  1716, 1716, 1716, 1188,
        2048, 1585, 1561, 1503, 1700, 1399, 1399, 1681, 1714, 762,  762,  1587, 1305, 2038, 1714, 1741,
        1501, 1741, 1577, 1475, 1397, 1663, 1585, 2259, 1579, 1483, 1485, 936,  748,  936,  1716, 1024,
        1024, 1382, 1466, 1214, 1466, 1389, 891,  1466, 1458, 702,  702,  1362, 702,  2134, 1458, 1407,
        1466, 1466, 1010, 1219, 979,  1458, 1335, 1892, 1321, 1335, 1192, 1458, 748,  1458, 1716, 0,
        0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,
        0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,
        713,  934,  1425, 1425, 1303, 1425, 748,  1024, 1024, 2048, 1155, 1323, 1716, 850,  2048, 1024,
        1024, 1716, 897,  897,  1024, 1507, 1303, 778,  1024, 897,  1155, 1323, 2120, 2120, 2120, 1188,
        1585, 1585, 1585, 1585, 1585, 1585, 2222, 1503, 1399, 1399, 1399, 1399, 762,  762,  762,  762,
        1716, 1714, 1741, 1741, 1741, 1741, 1741, 1716, 1741, 1663, 1663, 1663, 1663, 1483, 1511, 1473,
        1382, 1382, 1382, 1382, 1382, 1382, 2146, 1214, 1389, 1389, 1389, 1389, 702,  702,  702,  702,
        1407, 1458, 1407, 1407, 1407, 1407, 1407, 1716, 1407, 1458, 1458, 1458, 1458, 1335, 1466, 1335,
    },
};

pub const dejavu_sans_mono: Face = .{
    .ascent = 1901,
    .descent = 483,
    .line_gap = 0,
    .advances = .{
        1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233,
        1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233,
        1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233,
        1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233,
        1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233,
        1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 0,
        0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,
        0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,    0,
        1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233,
        1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233,
        1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233,
        1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233,
        1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233,
        1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233, 1233,
    },
};

const testing = std.testing;

test "a 16px paragraph of the default face is 18px of line: 14 + 3 + 1, as Chrome measured" {
    const font: Font = .{ .face = &liberation_serif, .size = 16 };
    try testing.expectEqual(@as(f64, 14), font.ascent());
    try testing.expectEqual(@as(f64, 3), font.descent());
    try testing.expectEqual(@as(f64, 18), font.normalLineHeight());
}

test "Ahem is exact: every glyph 1 em, ascent 0.8 em, descent 0.2 em" {
    const font: Font = .{ .face = &ahem, .size = 20 };
    try testing.expectEqual(@as(f64, 100), font.width("XpX x"));
    try testing.expectEqual(@as(f64, 16), font.ascent());
    try testing.expectEqual(@as(f64, 4), font.descent());
    try testing.expectEqual(@as(f64, 20), font.normalLineHeight());
}

test "a run's width sums its advances, then letter- and word-spacing" {
    const font: Font = .{ .face = &liberation_sans, .size = 2048 };
    // Arial's 'a' is 1139 units, space 569.
    try testing.expectEqual(@as(f64, 1139 + 569 + 1139), font.width("a a"));
    const spaced: Font = .{ .face = &liberation_sans, .size = 2048, .letter_spacing = 1, .word_spacing = 10 };
    try testing.expectEqual(@as(f64, 1139 + 569 + 1139 + 3 + 10), spaced.width("a a"));
    // CJK is 1 em; a combining mark advances nothing.
    try testing.expectEqual(@as(f64, 2048), font.width("\u{4E2D}"));
    try testing.expectEqual(@as(f64, 1139), font.width("a\u{0301}"));
}

test "the family list picks the first face a table knows, else the generic family" {
    try testing.expectEqual(&liberation_sans, faceFor("helvetica neue,helvetica,arial", .sans_serif, false));
    try testing.expectEqual(&liberation_sans, faceFor("segoe ui,roboto", .sans_serif, false));
    try testing.expectEqual(&dejavu_sans_mono, faceFor("", .monospace, false));
    try testing.expectEqual(&liberation_serif_bold, faceFor("", .none, true));
    try testing.expectEqual(&ahem, faceFor("ahem", .none, false));
}
