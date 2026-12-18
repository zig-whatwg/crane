//! Generated from: html.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const CanvasRenderingContext2DImpl = @import("impls").CanvasRenderingContext2D;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const CanvasSettings = @import("mixins").CanvasSettings;
const CanvasState = @import("mixins").CanvasState;
const CanvasTransform = @import("mixins").CanvasTransform;
const CanvasCompositing = @import("mixins").CanvasCompositing;
const CanvasImageSmoothing = @import("mixins").CanvasImageSmoothing;
const CanvasFillStrokeStyles = @import("mixins").CanvasFillStrokeStyles;
const CanvasShadowStyles = @import("mixins").CanvasShadowStyles;
const CanvasFilters = @import("mixins").CanvasFilters;
const CanvasRect = @import("mixins").CanvasRect;
const CanvasDrawPath = @import("mixins").CanvasDrawPath;
const CanvasUserInterface = @import("mixins").CanvasUserInterface;
const CanvasText = @import("mixins").CanvasText;
const CanvasDrawImage = @import("mixins").CanvasDrawImage;
const CanvasImageData = @import("mixins").CanvasImageData;
const CanvasPathDrawingStyles = @import("mixins").CanvasPathDrawingStyles;
const CanvasTextDrawingStyles = @import("mixins").CanvasTextDrawingStyles;
const CanvasPath = @import("mixins").CanvasPath;
const HTMLCanvasElement = @import("interfaces").HTMLCanvasElement;
const DOMMatrix2DInit = @import("dictionaries").DOMMatrix2DInit;
const CanvasFontVariantCaps = @import("enums").CanvasFontVariantCaps;
const CanvasFillRule = @import("enums").CanvasFillRule;
const TextMetrics = @import("interfaces").TextMetrics;
const ImageData = @import("interfaces").ImageData;
const Element = @import("interfaces").Element;
const CanvasDirection = @import("enums").CanvasDirection;
const DOMMatrix = @import("interfaces").DOMMatrix;
const CanvasTextBaseline = @import("enums").CanvasTextBaseline;
const CanvasGradient = @import("interfaces").CanvasGradient;
const CanvasLineCap = @import("enums").CanvasLineCap;
const CanvasPattern = @import("interfaces").CanvasPattern;
const DOMStringOrCanvasGradientOrCanvasPattern = @import("typedefs").DOMStringOrCanvasGradientOrCanvasPattern;
const UnrestrictedDoubleOrDOMPointInitOrSequenceOfUnrestrictedDoubleOrDOMPointInit = @import("typedefs").UnrestrictedDoubleOrDOMPointInitOrSequenceOfUnrestrictedDoubleOrDOMPointInit;
const CanvasImageSource = @import("typedefs").CanvasImageSource;
const CanvasTextRendering = @import("enums").CanvasTextRendering;
const Path2D = @import("interfaces").Path2D;
const CanvasRenderingContext2DSettings = @import("dictionaries").CanvasRenderingContext2DSettings;
const ImageDataSettings = @import("dictionaries").ImageDataSettings;
const CanvasTextAlign = @import("enums").CanvasTextAlign;
const ImageSmoothingQuality = @import("enums").ImageSmoothingQuality;
const CanvasLineJoin = @import("enums").CanvasLineJoin;
const CanvasFontKerning = @import("enums").CanvasFontKerning;
const CanvasFontStretch = @import("enums").CanvasFontStretch;
const DOMString = @import("typedefs").DOMString;

pub const CanvasRenderingContext2D = struct {
    pub const Meta = struct {
        pub const name = "CanvasRenderingContext2D";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{
            CanvasSettings,
            CanvasState,
            CanvasTransform,
            CanvasCompositing,
            CanvasImageSmoothing,
            CanvasFillStrokeStyles,
            CanvasShadowStyles,
            CanvasFilters,
            CanvasRect,
            CanvasDrawPath,
            CanvasUserInterface,
            CanvasText,
            CanvasDrawImage,
            CanvasImageData,
            CanvasPathDrawingStyles,
            CanvasTextDrawingStyles,
            CanvasPath,
        };
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("CanvasRenderingContext2D", implemented, .{
            .{ "canvas", "get_canvas", null },
            .{ "globalAlpha", "get_globalAlpha", "set_globalAlpha" },
            .{ "globalCompositeOperation", "get_globalCompositeOperation", "set_globalCompositeOperation" },
            .{ "imageSmoothingEnabled", "get_imageSmoothingEnabled", "set_imageSmoothingEnabled" },
            .{ "imageSmoothingQuality", "get_imageSmoothingQuality", "set_imageSmoothingQuality" },
            .{ "strokeStyle", "get_strokeStyle", "set_strokeStyle" },
            .{ "fillStyle", "get_fillStyle", "set_fillStyle" },
            .{ "shadowOffsetX", "get_shadowOffsetX", "set_shadowOffsetX" },
            .{ "shadowOffsetY", "get_shadowOffsetY", "set_shadowOffsetY" },
            .{ "shadowBlur", "get_shadowBlur", "set_shadowBlur" },
            .{ "shadowColor", "get_shadowColor", "set_shadowColor" },
            .{ "filter", "get_filter", "set_filter" },
            .{ "lineWidth", "get_lineWidth", "set_lineWidth" },
            .{ "lineCap", "get_lineCap", "set_lineCap" },
            .{ "lineJoin", "get_lineJoin", "set_lineJoin" },
            .{ "miterLimit", "get_miterLimit", "set_miterLimit" },
            .{ "lineDashOffset", "get_lineDashOffset", "set_lineDashOffset" },
            .{ "lang", "get_lang", "set_lang" },
            .{ "font", "get_font", "set_font" },
            .{ "textAlign", "get_textAlign", "set_textAlign" },
            .{ "textBaseline", "get_textBaseline", "set_textBaseline" },
            .{ "direction", "get_direction", "set_direction" },
            .{ "letterSpacing", "get_letterSpacing", "set_letterSpacing" },
            .{ "fontKerning", "get_fontKerning", "set_fontKerning" },
            .{ "fontStretch", "get_fontStretch", "set_fontStretch" },
            .{ "fontVariantCaps", "get_fontVariantCaps", "set_fontVariantCaps" },
            .{ "textRendering", "get_textRendering", "set_textRendering" },
            .{ "wordSpacing", "get_wordSpacing", "set_wordSpacing" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "getContextAttributes", "call_getContextAttributes", 0 },
            .{ "save", "call_save", 0 },
            .{ "restore", "call_restore", 0 },
            .{ "reset", "call_reset", 0 },
            .{ "isContextLost", "call_isContextLost", 0 },
            .{ "scale", "call_scale", 2 },
            .{ "rotate", "call_rotate", 1 },
            .{ "translate", "call_translate", 2 },
            .{ "transform", "call_transform", 6 },
            .{ "getTransform", "call_getTransform", 0 },
            .{ "setTransform", "call_setTransform", 0 },
            .{ "resetTransform", "call_resetTransform", 0 },
            .{ "createLinearGradient", "call_createLinearGradient", 4 },
            .{ "createRadialGradient", "call_createRadialGradient", 6 },
            .{ "createConicGradient", "call_createConicGradient", 3 },
            .{ "createPattern", "call_createPattern", 2 },
            .{ "clearRect", "call_clearRect", 4 },
            .{ "fillRect", "call_fillRect", 4 },
            .{ "strokeRect", "call_strokeRect", 4 },
            .{ "beginPath", "call_beginPath", 0 },
            .{ "fill", "call_fill", 0 },
            .{ "stroke", "call_stroke", 0 },
            .{ "clip", "call_clip", 0 },
            .{ "isPointInPath", "call_isPointInPath", 2 },
            .{ "isPointInStroke", "call_isPointInStroke", 2 },
            .{ "drawFocusIfNeeded", "call_drawFocusIfNeeded", 1 },
            .{ "fillText", "call_fillText", 3 },
            .{ "strokeText", "call_strokeText", 3 },
            .{ "measureText", "call_measureText", 1 },
            .{ "drawImage", "call_drawImage", 3 },
            .{ "createImageData", "call_createImageData", 1 },
            .{ "getImageData", "call_getImageData", 4 },
            .{ "putImageData", "call_putImageData", 3 },
            .{ "setLineDash", "call_setLineDash", 1 },
            .{ "getLineDash", "call_getLineDash", 0 },
            .{ "closePath", "call_closePath", 0 },
            .{ "moveTo", "call_moveTo", 2 },
            .{ "lineTo", "call_lineTo", 2 },
            .{ "quadraticCurveTo", "call_quadraticCurveTo", 4 },
            .{ "bezierCurveTo", "call_bezierCurveTo", 6 },
            .{ "arcTo", "call_arcTo", 5 },
            .{ "rect", "call_rect", 4 },
            .{ "roundRect", "call_roundRect", 4 },
            .{ "arc", "call_arc", 5 },
            .{ "ellipse", "call_ellipse", 7 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "getContextAttributes",
            "save",
            "restore",
            "reset",
            "isContextLost",
            "scale",
            "rotate",
            "translate",
            "transform",
            "getTransform",
            "setTransform",
            "resetTransform",
            "createLinearGradient",
            "createRadialGradient",
            "createConicGradient",
            "createPattern",
            "clearRect",
            "fillRect",
            "strokeRect",
            "beginPath",
            "fill",
            "stroke",
            "clip",
            "isPointInPath",
            "isPointInStroke",
            "drawFocusIfNeeded",
            "fillText",
            "strokeText",
            "measureText",
            "drawImage",
            "createImageData",
            "getImageData",
            "putImageData",
            "setLineDash",
            "getLineDash",
            "closePath",
            "moveTo",
            "lineTo",
            "quadraticCurveTo",
            "bezierCurveTo",
            "arcTo",
            "rect",
            "roundRect",
            "arc",
            "ellipse",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("CanvasRenderingContext2D", implemented, .{
            .{ "canvas", "get_canvas", null },
            .{ "globalAlpha", "get_globalAlpha", "set_globalAlpha" },
            .{ "globalCompositeOperation", "get_globalCompositeOperation", "set_globalCompositeOperation" },
            .{ "imageSmoothingEnabled", "get_imageSmoothingEnabled", "set_imageSmoothingEnabled" },
            .{ "imageSmoothingQuality", "get_imageSmoothingQuality", "set_imageSmoothingQuality" },
            .{ "strokeStyle", "get_strokeStyle", "set_strokeStyle" },
            .{ "fillStyle", "get_fillStyle", "set_fillStyle" },
            .{ "shadowOffsetX", "get_shadowOffsetX", "set_shadowOffsetX" },
            .{ "shadowOffsetY", "get_shadowOffsetY", "set_shadowOffsetY" },
            .{ "shadowBlur", "get_shadowBlur", "set_shadowBlur" },
            .{ "shadowColor", "get_shadowColor", "set_shadowColor" },
            .{ "filter", "get_filter", "set_filter" },
            .{ "lineWidth", "get_lineWidth", "set_lineWidth" },
            .{ "lineCap", "get_lineCap", "set_lineCap" },
            .{ "lineJoin", "get_lineJoin", "set_lineJoin" },
            .{ "miterLimit", "get_miterLimit", "set_miterLimit" },
            .{ "lineDashOffset", "get_lineDashOffset", "set_lineDashOffset" },
            .{ "lang", "get_lang", "set_lang" },
            .{ "font", "get_font", "set_font" },
            .{ "textAlign", "get_textAlign", "set_textAlign" },
            .{ "textBaseline", "get_textBaseline", "set_textBaseline" },
            .{ "direction", "get_direction", "set_direction" },
            .{ "letterSpacing", "get_letterSpacing", "set_letterSpacing" },
            .{ "fontKerning", "get_fontKerning", "set_fontKerning" },
            .{ "fontStretch", "get_fontStretch", "set_fontStretch" },
            .{ "fontVariantCaps", "get_fontVariantCaps", "set_fontVariantCaps" },
            .{ "textRendering", "get_textRendering", "set_textRendering" },
            .{ "wordSpacing", "get_wordSpacing", "set_wordSpacing" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("CanvasRenderingContext2D", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*CanvasRenderingContext2DImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_canvas = if (implemented.get_canvas) &get_canvas else null,
        .get_direction = if (implemented.get_direction) &get_direction else null,
        .get_fillStyle = if (implemented.get_fillStyle) &get_fillStyle else null,
        .get_filter = if (implemented.get_filter) &get_filter else null,
        .get_font = if (implemented.get_font) &get_font else null,
        .get_fontKerning = if (implemented.get_fontKerning) &get_fontKerning else null,
        .get_fontStretch = if (implemented.get_fontStretch) &get_fontStretch else null,
        .get_fontVariantCaps = if (implemented.get_fontVariantCaps) &get_fontVariantCaps else null,
        .get_globalAlpha = if (implemented.get_globalAlpha) &get_globalAlpha else null,
        .get_globalCompositeOperation = if (implemented.get_globalCompositeOperation) &get_globalCompositeOperation else null,
        .get_imageSmoothingEnabled = if (implemented.get_imageSmoothingEnabled) &get_imageSmoothingEnabled else null,
        .get_imageSmoothingQuality = if (implemented.get_imageSmoothingQuality) &get_imageSmoothingQuality else null,
        .get_lang = if (implemented.get_lang) &get_lang else null,
        .get_letterSpacing = if (implemented.get_letterSpacing) &get_letterSpacing else null,
        .get_lineCap = if (implemented.get_lineCap) &get_lineCap else null,
        .get_lineDashOffset = if (implemented.get_lineDashOffset) &get_lineDashOffset else null,
        .get_lineJoin = if (implemented.get_lineJoin) &get_lineJoin else null,
        .get_lineWidth = if (implemented.get_lineWidth) &get_lineWidth else null,
        .get_miterLimit = if (implemented.get_miterLimit) &get_miterLimit else null,
        .get_shadowBlur = if (implemented.get_shadowBlur) &get_shadowBlur else null,
        .get_shadowColor = if (implemented.get_shadowColor) &get_shadowColor else null,
        .get_shadowOffsetX = if (implemented.get_shadowOffsetX) &get_shadowOffsetX else null,
        .get_shadowOffsetY = if (implemented.get_shadowOffsetY) &get_shadowOffsetY else null,
        .get_strokeStyle = if (implemented.get_strokeStyle) &get_strokeStyle else null,
        .get_textAlign = if (implemented.get_textAlign) &get_textAlign else null,
        .get_textBaseline = if (implemented.get_textBaseline) &get_textBaseline else null,
        .get_textRendering = if (implemented.get_textRendering) &get_textRendering else null,
        .get_wordSpacing = if (implemented.get_wordSpacing) &get_wordSpacing else null,

        .set_direction = if (implemented.set_direction) &set_direction else null,
        .set_fillStyle = if (implemented.set_fillStyle) &set_fillStyle else null,
        .set_filter = if (implemented.set_filter) &set_filter else null,
        .set_font = if (implemented.set_font) &set_font else null,
        .set_fontKerning = if (implemented.set_fontKerning) &set_fontKerning else null,
        .set_fontStretch = if (implemented.set_fontStretch) &set_fontStretch else null,
        .set_fontVariantCaps = if (implemented.set_fontVariantCaps) &set_fontVariantCaps else null,
        .set_globalAlpha = if (implemented.set_globalAlpha) &set_globalAlpha else null,
        .set_globalCompositeOperation = if (implemented.set_globalCompositeOperation) &set_globalCompositeOperation else null,
        .set_imageSmoothingEnabled = if (implemented.set_imageSmoothingEnabled) &set_imageSmoothingEnabled else null,
        .set_imageSmoothingQuality = if (implemented.set_imageSmoothingQuality) &set_imageSmoothingQuality else null,
        .set_lang = if (implemented.set_lang) &set_lang else null,
        .set_letterSpacing = if (implemented.set_letterSpacing) &set_letterSpacing else null,
        .set_lineCap = if (implemented.set_lineCap) &set_lineCap else null,
        .set_lineDashOffset = if (implemented.set_lineDashOffset) &set_lineDashOffset else null,
        .set_lineJoin = if (implemented.set_lineJoin) &set_lineJoin else null,
        .set_lineWidth = if (implemented.set_lineWidth) &set_lineWidth else null,
        .set_miterLimit = if (implemented.set_miterLimit) &set_miterLimit else null,
        .set_shadowBlur = if (implemented.set_shadowBlur) &set_shadowBlur else null,
        .set_shadowColor = if (implemented.set_shadowColor) &set_shadowColor else null,
        .set_shadowOffsetX = if (implemented.set_shadowOffsetX) &set_shadowOffsetX else null,
        .set_shadowOffsetY = if (implemented.set_shadowOffsetY) &set_shadowOffsetY else null,
        .set_strokeStyle = if (implemented.set_strokeStyle) &set_strokeStyle else null,
        .set_textAlign = if (implemented.set_textAlign) &set_textAlign else null,
        .set_textBaseline = if (implemented.set_textBaseline) &set_textBaseline else null,
        .set_textRendering = if (implemented.set_textRendering) &set_textRendering else null,
        .set_wordSpacing = if (implemented.set_wordSpacing) &set_wordSpacing else null,

        .call_arc = if (implemented.call_arc) &call_arc else null,
        .call_arcTo = if (implemented.call_arcTo) &call_arcTo else null,
        .call_beginPath = if (implemented.call_beginPath) &call_beginPath else null,
        .call_bezierCurveTo = if (implemented.call_bezierCurveTo) &call_bezierCurveTo else null,
        .call_clearRect = if (implemented.call_clearRect) &call_clearRect else null,
        .call_clip = if (implemented.call_clip) &call_clip else null,
        .call_closePath = if (implemented.call_closePath) &call_closePath else null,
        .call_createConicGradient = if (implemented.call_createConicGradient) &call_createConicGradient else null,
        .call_createImageData = if (implemented.call_createImageData) &call_createImageData else null,
        .call_createLinearGradient = if (implemented.call_createLinearGradient) &call_createLinearGradient else null,
        .call_createPattern = if (implemented.call_createPattern) &call_createPattern else null,
        .call_createRadialGradient = if (implemented.call_createRadialGradient) &call_createRadialGradient else null,
        .call_drawFocusIfNeeded = if (implemented.call_drawFocusIfNeeded) &call_drawFocusIfNeeded else null,
        .call_drawImage = if (implemented.call_drawImage) &call_drawImage else null,
        .call_ellipse = if (implemented.call_ellipse) &call_ellipse else null,
        .call_fill = if (implemented.call_fill) &call_fill else null,
        .call_fillRect = if (implemented.call_fillRect) &call_fillRect else null,
        .call_fillText = if (implemented.call_fillText) &call_fillText else null,
        .call_getContextAttributes = if (implemented.call_getContextAttributes) &call_getContextAttributes else null,
        .call_getImageData = if (implemented.call_getImageData) &call_getImageData else null,
        .call_getLineDash = if (implemented.call_getLineDash) &call_getLineDash else null,
        .call_getTransform = if (implemented.call_getTransform) &call_getTransform else null,
        .call_isContextLost = if (implemented.call_isContextLost) &call_isContextLost else null,
        .call_isPointInPath = if (implemented.call_isPointInPath) &call_isPointInPath else null,
        .call_isPointInStroke = if (implemented.call_isPointInStroke) &call_isPointInStroke else null,
        .call_lineTo = if (implemented.call_lineTo) &call_lineTo else null,
        .call_measureText = if (implemented.call_measureText) &call_measureText else null,
        .call_moveTo = if (implemented.call_moveTo) &call_moveTo else null,
        .call_putImageData = if (implemented.call_putImageData) &call_putImageData else null,
        .call_quadraticCurveTo = if (implemented.call_quadraticCurveTo) &call_quadraticCurveTo else null,
        .call_rect = if (implemented.call_rect) &call_rect else null,
        .call_reset = if (implemented.call_reset) &call_reset else null,
        .call_resetTransform = if (implemented.call_resetTransform) &call_resetTransform else null,
        .call_restore = if (implemented.call_restore) &call_restore else null,
        .call_rotate = if (implemented.call_rotate) &call_rotate else null,
        .call_roundRect = if (implemented.call_roundRect) &call_roundRect else null,
        .call_save = if (implemented.call_save) &call_save else null,
        .call_scale = if (implemented.call_scale) &call_scale else null,
        .call_setLineDash = if (implemented.call_setLineDash) &call_setLineDash else null,
        .call_setTransform = if (implemented.call_setTransform) &call_setTransform else null,
        .call_stroke = if (implemented.call_stroke) &call_stroke else null,
        .call_strokeRect = if (implemented.call_strokeRect) &call_strokeRect else null,
        .call_strokeText = if (implemented.call_strokeText) &call_strokeText else null,
        .call_transform = if (implemented.call_transform) &call_transform else null,
        .call_translate = if (implemented.call_translate) &call_translate else null,

        .deinit = &deinit,
    };
    pub const vtable = runtime.buildVTable(&delegates, Meta.name, State);

    /// Make a new instance: the construction chain, this interface's State
    /// and vtable.
    pub fn init(allocator: std.mem.Allocator, ctx: runtime.Context) !*runtime.Instance {
        return initChain(allocator, State, &vtable, ctx, .{});
    }

    /// Make a new instance with construction arguments: facts given at
    /// construction, as a C++ constructor's parameters. Each field of `args`
    /// must be taken by an impl on the chain (its `construction_args`).
    pub fn initWith(allocator: std.mem.Allocator, ctx: runtime.Context, args: anytype) !*runtime.Instance {
        inline for (@typeInfo(@TypeOf(args)).@"struct".field_names) |field_name| {
            if (comptime !takesConstructionArg(field_name)) @compileError("CanvasRenderingContext2D has no construction argument '" ++ field_name ++ "'");
        }
        return initChain(allocator, State, &vtable, ctx, args);
    }

    /// The construction chain for a descendant's State and vtable, for an
    /// impl that still chains by hand.
    pub fn initWithState(
        allocator: std.mem.Allocator,
        comptime StateType: type,
        vtable_ptr: *const runtime.VTable,
        ctx: runtime.Context,
    ) !*runtime.Instance {
        return initChain(allocator, StateType, vtable_ptr, ctx, .{});
    }

    /// The construction chain: the parent interface's, then the impl's own
    /// steps (`initOwn`), whose failure unwinds the parent's part and frees
    /// the slot. An impl that still defines `init` chains by hand.
    pub inline fn initChain(
        allocator: std.mem.Allocator,
        comptime StateType: type,
        vtable_ptr: *const runtime.VTable,
        ctx: runtime.Context,
        args: anytype,
    ) !*runtime.Instance {
        if (comptime @hasDecl(CanvasRenderingContext2DImpl, "init") and @hasDecl(CanvasRenderingContext2DImpl, "initOwn")) @compileError("CanvasRenderingContext2DImpl defines both init and initOwn");
        if (comptime @hasDecl(CanvasRenderingContext2DImpl, "init")) return CanvasRenderingContext2DImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(CanvasRenderingContext2DImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try CanvasRenderingContext2DImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(CanvasRenderingContext2DImpl, "init")) return false;
        if (comptime @hasDecl(CanvasRenderingContext2DImpl, "construction_args")) {
            inline for (CanvasRenderingContext2DImpl.construction_args) |arg| {
                if (comptime std.mem.eql(u8, arg, name)) return true;
            }
        }
        return false;
    }

    /// The vtable's destructor: the destruction chain.
    pub fn deinit(instance: *runtime.Instance) void {
        deinitChain(instance);
    }

    /// The destruction chain: the impl's own part (`deinitOwn`), then the
    /// parent interface's - construction in reverse. An impl that still
    /// defines `deinit` chains by hand.
    pub inline fn deinitChain(instance: *runtime.Instance) void {
        if (comptime @hasDecl(CanvasRenderingContext2DImpl, "deinit") and @hasDecl(CanvasRenderingContext2DImpl, "deinitOwn")) @compileError("CanvasRenderingContext2DImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(CanvasRenderingContext2DImpl, "deinit")) return CanvasRenderingContext2DImpl.deinit(instance);
        if (comptime @hasDecl(CanvasRenderingContext2DImpl, "deinitOwn")) CanvasRenderingContext2DImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "CanvasRenderingContext2D")) {
            if (comptime @hasDecl(impls.CanvasRenderingContext2D, "installHooks")) impls.CanvasRenderingContext2D.installHooks();
        }
    }

    pub fn get_canvas(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_canvas) @compileError("CanvasRenderingContext2DImpl declares no get_canvas: CanvasRenderingContext2D.canvas is not implemented");
        return try CanvasRenderingContext2DImpl.get_canvas(instance);
    }

    pub const get_globalAlpha = mixins.CanvasCompositing.get_globalAlpha;
    pub const set_globalAlpha = mixins.CanvasCompositing.set_globalAlpha;

    pub const get_globalCompositeOperation = mixins.CanvasCompositing.get_globalCompositeOperation;
    pub const set_globalCompositeOperation = mixins.CanvasCompositing.set_globalCompositeOperation;

    pub const get_imageSmoothingEnabled = mixins.CanvasImageSmoothing.get_imageSmoothingEnabled;
    pub const set_imageSmoothingEnabled = mixins.CanvasImageSmoothing.set_imageSmoothingEnabled;

    pub const get_imageSmoothingQuality = mixins.CanvasImageSmoothing.get_imageSmoothingQuality;
    pub const set_imageSmoothingQuality = mixins.CanvasImageSmoothing.set_imageSmoothingQuality;

    pub const get_strokeStyle = mixins.CanvasFillStrokeStyles.get_strokeStyle;
    pub const set_strokeStyle = mixins.CanvasFillStrokeStyles.set_strokeStyle;

    pub const get_fillStyle = mixins.CanvasFillStrokeStyles.get_fillStyle;
    pub const set_fillStyle = mixins.CanvasFillStrokeStyles.set_fillStyle;

    pub const get_shadowOffsetX = mixins.CanvasShadowStyles.get_shadowOffsetX;
    pub const set_shadowOffsetX = mixins.CanvasShadowStyles.set_shadowOffsetX;

    pub const get_shadowOffsetY = mixins.CanvasShadowStyles.get_shadowOffsetY;
    pub const set_shadowOffsetY = mixins.CanvasShadowStyles.set_shadowOffsetY;

    pub const get_shadowBlur = mixins.CanvasShadowStyles.get_shadowBlur;
    pub const set_shadowBlur = mixins.CanvasShadowStyles.set_shadowBlur;

    pub const get_shadowColor = mixins.CanvasShadowStyles.get_shadowColor;
    pub const set_shadowColor = mixins.CanvasShadowStyles.set_shadowColor;

    pub const get_filter = mixins.CanvasFilters.get_filter;
    pub const set_filter = mixins.CanvasFilters.set_filter;

    pub const get_lineWidth = mixins.CanvasPathDrawingStyles.get_lineWidth;
    pub const set_lineWidth = mixins.CanvasPathDrawingStyles.set_lineWidth;

    pub const get_lineCap = mixins.CanvasPathDrawingStyles.get_lineCap;
    pub const set_lineCap = mixins.CanvasPathDrawingStyles.set_lineCap;

    pub const get_lineJoin = mixins.CanvasPathDrawingStyles.get_lineJoin;
    pub const set_lineJoin = mixins.CanvasPathDrawingStyles.set_lineJoin;

    pub const get_miterLimit = mixins.CanvasPathDrawingStyles.get_miterLimit;
    pub const set_miterLimit = mixins.CanvasPathDrawingStyles.set_miterLimit;

    pub const get_lineDashOffset = mixins.CanvasPathDrawingStyles.get_lineDashOffset;
    pub const set_lineDashOffset = mixins.CanvasPathDrawingStyles.set_lineDashOffset;

    pub const get_lang = mixins.CanvasTextDrawingStyles.get_lang;
    pub const set_lang = mixins.CanvasTextDrawingStyles.set_lang;

    pub const get_font = mixins.CanvasTextDrawingStyles.get_font;
    pub const set_font = mixins.CanvasTextDrawingStyles.set_font;

    pub const get_textAlign = mixins.CanvasTextDrawingStyles.get_textAlign;
    pub const set_textAlign = mixins.CanvasTextDrawingStyles.set_textAlign;

    pub const get_textBaseline = mixins.CanvasTextDrawingStyles.get_textBaseline;
    pub const set_textBaseline = mixins.CanvasTextDrawingStyles.set_textBaseline;

    pub const get_direction = mixins.CanvasTextDrawingStyles.get_direction;
    pub const set_direction = mixins.CanvasTextDrawingStyles.set_direction;

    pub const get_letterSpacing = mixins.CanvasTextDrawingStyles.get_letterSpacing;
    pub const set_letterSpacing = mixins.CanvasTextDrawingStyles.set_letterSpacing;

    pub const get_fontKerning = mixins.CanvasTextDrawingStyles.get_fontKerning;
    pub const set_fontKerning = mixins.CanvasTextDrawingStyles.set_fontKerning;

    pub const get_fontStretch = mixins.CanvasTextDrawingStyles.get_fontStretch;
    pub const set_fontStretch = mixins.CanvasTextDrawingStyles.set_fontStretch;

    pub const get_fontVariantCaps = mixins.CanvasTextDrawingStyles.get_fontVariantCaps;
    pub const set_fontVariantCaps = mixins.CanvasTextDrawingStyles.set_fontVariantCaps;

    pub const get_textRendering = mixins.CanvasTextDrawingStyles.get_textRendering;
    pub const set_textRendering = mixins.CanvasTextDrawingStyles.set_textRendering;

    pub const get_wordSpacing = mixins.CanvasTextDrawingStyles.get_wordSpacing;
    pub const set_wordSpacing = mixins.CanvasTextDrawingStyles.set_wordSpacing;

    pub const call_createRadialGradient = mixins.CanvasFillStrokeStyles.call_createRadialGradient;

    pub const call_save = mixins.CanvasState.call_save;

    pub const call_createImageData = mixins.CanvasImageData.call_createImageData;

    pub const call_moveTo = mixins.CanvasPath.call_moveTo;

    pub const call_stroke = mixins.CanvasDrawPath.call_stroke;

    pub const call_setLineDash = mixins.CanvasPathDrawingStyles.call_setLineDash;

    pub const call_bezierCurveTo = mixins.CanvasPath.call_bezierCurveTo;

    pub const call_fillRect = mixins.CanvasRect.call_fillRect;

    pub const call_createConicGradient = mixins.CanvasFillStrokeStyles.call_createConicGradient;

    pub const call_getTransform = mixins.CanvasTransform.call_getTransform;

    pub const call_roundRect = mixins.CanvasPath.call_roundRect;

    pub const call_ellipse = mixins.CanvasPath.call_ellipse;

    pub const call_drawFocusIfNeeded = mixins.CanvasUserInterface.call_drawFocusIfNeeded;

    pub const call_getImageData = mixins.CanvasImageData.call_getImageData;

    pub const call_rect = mixins.CanvasPath.call_rect;

    pub const call_isPointInPath = mixins.CanvasDrawPath.call_isPointInPath;

    pub const call_arc = mixins.CanvasPath.call_arc;

    pub const call_isContextLost = mixins.CanvasState.call_isContextLost;

    pub const call_getContextAttributes = mixins.CanvasSettings.call_getContextAttributes;

    pub const call_rotate = mixins.CanvasTransform.call_rotate;

    pub const call_putImageData = mixins.CanvasImageData.call_putImageData;

    pub const call_beginPath = mixins.CanvasDrawPath.call_beginPath;

    pub const call_clearRect = mixins.CanvasRect.call_clearRect;

    pub const call_scale = mixins.CanvasTransform.call_scale;

    pub const call_strokeRect = mixins.CanvasRect.call_strokeRect;

    pub const call_reset = mixins.CanvasState.call_reset;

    pub const call_translate = mixins.CanvasTransform.call_translate;

    pub const call_drawImage = mixins.CanvasDrawImage.call_drawImage;

    pub const call_setTransform = mixins.CanvasTransform.call_setTransform;

    pub const call_createLinearGradient = mixins.CanvasFillStrokeStyles.call_createLinearGradient;

    pub const call_fill = mixins.CanvasDrawPath.call_fill;

    pub const call_fillText = mixins.CanvasText.call_fillText;

    pub const call_restore = mixins.CanvasState.call_restore;

    pub const call_getLineDash = mixins.CanvasPathDrawingStyles.call_getLineDash;

    pub const call_arcTo = mixins.CanvasPath.call_arcTo;

    pub const call_strokeText = mixins.CanvasText.call_strokeText;

    pub const call_createPattern = mixins.CanvasFillStrokeStyles.call_createPattern;

    pub const call_closePath = mixins.CanvasPath.call_closePath;

    pub const call_resetTransform = mixins.CanvasTransform.call_resetTransform;

    pub const call_isPointInStroke = mixins.CanvasDrawPath.call_isPointInStroke;

    pub const call_transform = mixins.CanvasTransform.call_transform;

    pub const call_measureText = mixins.CanvasText.call_measureText;

    pub const call_quadraticCurveTo = mixins.CanvasPath.call_quadraticCurveTo;

    pub const call_lineTo = mixins.CanvasPath.call_lineTo;

    pub const call_clip = mixins.CanvasDrawPath.call_clip;

    pub const call_createImageData__1 = mixins.CanvasImageData.call_createImageData__1;

    pub const call_stroke__1 = mixins.CanvasDrawPath.call_stroke__1;

    pub const call_drawFocusIfNeeded__1 = mixins.CanvasUserInterface.call_drawFocusIfNeeded__1;

    pub const call_isPointInPath__1 = mixins.CanvasDrawPath.call_isPointInPath__1;

    pub const call_putImageData__1 = mixins.CanvasImageData.call_putImageData__1;

    pub const call_drawImage__1 = mixins.CanvasDrawImage.call_drawImage__1;

    pub const call_drawImage__2 = mixins.CanvasDrawImage.call_drawImage__2;

    pub const call_setTransform__1 = mixins.CanvasTransform.call_setTransform__1;

    pub const call_fill__1 = mixins.CanvasDrawPath.call_fill__1;

    pub const call_isPointInStroke__1 = mixins.CanvasDrawPath.call_isPointInStroke__1;

    pub const call_clip__1 = mixins.CanvasDrawPath.call_clip__1;

    /// WebIDL overload sets: every overload of each overloaded operation,
    /// in IDL order, for the overload resolution algorithm
    /// (webidl.overload_resolution). The binding is installed for the first
    /// overload and forwards to the one the arguments select.
    pub const overloads = .{
        .{ "createImageData", &[_]webidl.overload_resolution.Overload{
            .{ .function = "call_createImageData", .args = &.{ .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.dictionary}, .optionality = .optional } } },
            .{ .function = "call_createImageData__1", .implemented = @hasDecl(@import("impls").CanvasImageData, "call_createImageData__1"), .args = &.{.{ .kinds = &.{(if (@hasDecl(@import("interfaces"), "ImageData")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").ImageData.State) } else .other)} }} },
        } },
        .{ "stroke", &[_]webidl.overload_resolution.Overload{
            .{ .function = "call_stroke", .args = &.{} },
            .{ .function = "call_stroke__1", .implemented = @hasDecl(@import("impls").CanvasDrawPath, "call_stroke__1"), .args = &.{.{ .kinds = &.{(if (@hasDecl(@import("interfaces"), "Path2D")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").Path2D.State) } else .other)} }} },
        } },
        .{ "drawFocusIfNeeded", &[_]webidl.overload_resolution.Overload{
            .{ .function = "call_drawFocusIfNeeded", .args = &.{.{ .kinds = &.{(if (@hasDecl(@import("interfaces"), "Element")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").Element.State) } else .other)} }} },
            .{ .function = "call_drawFocusIfNeeded__1", .implemented = @hasDecl(@import("impls").CanvasUserInterface, "call_drawFocusIfNeeded__1"), .args = &.{ .{ .kinds = &.{(if (@hasDecl(@import("interfaces"), "Path2D")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").Path2D.State) } else .other)} }, .{ .kinds = &.{(if (@hasDecl(@import("interfaces"), "Element")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").Element.State) } else .other)} } } },
        } },
        .{ "isPointInPath", &[_]webidl.overload_resolution.Overload{
            .{ .function = "call_isPointInPath", .args = &.{ .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.string}, .optionality = .optional } } },
            .{ .function = "call_isPointInPath__1", .implemented = @hasDecl(@import("impls").CanvasDrawPath, "call_isPointInPath__1"), .args = &.{ .{ .kinds = &.{(if (@hasDecl(@import("interfaces"), "Path2D")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").Path2D.State) } else .other)} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.string}, .optionality = .optional } } },
        } },
        .{ "putImageData", &[_]webidl.overload_resolution.Overload{
            .{ .function = "call_putImageData", .args = &.{ .{ .kinds = &.{(if (@hasDecl(@import("interfaces"), "ImageData")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").ImageData.State) } else .other)} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} } } },
            .{ .function = "call_putImageData__1", .implemented = @hasDecl(@import("impls").CanvasImageData, "call_putImageData__1"), .args = &.{ .{ .kinds = &.{(if (@hasDecl(@import("interfaces"), "ImageData")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").ImageData.State) } else .other)} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} } } },
        } },
        .{ "drawImage", &[_]webidl.overload_resolution.Overload{
            .{ .function = "call_drawImage", .args = &.{ .{ .kinds = &.{ (if (@hasDecl(@import("interfaces"), "HTMLImageElement")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").HTMLImageElement.State) } else .other), (if (@hasDecl(@import("interfaces"), "SVGImageElement")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").SVGImageElement.State) } else .other), (if (@hasDecl(@import("interfaces"), "HTMLVideoElement")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").HTMLVideoElement.State) } else .other), (if (@hasDecl(@import("interfaces"), "HTMLCanvasElement")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").HTMLCanvasElement.State) } else .other), (if (@hasDecl(@import("interfaces"), "ImageBitmap")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").ImageBitmap.State) } else .other), (if (@hasDecl(@import("interfaces"), "OffscreenCanvas")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").OffscreenCanvas.State) } else .other), (if (@hasDecl(@import("interfaces"), "VideoFrame")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").VideoFrame.State) } else .other) } }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} } } },
            .{ .function = "call_drawImage__1", .implemented = @hasDecl(@import("impls").CanvasDrawImage, "call_drawImage__1"), .args = &.{ .{ .kinds = &.{ (if (@hasDecl(@import("interfaces"), "HTMLImageElement")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").HTMLImageElement.State) } else .other), (if (@hasDecl(@import("interfaces"), "SVGImageElement")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").SVGImageElement.State) } else .other), (if (@hasDecl(@import("interfaces"), "HTMLVideoElement")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").HTMLVideoElement.State) } else .other), (if (@hasDecl(@import("interfaces"), "HTMLCanvasElement")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").HTMLCanvasElement.State) } else .other), (if (@hasDecl(@import("interfaces"), "ImageBitmap")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").ImageBitmap.State) } else .other), (if (@hasDecl(@import("interfaces"), "OffscreenCanvas")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").OffscreenCanvas.State) } else .other), (if (@hasDecl(@import("interfaces"), "VideoFrame")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").VideoFrame.State) } else .other) } }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} } } },
            .{ .function = "call_drawImage__2", .implemented = @hasDecl(@import("impls").CanvasDrawImage, "call_drawImage__2"), .args = &.{ .{ .kinds = &.{ (if (@hasDecl(@import("interfaces"), "HTMLImageElement")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").HTMLImageElement.State) } else .other), (if (@hasDecl(@import("interfaces"), "SVGImageElement")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").SVGImageElement.State) } else .other), (if (@hasDecl(@import("interfaces"), "HTMLVideoElement")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").HTMLVideoElement.State) } else .other), (if (@hasDecl(@import("interfaces"), "HTMLCanvasElement")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").HTMLCanvasElement.State) } else .other), (if (@hasDecl(@import("interfaces"), "ImageBitmap")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").ImageBitmap.State) } else .other), (if (@hasDecl(@import("interfaces"), "OffscreenCanvas")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").OffscreenCanvas.State) } else .other), (if (@hasDecl(@import("interfaces"), "VideoFrame")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").VideoFrame.State) } else .other) } }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} } } },
        } },
        .{ "setTransform", &[_]webidl.overload_resolution.Overload{
            .{ .function = "call_setTransform", .args = &.{ .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} } } },
            .{ .function = "call_setTransform__1", .implemented = @hasDecl(@import("impls").CanvasTransform, "call_setTransform__1"), .args = &.{.{ .kinds = &.{.dictionary}, .optionality = .optional }} },
        } },
        .{ "fill", &[_]webidl.overload_resolution.Overload{
            .{ .function = "call_fill", .args = &.{.{ .kinds = &.{.string}, .optionality = .optional }} },
            .{ .function = "call_fill__1", .implemented = @hasDecl(@import("impls").CanvasDrawPath, "call_fill__1"), .args = &.{ .{ .kinds = &.{(if (@hasDecl(@import("interfaces"), "Path2D")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").Path2D.State) } else .other)} }, .{ .kinds = &.{.string}, .optionality = .optional } } },
        } },
        .{ "isPointInStroke", &[_]webidl.overload_resolution.Overload{
            .{ .function = "call_isPointInStroke", .args = &.{ .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} } } },
            .{ .function = "call_isPointInStroke__1", .implemented = @hasDecl(@import("impls").CanvasDrawPath, "call_isPointInStroke__1"), .args = &.{ .{ .kinds = &.{(if (@hasDecl(@import("interfaces"), "Path2D")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").Path2D.State) } else .other)} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} } } },
        } },
        .{ "clip", &[_]webidl.overload_resolution.Overload{
            .{ .function = "call_clip", .args = &.{.{ .kinds = &.{.string}, .optionality = .optional }} },
            .{ .function = "call_clip__1", .implemented = @hasDecl(@import("impls").CanvasDrawPath, "call_clip__1"), .args = &.{ .{ .kinds = &.{(if (@hasDecl(@import("interfaces"), "Path2D")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").Path2D.State) } else .other)} }, .{ .kinds = &.{.string}, .optionality = .optional } } },
        } },
    };

    /// WebIDL [LegacyNullToEmptyString]: the values null converts to "" for
    /// (bit i = argument i; an attribute setter's value is bit 0).
    pub const legacy_null_to_empty = .{
        .{ "call_createPattern", 0b10 },
    };

    /// WebIDL `double` and `float` (not `unrestricted`): the values NaN and
    /// the infinities throw a TypeError for (bit i = argument i; an attribute
    /// setter's value is bit 0).
    pub const restricted_floats = .{
        .{ "call_createRadialGradient", 0b111111 },
        .{ "call_createConicGradient", 0b111 },
        .{ "call_createLinearGradient", 0b1111 },
    };

    /// WebIDL sequence arguments: the slice parameters that are one sequence
    /// argument, converted in their place, never a variadic (bit i = argument i).
    pub const sequence_arguments = .{
        .{ "call_setLineDash", 0b1 },
    };

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "call_createImageData__1", 0, "ImageData" },
        .{ "call_stroke__1", 0, "Path2D" },
        .{ "call_drawFocusIfNeeded", 0, "Element" },
        .{ "call_drawFocusIfNeeded__1", 0, "Path2D" },
        .{ "call_drawFocusIfNeeded__1", 1, "Element" },
        .{ "call_isPointInPath__1", 0, "Path2D" },
        .{ "call_putImageData", 0, "ImageData" },
        .{ "call_putImageData__1", 0, "ImageData" },
        .{ "call_fill__1", 0, "Path2D" },
        .{ "call_isPointInStroke__1", 0, "Path2D" },
        .{ "call_clip__1", 0, "Path2D" },
    };

    /// WebIDL [EnforceRange]: the integer arguments and attribute values
    /// whose conversion takes that branch of ConvertToInt (bit i = argument i;
    /// an attribute setter's value is bit 0).
    pub const enforce_range = .{
        .{ "call_createImageData", 0b11 },
        .{ "call_getImageData", 0b1111 },
        .{ "call_putImageData", 0b110 },
        .{ "call_putImageData__1", 0b1111110 },
    };

    /// WebIDL [NewObject] operations: a new platform object per call, which
    /// the binding frees itself when it cannot wrap it.
    pub const new_object_operations = .{
        "call_getTransform",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_canvas = @hasDecl(CanvasRenderingContext2DImpl, "get_canvas"),
        .get_globalAlpha = mixins.CanvasCompositing.implemented.get_globalAlpha,
        .set_globalAlpha = mixins.CanvasCompositing.implemented.set_globalAlpha,
        .get_globalCompositeOperation = mixins.CanvasCompositing.implemented.get_globalCompositeOperation,
        .set_globalCompositeOperation = mixins.CanvasCompositing.implemented.set_globalCompositeOperation,
        .get_imageSmoothingEnabled = mixins.CanvasImageSmoothing.implemented.get_imageSmoothingEnabled,
        .set_imageSmoothingEnabled = mixins.CanvasImageSmoothing.implemented.set_imageSmoothingEnabled,
        .get_imageSmoothingQuality = mixins.CanvasImageSmoothing.implemented.get_imageSmoothingQuality,
        .set_imageSmoothingQuality = mixins.CanvasImageSmoothing.implemented.set_imageSmoothingQuality,
        .get_strokeStyle = mixins.CanvasFillStrokeStyles.implemented.get_strokeStyle,
        .set_strokeStyle = mixins.CanvasFillStrokeStyles.implemented.set_strokeStyle,
        .get_fillStyle = mixins.CanvasFillStrokeStyles.implemented.get_fillStyle,
        .set_fillStyle = mixins.CanvasFillStrokeStyles.implemented.set_fillStyle,
        .get_shadowOffsetX = mixins.CanvasShadowStyles.implemented.get_shadowOffsetX,
        .set_shadowOffsetX = mixins.CanvasShadowStyles.implemented.set_shadowOffsetX,
        .get_shadowOffsetY = mixins.CanvasShadowStyles.implemented.get_shadowOffsetY,
        .set_shadowOffsetY = mixins.CanvasShadowStyles.implemented.set_shadowOffsetY,
        .get_shadowBlur = mixins.CanvasShadowStyles.implemented.get_shadowBlur,
        .set_shadowBlur = mixins.CanvasShadowStyles.implemented.set_shadowBlur,
        .get_shadowColor = mixins.CanvasShadowStyles.implemented.get_shadowColor,
        .set_shadowColor = mixins.CanvasShadowStyles.implemented.set_shadowColor,
        .get_filter = mixins.CanvasFilters.implemented.get_filter,
        .set_filter = mixins.CanvasFilters.implemented.set_filter,
        .get_lineWidth = mixins.CanvasPathDrawingStyles.implemented.get_lineWidth,
        .set_lineWidth = mixins.CanvasPathDrawingStyles.implemented.set_lineWidth,
        .get_lineCap = mixins.CanvasPathDrawingStyles.implemented.get_lineCap,
        .set_lineCap = mixins.CanvasPathDrawingStyles.implemented.set_lineCap,
        .get_lineJoin = mixins.CanvasPathDrawingStyles.implemented.get_lineJoin,
        .set_lineJoin = mixins.CanvasPathDrawingStyles.implemented.set_lineJoin,
        .get_miterLimit = mixins.CanvasPathDrawingStyles.implemented.get_miterLimit,
        .set_miterLimit = mixins.CanvasPathDrawingStyles.implemented.set_miterLimit,
        .get_lineDashOffset = mixins.CanvasPathDrawingStyles.implemented.get_lineDashOffset,
        .set_lineDashOffset = mixins.CanvasPathDrawingStyles.implemented.set_lineDashOffset,
        .get_lang = mixins.CanvasTextDrawingStyles.implemented.get_lang,
        .set_lang = mixins.CanvasTextDrawingStyles.implemented.set_lang,
        .get_font = mixins.CanvasTextDrawingStyles.implemented.get_font,
        .set_font = mixins.CanvasTextDrawingStyles.implemented.set_font,
        .get_textAlign = mixins.CanvasTextDrawingStyles.implemented.get_textAlign,
        .set_textAlign = mixins.CanvasTextDrawingStyles.implemented.set_textAlign,
        .get_textBaseline = mixins.CanvasTextDrawingStyles.implemented.get_textBaseline,
        .set_textBaseline = mixins.CanvasTextDrawingStyles.implemented.set_textBaseline,
        .get_direction = mixins.CanvasTextDrawingStyles.implemented.get_direction,
        .set_direction = mixins.CanvasTextDrawingStyles.implemented.set_direction,
        .get_letterSpacing = mixins.CanvasTextDrawingStyles.implemented.get_letterSpacing,
        .set_letterSpacing = mixins.CanvasTextDrawingStyles.implemented.set_letterSpacing,
        .get_fontKerning = mixins.CanvasTextDrawingStyles.implemented.get_fontKerning,
        .set_fontKerning = mixins.CanvasTextDrawingStyles.implemented.set_fontKerning,
        .get_fontStretch = mixins.CanvasTextDrawingStyles.implemented.get_fontStretch,
        .set_fontStretch = mixins.CanvasTextDrawingStyles.implemented.set_fontStretch,
        .get_fontVariantCaps = mixins.CanvasTextDrawingStyles.implemented.get_fontVariantCaps,
        .set_fontVariantCaps = mixins.CanvasTextDrawingStyles.implemented.set_fontVariantCaps,
        .get_textRendering = mixins.CanvasTextDrawingStyles.implemented.get_textRendering,
        .set_textRendering = mixins.CanvasTextDrawingStyles.implemented.set_textRendering,
        .get_wordSpacing = mixins.CanvasTextDrawingStyles.implemented.get_wordSpacing,
        .set_wordSpacing = mixins.CanvasTextDrawingStyles.implemented.set_wordSpacing,
        .call_createRadialGradient = mixins.CanvasFillStrokeStyles.implemented.call_createRadialGradient,
        .call_save = mixins.CanvasState.implemented.call_save,
        .call_createImageData = mixins.CanvasImageData.implemented.call_createImageData,
        .call_moveTo = mixins.CanvasPath.implemented.call_moveTo,
        .call_stroke = mixins.CanvasDrawPath.implemented.call_stroke,
        .call_setLineDash = mixins.CanvasPathDrawingStyles.implemented.call_setLineDash,
        .call_bezierCurveTo = mixins.CanvasPath.implemented.call_bezierCurveTo,
        .call_fillRect = mixins.CanvasRect.implemented.call_fillRect,
        .call_createConicGradient = mixins.CanvasFillStrokeStyles.implemented.call_createConicGradient,
        .call_getTransform = mixins.CanvasTransform.implemented.call_getTransform,
        .call_roundRect = mixins.CanvasPath.implemented.call_roundRect,
        .call_ellipse = mixins.CanvasPath.implemented.call_ellipse,
        .call_drawFocusIfNeeded = mixins.CanvasUserInterface.implemented.call_drawFocusIfNeeded,
        .call_getImageData = mixins.CanvasImageData.implemented.call_getImageData,
        .call_rect = mixins.CanvasPath.implemented.call_rect,
        .call_isPointInPath = mixins.CanvasDrawPath.implemented.call_isPointInPath,
        .call_arc = mixins.CanvasPath.implemented.call_arc,
        .call_isContextLost = mixins.CanvasState.implemented.call_isContextLost,
        .call_getContextAttributes = mixins.CanvasSettings.implemented.call_getContextAttributes,
        .call_rotate = mixins.CanvasTransform.implemented.call_rotate,
        .call_putImageData = mixins.CanvasImageData.implemented.call_putImageData,
        .call_beginPath = mixins.CanvasDrawPath.implemented.call_beginPath,
        .call_clearRect = mixins.CanvasRect.implemented.call_clearRect,
        .call_scale = mixins.CanvasTransform.implemented.call_scale,
        .call_strokeRect = mixins.CanvasRect.implemented.call_strokeRect,
        .call_reset = mixins.CanvasState.implemented.call_reset,
        .call_translate = mixins.CanvasTransform.implemented.call_translate,
        .call_drawImage = mixins.CanvasDrawImage.implemented.call_drawImage,
        .call_setTransform = mixins.CanvasTransform.implemented.call_setTransform,
        .call_createLinearGradient = mixins.CanvasFillStrokeStyles.implemented.call_createLinearGradient,
        .call_fill = mixins.CanvasDrawPath.implemented.call_fill,
        .call_fillText = mixins.CanvasText.implemented.call_fillText,
        .call_restore = mixins.CanvasState.implemented.call_restore,
        .call_getLineDash = mixins.CanvasPathDrawingStyles.implemented.call_getLineDash,
        .call_arcTo = mixins.CanvasPath.implemented.call_arcTo,
        .call_strokeText = mixins.CanvasText.implemented.call_strokeText,
        .call_createPattern = mixins.CanvasFillStrokeStyles.implemented.call_createPattern,
        .call_closePath = mixins.CanvasPath.implemented.call_closePath,
        .call_resetTransform = mixins.CanvasTransform.implemented.call_resetTransform,
        .call_isPointInStroke = mixins.CanvasDrawPath.implemented.call_isPointInStroke,
        .call_transform = mixins.CanvasTransform.implemented.call_transform,
        .call_measureText = mixins.CanvasText.implemented.call_measureText,
        .call_quadraticCurveTo = mixins.CanvasPath.implemented.call_quadraticCurveTo,
        .call_lineTo = mixins.CanvasPath.implemented.call_lineTo,
        .call_clip = mixins.CanvasDrawPath.implemented.call_clip,
    };
};
