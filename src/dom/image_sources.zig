//! HTML's image sources for 2D rendering contexts (4.12.5.1.9) and the 2D
//! context's output bitmap (4.12.5.1, 4.12.5.7): the pixels behind
//! drawImage, getImageData and putImageData, which have no IDL member.
//!
//! An img element's current image, a canvas element's bitmap and a context's
//! output bitmap each belong to their own type, and the CanvasDrawImage and
//! CanvasImageData mixins - implemented once, for every context that
//! includes them - read and write them through this module: each owner
//! installs its steps at process start, and the mixins never name an impl.
//!
//! It also names the node ids Crane's geometry reads pass the platform's
//! layout operations (`layoutNode`).
//!
//! It also reaches, for the same mixins, the two canvas objects with no IDL
//! member for what they hold: a Path2D's path (CanvasPath and CanvasDrawPath
//! build and read it) and whether a CanvasPattern is origin-clean (the
//! fillStyle and strokeStyle setters' step 2).
//!
//! lint-impls: hook for HTMLImageElement, HTMLCanvasElement, CanvasRenderingContext2D, ImageBitmap, OffscreenCanvas, OffscreenCanvasRenderingContext2D, Path2D, CanvasPattern

const std = @import("std");
const runtime = @import("runtime");
const platform = @import("platform");
const typedefs = @import("typedefs");
const Hook = @import("hook.zig").Hook;
const image_bitmaps = @import("image_bitmaps.zig");
const canvas_2d = @import("canvas_2d.zig");
const canvas_path = @import("canvas_path.zig");

/// Pixels a context can draw: `width` x `height`, RGBA8, rows top down.
/// BORROWED for the call that asked: the source's owner keeps them.
pub const ImageSource = struct {
    width: u32,
    height: u32,
    /// `width * height * 4` bytes - or none, for a bitmap nothing stores (a
    /// canvas with no rendering context): transparent black.
    pixels: []const u8,
    /// A decoded image is straight alpha; a canvas bitmap is premultiplied
    /// (4.12.5.7).
    alpha: enum { straight, premultiplied },
    /// 4.12.5.1.9 "an object image is not origin-clean if ...": false for an
    /// img whose image data is CORS-cross-origin, and for a canvas whose
    /// bitmap's origin-clean flag is false.
    origin_clean: bool,
};

/// HTML "check the usability of the image argument" (4.12.5.1.9), with the
/// image a good one draws.
pub const Usability = union(enum) {
    good: ImageSource,
    /// Nothing is drawn: an img that is not fully decodable or has a zero
    /// natural size.
    bad,
    /// An "InvalidStateError" DOMException: a broken img, a canvas with a
    /// zero dimension.
    invalid_state,
};

/// A 2D context's output bitmap: premultiplied RGBA8 (4.12.5.7), rows top
/// down, with its origin-clean flag (4.12.5.1.2). The context's: the canvas
/// element shares it (the 2D context creation algorithm, step 4).
pub const OutputBitmap = struct {
    allocator: std.mem.Allocator,
    width: u32 = 0,
    height: u32 = 0,
    /// `width * height * 4` bytes, OWNED by `allocator`.
    pixels: []u8 = &.{},
    /// Initially true; false once a source that is not origin-clean is drawn.
    /// Resizing does not reset it.
    origin_clean: bool = true,

    /// Resize to `width` x `height` of transparent black (the canvas's "set
    /// bitmap dimensions" step 2).
    pub fn resize(self: *OutputBitmap, width: u32, height: u32) error{OutOfMemory}!void {
        const len = std.math.mul(usize, std.math.mul(usize, width, height) catch return error.OutOfMemory, 4) catch return error.OutOfMemory;
        const pixels = try self.allocator.alloc(u8, len);
        @memset(pixels, 0);
        self.allocator.free(self.pixels);
        self.pixels = pixels;
        self.width = width;
        self.height = height;
    }

    pub fn deinit(self: *OutputBitmap) void {
        self.allocator.free(self.pixels);
        self.pixels = &.{};
        self.width = 0;
        self.height = 0;
    }
};

/// The steps each owner installs.
pub const Implementation = struct {
    /// HTMLImageElement: its usability as an image source.
    image_usability: ?*const fn (image: *runtime.Instance) Usability = null,
    /// HTMLImageElement: run the image update for a relevant mutation.
    update_image_data: ?*const fn (image: *runtime.Instance) void = null,
    /// HTMLCanvasElement: its usability as an image source - its bitmap.
    canvas_usability: ?*const fn (canvas: *runtime.Instance) Usability = null,
    /// ImageBitmap: its usability as an image source - its bitmap data.
    image_bitmap_usability: ?*const fn (image_bitmap: *runtime.Instance) Usability = null,
    /// OffscreenCanvas: its usability as an image source - its bitmap.
    offscreen_canvas_usability: ?*const fn (canvas: *runtime.Instance) Usability = null,
    /// ImageBitmap: its transfer steps (dom.image_bitmaps).
    image_bitmap_transfer: ?image_bitmaps.ImageBitmapSteps = null,
    /// OffscreenCanvas: its transfer steps (dom.image_bitmaps).
    offscreen_canvas_transfer: ?image_bitmaps.OffscreenCanvasSteps = null,
    /// CanvasRenderingContext2D: its state (dom.canvas_2d).
    element_context_state: ?canvas_2d.StateOf = null,
    /// OffscreenCanvasRenderingContext2D: its state and resize (dom.canvas_2d).
    offscreen_context: ?canvas_2d.OffscreenSteps = null,
    /// CanvasRenderingContext2D (its output bitmap is its dom.canvas_2d
    /// state's): the 2D context creation algorithm's steps 3, 5 and 6 for a
    /// context just made for `canvas` - its canvas attribute, its bitmap
    /// dimensions, and its settings.
    attach_context: ?*const fn (context: *runtime.Instance, canvas: *runtime.Instance, width: u32, height: u32, settings: canvas_2d.Settings) anyerror!void = null,
    /// CanvasRenderingContext2D: "set bitmap dimensions" steps 1 and 2 -
    /// reset the context to its default state and resize its output bitmap.
    set_bitmap_dimensions: ?*const fn (context: *runtime.Instance, width: u32, height: u32) anyerror!void = null,
    /// Path2D: its path, or null for an object that is not a Path2D.
    path2d_path: ?*const fn (path: *runtime.Instance) ?*canvas_path.Owned = null,
    /// CanvasPattern: whether it is marked as not origin-clean
    /// (createPattern step 7); null for an object that is not a pattern.
    pattern_not_origin_clean: ?*const fn (pattern: *runtime.Instance) ?bool = null,
};

// process-wide: hook table written only by its owners at process start (B0); immutable while Browsers run, comptime in B9
var implementation: Hook(Implementation) = .init(.{});

/// The installed steps, for dom.image_bitmaps and dom.canvas_2d, whose
/// owners install them into this one table.
pub fn installed() *const Implementation {
    return implementation.read();
}

/// dom.image_bitmaps.installImageBitmap's slot.
pub fn installImageBitmapTransfer(steps: image_bitmaps.ImageBitmapSteps) void {
    implementation.installField("image_bitmap_transfer", steps);
}

/// dom.image_bitmaps.installOffscreenCanvas's slot.
pub fn installOffscreenCanvasTransfer(steps: image_bitmaps.OffscreenCanvasSteps) void {
    implementation.installField("offscreen_canvas_transfer", steps);
}

/// dom.canvas_2d.installElementContext's slot.
pub fn installElementContextState(state_of: canvas_2d.StateOf) void {
    implementation.installField("element_context_state", state_of);
}

/// dom.canvas_2d.installOffscreenContext's slot.
pub fn installOffscreenContextSteps(steps: canvas_2d.OffscreenSteps) void {
    implementation.installField("offscreen_context", steps);
}

pub fn installImageElement(
    usability: *const fn (*runtime.Instance) Usability,
    update_image_data: *const fn (*runtime.Instance) void,
) void {
    implementation.installField("image_usability", usability);
    implementation.installField("update_image_data", update_image_data);
}

/// HTML relevant mutations: the source element notifies following img
/// siblings through the image owner's installed step.
pub fn updateImageData(image: *runtime.Instance) void {
    const steps = implementation.read().update_image_data orelse return;
    steps(image);
}

/// The layout node id of `node` that a geometry read passes the platform's
/// layout operations (docs/platform-protocol.md 6.9): its address, opaque to
/// the platform - an id for the queried element only, with no table behind
/// it, until OQ4's DOM-to-renderer design names nodes. 0 is none.
pub fn layoutNode(node: ?*runtime.Instance) platform.LayoutNode {
    return .{ .id = if (node) |n| @intFromPtr(n) else 0 };
}

pub fn installCanvasElement(usability: *const fn (*runtime.Instance) Usability) void {
    implementation.installField("canvas_usability", usability);
}

pub fn installContext2D(
    attach_context: *const fn (*runtime.Instance, *runtime.Instance, u32, u32, canvas_2d.Settings) anyerror!void,
    set_bitmap_dimensions: *const fn (*runtime.Instance, u32, u32) anyerror!void,
) void {
    implementation.installField("attach_context", attach_context);
    implementation.installField("set_bitmap_dimensions", set_bitmap_dimensions);
}

/// Path2D's installHooks.
pub fn installPath2D(path_of: *const fn (*runtime.Instance) ?*canvas_path.Owned) void {
    implementation.installField("path2d_path", path_of);
}

/// CanvasPattern's installHooks.
pub fn installCanvasPattern(not_origin_clean: *const fn (*runtime.Instance) ?bool) void {
    implementation.installField("pattern_not_origin_clean", not_origin_clean);
}

/// `path`'s path when it is a Path2D; null for anything else (or when no
/// owner installed the step).
pub fn path2dPath(path: *runtime.Instance) ?*canvas_path.Owned {
    const step = implementation.read().path2d_path orelse return null;
    return step(path);
}

/// Whether `pattern`, a CanvasPattern, is marked as not origin-clean; false
/// for anything else.
pub fn patternIsNotOriginClean(pattern: *runtime.Instance) bool {
    const step = implementation.read().pattern_not_origin_clean orelse return false;
    return step(pattern) orelse false;
}

pub fn installImageBitmap(usability: *const fn (*runtime.Instance) Usability) void {
    implementation.installField("image_bitmap_usability", usability);
}

pub fn installOffscreenCanvas(usability: *const fn (*runtime.Instance) Usability) void {
    implementation.installField("offscreen_canvas_usability", usability);
}

/// An ImageBitmap's usability; an InvalidStateError when no owner installed
/// one (no ImageBitmap has bitmap data then).
pub fn imageBitmapUsability(image_bitmap: *runtime.Instance) Usability {
    const steps = implementation.read().image_bitmap_usability orelse return .invalid_state;
    return steps(image_bitmap);
}

/// An OffscreenCanvas's usability; `bad` when no owner installed one.
pub fn offscreenCanvasUsability(canvas: *runtime.Instance) Usability {
    const steps = implementation.read().offscreen_canvas_usability orelse return .bad;
    return steps(canvas);
}

/// An img element's usability; `bad` when no owner installed one.
pub fn imageUsability(image: *runtime.Instance) Usability {
    const steps = implementation.read().image_usability orelse return .bad;
    return steps(image);
}

/// A canvas element's usability; `bad` when no owner installed one.
pub fn canvasUsability(canvas: *runtime.Instance) Usability {
    const steps = implementation.read().canvas_usability orelse return .bad;
    return steps(canvas);
}

/// "Check the usability of the image argument" (4.12.5.1.9) for a
/// CanvasImageSource, switching on its type; null for a VideoFrame, which no
/// owner answers yet (TODO: its display size and [[Detached]]). An SVG image
/// element is "not fully decodable" - Crane does not fetch its href yet
/// (TODO: SVG image loading, an img's twin), so its image never becomes
/// available - and is bad, as an img not yet loaded is. A video's
/// readyState is not modelled past HAVE_NOTHING: bad.
pub fn canvasImageUsability(image: typedefs.CanvasImageSource) ?Usability {
    return switch (image) {
        .htmlor_svgimage_element => |element| switch (element) {
            .htmlimage_element => |img| imageUsability(img),
            .svgimage_element => .bad,
        },
        .htmlcanvas_element => |canvas| canvasUsability(canvas),
        .image_bitmap => |image_bitmap| imageBitmapUsability(image_bitmap),
        .offscreen_canvas => |canvas| offscreenCanvasUsability(canvas),
        .htmlvideo_element => .bad,
        .video_frame => null,
    };
}

/// `context`'s output bitmap, if it has one: a CanvasRenderingContext2D's
/// or an OffscreenCanvasRenderingContext2D's (dom.canvas_2d).
pub fn outputBitmap(context: *runtime.Instance) ?*OutputBitmap {
    const state = canvas_2d.stateOf(context) orelse return null;
    return &state.bitmap;
}

pub fn attachContext(context: *runtime.Instance, canvas: *runtime.Instance, width: u32, height: u32, settings: canvas_2d.Settings) !void {
    const steps = implementation.read().attach_context orelse return error.NotSupported;
    return steps(context, canvas, width, height, settings);
}

pub fn setBitmapDimensions(context: *runtime.Instance, width: u32, height: u32) !void {
    const steps = implementation.read().set_bitmap_dimensions orelse return error.NotSupported;
    return steps(context, width, height);
}

// ---------------------------------------------------------------------------
// Pixel arithmetic shared by the context's operations
// ---------------------------------------------------------------------------

/// `component` * `alpha` / 255, rounded: straight to premultiplied.
pub fn premultiply(component: u8, alpha: u8) u8 {
    const product = @as(u32, component) * alpha + 128;
    return @intCast((product + (product >> 8)) >> 8);
}

/// `component` * 255 / `alpha`, rounded and clamped: premultiplied to
/// straight. Alpha 0 is transparent black.
pub fn unpremultiply(component: u8, alpha: u8) u8 {
    if (alpha == 0) return 0;
    if (alpha == 255) return component;
    const value = (@as(u32, component) * 255 + alpha / 2) / alpha;
    return @intCast(@min(value, 255));
}

/// Source-over (Compositing 9.1.4 with the default operator) of one
/// premultiplied pixel onto another: co = cs + cb x (1 - as).
pub fn sourceOver(destination: *[4]u8, source: [4]u8) void {
    const inverse = 255 - source[3];
    for (destination, source) |*d, s| {
        d.* = @intCast(@min(@as(u32, s) + premultiply(d.*, inverse), 255));
    }
}

test "premultiply and unpremultiply round opaque and transparent pixels exactly" {
    for (0..256) |c| {
        try std.testing.expectEqual(@as(u8, @intCast(c)), premultiply(@intCast(c), 255));
        try std.testing.expectEqual(@as(u8, 0), premultiply(@intCast(c), 0));
        try std.testing.expectEqual(@as(u8, @intCast(c)), unpremultiply(@intCast(c), 255));
    }
    try std.testing.expectEqual(@as(u8, 0), unpremultiply(200, 0));
    // round(224 * 41 / 255) = 36; back: round(36 * 255 / 41) = 224.
    try std.testing.expectEqual(@as(u8, 36), premultiply(224, 41));
    try std.testing.expectEqual(@as(u8, 224), unpremultiply(36, 41));
}

test "source-over: an opaque source replaces, a transparent one leaves the destination" {
    var d: [4]u8 = .{ 10, 20, 30, 255 };
    sourceOver(&d, .{ 1, 2, 3, 255 });
    try std.testing.expectEqualSlices(u8, &.{ 1, 2, 3, 255 }, &d);
    sourceOver(&d, .{ 0, 0, 0, 0 });
    try std.testing.expectEqualSlices(u8, &.{ 1, 2, 3, 255 }, &d);
    // Half-transparent red over opaque blue: (128, 0, 0, 128) + blue x 127/255.
    var blue: [4]u8 = .{ 0, 0, 255, 255 };
    sourceOver(&blue, .{ 128, 0, 0, 128 });
    try std.testing.expectEqualSlices(u8, &.{ 128, 0, 127, 255 }, &blue);
}
