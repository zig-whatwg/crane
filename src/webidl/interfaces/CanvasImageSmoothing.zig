//! Generated from: html.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const CanvasImageSmoothingImpl = @import("impls").CanvasImageSmoothing;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const ImageSmoothingQuality = @import("enums").ImageSmoothingQuality;

pub const CanvasImageSmoothing = struct {
    pub const Meta = struct {
        pub const name = "CanvasImageSmoothing";
        pub const is_mixin = true;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{};

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("CanvasImageSmoothing", implemented, .{
            .{ "imageSmoothingEnabled", "get_imageSmoothingEnabled", "set_imageSmoothingEnabled" },
            .{ "imageSmoothingQuality", "get_imageSmoothingQuality", "set_imageSmoothingQuality" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("CanvasImageSmoothing", implemented, .{
            .{ "imageSmoothingEnabled", "get_imageSmoothingEnabled", "set_imageSmoothingEnabled" },
            .{ "imageSmoothingQuality", "get_imageSmoothingQuality", "set_imageSmoothingQuality" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("CanvasImageSmoothing", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*CanvasImageSmoothingImpl.InternalState = null,
        },
    );

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "CanvasImageSmoothing")) {
            if (comptime @hasDecl(impls.CanvasImageSmoothing, "installHooks")) impls.CanvasImageSmoothing.installHooks();
        }
    }

    pub fn get_imageSmoothingEnabled(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_imageSmoothingEnabled) @compileError("CanvasImageSmoothingImpl declares no get_imageSmoothingEnabled: CanvasImageSmoothing.imageSmoothingEnabled is not implemented");
        return try CanvasImageSmoothingImpl.get_imageSmoothingEnabled(instance);
    }

    pub fn set_imageSmoothingEnabled(instance: *runtime.Instance, value: bool) anyerror!void {
        if (comptime !implemented.set_imageSmoothingEnabled) @compileError("CanvasImageSmoothingImpl declares no set_imageSmoothingEnabled: CanvasImageSmoothing.imageSmoothingEnabled is not implemented");
        try CanvasImageSmoothingImpl.set_imageSmoothingEnabled(instance, value);
    }

    pub fn get_imageSmoothingQuality(instance: *runtime.Instance) anyerror!ImageSmoothingQuality {
        if (comptime !implemented.get_imageSmoothingQuality) @compileError("CanvasImageSmoothingImpl declares no get_imageSmoothingQuality: CanvasImageSmoothing.imageSmoothingQuality is not implemented");
        return try CanvasImageSmoothingImpl.get_imageSmoothingQuality(instance);
    }

    pub fn set_imageSmoothingQuality(instance: *runtime.Instance, value: ImageSmoothingQuality) anyerror!void {
        if (comptime !implemented.set_imageSmoothingQuality) @compileError("CanvasImageSmoothingImpl declares no set_imageSmoothingQuality: CanvasImageSmoothing.imageSmoothingQuality is not implemented");
        try CanvasImageSmoothingImpl.set_imageSmoothingQuality(instance, value);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_imageSmoothingEnabled = @hasDecl(CanvasImageSmoothingImpl, "get_imageSmoothingEnabled"),
        .set_imageSmoothingEnabled = @hasDecl(CanvasImageSmoothingImpl, "set_imageSmoothingEnabled"),
        .get_imageSmoothingQuality = @hasDecl(CanvasImageSmoothingImpl, "get_imageSmoothingQuality"),
        .set_imageSmoothingQuality = @hasDecl(CanvasImageSmoothingImpl, "set_imageSmoothingQuality"),
    };
};
