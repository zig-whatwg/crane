//! Computed values to used values (CSS 2 10.1-10.7; CSS Values 4 10.10;
//! CSS Sizing 3 3.1-3.3, 5): percentages against their basis, `auto` left
//! for the formatting context to resolve, box-sizing.

const std = @import("std");
const platform = @import("platform");
const text_metrics = @import("text_metrics.zig");

const LayoutLength = platform.LayoutLength;
const LayoutStyle = platform.LayoutStyle;

pub const top = 0;
pub const right = 1;
pub const bottom = 2;
pub const left = 3;

/// A <length-percentage>'s used value against `basis`; null for `auto`,
/// `none` and the sizing keywords, and for a percentage whose basis is
/// indefinite (null).
pub fn resolve(length: LayoutLength, basis: ?f64) ?f64 {
    if (length.kind != .length) return null;
    if (!length.has_percent) return length.px;
    const b = basis orelse return null;
    return length.px + length.percent * b / 100;
}

/// `resolve`, with `fallback` where it has no value.
pub fn resolveOr(length: LayoutLength, basis: ?f64, fallback: f64) f64 {
    return resolve(length, basis) orelse fallback;
}

/// Whether a size is `auto`, or a percentage of an indefinite basis, which
/// CSS 2 10.5 and 10.2 treat as auto.
pub fn isAuto(length: LayoutLength, basis: ?f64) bool {
    return resolve(length, basis) == null and length.kind != .min_content and length.kind != .max_content and length.kind != .fit_content and length.kind != .stretch;
}

/// The used paddings: percentages of the containing block's width, even
/// vertically (CSS 2 8.4); never negative.
pub fn paddings(style: *const LayoutStyle, cb_width: f64) [4]f64 {
    var out: [4]f64 = undefined;
    for (0..4) |i| out[i] = @max(0, resolveOr(style.padding[i], cb_width, 0));
    return out;
}

/// The used margins, with `auto` as null (the formatting context decides).
pub fn margins(style: *const LayoutStyle, cb_width: f64) [4]?f64 {
    var out: [4]?f64 = undefined;
    for (0..4) |i| out[i] = if (style.margin[i].kind == .auto) null else resolveOr(style.margin[i], cb_width, 0);
    return out;
}

/// What `box-sizing` adds to a content size to make the size `width` and
/// `height` set: the paddings and borders of the axis for border-box.
pub fn sizingExtra(style: *const LayoutStyle, pad: [4]f64, border: [4]f64, horizontal: bool) f64 {
    if (style.box_sizing != .border_box) return 0;
    return if (horizontal) pad[left] + pad[right] + border[left] + border[right] else pad[top] + pad[bottom] + border[top] + border[bottom];
}

/// A content size from a `width`/`height`-like value, box-sizing applied
/// (never below 0); null when it is auto.
pub fn contentSize(style: *const LayoutStyle, value: LayoutLength, basis: ?f64, extra: f64) ?f64 {
    _ = style;
    const used = resolve(value, basis) orelse return null;
    return @max(0, used - extra);
}

/// CSS 2 10.4 and 10.7: `value` clamped by min and max (max first, then
/// min wins), each a content size after box-sizing.
pub fn clamp(value: f64, min_value: LayoutLength, max_value: LayoutLength, basis: ?f64, extra: f64) f64 {
    var out = value;
    if (resolve(max_value, basis)) |max| out = @min(out, @max(0, max - extra));
    if (resolve(min_value, basis)) |min| out = @max(out, @max(0, min - extra));
    return out;
}

/// The used line height (CSS 2 10.8.1; CSS Inline 3 5.1): `normal` is the
/// font's own (text_metrics).
pub fn lineHeight(style: *const LayoutStyle, font: text_metrics.Font) f64 {
    return switch (style.line_height.kind) {
        .normal => font.normalLineHeight(),
        .number => style.line_height.value * style.font_size,
        .length => style.line_height.value,
    };
}

/// Whether the box's overflow makes it a scroll container (CSS Overflow 3
/// 3.1): hidden, scroll or auto on either axis.
pub fn isScrollContainer(style: *const LayoutStyle) bool {
    return scrolls(style.overflow_x) or scrolls(style.overflow_y);
}

fn scrolls(overflow: LayoutStyle.Overflow) bool {
    return overflow == .hidden or overflow == .scroll or overflow == .auto;
}

/// Whether two computed styles hold the same values, byte for byte over
/// their fields (a float's bits: 0 and -0 differ, as do two NaNs, which only
/// keeps two equal styles apart). An extern struct's padding is undefined,
/// so it is never read: the byte ranges that hold fields come from the type.
/// box_tree shares one LayoutStyle between the elements whose computed
/// values are equal ([ruling geo2-21]).
pub fn sameStyle(a: *const LayoutStyle, b: *const LayoutStyle) bool {
    const x = std.mem.asBytes(a);
    const y = std.mem.asBytes(b);
    inline for (value_ranges) |r| {
        if (!std.mem.eql(u8, x[r.start..r.end], y[r.start..r.end])) return false;
    }
    return true;
}

/// A hash of the values `sameStyle` compares: equal styles hash alike.
pub fn hashStyle(style: *const LayoutStyle) u64 {
    const bytes = std.mem.asBytes(style);
    var hasher = std.hash.Wyhash.init(0);
    inline for (value_ranges) |r| hasher.update(bytes[r.start..r.end]);
    return hasher.final();
}

const ByteRange = struct { start: usize, end: usize };

/// LayoutStyle's bytes that hold fields, in order, the touching ones
/// merged: everything but its padding.
const value_ranges = ranges: {
    @setEvalBranchQuota(100_000);
    var found: [512]ByteRange = undefined;
    var count: usize = 0;
    addRanges(LayoutStyle, 0, &found, &count);
    var merged: [512]ByteRange = undefined;
    var kept: usize = 0;
    for (found[0..count]) |r| {
        if (kept > 0 and merged[kept - 1].end == r.start) {
            merged[kept - 1].end = r.end;
        } else {
            merged[kept] = r;
            kept += 1;
        }
    }
    const final = merged[0..kept].*;
    break :ranges final;
};

fn addRanges(comptime T: type, comptime base: usize, comptime found: *[512]ByteRange, comptime count: *usize) void {
    switch (@typeInfo(T)) {
        .@"struct" => |info| {
            inline for (info.field_names) |name| addRanges(@FieldType(T, name), base + @offsetOf(T, name), found, count);
        },
        .array => |info| {
            if (@typeInfo(info.child) == .@"struct") {
                inline for (0..info.len) |i| addRanges(info.child, base + i * @sizeOf(info.child), found, count);
            } else {
                found[count.*] = .{ .start = base, .end = base + @sizeOf(T) };
                count.* += 1;
            }
        },
        else => {
            found[count.*] = .{ .start = base, .end = base + @sizeOf(T) };
            count.* += 1;
        },
    }
}

const testing = std.testing;

test "a percentage resolves against its basis; against none it is auto" {
    try testing.expectEqual(@as(?f64, 50), resolve(LayoutLength.percentage(25), 200));
    try testing.expectEqual(@as(?f64, null), resolve(LayoutLength.percentage(25), null));
    try testing.expectEqual(@as(?f64, 30), resolve(.{ .kind = .length, .has_percent = true, .px = 10, .percent = 10 }, 200));
    try testing.expectEqual(@as(?f64, null), resolve(.{}, 200));
    try testing.expect(isAuto(LayoutLength.percentage(50), null));
    try testing.expect(!isAuto(LayoutLength.fixed(0), null));
}

test "min wins over max, each after box-sizing" {
    try testing.expectEqual(@as(f64, 100), clamp(150, LayoutLength.fixed(100), LayoutLength.fixed(80), 0, 0));
    try testing.expectEqual(@as(f64, 70), clamp(150, .{}, LayoutLength.fixed(80), 0, 10));
}

test "equal computed values are the same style whatever their padding bytes; any field's value tells two apart" {
    var a: LayoutStyle = .{};
    a.width = LayoutLength.fixed(10);
    var b = a;
    // A LayoutLength's kind and has_percent are followed by padding before
    // its px: flip a padding byte.
    const padding = @offsetOf(LayoutStyle, "width") + @offsetOf(LayoutLength, "has_percent") + 1;
    try testing.expect(padding < @offsetOf(LayoutStyle, "width") + @offsetOf(LayoutLength, "px"));
    std.mem.asBytes(&b)[padding] ^= 0xFF;
    try testing.expect(sameStyle(&a, &b));
    try testing.expectEqual(hashStyle(&a), hashStyle(&b));
    b.width = LayoutLength.fixed(11);
    try testing.expect(!sameStyle(&a, &b));
    var c = a;
    c.font_family[63] = 'x';
    try testing.expect(!sameStyle(&a, &c));
    var d = a;
    d.picker_open = true;
    try testing.expect(!sameStyle(&a, &d));
}
