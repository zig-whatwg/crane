//! Vendored JPEG/SVG decoders for kit/image_decoding, which every built-in
//! platform runs (D1, the user 2026-11-09). The returned pixels use the
//! caller's allocator; native codec contexts are scoped to one call.
const std = @import("std");
const platform = @import("platform");
// image_codecs.h, translated by build.zig (addCImport).
const c = @import("image_codecs_c");

/// The limits' check on an image of `width` x `height`, before any pixel
/// memory: `pixels`' first step, and the metadata's last.
fn checkLimits(width: u32, height: u32, limits: platform.ImageLimits) platform.ImageError!void {
    const count = @as(u64, width) * height;
    if (width > limits.max_dimension or height > limits.max_dimension or count > limits.max_pixels or count > std.math.maxInt(usize) / 4)
        return error.TooLarge;
}

fn pixels(allocator: std.mem.Allocator, width: u32, height: u32, limits: platform.ImageLimits) platform.ImageError![]u8 {
    try checkLimits(width, height, limits);
    const count = @as(u64, width) * height;
    const output = try allocator.alloc(u8, @as(usize, @intCast(count)) * 4);
    @memset(output, 0);
    return output;
}

pub fn jpeg(allocator: std.mem.Allocator, bytes: []const u8, limits: platform.ImageLimits) platform.ImageError!platform.DecodedImage {
    var width: u32 = 0;
    var height: u32 = 0;
    var result: c_int = 0;
    const codec = c.crane_jpeg_open(bytes.ptr, bytes.len, &width, &height, &result) orelse
        return if (result == c.CRANE_OOM) error.OutOfMemory else error.Corrupt;
    defer c.crane_jpeg_close(codec);
    var output = try pixels(allocator, width, height, limits);
    errdefer allocator.free(output);
    // jpeg_finish_decompress releases saved APP markers: read metadata first.
    const orientation = c.crane_jpeg_orientation(codec);
    var empty: c_int = 0;
    result = c.crane_jpeg_decode(codec, output.ptr, &empty);
    if (result == c.CRANE_OOM) return error.OutOfMemory;
    if (orientation != 1) {
        // EXIF/TIFF orientation, CSS Images 3 5.1's from-image default.
        const oriented = try allocator.alloc(u8, output.len);
        const target_width = if (orientation >= 5) height else width;
        for (0..height) |y| for (0..width) |x| {
            const target_x = switch (orientation) {
                2, 3 => width - 1 - x,
                5, 8 => y,
                6, 7 => height - 1 - y,
                else => x,
            };
            const target_y = switch (orientation) {
                3, 4 => height - 1 - y,
                5, 6 => x,
                7, 8 => width - 1 - x,
                else => y,
            };
            @memcpy(oriented[(target_y * target_width + target_x) * 4 ..][0..4], output[(y * width + x) * 4 ..][0..4]);
        };
        allocator.free(output);
        output = oriented;
        if (orientation >= 5) std.mem.swap(u32, &width, &height);
    }
    return .{
        .width = width,
        .height = height,
        .pixels = .from(output),
        .status = switch (result) {
            c.CRANE_COMPLETE => .complete,
            c.CRANE_TRUNCATED => .truncated,
            else => .corrupt,
        },
        .empty = empty != 0,
    };
}

/// decodeImageMetadata's JPEG ([ruling imgdecode1-1]): `jpeg`'s own steps up
/// to its pixel memory - libjpeg-turbo's header read (crane_jpeg_open), the
/// limits, and the EXIF orientation that swaps a rotated image's sides - so
/// the two fail at exactly the same places.
pub fn jpegMetadata(bytes: []const u8, limits: platform.ImageLimits) platform.ImageError!platform.ImageMetadata {
    var width: u32 = 0;
    var height: u32 = 0;
    var result: c_int = 0;
    const codec = c.crane_jpeg_open(bytes.ptr, bytes.len, &width, &height, &result) orelse
        return if (result == c.CRANE_OOM) error.OutOfMemory else error.Corrupt;
    defer c.crane_jpeg_close(codec);
    try checkLimits(width, height, limits);
    const orientation = c.crane_jpeg_orientation(codec);
    return if (orientation >= 5) .{ .width = height, .height = width } else .{ .width = width, .height = height };
}

/// decodeImageMetadata's SVG ([ruling imgdecode1-1]): `svg`'s own steps up
/// to its pixel memory - the parse (crane_svg_open) and the size checks -
/// with no rasterization.
pub fn svgMetadata(bytes: []const u8, limits: platform.ImageLimits) platform.ImageError!platform.ImageMetadata {
    var width_f: f64 = 0;
    var height_f: f64 = 0;
    var result: c_int = 0;
    const codec = c.crane_svg_open(bytes.ptr, bytes.len, &width_f, &height_f, &result) orelse
        return if (result == c.CRANE_OOM) error.OutOfMemory else error.Corrupt;
    defer c.crane_svg_close(codec);
    const width, const height = try svgSize(width_f, height_f, limits);
    try checkLimits(width, height, limits);
    return .{ .width = width, .height = height };
}

/// An SVG's size in whole pixels, checked as the rasterizer needs it.
fn svgSize(width_f: f64, height_f: f64, limits: platform.ImageLimits) platform.ImageError!struct { u32, u32 } {
    if (!std.math.isFinite(width_f) or !std.math.isFinite(height_f) or width_f < 0 or height_f < 0) return error.Corrupt;
    if (width_f > @as(f64, @floatFromInt(@min(limits.max_dimension, std.math.maxInt(c_int) / 4))) or
        height_f > @as(f64, @floatFromInt(@min(limits.max_dimension, std.math.maxInt(c_int))))) return error.TooLarge;
    const width: u32 = @intFromFloat(@ceil(width_f));
    const height: u32 = @intFromFloat(@ceil(height_f));
    // NanoSVG indexes rows with signed int arithmetic.
    if (@as(u64, width) * height > std.math.maxInt(c_int) / 4) return error.TooLarge;
    return .{ width, height };
}

pub fn svg(allocator: std.mem.Allocator, bytes: []const u8, limits: platform.ImageLimits) platform.ImageError!platform.DecodedImage {
    var width_f: f64 = 0;
    var height_f: f64 = 0;
    var result: c_int = 0;
    const codec = c.crane_svg_open(bytes.ptr, bytes.len, &width_f, &height_f, &result) orelse
        return if (result == c.CRANE_OOM) error.OutOfMemory else error.Corrupt;
    defer c.crane_svg_close(codec);
    const width, const height = try svgSize(width_f, height_f, limits);
    const output = try pixels(allocator, width, height, limits);
    errdefer allocator.free(output);
    result = c.crane_svg_render(codec, output.ptr, @intCast(width), @intCast(height));
    if (result == c.CRANE_OOM) return error.OutOfMemory;
    return .{ .width = width, .height = height, .pixels = .from(output), .status = if (result == c.CRANE_COMPLETE) .complete else .corrupt, .empty = result != c.CRANE_COMPLETE };
}
