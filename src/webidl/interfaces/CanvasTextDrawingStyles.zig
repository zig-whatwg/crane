//! Generated from: html.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const CanvasTextDrawingStylesImpl = @import("impls").CanvasTextDrawingStyles;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const CanvasTextBaseline = @import("enums").CanvasTextBaseline;
const CanvasTextAlign = @import("enums").CanvasTextAlign;
const CanvasFontVariantCaps = @import("enums").CanvasFontVariantCaps;
const CanvasFontStretch = @import("enums").CanvasFontStretch;
const CanvasDirection = @import("enums").CanvasDirection;
const CanvasFontKerning = @import("enums").CanvasFontKerning;
const CanvasTextRendering = @import("enums").CanvasTextRendering;
const DOMString = @import("typedefs").DOMString;

pub const CanvasTextDrawingStyles = struct {
    pub const Meta = struct {
        pub const name = "CanvasTextDrawingStyles";
        pub const is_mixin = true;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{};

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("CanvasTextDrawingStyles", implemented, .{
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
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("CanvasTextDrawingStyles", implemented, .{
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
        pub const lazy_properties = webidl.exposure.attributes("CanvasTextDrawingStyles", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*CanvasTextDrawingStylesImpl.InternalState = null,
        },
    );

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "CanvasTextDrawingStyles")) {
            if (comptime @hasDecl(impls.CanvasTextDrawingStyles, "installHooks")) impls.CanvasTextDrawingStyles.installHooks();
        }
    }

    pub fn get_lang(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_lang) @compileError("CanvasTextDrawingStylesImpl declares no get_lang: CanvasTextDrawingStyles.lang is not implemented");
        return try CanvasTextDrawingStylesImpl.get_lang(instance);
    }

    pub fn set_lang(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_lang) @compileError("CanvasTextDrawingStylesImpl declares no set_lang: CanvasTextDrawingStyles.lang is not implemented");
        try CanvasTextDrawingStylesImpl.set_lang(instance, value);
    }

    pub fn get_font(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_font) @compileError("CanvasTextDrawingStylesImpl declares no get_font: CanvasTextDrawingStyles.font is not implemented");
        return try CanvasTextDrawingStylesImpl.get_font(instance);
    }

    pub fn set_font(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_font) @compileError("CanvasTextDrawingStylesImpl declares no set_font: CanvasTextDrawingStyles.font is not implemented");
        try CanvasTextDrawingStylesImpl.set_font(instance, value);
    }

    pub fn get_textAlign(instance: *runtime.Instance) anyerror!CanvasTextAlign {
        if (comptime !implemented.get_textAlign) @compileError("CanvasTextDrawingStylesImpl declares no get_textAlign: CanvasTextDrawingStyles.textAlign is not implemented");
        return try CanvasTextDrawingStylesImpl.get_textAlign(instance);
    }

    pub fn set_textAlign(instance: *runtime.Instance, value: CanvasTextAlign) anyerror!void {
        if (comptime !implemented.set_textAlign) @compileError("CanvasTextDrawingStylesImpl declares no set_textAlign: CanvasTextDrawingStyles.textAlign is not implemented");
        try CanvasTextDrawingStylesImpl.set_textAlign(instance, value);
    }

    pub fn get_textBaseline(instance: *runtime.Instance) anyerror!CanvasTextBaseline {
        if (comptime !implemented.get_textBaseline) @compileError("CanvasTextDrawingStylesImpl declares no get_textBaseline: CanvasTextDrawingStyles.textBaseline is not implemented");
        return try CanvasTextDrawingStylesImpl.get_textBaseline(instance);
    }

    pub fn set_textBaseline(instance: *runtime.Instance, value: CanvasTextBaseline) anyerror!void {
        if (comptime !implemented.set_textBaseline) @compileError("CanvasTextDrawingStylesImpl declares no set_textBaseline: CanvasTextDrawingStyles.textBaseline is not implemented");
        try CanvasTextDrawingStylesImpl.set_textBaseline(instance, value);
    }

    pub fn get_direction(instance: *runtime.Instance) anyerror!CanvasDirection {
        if (comptime !implemented.get_direction) @compileError("CanvasTextDrawingStylesImpl declares no get_direction: CanvasTextDrawingStyles.direction is not implemented");
        return try CanvasTextDrawingStylesImpl.get_direction(instance);
    }

    pub fn set_direction(instance: *runtime.Instance, value: CanvasDirection) anyerror!void {
        if (comptime !implemented.set_direction) @compileError("CanvasTextDrawingStylesImpl declares no set_direction: CanvasTextDrawingStyles.direction is not implemented");
        try CanvasTextDrawingStylesImpl.set_direction(instance, value);
    }

    pub fn get_letterSpacing(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_letterSpacing) @compileError("CanvasTextDrawingStylesImpl declares no get_letterSpacing: CanvasTextDrawingStyles.letterSpacing is not implemented");
        return try CanvasTextDrawingStylesImpl.get_letterSpacing(instance);
    }

    pub fn set_letterSpacing(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_letterSpacing) @compileError("CanvasTextDrawingStylesImpl declares no set_letterSpacing: CanvasTextDrawingStyles.letterSpacing is not implemented");
        try CanvasTextDrawingStylesImpl.set_letterSpacing(instance, value);
    }

    pub fn get_fontKerning(instance: *runtime.Instance) anyerror!CanvasFontKerning {
        if (comptime !implemented.get_fontKerning) @compileError("CanvasTextDrawingStylesImpl declares no get_fontKerning: CanvasTextDrawingStyles.fontKerning is not implemented");
        return try CanvasTextDrawingStylesImpl.get_fontKerning(instance);
    }

    pub fn set_fontKerning(instance: *runtime.Instance, value: CanvasFontKerning) anyerror!void {
        if (comptime !implemented.set_fontKerning) @compileError("CanvasTextDrawingStylesImpl declares no set_fontKerning: CanvasTextDrawingStyles.fontKerning is not implemented");
        try CanvasTextDrawingStylesImpl.set_fontKerning(instance, value);
    }

    pub fn get_fontStretch(instance: *runtime.Instance) anyerror!CanvasFontStretch {
        if (comptime !implemented.get_fontStretch) @compileError("CanvasTextDrawingStylesImpl declares no get_fontStretch: CanvasTextDrawingStyles.fontStretch is not implemented");
        return try CanvasTextDrawingStylesImpl.get_fontStretch(instance);
    }

    pub fn set_fontStretch(instance: *runtime.Instance, value: CanvasFontStretch) anyerror!void {
        if (comptime !implemented.set_fontStretch) @compileError("CanvasTextDrawingStylesImpl declares no set_fontStretch: CanvasTextDrawingStyles.fontStretch is not implemented");
        try CanvasTextDrawingStylesImpl.set_fontStretch(instance, value);
    }

    pub fn get_fontVariantCaps(instance: *runtime.Instance) anyerror!CanvasFontVariantCaps {
        if (comptime !implemented.get_fontVariantCaps) @compileError("CanvasTextDrawingStylesImpl declares no get_fontVariantCaps: CanvasTextDrawingStyles.fontVariantCaps is not implemented");
        return try CanvasTextDrawingStylesImpl.get_fontVariantCaps(instance);
    }

    pub fn set_fontVariantCaps(instance: *runtime.Instance, value: CanvasFontVariantCaps) anyerror!void {
        if (comptime !implemented.set_fontVariantCaps) @compileError("CanvasTextDrawingStylesImpl declares no set_fontVariantCaps: CanvasTextDrawingStyles.fontVariantCaps is not implemented");
        try CanvasTextDrawingStylesImpl.set_fontVariantCaps(instance, value);
    }

    pub fn get_textRendering(instance: *runtime.Instance) anyerror!CanvasTextRendering {
        if (comptime !implemented.get_textRendering) @compileError("CanvasTextDrawingStylesImpl declares no get_textRendering: CanvasTextDrawingStyles.textRendering is not implemented");
        return try CanvasTextDrawingStylesImpl.get_textRendering(instance);
    }

    pub fn set_textRendering(instance: *runtime.Instance, value: CanvasTextRendering) anyerror!void {
        if (comptime !implemented.set_textRendering) @compileError("CanvasTextDrawingStylesImpl declares no set_textRendering: CanvasTextDrawingStyles.textRendering is not implemented");
        try CanvasTextDrawingStylesImpl.set_textRendering(instance, value);
    }

    pub fn get_wordSpacing(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_wordSpacing) @compileError("CanvasTextDrawingStylesImpl declares no get_wordSpacing: CanvasTextDrawingStyles.wordSpacing is not implemented");
        return try CanvasTextDrawingStylesImpl.get_wordSpacing(instance);
    }

    pub fn set_wordSpacing(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        if (comptime !implemented.set_wordSpacing) @compileError("CanvasTextDrawingStylesImpl declares no set_wordSpacing: CanvasTextDrawingStyles.wordSpacing is not implemented");
        try CanvasTextDrawingStylesImpl.set_wordSpacing(instance, value);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_lang = @hasDecl(CanvasTextDrawingStylesImpl, "get_lang"),
        .set_lang = @hasDecl(CanvasTextDrawingStylesImpl, "set_lang"),
        .get_font = @hasDecl(CanvasTextDrawingStylesImpl, "get_font"),
        .set_font = @hasDecl(CanvasTextDrawingStylesImpl, "set_font"),
        .get_textAlign = @hasDecl(CanvasTextDrawingStylesImpl, "get_textAlign"),
        .set_textAlign = @hasDecl(CanvasTextDrawingStylesImpl, "set_textAlign"),
        .get_textBaseline = @hasDecl(CanvasTextDrawingStylesImpl, "get_textBaseline"),
        .set_textBaseline = @hasDecl(CanvasTextDrawingStylesImpl, "set_textBaseline"),
        .get_direction = @hasDecl(CanvasTextDrawingStylesImpl, "get_direction"),
        .set_direction = @hasDecl(CanvasTextDrawingStylesImpl, "set_direction"),
        .get_letterSpacing = @hasDecl(CanvasTextDrawingStylesImpl, "get_letterSpacing"),
        .set_letterSpacing = @hasDecl(CanvasTextDrawingStylesImpl, "set_letterSpacing"),
        .get_fontKerning = @hasDecl(CanvasTextDrawingStylesImpl, "get_fontKerning"),
        .set_fontKerning = @hasDecl(CanvasTextDrawingStylesImpl, "set_fontKerning"),
        .get_fontStretch = @hasDecl(CanvasTextDrawingStylesImpl, "get_fontStretch"),
        .set_fontStretch = @hasDecl(CanvasTextDrawingStylesImpl, "set_fontStretch"),
        .get_fontVariantCaps = @hasDecl(CanvasTextDrawingStylesImpl, "get_fontVariantCaps"),
        .set_fontVariantCaps = @hasDecl(CanvasTextDrawingStylesImpl, "set_fontVariantCaps"),
        .get_textRendering = @hasDecl(CanvasTextDrawingStylesImpl, "get_textRendering"),
        .set_textRendering = @hasDecl(CanvasTextDrawingStylesImpl, "set_textRendering"),
        .get_wordSpacing = @hasDecl(CanvasTextDrawingStylesImpl, "get_wordSpacing"),
        .set_wordSpacing = @hasDecl(CanvasTextDrawingStylesImpl, "set_wordSpacing"),
    };
};
