//! decodeImageMetadata against decodeImage [ruling imgdecode1-1]: HTML's
//! image steps read an image's header when its fetch ends - its dimensions,
//! or that "the image dimensions cannot be obtained" - and decode its pixels
//! only when something draws them or img.decode() asks (Gecko's metadata
//! decode, RasterImage::DecodeMetadata; Blink's metadata decoder,
//! DeferredImageDecoder::SetDataInternal). The two operations are
//! interchangeable only if they agree exactly: the metadata fails when the
//! decode fails, with the same error, and otherwise gives the decode's size.
//!
//! So every image here is checked at EVERY length it can be cut to (the
//! header region in full, the rest every few bytes), with every byte of its
//! header region damaged, and under limits that refuse it: the place each
//! format's dimensions become known - PNG at its first IDAT chunk, GIF at
//! its first image descriptor, BMP after its headers, masks and colour
//! table, JPEG at its frame header, SVG once its root element is parsed - is
//! pinned on both sides at once.

const std = @import("std");
const platform = @import("platform");

const testing = std.testing;

const limits: platform.ImageLimits = .{ .max_dimension = 1 << 15, .max_pixels = 1 << 22 };

fn readWpt(path: []const u8) ![]u8 {
    var buffer: [512]u8 = undefined;
    const full = try std.fmt.bufPrint(&buffer, "tests/wpt/{s}", .{path});
    return std.Io.Dir.cwd().readFileAlloc(testing.io, full, testing.allocator, .limited(1 << 22));
}

const Fixture = struct { mime: []const u8, path: []const u8 };

const fixtures = [_]Fixture{
    .{ .mime = "image/png", .path = "images/smiley.png" },
    .{ .mime = "image/png", .path = "images/lcp-133x106.png" },
    .{ .mime = "image/png", .path = "images/undecodable.png" },
    .{ .mime = "image/gif", .path = "images/anim-gr.gif" },
    .{ .mime = "image/gif", .path = "images/red-green-animated.gif" },
    .{ .mime = "image/gif", .path = "css/css-images/support/1x1-green.gif" },
    .{ .mime = "image/gif", .path = "gif/reset-no-gce.gif" },
    .{ .mime = "image/gif", .path = "css/CSS2/ui/support/cat.gif" },
    .{ .mime = "image/bmp", .path = "dom/nodes/Document-contentType/resources/t.bmp" },
    .{ .mime = "image/bmp", .path = "html/canvas/element/manual/wide-gamut-canvas/resources/pattern-srgb.bmp" },
    .{ .mime = "image/bmp", .path = "html/canvas/element/manual/wide-gamut-canvas/resources/pattern-srgb-transparent.bmp" },
    .{ .mime = "image/bmp", .path = "permissions-policy/reporting/image.bmp" },
    .{ .mime = "image/jpeg", .path = "images/computer.jpg" },
    .{ .mime = "image/jpeg", .path = "images/arrow-oriented-upright.jpg" },
    .{ .mime = "image/jpeg", .path = "webcodecs/four-colors.jpg" },
    .{ .mime = "image/jpeg", .path = "element-timing/resources/square20.jpg" },
    .{ .mime = "image/jpeg", .path = "css/css-images/image-orientation/support/exif-orientation-5-lu.jpg" },
    .{ .mime = "image/jpeg", .path = "css/css-images/image-orientation/support/exif-orientation-3-lr.jpg" },
    .{ .mime = "image/jpeg", .path = "resource-timing/resources/invalid.jpg" },
    .{ .mime = "image/svg+xml", .path = "images/green-100x100.svg" },
    .{ .mime = "image/svg+xml", .path = "images/pattern-nosize.svg" },
    .{ .mime = "image/svg+xml", .path = "images/red-zerosize.svg" },
    .{ .mime = "image/svg+xml", .path = "images/colors.svg" },
};

/// The metadata and the decode of `bytes` agree: the same error, or the same
/// size. `what` names the case when they do not.
fn expectAgree(mime: []const u8, bytes: []const u8, with: platform.ImageLimits, comptime fmt: []const u8, args: anytype) !void {
    var buffer: [256]u8 = undefined;
    const what = std.fmt.bufPrint(&buffer, fmt, args) catch fmt;
    const decoded = platform.decodeImage(testing.allocator, platform.Str.from(mime), platform.Bytes.from(bytes), with);
    defer if (decoded) |image| testing.allocator.free(image.pixels.slice()) else |_| {};
    const metadata = platform.decodeImageMetadata(platform.Str.from(mime), platform.Bytes.from(bytes), with);
    if (decoded) |image| {
        const header = metadata catch |err| {
            std.debug.print("{s}: decodeImage gave {d}x{d}, decodeImageMetadata {t}\n", .{ what, image.width, image.height, err });
            return error.TestUnexpectedResult;
        };
        if (header.width != image.width or header.height != image.height) {
            std.debug.print("{s}: decodeImage gave {d}x{d}, decodeImageMetadata {d}x{d}\n", .{ what, image.width, image.height, header.width, header.height });
            return error.TestUnexpectedResult;
        }
    } else |want| {
        if (want == error.OutOfMemory) return;
        if (metadata) |header| {
            std.debug.print("{s}: decodeImage failed {t}, decodeImageMetadata gave {d}x{d}\n", .{ what, want, header.width, header.height });
            return error.TestUnexpectedResult;
        } else |got| if (got != want) {
            std.debug.print("{s}: decodeImage failed {t}, decodeImageMetadata {t}\n", .{ what, want, got });
            return error.TestUnexpectedResult;
        }
    }
}

/// The header region, cut at every length and damaged at every byte: where
/// a format's dimensions become known lies inside it for every fixture.
const header_region = 600;

test "metadata: every fixture agrees with its decode whole and at every cut" {
    if (platform.capabilities.image_decoding == .unsupported) return;
    for (fixtures) |fixture| {
        const bytes = try readWpt(fixture.path);
        defer testing.allocator.free(bytes);
        try expectAgree(fixture.mime, bytes, limits, "{s} whole", .{fixture.path});
        var cut: usize = 0;
        while (cut < bytes.len) : (cut += if (cut < header_region) 1 else 7) {
            try expectAgree(fixture.mime, bytes[0..cut], limits, "{s} cut at {d}", .{ fixture.path, cut });
        }
    }
}

test "metadata: every fixture agrees with its decode with any one header byte damaged" {
    if (platform.capabilities.image_decoding == .unsupported) return;
    for (fixtures) |fixture| {
        const bytes = try readWpt(fixture.path);
        defer testing.allocator.free(bytes);
        const copy = try testing.allocator.dupe(u8, bytes);
        defer testing.allocator.free(copy);
        for (0..@min(bytes.len, header_region)) |at| {
            // Two damages per byte: every bit flipped, and the top bit set
            // (a length or a dimension made huge).
            for ([_]u8{ 0xff, 0x80 }) |mask| {
                copy[at] = bytes[at] ^ mask;
                try expectAgree(fixture.mime, copy, limits, "{s} byte {d} xor 0x{x}", .{ fixture.path, at, mask });
            }
            copy[at] = bytes[at];
        }
    }
}

test "metadata: every fixture agrees with its decode under limits that refuse it" {
    if (platform.capabilities.image_decoding == .unsupported) return;
    for (fixtures) |fixture| {
        const bytes = try readWpt(fixture.path);
        defer testing.allocator.free(bytes);
        for ([_]platform.ImageLimits{
            .{ .max_dimension = 1, .max_pixels = 1 << 24 },
            .{ .max_dimension = 16, .max_pixels = 1 << 24 },
            .{ .max_dimension = 1 << 15, .max_pixels = 100 },
        }) |small| try expectAgree(fixture.mime, bytes, small, "{s} limits {d}/{d}", .{ fixture.path, small.max_dimension, small.max_pixels });
    }
}

test "metadata: PngSuite agrees with its decode at every cut" {
    if (platform.capabilities.image_decoding == .unsupported) return;
    var dir = try std.Io.Dir.cwd().openDir(testing.io, "tests/wpt/css/css-ui/support/PTS", .{ .iterate = true });
    defer dir.close(testing.io);
    var files: usize = 0;
    var iterator = dir.iterate();
    while (try iterator.next(testing.io)) |entry| {
        if (!std.mem.endsWith(u8, entry.name, ".png")) continue;
        const bytes = try dir.readFileAlloc(testing.io, entry.name, testing.allocator, .limited(1 << 20));
        defer testing.allocator.free(bytes);
        files += 1;
        var cut: usize = 0;
        while (cut <= bytes.len) : (cut += if (cut < 256) 1 else 5) {
            try expectAgree("image/png", bytes[0..cut], limits, "{s} cut at {d}", .{ entry.name, cut });
        }
    }
    // PngSuite's images, as WPT carries them (177 files, 2026-12-05).
    try testing.expect(files > 100);
}

test "metadata: a type the platform does not decode is UnsupportedFormat on both sides" {
    if (platform.capabilities.image_decoding == .unsupported) return;
    try expectAgree("image/x-unknown", "bytes", limits, "unknown type", .{});
    try expectAgree("image/webp", "RIFF\x00\x00\x00\x00WEBPVP8 ", limits, "webp", .{});
}
