//! HTML 4.12.5.1 (CanvasRenderingContext2D) and 4.12.5.3.1
//! (OffscreenCanvasRenderingContext2D): the state a 2D rendering context
//! keeps - its output bitmap and the drawing state the context's mixins
//! read and write (the fill and stroke styles, the dash list) - and the
//! painting those mixins share. The two context interfaces include the same
//! mixins (CanvasFillStrokeStyles, CanvasPathDrawingStyles, CanvasRect,
//! CanvasImageData, CanvasDrawImage), and a mixin's members are implemented
//! once, in the mixin's impl: each context owns a `Context2D` and installs
//! the step that finds it (`stateOf`), so the mixins never name a context's
//! impl.
//!
//! The drawing state (4.12.5.1.3) is one value, `DrawingState`, which
//! save() pushes and restore() pops whole: it holds the current
//! transformation matrix and the clipping region too. The current default
//! path (4.12.5.1.13) is the context's, outside the drawing state.
//!
//! Painting: Crane 0.1 has no rasterizer (the user's rulings on GitHub #221:
//! the 2D context's state and steps are the spec's, the rasterization a
//! renderer's - and [ruling user-canvas-a], 2026-12-09, "paint where the
//! answer is exact"). Rectangles (fillRect, strokeRect, clearRect) and
//! images (drawImage) are painted only while the current transformation
//! matrix is axis-aligned and no clipping region is set, and only in a
//! solid color (a rectangle) or with alpha 1, no shadow, source-over and no
//! filter (an image) - `exactPainting`, `exactImagePainting`; otherwise
//! nothing is painted. putImageData always writes: it is no drawing, "not
//! affected by the current transformation matrix, the current clipping
//! region, global alpha, shadows, or the current compositing operator"
//! (4.12.5.1.16; [ruling canvas1-5]). Paths and text paint nothing.
//! Shadows, filters, the compositing operator other than source-over,
//! dashes and round or bevel joins are kept in the state and read back, as
//! the attributes require, but not painted.
//!
//! A fill or stroke style can be a CanvasGradient or a CanvasPattern, which
//! the getters must return as the very object they were given for as long
//! as a drawing state holds it - the current one or one save() pushed. The
//! context keeps each such object through a traced edge from its own
//! wrapper (engine.traceChildChecked), one slot per style and state depth
//! (`styleSlot`), as Blink's CanvasRenderingContext2DState traces its
//! CanvasStyle members.
//!
//! lint-impls: hook for CanvasRenderingContext2D, OffscreenCanvasRenderingContext2D

const std = @import("std");
const Allocator = std.mem.Allocator;
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const dictionaries = @import("dictionaries");
const webidl = @import("webidl");
const css = @import("css");
const enums = @import("enums");
const engine = @import("engine");
const invariant = @import("invariant");
const image_sources = @import("image_sources.zig");
const canvas_path = @import("canvas_path.zig");
const same_object = @import("same_object.zig");
const fire_event = @import("fire_event.zig");
const node_holds = @import("node_holds.zig");
const update_the_rendering = @import("update_the_rendering.zig");

/// A CSS color as a 2D context keeps it: sRGB with 8-bit channels and 8-bit
/// alpha, as Chrome, Firefox and Safari keep a canvas color (their
/// serialization of it is 8-bit quantized: fillStyle = "rgba(0,0,0,0.3)"
/// reads back as alpha 0.3 = 77/255).
pub const Color = struct {
    r: u8,
    g: u8,
    b: u8,
    a: u8,

    pub const black: Color = .{ .r = 0, .g = 0, .b = 0, .a = 255 };
    pub const transparent_black: Color = .{ .r = 0, .g = 0, .b = 0, .a = 0 };

    /// The color premultiplied by its alpha scaled by `coverage` (0-1): the
    /// premultiplied source a shape covering that much of a pixel paints.
    fn premultipliedSource(self: Color, coverage: f64) [4]u8 {
        const alpha: u8 = @intFromFloat(@round(@as(f64, @floatFromInt(self.a)) * std.math.clamp(coverage, 0, 1)));
        return .{
            image_sources.premultiply(self.r, alpha),
            image_sources.premultiply(self.g, alpha),
            image_sources.premultiply(self.b, alpha),
            alpha,
        };
    }
};

/// A fill or stroke style (4.12.5.1.10): "either CSS colors,
/// CanvasPatterns, or CanvasGradients". The objects are kept alive by the
/// context's traced edges (`Context2D.setStyle`), never by the state alone.
pub const Style = union(enum) {
    color: Color,
    gradient: *runtime.Instance,
    pattern: *runtime.Instance,

    /// The CanvasGradient or CanvasPattern this style holds; null for a
    /// color.
    pub fn object(self: Style) ?*runtime.Instance {
        return switch (self) {
            .color => null,
            .gradient, .pattern => |held| held,
        };
    }
};

/// Which of the two styles.
pub const StyleKind = enum { fill, stroke };

/// A CanvasGradient's kind and geometry, as its factory was given them
/// (4.12.5.1.10): the line of a linear gradient, the two circles of a
/// radial one, the start angle and center of a conic one.
pub const Gradient = union(enum) {
    linear: struct { x0: f64, y0: f64, x1: f64, y1: f64 },
    radial: struct { x0: f64, y0: f64, r0: f64, x1: f64, y1: f64, r1: f64 },
    conic: struct { start_angle: f64, x: f64, y: f64 },
};

/// A gradient's color stop: its offset, in [0, 1], and its color.
pub const ColorStop = struct {
    offset: f64,
    color: Color,
};

/// addColorStop() step 4: "place a new stop on the gradient, at offset
/// offset ... If multiple stops are added at the same offset on a gradient,
/// then they must be placed in the order added": `stops` stays sorted by
/// offset, a new stop after every stop at an offset no greater than its.
pub fn placeStop(allocator: Allocator, stops: *std.ArrayList(ColorStop), stop: ColorStop) Allocator.Error!void {
    var index = stops.items.len;
    while (index > 0 and stops.items[index - 1].offset > stop.offset) index -= 1;
    try stops.insert(allocator, index, stop);
}

/// A CanvasPattern's repetition behavior (createPattern step 5's four
/// values).
pub const Repetition = enum { repeat, repeat_x, repeat_y, no_repeat };

/// createPattern() steps 4-5: the repetition behavior `text` names - the
/// empty string is "repeat" - or null for anything else (a SyntaxError):
/// "identical to" one of the four, so case-sensitive.
pub fn parseRepetition(text: []const u8) ?Repetition {
    if (text.len == 0) return .repeat;
    const names = [_]struct { []const u8, Repetition }{
        .{ "repeat", .repeat }, .{ "repeat-x", .repeat_x }, .{ "repeat-y", .repeat_y }, .{ "no-repeat", .no_repeat },
    };
    for (names) |entry| if (std.mem.eql(u8, text, entry[0])) return entry[1];
    return null;
}

/// getContext()'s step 1 - "If options is not an object, then set options
/// to null" (HTMLCanvasElement's and OffscreenCanvas's alike) - then the 2D
/// context creation algorithm's step 1 (and the offscreen one's): "Let
/// settings be the result of converting options to the dictionary type
/// CanvasRenderingContext2DSettings. (This can throw an exception.)" - in
/// `realm`, with what it throws rethrown there (error.ExceptionPending). A
/// null options converts to every member's default.
pub fn convertSettings(realm: runtime.Context, options: runtime.JSValue, allocator: Allocator) (engine.Error || error{ExceptionPending})!Settings {
    if (engine.typeOf(realm, options) != .object) return .{};
    const result = try engine.convertFromJS(dictionaries.CanvasRenderingContext2DSettings, .{}, realm, options, allocator);
    switch (result) {
        .normal => |held| {
            defer held.release(allocator);
            return Settings.from(held.value);
        },
        .throw => |exception| {
            defer exception.release();
            try engine.throwValue(realm, exception.value);
            return error.ExceptionPending;
        },
    }
}

/// The clipping region (4.12.5.1.13): "the largest infinite surface"
/// (null) intersected with the area of each path clip() was given, each
/// under its fill rule, implicitly closed. Kept as a chain, newest first,
/// shared by every drawing state that holds it (save() copies a reference,
/// not the paths). OWNED by its references.
pub const Clip = struct {
    allocator: Allocator,
    references: usize = 1,
    /// The region this one was intersected with; null for the whole
    /// surface.
    parent: ?*Clip,
    /// The path's commands as the clip steps got them: the intended path
    /// in the canvas's coordinate space (a Path2D transformed by the
    /// current transformation matrix).
    path: canvas_path.Path,
    rule: enums.CanvasFillRule,

    fn retain(self: *Clip) *Clip {
        self.references += 1;
        return self;
    }

    fn release(self: *Clip) void {
        var next: ?*Clip = self;
        while (next) |clip| {
            clip.references -= 1;
            if (clip.references > 0) return;
            next = clip.parent;
            clip.path.deinit(clip.allocator);
            clip.allocator.destroy(clip);
        }
    }
};

/// A canvas bitmap larger than this many pixels (Blink's limit, 2^28: 1 GiB
/// of RGBA8) gets no pixels: it is 0 x 0, so nothing is drawn on it and it
/// reads back as transparent black.
pub const max_bitmap_pixels: u64 = 1 << 28;

/// The compositing and blending operators (4.12.5.1.17): the values
/// Compositing and Blending 1's <blend-mode> and <composite-mode> take
/// (HTML's [COMPOSITE] reference), in the order of `operators`.
pub const operators = [_][]const u8{
    // <composite-mode>
    "clear",          "copy",       "source-over",     "destination-over", "source-in",
    "destination-in", "source-out", "destination-out", "source-atop",      "destination-atop",
    "xor",            "lighter",
    // <blend-mode>
       "normal",          "multiply",         "screen",
    "overlay",        "darken",     "lighten",         "color-dodge",      "color-burn",
    "hard-light",     "soft-light", "difference",      "exclusion",        "hue",
    "saturation",     "color",      "luminosity",
};
const source_over: u8 = 2;

/// A context's drawing state (4.12.5.1.3), as one value: everything it
/// consists of that this context models, each at its initial value. The
/// owned strings are null at their initial value. Copy it only with
/// `clone`; free it with `deinit`.
pub const DrawingState = struct {
    /// 4.12.5.1.8: "When an object implementing the CanvasTransform
    /// interface is created, its transformation matrix must be initialized
    /// to the identity matrix."
    transform: canvas_path.Transform = .identity,
    /// 4.12.5.1.13: "When the context is initialized, its current clipping
    /// region must be set to the largest infinite surface" - null. A
    /// reference, OWNED.
    clip: ?*Clip = null,
    /// The dash list (CanvasPathDrawingStyles), OWNED.
    line_dash: []f64 = &.{},
    line_dash_offset: f64 = 0,
    /// "Initially, both must be the result of parsing the string
    /// "#000000"."
    fill_style: Style = .{ .color = Color.black },
    stroke_style: Style = .{ .color = Color.black },
    /// 4.12.5.1.4: "initially ... 1.0", "butt", "miter", "10.0".
    line_width: f64 = 1.0,
    line_cap: enums.CanvasLineCap = ._butt_,
    line_join: enums.CanvasLineJoin = ._miter_,
    miter_limit: f64 = 10.0,
    /// 4.12.5.1.17: global alpha 1.0; the operator an index into
    /// `operators`, initially source-over.
    global_alpha: f64 = 1.0,
    composite_operator: u8 = source_over,
    /// 4.12.5.1.19: offsets and blur 0; the shadow color transparent black.
    shadow_offset_x: f64 = 0,
    shadow_offset_y: f64 = 0,
    shadow_blur: f64 = 0,
    shadow_color: Color = Color.transparent_black,
    /// 4.12.5.1.20: the current filter, a string, initially "none"; OWNED.
    filter: ?[]u8 = null,
    /// 4.12.5.1.5: the font, the serialization of the computed font,
    /// initially "10px sans-serif"; OWNED.
    font: ?[]u8 = null,
    text_align: enums.CanvasTextAlign = ._start_,
    text_baseline: enums.CanvasTextBaseline = ._alphabetic_,
    direction: enums.CanvasDirection = ._inherit_,
    /// The letter and word spacing, serialized CSS <length>s, initially
    /// "0px"; OWNED.
    letter_spacing: ?[]u8 = null,
    word_spacing: ?[]u8 = null,
    font_kerning: enums.CanvasFontKerning = ._auto_,
    font_stretch: enums.CanvasFontStretch = ._normal_,
    font_variant_caps: enums.CanvasFontVariantCaps = ._normal_,
    text_rendering: enums.CanvasTextRendering = ._auto_,
    /// The language, initially "inherit"; OWNED.
    lang: ?[]u8 = null,
    /// 4.12.5.1.18: true, and "low".
    image_smoothing_enabled: bool = true,
    image_smoothing_quality: enums.ImageSmoothingQuality = ._low_,

    pub const initial_filter = "none";
    pub const initial_font = "10px sans-serif";
    pub const initial_spacing = "0px";
    pub const initial_lang = "inherit";

    /// A copy owning copies of the strings and the dash list.
    pub fn clone(self: *const DrawingState, allocator: Allocator) Allocator.Error!DrawingState {
        var copy = self.*;
        copy.line_dash = &.{};
        copy.filter = null;
        copy.font = null;
        copy.letter_spacing = null;
        copy.word_spacing = null;
        copy.lang = null;
        copy.clip = null;
        errdefer copy.deinit(allocator);
        if (self.clip) |clip| copy.clip = clip.retain();
        if (self.line_dash.len > 0) copy.line_dash = try allocator.dupe(f64, self.line_dash);
        inline for (.{ "filter", "font", "letter_spacing", "word_spacing", "lang" }) |name| {
            if (@field(self, name)) |text| @field(copy, name) = try allocator.dupe(u8, text);
        }
        return copy;
    }

    pub fn deinit(self: *DrawingState, allocator: Allocator) void {
        if (self.clip) |clip| clip.release();
        if (self.line_dash.len > 0) allocator.free(self.line_dash);
        inline for (.{ "filter", "font", "letter_spacing", "word_spacing", "lang" }) |name| {
            if (@field(self, name)) |text| allocator.free(text);
        }
        self.* = .{};
    }

    /// Replace the owned string `field` (one of the optional string fields)
    /// with a copy of `text`; its initial value when `text` is `initial`.
    pub fn setText(self: *DrawingState, allocator: Allocator, comptime field: []const u8, text: []const u8, initial: []const u8) Allocator.Error!void {
        const copy: ?[]u8 = if (std.mem.eql(u8, text, initial)) null else try allocator.dupe(u8, text);
        if (@field(self, field)) |old| allocator.free(old);
        @field(self, field) = copy;
    }
};

/// CanvasSettings (4.12.5.1.2): what "initialize a CanvasSettings output
/// bitmap" set from the CanvasRenderingContext2DSettings the context was
/// created with, and getContextAttributes() returns.
pub const Settings = struct {
    alpha: bool = true,
    desynchronized: bool = false,
    color_space: enums.PredefinedColorSpace = ._srgb_,
    color_type: enums.CanvasColorType = ._unorm8_,
    will_read_frequently: bool = false,

    /// "Initialize a CanvasSettings output bitmap" steps 1-3 and 5-6 from
    /// `settings`, the converted dictionary: each member its value, or its
    /// IDL default when absent. (Step 4's tone mapping is not in the IDL
    /// Crane's bindings are generated from.)
    pub fn from(settings: dictionaries.CanvasRenderingContext2DSettings) Settings {
        return .{
            .alpha = settings.alpha orelse true, // 1.
            .desynchronized = settings.desynchronized orelse false, // 2.
            .color_space = settings.colorSpace orelse ._srgb_, // 3.
            .color_type = settings.colorType orelse ._unorm8_, // 5.
            .will_read_frequently = settings.willReadFrequently orelse false, // 6.
        };
    }
};

/// The context object a `Context2D` is the state of, and the engine's steps
/// for the edges from it that keep its styles' objects: the context's impl
/// gives `Owner.of(instance)`, so this module's own tests, which make states
/// no object owns, link no engine.
pub const Owner = struct {
    instance: *runtime.Instance,
    trace: *const fn (owner: *runtime.Instance, child: *runtime.Instance, slot: engine.TracedSlot) engine.Error!void,
    forget: *const fn (owner: *runtime.Instance, slot: engine.TracedSlot) void,

    /// `instance`'s edges, drawn and ended by engine.traceChildChecked and
    /// engine.forgetTracedChild.
    pub fn of(instance: *runtime.Instance) Owner {
        return .{ .instance = instance, .trace = traceEdge, .forget = forgetEdge };
    }

    fn traceEdge(owner: *runtime.Instance, child: *runtime.Instance, slot: engine.TracedSlot) engine.Error!void {
        return engine.traceChildChecked(owner, child, slot);
    }

    fn forgetEdge(owner: *runtime.Instance, slot: engine.TracedSlot) void {
        engine.forgetTracedChild(owner, slot);
    }
};

/// A 2D rendering context's state: its output bitmap (shared with its
/// canvas), its drawing state and the stack save() pushes it on, and its
/// current default path.
pub const Context2D = struct {
    allocator: Allocator,
    /// The context object this state is, and the edges that keep its
    /// styles' objects (`Owner`). Null for a state no object owns (a unit
    /// test's): no edges are drawn then.
    owner: ?Owner = null,
    /// The output bitmap: premultiplied RGBA8 with its origin-clean flag.
    bitmap: image_sources.OutputBitmap,
    /// The current drawing state.
    drawing: DrawingState = .{},
    /// The drawing state stack (4.12.5.1.3), OWNED.
    stack: std.ArrayList(DrawingState) = .empty,
    /// The current default path (4.12.5.1.13): "not part of the drawing
    /// state", in the canvas's coordinate space (its points were mapped by
    /// the current transformation matrix as they were added). OWNED.
    path: canvas_path.Path = .{},
    /// The settings the context was created with.
    settings: Settings = .{},
    /// CanvasState's context lost flag: "initialized to false when the
    /// object is created", updated by HTML 8.1.7.3 step 13
    /// (`runContextLostSteps`). Automatic GPU/driver loss detection is
    /// `needs-renderer` (Crane uses CPU bitmaps with no GPU).
    context_lost: bool = false,

    pub fn init(allocator: Allocator) Context2D {
        return .{ .allocator = allocator, .bitmap = .{ .allocator = allocator } };
    }

    /// "Reset the rendering context to its default state" (4.12.5.1.3)
    /// steps 2-4: 2. empty the list of subpaths in the current default
    /// path; 3. clear the drawing state stack; 4. reset everything the
    /// drawing state consists of to its initial values. Step 1, clearing
    /// the bitmap, is the caller's ("set bitmap dimensions" resizes it;
    /// reset() clears it: `clearBitmap`). The edges that kept the styles'
    /// objects end with the states that held them.
    pub fn reset(self: *Context2D) void {
        self.path.clear(); // 2.
        const current_depth = self.stack.items.len;
        for (self.stack.items, 0..) |*saved, depth| {
            self.forgetStyles(saved, depth);
            saved.deinit(self.allocator);
        }
        self.stack.clearRetainingCapacity(); // 3.
        self.forgetStyles(&self.drawing, current_depth);
        self.drawing.deinit(self.allocator); // 4.
    }

    /// save(): "push a copy of the current drawing state onto the drawing
    /// state stack". The copy keeps the edges the current state had at its
    /// depth; the current state, one deeper now, gets edges of its own.
    pub fn save(self: *Context2D) (Allocator.Error || engine.Error)!void {
        var copy = try self.drawing.clone(self.allocator);
        errdefer copy.deinit(self.allocator);
        try self.stack.ensureUnusedCapacity(self.allocator, 1);
        const depth = self.stack.items.len + 1;
        try self.traceStyle(.fill, depth, self.drawing.fill_style);
        self.traceStyle(.stroke, depth, self.drawing.stroke_style) catch |err| {
            self.forgetStyle(.fill, depth, self.drawing.fill_style);
            return err;
        };
        self.stack.appendAssumeCapacity(copy);
    }

    /// restore(): "pop the top entry in the drawing state stack, and reset
    /// the drawing state it describes. If there is no saved state, then the
    /// method must do nothing." The popped state already has its edges, at
    /// its depth; the replaced state's end.
    pub fn restore(self: *Context2D) void {
        if (self.stack.items.len == 0) return;
        self.forgetStyles(&self.drawing, self.stack.items.len);
        const saved = self.stack.pop().?;
        self.drawing.deinit(self.allocator);
        self.drawing = saved;
    }

    /// Set the current fill or stroke style to `style`, keeping a
    /// CanvasGradient or CanvasPattern it holds - and no longer the object
    /// it replaces. Fails, changing nothing, when the edge could not be
    /// drawn (engine.traceChildChecked).
    pub fn setStyle(self: *Context2D, kind: StyleKind, style: Style) engine.Error!void {
        const depth = self.stack.items.len;
        const slot = switch (kind) {
            .fill => &self.drawing.fill_style,
            .stroke => &self.drawing.stroke_style,
        };
        // A new object replaces the edge in the slot; a color ends it.
        if (style.object() != null) {
            try self.traceStyle(kind, depth, style);
        } else {
            self.forgetStyle(kind, depth, slot.*);
        }
        slot.* = style;
    }

    /// clip()'s clip steps for an intended path already in the canvas's
    /// coordinate space: "create a new clipping region by calculating the
    /// intersection of context's current clipping region and the area
    /// described by the intended path ... The new clipping region replaces
    /// the current clipping region." `path` is copied.
    pub fn clip(self: *Context2D, path: []const canvas_path.Command, rule: enums.CanvasFillRule) Allocator.Error!void {
        const region = try self.allocator.create(Clip);
        errdefer self.allocator.destroy(region);
        var copy: canvas_path.Path = .{};
        try copy.appendTransformed(self.allocator, path, .identity);
        // The current region's reference moves to the new region, its parent.
        region.* = .{ .allocator = self.allocator, .parent = self.drawing.clip, .path = copy, .rule = rule };
        self.drawing.clip = region;
    }

    /// Step 1 of resetting to the default state: "Clear canvas's bitmap to
    /// transparent black." A context whose alpha is false keeps every
    /// pixel's alpha at 1.0 - "attempts to change the alpha component of any
    /// pixel must be silently ignored", so its bitmap "starts off as opaque
    /// black" and clears to it (4.12.5.1.2).
    pub fn clearBitmap(self: *Context2D) void {
        @memset(self.bitmap.pixels, 0);
        if (self.settings.alpha) return;
        var i: usize = 3;
        while (i < self.bitmap.pixels.len) : (i += 4) self.bitmap.pixels[i] = 255;
    }

    pub fn deinit(self: *Context2D) void {
        self.reset();
        self.stack.deinit(self.allocator);
        self.path.deinit(self.allocator);
        self.bitmap.deinit();
    }

    /// The traced-edge slot of the `kind` style of the drawing state at
    /// `depth` (the current state's depth is the stack's length).
    fn styleSlot(buffer: *[48]u8, kind: StyleKind, depth: usize) engine.TracedSlot {
        return .{ .name = std.fmt.bufPrint(buffer, "canvas2d.{s}.{d}", .{ @tagName(kind), depth }) catch |err| invariant.unexpected(err, @src()) };
    }

    /// Keep the object `style` holds, if any, in the slot of `kind` at
    /// `depth`.
    fn traceStyle(self: *Context2D, kind: StyleKind, depth: usize, style: Style) engine.Error!void {
        const owner = self.owner orelse return;
        const object = style.object() orelse return;
        var buffer: [48]u8 = undefined;
        try owner.trace(owner.instance, object, styleSlot(&buffer, kind, depth));
    }

    /// End the edge that kept the object `style` holds, if any, in the slot
    /// of `kind` at `depth`.
    fn forgetStyle(self: *Context2D, kind: StyleKind, depth: usize, style: Style) void {
        const owner = self.owner orelse return;
        if (style.object() == null) return;
        var buffer: [48]u8 = undefined;
        owner.forget(owner.instance, styleSlot(&buffer, kind, depth));
    }

    fn forgetStyles(self: *Context2D, state: *const DrawingState, depth: usize) void {
        self.forgetStyle(.fill, depth, state.fill_style);
        self.forgetStyle(.stroke, depth, state.stroke_style);
    }
};

/// The step each kind of context installs: its Context2D, or null for an
/// object that is not that kind (or whose state is gone).
pub const StateOf = *const fn (context: *runtime.Instance) ?*Context2D;

/// The steps OffscreenCanvasRenderingContext2D installs: its state, and
/// the resize its OffscreenCanvas's width and height setters run.
pub const OffscreenSteps = struct {
    state_of: StateOf,
    /// "Reset the rendering context to its default state and resize the
    /// OffscreenCanvas object's bitmap to the new values of the width and
    /// height attributes" (4.12.5.3).
    set_bitmap_dimensions: *const fn (context: *runtime.Instance, width: u64, height: u64) anyerror!void,
};

/// CanvasRenderingContext2D's installHooks (the step lives in
/// dom.image_sources' one hook table).
pub fn installElementContext(state_of: StateOf) void {
    image_sources.installElementContextState(state_of);
}

/// OffscreenCanvasRenderingContext2D's installHooks.
pub fn installOffscreenContext(steps: OffscreenSteps) void {
    image_sources.installOffscreenContextSteps(steps);
}

/// The OffscreenCanvas width and height setters' steps for its 2d context
/// `context`.
pub fn resizeOffscreen(context: *runtime.Instance, width: u64, height: u64) !void {
    const offscreen = image_sources.installed().offscreen_context orelse return error.NotSupported;
    return offscreen.set_bitmap_dimensions(context, width, height);
}

/// `context`'s state: a CanvasRenderingContext2D's or an
/// OffscreenCanvasRenderingContext2D's; null for anything else.
pub fn stateOf(context: *runtime.Instance) ?*Context2D {
    const table = image_sources.installed();
    if (table.element_context_state) |element| if (element(context)) |state| return state;
    const offscreen = table.offscreen_context orelse return null;
    return offscreen.state_of(context);
}

// ---------------------------------------------------------------------------
// Colors (4.12.5.1.10)
// ---------------------------------------------------------------------------

/// HTML "parse a CSS <color> value" for a fill or stroke style given
/// `text`: the color, or null on failure. With no context element,
/// currentcolor is opaque black (CSS Color 4 4.5 step 2: the initial value
/// of 'color' - an OffscreenCanvas's context, and a canvas element's until
/// its computed 'color' is read here: stated, the element's own color is
/// not consulted yet).
pub fn parseColor(text: []const u8) ?Color {
    // The parser's scratch on the stack: its error set has no OutOfMemory,
    // so an allocation failure would read as "not a color".
    var buffer: [4096]u8 = undefined;
    var fixed = std.heap.FixedBufferAllocator.init(&buffer);
    const float = css.ColorParser.parseWithoutContext(text, fixed.allocator()) catch return null;
    const quantized = float.quantize();
    return .{
        .r = quantized.r,
        .g = quantized.g,
        .b = quantized.b,
        .a = @intFromFloat(@round(std.math.clamp(quantized.a, 0, 1) * 255)),
    };
}

/// The serialization of `color` with HTML-compatible serialization
/// requested (CSS Color 4 15.2 / HTML 4.12.5.1.10): "#rrggbb" in lowercase
/// hex when opaque, otherwise "rgba(r, g, b, a)" with the alpha in its
/// shortest form at 8 bits. OWNED by `allocator`.
pub fn serializeColor(allocator: Allocator, color: Color) Allocator.Error![]u8 {
    if (color.a == 255) return std.fmt.allocPrint(allocator, "#{x:0>2}{x:0>2}{x:0>2}", .{ color.r, color.g, color.b });
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(allocator);
    try css.style_values.serializeRgba(.{ .r = color.r, .g = color.g, .b = color.b, .a = @as(f32, @floatFromInt(color.a)) / 255 }, &out, allocator);
    return out.toOwnedSlice(allocator);
}

// ---------------------------------------------------------------------------
// Text styles (4.12.5.1.5) and filters (4.12.5.1.20)
// ---------------------------------------------------------------------------

const Block = css.declarations.DeclarationBlock;

/// Whether every longhand of `block`'s declaration of `longhands` is a value:
/// no CSS-wide keyword ("without supporting property-independent style sheet
/// syntax like 'inherit'"), and no var() (property-independent too).
fn plainValues(block: *const Block, longhands: []const css.properties.Longhand) bool {
    for (longhands) |l| {
        const declaration = block.get(l) orelse return false;
        switch (declaration.value) {
            .css_wide => return false,
            .value => |v| if (v == .pending) return false,
        }
    }
    return true;
}

/// The `font` setter's parsing (4.12.5.1.5): `text` parsed as a CSS
/// <'font'> value without CSS-wide keywords, computed - "with the
/// 'line-height' component forced to 'normal', with the 'font-size'
/// component converted to CSS pixels" - and serialized as the getter
/// returns it, "with no 'line-height' component". OWNED; null when it does
/// not parse (the setter then ignores it). Relative sizes and weights are
/// computed against "the normal-weight 10px sans-serif default". TODO: a
/// canvas element being rendered is the font style source object, its
/// computed font the base instead; the element is not consulted yet (as
/// parseColor's currentcolor is not).
pub fn parseFont(allocator: Allocator, text: []const u8) Allocator.Error!?[]u8 {
    const options: css.properties.ParseOptions = .{ .allocator = allocator };
    var block = Block.init(allocator);
    defer block.deinit();
    if (!try block.setProperty(options, "font", text, "")) return null;
    const longhands = &css.font_shorthand.longhands;
    if (!plainValues(&block, longhands)) return null;

    var default_block = Block.init(allocator);
    defer default_block.deinit();
    _ = try default_block.setProperty(options, "font", DrawingState.initial_font, "");
    const default_style = try css.cascade.cascade(.{ .allocator = allocator, .parent = null }, &.{.{ .block = &default_block, .source = .{ .origin = .author } }});
    defer default_style.destroy();
    const style = try css.cascade.cascade(.{ .allocator = allocator, .parent = default_style }, &.{.{ .block = &block, .source = .{ .origin = .author } }});
    defer style.destroy();

    var assigned: [longhands.len]css.properties.Assigned = undefined;
    for (longhands, 0..) |l, i| assigned[i] = .{ .value = if (l == .line_height) css.style_values.Value.kw(.normal) else style.get(l) };
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(allocator);
    if (!try css.properties.serializeShorthand(.font, &assigned, .computed, &out, allocator)) {
        out.deinit(allocator);
        return null;
    }
    return try out.toOwnedSlice(allocator);
}

/// The letterSpacing and wordSpacing setters' parsing: `text` as a CSS
/// <length>, serialized; OWNED, or null when it is not one (ignored then).
pub fn parseLength(allocator: Allocator, text: []const u8) Allocator.Error!?[]u8 {
    const options: css.properties.ParseOptions = .{ .allocator = allocator };
    var stream = css.properties.Stream.init(text);
    // outline-offset's grammar is exactly <length>, of either sign.
    const value = (try css.properties.parseLonghand(options, .outline_offset, &stream)) orelse return null;
    defer value.release();
    if (!stream.atEnd()) return null;
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(allocator);
    try css.properties.serializeValue(.outline_offset, value, &out, allocator);
    return try out.toOwnedSlice(allocator);
}

/// The filter setter's step 2: whether `text` parses as a
/// <filter-value-list> with no property-independent syntax.
pub fn isFilterValueList(allocator: Allocator, text: []const u8) Allocator.Error!bool {
    var block = Block.init(allocator);
    defer block.deinit();
    if (!try block.setProperty(.{ .allocator = allocator }, "filter", text, "")) return false;
    if (!plainValues(&block, &.{.filter})) return false;
    // `none` is filter's other value, not a <filter-value-list> (step 1
    // takes the exact string "none").
    const declaration = block.get(.filter).?;
    return !declaration.value.value.isKeyword(.none);
}

// ---------------------------------------------------------------------------
// Painting (4.12.5.1.14, CanvasRect)
// ---------------------------------------------------------------------------

/// An axis-aligned rectangle in bitmap coordinates, with a positive size.
pub const Rect = struct {
    left: f64,
    top: f64,
    right: f64,
    bottom: f64,

    /// The rectangle with corners (x, y) and (x + w, y + h): a negative
    /// width or height puts the corner on the other side.
    pub fn of(x: f64, y: f64, w: f64, h: f64) Rect {
        return .{ .left = @min(x, x + w), .top = @min(y, y + h), .right = @max(x, x + w), .bottom = @max(y, y + h) };
    }

    fn isEmpty(self: Rect) bool {
        return !(self.right > self.left and self.bottom > self.top);
    }

    /// The fraction of the pixel at (column, row) this rectangle covers.
    fn coverage(self: Rect, column: usize, row: usize) f64 {
        const x: f64 = @floatFromInt(column);
        const y: f64 = @floatFromInt(row);
        const width = @min(x + 1, self.right) - @max(x, self.left);
        const height = @min(y + 1, self.bottom) - @max(y, self.top);
        if (width <= 0 or height <= 0) return 0;
        return width * height;
    }
};

/// The pixels of `bitmap` a shape could touch: its bounds, clamped to the
/// bitmap. Empty when it touches none.
const Span = struct {
    first_column: usize,
    end_column: usize,
    first_row: usize,
    end_row: usize,

    fn of(bitmap: *const image_sources.OutputBitmap, bounds: Rect) ?Span {
        const width: f64 = @floatFromInt(bitmap.width);
        const height: f64 = @floatFromInt(bitmap.height);
        const left = @max(bounds.left, 0);
        const top = @max(bounds.top, 0);
        const right = @min(bounds.right, width);
        const bottom = @min(bounds.bottom, height);
        if (!(right > left and bottom > top)) return null;
        return .{
            .first_column = @intFromFloat(@floor(left)),
            .end_column = @intFromFloat(@ceil(right)),
            .first_row = @intFromFloat(@floor(top)),
            .end_row = @intFromFloat(@ceil(bottom)),
        };
    }
};

/// Paint `color` over the area `outer` covers less what `inner` covers
/// (inner inside outer, or null), source-over, each pixel by its coverage
/// (the edges anti-aliased by area, as the browsers' rasterizers do).
fn paint(bitmap: *image_sources.OutputBitmap, outer: Rect, inner: ?Rect, color: Color) void {
    if (outer.isEmpty() or color.a == 0) return;
    const span = Span.of(bitmap, outer) orelse return;
    const stride = @as(usize, bitmap.width) * 4;
    var row = span.first_row;
    while (row < span.end_row) : (row += 1) {
        var column = span.first_column;
        while (column < span.end_column) : (column += 1) {
            var covered = outer.coverage(column, row);
            if (inner) |hole| if (!hole.isEmpty()) {
                covered -= hole.coverage(column, row);
            };
            if (covered <= 0) continue;
            const pixel: *[4]u8 = bitmap.pixels[row * stride + column * 4 ..][0..4];
            image_sources.sourceOver(pixel, color.premultipliedSource(covered));
        }
    }
}

/// A style's color with the global alpha applied (4.12.5.1.17: "an alpha
/// value that is applied to shapes and images before they are composited").
fn withGlobalAlpha(color: Color, global_alpha: f64) Color {
    var out = color;
    out.a = @intFromFloat(@round(@as(f64, @floatFromInt(color.a)) * std.math.clamp(global_alpha, 0, 1)));
    return out;
}

/// When painting now has an exact answer without a rasterizer: the
/// axis-aligned current transformation matrix, and the clipping region when
/// it is a rectangle - the user's ruling on GitHub #221 ([ruling
/// user-canvas-a], 2026-12-09: "paint where the answer is exact"):
/// rectangles and images are painted only while the matrix is axis-aligned
/// (a scale and a translation, applied to their corners) and the clipping
/// region is the whole surface or an axis-aligned rectangle (every path
/// clip() was given one, under the matrix it was given under: [ruling
/// canvas1-10]), which the shape is intersected with; with a rotating or
/// skewing matrix, or any other clip, nothing is painted - the renderer's
/// job, and Crane 0.1 has none. (The style's part of the rule is each
/// painter's: a solid color for a rectangle; for an image, a global alpha
/// of 1, no shadow, source-over and no filter.)
pub const Exact = struct {
    transform: canvas_path.Transform,
    /// The clipping region as a rectangle in the canvas's coordinate space;
    /// null for none (the whole surface).
    clip: ?Rect,

    /// `rect` within the clipping region.
    fn clipped(self: Exact, rect: Rect) Rect {
        const region = self.clip orelse return rect;
        return .{
            .left = @max(rect.left, region.left),
            .top = @max(rect.top, region.top),
            .right = @min(rect.right, region.right),
            .bottom = @min(rect.bottom, region.bottom),
        };
    }
};

pub fn exactPainting(state: *const Context2D) ?Exact {
    const t = state.drawing.transform;
    if (t.b != 0 or t.c != 0) return null;
    var region: ?Rect = null;
    var clip = state.drawing.clip;
    while (clip) |node| : (clip = node.parent) {
        const rect = rectangleOf(node.path.commands.items) orelse return null;
        // The browsers anti-alias a clip edge that falls inside a pixel: a
        // clip rectangle is exact only with every edge on a whole device
        // pixel ([ruling canvas1-10]).
        inline for (.{ rect.left, rect.top, rect.right, rect.bottom }) |edge| {
            if (!std.math.isFinite(edge) or @floor(edge) != edge) return null;
        }
        region = if (region) |r| (Exact{ .transform = t, .clip = r }).clipped(rect) else rect;
    }
    return .{ .transform = t, .clip = region };
}

/// The area of the path `commands` when it is one axis-aligned rectangle -
/// a single subpath of four corners joined by horizontal and vertical lines
/// (closed, or back at its first point; trailing subpaths of one point add
/// no area) - an empty rectangle for a path with no lines, and null for
/// anything else.
fn rectangleOf(commands: []const canvas_path.Command) ?Rect {
    var found: ?[4]canvas_path.Point = null;
    var current: [6]canvas_path.Point = undefined;
    var n: usize = 0;
    for (commands) |command| {
        switch (command) {
            .move => |p| {
                if (n >= 2) {
                    if (found != null) return null;
                    found = fourCorners(current[0..n]) orelse return null;
                }
                current[0] = p;
                n = 1;
            },
            .line => |p| {
                if (n > 0 and current[n - 1].x == p.x and current[n - 1].y == p.y) continue;
                if (n == current.len) return null;
                current[n] = p;
                n += 1;
            },
            .close => {},
            .quad, .cubic, .arc => return null,
        }
    }
    if (n >= 2) {
        if (found != null) return null;
        found = fourCorners(current[0..n]) orelse return null;
    }
    const c = found orelse return .{ .left = 0, .top = 0, .right = 0, .bottom = 0 };
    return .{
        .left = @min(@min(c[0].x, c[1].x), @min(c[2].x, c[3].x)),
        .top = @min(@min(c[0].y, c[1].y), @min(c[2].y, c[3].y)),
        .right = @max(@max(c[0].x, c[1].x), @max(c[2].x, c[3].x)),
        .bottom = @max(@max(c[0].y, c[1].y), @max(c[2].y, c[3].y)),
    };
}

/// The four corners of a subpath's points when they are an axis-aligned
/// rectangle (a last point back at the first dropped); null otherwise.
fn fourCorners(points: []const canvas_path.Point) ?[4]canvas_path.Point {
    var list = points;
    if (list.len == 5 and list[4].x == list[0].x and list[4].y == list[0].y) list = list[0..4];
    if (list.len != 4) return null;
    const p = list;
    const vertical_first = p[0].x == p[1].x and p[1].y == p[2].y and p[2].x == p[3].x and p[3].y == p[0].y;
    const horizontal_first = p[0].y == p[1].y and p[1].x == p[2].x and p[2].y == p[3].y and p[3].x == p[0].x;
    if (!vertical_first and !horizontal_first) return null;
    return p[0..4].*;
}

/// The rectangle (x, y, w, h) mapped by the axis-aligned matrix `t`.
fn mapped(t: canvas_path.Transform, x: f64, y: f64, w: f64, h: f64) Rect {
    return Rect.of(t.a * x + t.e, t.d * y + t.f, t.a * w, t.d * h);
}

/// fillRect(x, y, w, h) steps 2-3 (step 1, the non-finite check, is the
/// caller's): paint the rectangle, through the current transformation
/// matrix, with the fill style - only where that is exact
/// (`exactPainting`) and the style is a solid color.
pub fn fillRect(state: *Context2D, x: f64, y: f64, w: f64, h: f64) void {
    // 2. If either w or h are zero, then return.
    if (w == 0 or h == 0) return;
    const exact = exactPainting(state) orelse return;
    switch (state.drawing.fill_style) {
        .color => |color| paint(&state.bitmap, exact.clipped(mapped(exact.transform, x, y, w, h)), null, withGlobalAlpha(color, state.drawing.global_alpha)),
        .gradient, .pattern => {},
    }
}

/// clearRect(x, y, w, h) step 2: "Let pixels be the set of pixels in the
/// specified rectangle that also intersect the current clipping region",
/// cleared to transparent black - a pixel the rectangle only partly covers
/// keeps the uncovered part. The rectangle passes through the current
/// transformation matrix; cleared only where that is exact
/// (`exactPainting`: within a rectangular clip, none other).
pub fn clearRect(state: *Context2D, x: f64, y: f64, w: f64, h: f64) void {
    const exact = exactPainting(state) orelse return;
    const bitmap = &state.bitmap;
    const rect = exact.clipped(mapped(exact.transform, x, y, w, h));
    if (rect.isEmpty()) return;
    const span = Span.of(bitmap, rect) orelse return;
    const stride = @as(usize, bitmap.width) * 4;
    var row = span.first_row;
    while (row < span.end_row) : (row += 1) {
        var column = span.first_column;
        while (column < span.end_column) : (column += 1) {
            const covered = rect.coverage(column, row);
            if (covered <= 0) continue;
            const keep: u8 = @intFromFloat(@round((1 - std.math.clamp(covered, 0, 1)) * 255));
            const pixel: *[4]u8 = bitmap.pixels[row * stride + column * 4 ..][0..4];
            for (pixel) |*channel| channel.* = image_sources.premultiply(channel.*, keep);
            // alpha false: "clearRect() always results in opaque black
            // pixels" (4.12.5.1.2).
            if (!state.settings.alpha) pixel[3] = 255;
        }
    }
}

/// strokeRect(x, y, w, h) step 2: the path of the rectangle traced with the
/// line styles and filled with the stroke style, through the current
/// transformation matrix - only where that is exact (`exactPainting`) and
/// the style is a solid color. The line is traced in the rectangle's own
/// space, so an axis-aligned matrix scales its width per axis: half the
/// width times |a| across the vertical sides, times |d| across the
/// horizontal ones. Both w and h zero: an empty path, nothing drawn. One
/// zero: a single line from (x, y) to (x + w, y + h), capped: a butt cap
/// ends it at its points, a square cap half the line width past them.
/// Otherwise a closed path of four lines whose right-angled corners are
/// mitred, so the trace is the rectangle grown by half the line width less
/// the rectangle shrunk by it. TODO: round caps, round and bevel joins, a
/// miter limit under sqrt 2 (which bevels the corners) and the dash list are
/// not traced yet: those shapes paint as butt caps and miter joins.
pub fn strokeRect(state: *Context2D, x: f64, y: f64, w: f64, h: f64) void {
    const exact = exactPainting(state) orelse return;
    const t = exact.transform;
    const color = withGlobalAlpha(switch (state.drawing.stroke_style) {
        .color => |color| color,
        // A gradient or a pattern paints nothing (the module's header).
        .gradient, .pattern => return,
    }, state.drawing.global_alpha);
    if (w == 0 and h == 0) return;
    const half_x = @abs(t.a) * state.drawing.line_width / 2;
    const half_y = @abs(t.d) * state.drawing.line_width / 2;
    const rect = mapped(t, x, y, w, h);
    if (w == 0 or h == 0) {
        // One line: its caps end it at its points (butt) or half the line
        // width past them (square).
        const square = state.drawing.line_cap == ._square_;
        const line: Rect = if (w == 0) blk: {
            const cap: f64 = if (square) half_y else 0;
            const at = t.a * x + t.e;
            break :blk .{ .left = at - half_x, .right = at + half_x, .top = rect.top - cap, .bottom = rect.bottom + cap };
        } else blk: {
            const cap: f64 = if (square) half_x else 0;
            const at = t.d * y + t.f;
            break :blk .{ .left = rect.left - cap, .right = rect.right + cap, .top = at - half_y, .bottom = at + half_y };
        };
        return paint(&state.bitmap, exact.clipped(line), null, color);
    }
    const outer: Rect = .{ .left = rect.left - half_x, .top = rect.top - half_y, .right = rect.right + half_x, .bottom = rect.bottom + half_y };
    const inner: Rect = .{ .left = rect.left + half_x, .top = rect.top + half_y, .right = rect.right - half_x, .bottom = rect.bottom - half_y };
    paint(&state.bitmap, exact.clipped(outer), exact.clipped(inner), color);
}

/// Whether drawing an image now has an exact answer without a rasterizer:
/// `exactPainting`'s, with a positive scale (a negative one mirrors the
/// image, which the copy does not), a global alpha of 1, no shadow,
/// source-over and no filter - drawImage() is subject to each, and the
/// image painter copies pixels source-over and nothing more ([ruling
/// user-canvas-a], [ruling canvas1-5]).
pub fn exactImagePainting(state: *const Context2D) ?Exact {
    const exact = exactPainting(state) orelse return null;
    const t = exact.transform;
    if (!(t.a > 0 and t.d > 0)) return null;
    const drawing = &state.drawing;
    if (drawing.global_alpha != 1) return null;
    if (drawing.composite_operator != source_over) return null;
    if (drawing.filter != null) return null;
    // 4.12.5.1.19: shadows are drawn only when the shadow color is not
    // fully transparent and the blur or an offset is non-zero.
    if (drawing.shadow_color.a != 0 and (drawing.shadow_blur != 0 or drawing.shadow_offset_x != 0 or drawing.shadow_offset_y != 0)) return null;
    return exact;
}

// ---------------------------------------------------------------------------
// Context lost steps (HTML 8.1.7.3 step 13)
// ---------------------------------------------------------------------------

const LostEntry = struct {
    document: same_object.Link,
    context: same_object.Link,
};

/// Per-Browser supplement holding 2D rendering contexts whose backing storage
/// was detected as lost since the last rendering opportunity. Created lazily
/// only when `markContextLost` is called; `runContextLostSteps` is strictly
/// read-only when empty (0 allocations on idle frames).
pub const PendingLost = struct {
    allocator: Allocator,
    entries: std.ArrayListUnmanaged(LostEntry) = .empty,

    pub fn init(allocator: Allocator) PendingLost {
        return .{ .allocator = allocator };
    }

    pub fn deinit(self: *PendingLost) void {
        self.entries.deinit(self.allocator);
    }
};

/// Record that `context` (a `CanvasRenderingContext2D` or
/// `OffscreenCanvasRenderingContext2D` associated with `document`) has lost
/// its backing storage, and request a rendering opportunity so HTML 8.1.7.3
/// step 13 runs the context lost steps for it.
///
/// Note (`needs-renderer`): headless Crane keeps CPU bitmaps in
/// `image_sources.OutputBitmap` with no GPU/driver backing storage, so no
/// context spontaneously loses backing storage without a renderer/host
/// reporting it through this entry point.
pub fn markContextLost(document: *runtime.Instance, context: *runtime.Instance) void {
    const scope = runtime.BrowserScope.ofInstance(document);
    const pending = scope.of(PendingLost) catch return;
    const doc_link = same_object.Link.to(document);
    const ctx_link = same_object.Link.to(context);
    for (pending.entries.items) |item| {
        if (item.document.instance == doc_link.instance and
            item.document.generation == doc_link.generation and
            item.context.instance == ctx_link.instance and
            item.context.generation == ctx_link.generation)
        {
            update_the_rendering.requestFrame(document);
            return;
        }
    }
    pending.entries.append(pending.allocator, .{ .document = doc_link, .context = ctx_link }) catch return;
    update_the_rendering.requestFrame(document);
}

/// Read-only: whether `document` has any 2D contexts pending step 13.
pub fn hasPendingContextLost(document: *runtime.Instance) bool {
    const pending = runtime.BrowserScope.ofInstance(document).existing(PendingLost) orelse return false;
    const gen = runtime.SlabAllocator.generationOf(document);
    for (pending.entries.items) |item| {
        if (item.document.instance == document and item.document.generation == gen) return true;
    }
    return false;
}

/// HTML 8.1.7.3 step 13: "For each doc of docs, if the user agent detects
/// that the backing storage associated with a CanvasRenderingContext2D or an
/// OffscreenCanvasRenderingContext2D, context, has been lost, then it must
/// run the context lost steps for each such context."
/// Read-only when no context is pending (0 allocations).
pub fn runContextLostSteps(document: *runtime.Instance, frame: update_the_rendering.Frame) void {
    _ = frame;
    const pending = runtime.BrowserScope.ofInstance(document).existing(PendingLost) orelse return;
    if (pending.entries.items.len == 0) return;

    const doc_link = same_object.Link.to(document);
    var batch: std.ArrayListUnmanaged(same_object.Link) = .empty;
    defer batch.deinit(pending.allocator);

    var i: usize = 0;
    while (i < pending.entries.items.len) {
        const item = pending.entries.items[i];
        if (!item.document.isLive()) {
            _ = pending.entries.orderedRemove(i);
            continue;
        }
        if (item.document.instance == doc_link.instance and item.document.generation == doc_link.generation) {
            _ = pending.entries.orderedRemove(i);
            batch.append(pending.allocator, item.context) catch continue;
            continue;
        }
        i += 1;
    }
    if (batch.items.len == 0) return;

    var doc_hold: node_holds.TaskHold = .{};
    doc_hold.take(document);
    defer doc_hold.release();

    for (batch.items) |ctx_link| {
        if (doc_hold.get() == null) break;
        if (!ctx_link.isLive()) continue;
        const context = ctx_link.instance;
        const state = stateOf(context) orelse continue;

        // 13.1. Let canvas be context's canvas attribute (CanvasRenderingContext2D)
        //       or associated OffscreenCanvas (OffscreenCanvasRenderingContext2D).
        const canvas = canvasOf(context) orelse continue;
        const canvas_link = same_object.Link.to(canvas);
        const width = state.bitmap.width;
        const height = state.bitmap.height;

        // 13.2. Set context's context lost to true.
        state.context_lost = true;

        // 13.3. Reset the rendering context to its default state given context.
        state.clearBitmap();
        state.reset();

        // 13.4. Let shouldRestore be the result of firing an event named
        //       contextlost at canvas, with cancelable initialized to true.
        const should_restore = dispatchCanvasEvent(canvas, "contextlost", true);

        // 13.5. If shouldRestore is false, then abort these steps.
        if (!should_restore) continue;

        // Revalidate after script ran in step 13.4.
        if (!ctx_link.isLive() or !canvas_link.isLive()) continue;
        const live_state = stateOf(context) orelse continue;

        // 13.6. Attempt to restore context by creating a backing storage
        //       using context's attributes and associating them with context.
        //       If this fails, then abort these steps.
        live_state.bitmap.resize(width, height) catch continue;

        // 13.7. Set context's context lost to false.
        live_state.context_lost = false;

        // 13.8. Fire an event named contextrestored at canvas.
        _ = dispatchCanvasEvent(canvas_link.instance, "contextrestored", false);
    }
}

fn canvasOf(context: *runtime.Instance) ?*runtime.Instance {
    if (std.mem.eql(u8, context.vtable.name, "CanvasRenderingContext2D")) {
        return interfaces.CanvasRenderingContext2D.get_canvas(context) catch null;
    }
    if (std.mem.eql(u8, context.vtable.name, "OffscreenCanvasRenderingContext2D")) {
        return interfaces.OffscreenCanvasRenderingContext2D.get_canvas(context) catch null;
    }
    return null;
}

fn dispatchCanvasEvent(target: *runtime.Instance, comptime event_name: []const u8, cancelable: bool) bool {
    if (!target.ctx.hasEngine()) return true;
    const event = interfaces.Event.call_constructor(
        target.ctx,
        runtime.DOMString.initInterned(event_name),
        webidl.Opt(dictionaries.EventInit).passed(.{ .bubbles = false, .cancelable = cancelable }),
    ) catch return true;
    const generation = runtime.SlabAllocator.generationOf(event);
    defer event.releaseIfUnwrapped(generation);
    return fire_event.dispatchTrusted(target, event) catch true;
}

test "parseColor quantizes to 8-bit sRGB with 8-bit alpha; serializeColor is HTML-compatible" {
    const allocator = std.testing.allocator;
    const red = parseColor("red").?;
    try std.testing.expectEqual(Color{ .r = 255, .g = 0, .b = 0, .a = 255 }, red);
    const opaque_text = try serializeColor(allocator, red);
    defer allocator.free(opaque_text);
    try std.testing.expectEqualStrings("#ff0000", opaque_text);
    const translucent = parseColor("rgba(0, 0, 255, 0.3)").?;
    try std.testing.expectEqual(@as(u8, 77), translucent.a);
    const translucent_text = try serializeColor(allocator, translucent);
    defer allocator.free(translucent_text);
    try std.testing.expectEqualStrings("rgba(0, 0, 255, 0.3)", translucent_text);
    try std.testing.expect(parseColor("not a color") == null);
    try std.testing.expectEqual(Color.black, parseColor("currentcolor").?);
}

test "fillRect paints whole pixels exactly and a half-covered pixel at half alpha" {
    const allocator = std.testing.allocator;
    var state = Context2D.init(allocator);
    defer state.deinit();
    try state.bitmap.resize(3, 1);
    state.drawing.fill_style = .{ .color = .{ .r = 255, .g = 0, .b = 0, .a = 255 } };
    fillRect(&state, 0, 0, 1.5, 1);
    try std.testing.expectEqualSlices(u8, &.{ 255, 0, 0, 255 }, state.bitmap.pixels[0..4]);
    try std.testing.expectEqualSlices(u8, &.{ 128, 0, 0, 128 }, state.bitmap.pixels[4..8]);
    try std.testing.expectEqualSlices(u8, &.{ 0, 0, 0, 0 }, state.bitmap.pixels[8..12]);
    // A negative size draws on the other side of the corner.
    fillRect(&state, 3, 1, -1, -1);
    try std.testing.expectEqualSlices(u8, &.{ 255, 0, 0, 255 }, state.bitmap.pixels[8..12]);
}

test "clearRect clears what it covers; strokeRect traces the rectangle's outline" {
    const allocator = std.testing.allocator;
    var state = Context2D.init(allocator);
    defer state.deinit();
    try state.bitmap.resize(4, 4);
    state.drawing.fill_style = .{ .color = Color.black };
    fillRect(&state, 0, 0, 4, 4);
    clearRect(&state, 1, 1, 2, 2);
    try std.testing.expectEqualSlices(u8, &.{ 0, 0, 0, 255 }, state.bitmap.pixels[0..4]);
    try std.testing.expectEqualSlices(u8, &.{ 0, 0, 0, 0 }, state.bitmap.pixels[(1 * 4 + 1) * 4 ..][0..4]);
    clearRect(&state, 0, 0, 4, 4);
    // A 1-wide stroke of the rectangle (0.5, 0.5)-(3.5, 3.5) covers the
    // edge pixels exactly and leaves the middle.
    strokeRect(&state, 0.5, 0.5, 3, 3);
    try std.testing.expectEqualSlices(u8, &.{ 0, 0, 0, 255 }, state.bitmap.pixels[0..4]);
    try std.testing.expectEqualSlices(u8, &.{ 0, 0, 0, 0 }, state.bitmap.pixels[(1 * 4 + 1) * 4 ..][0..4]);
    try std.testing.expectEqualSlices(u8, &.{ 0, 0, 0, 255 }, state.bitmap.pixels[(3 * 4 + 3) * 4 ..][0..4]);
}

test "save and restore carry the matrix and the clipping region; reset ends both and empties the path" {
    const allocator = std.testing.allocator;
    var state = Context2D.init(allocator);
    defer state.deinit();
    state.drawing.transform = state.drawing.transform.scale(2, 2);
    var path: canvas_path.Path = .{};
    defer path.deinit(allocator);
    try (canvas_path.Builder{ .allocator = allocator, .path = &path }).rect(0, 0, 5, 5);
    try state.clip(path.commands.items, ._nonzero_);
    const first_clip = state.drawing.clip.?;
    try state.save();
    // The saved state shares the region; a further clip() chains onto it.
    try std.testing.expectEqual(first_clip, state.stack.items[0].clip.?);
    try state.clip(path.commands.items, ._evenodd_);
    try std.testing.expectEqual(first_clip, state.drawing.clip.?.parent.?);
    state.drawing.transform = state.drawing.transform.translate(1, 1);
    state.restore();
    try std.testing.expectEqual(first_clip, state.drawing.clip.?);
    try std.testing.expectEqual(canvas_path.Transform{ .a = 2, .d = 2 }, state.drawing.transform);
    // reset(): the path emptied, the region and the matrix back to their
    // initial values.
    try (canvas_path.Builder{ .allocator = allocator, .path = &state.path }).moveTo(1, 1);
    try state.save();
    state.reset();
    try std.testing.expect(!state.path.hasSubpaths());
    try std.testing.expect(state.drawing.clip == null);
    try std.testing.expect(state.drawing.transform.isIdentity());
    try std.testing.expectEqual(@as(usize, 0), state.stack.items.len);
}

test "addColorStop places stops by offset, equal offsets in the order added" {
    const allocator = std.testing.allocator;
    var stops: std.ArrayList(ColorStop) = .empty;
    defer stops.deinit(allocator);
    const red = parseColor("red").?;
    const green = parseColor("lime").?;
    const blue = parseColor("blue").?;
    try placeStop(allocator, &stops, .{ .offset = 1, .color = red });
    try placeStop(allocator, &stops, .{ .offset = 0.5, .color = green });
    try placeStop(allocator, &stops, .{ .offset = 0.5, .color = blue });
    try placeStop(allocator, &stops, .{ .offset = 0, .color = red });
    try std.testing.expectEqual(@as(usize, 4), stops.items.len);
    try std.testing.expectEqual(@as(f64, 0), stops.items[0].offset);
    try std.testing.expectEqual(green, stops.items[1].color);
    try std.testing.expectEqual(blue, stops.items[2].color);
    try std.testing.expectEqual(@as(f64, 1), stops.items[3].offset);
}

test "createPattern's repetition: the four values, the empty string, nothing else" {
    try std.testing.expectEqual(Repetition.repeat, parseRepetition("").?);
    try std.testing.expectEqual(Repetition.repeat_x, parseRepetition("repeat-x").?);
    try std.testing.expectEqual(Repetition.no_repeat, parseRepetition("no-repeat").?);
    try std.testing.expect(parseRepetition("Repeat") == null);
    try std.testing.expect(parseRepetition("repeat ") == null);
}

test "exactPainting: an axis-aligned matrix, and a clip only as a whole-pixel rectangle" {
    const allocator = std.testing.allocator;
    var state = Context2D.init(allocator);
    defer state.deinit();
    try std.testing.expect(exactPainting(&state).?.clip == null);
    state.drawing.transform = state.drawing.transform.rotate(0.1);
    try std.testing.expect(exactPainting(&state) == null);
    state.drawing.transform = .identity;
    var path: canvas_path.Path = .{};
    defer path.deinit(allocator);
    // rect() and the same four lines back to the start are rectangles.
    try (canvas_path.Builder{ .allocator = allocator, .path = &path }).rect(10, 10, 20, 20);
    try state.clip(path.commands.items, ._nonzero_);
    path.clear();
    const lines: canvas_path.Builder = .{ .allocator = allocator, .path = &path };
    try lines.moveTo(0, 0);
    try lines.lineTo(0, 15);
    try lines.lineTo(100, 15);
    try lines.lineTo(100, 0);
    try lines.lineTo(0, 0);
    try state.clip(path.commands.items, ._evenodd_);
    const exact = exactPainting(&state).?;
    try std.testing.expectEqual(Rect{ .left = 10, .top = 10, .right = 30, .bottom = 15 }, exact.clip.?);
    // A fractional edge, or a curve, is no exact clip.
    path.clear();
    try (canvas_path.Builder{ .allocator = allocator, .path = &path }).rect(0.5, 0, 10, 10);
    try state.save();
    try state.clip(path.commands.items, ._nonzero_);
    try std.testing.expect(exactPainting(&state) == null);
    state.restore();
    path.clear();
    try (canvas_path.Builder{ .allocator = allocator, .path = &path }).arc(5, 5, 5, 0, 1, false);
    try state.clip(path.commands.items, ._nonzero_);
    try std.testing.expect(exactPainting(&state) == null);
}
