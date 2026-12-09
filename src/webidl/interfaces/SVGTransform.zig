//! Generated from: SVG.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const SVGTransformImpl = @import("impls").SVGTransform;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const DOMMatrix2DInit = @import("dictionaries").DOMMatrix2DInit;
const SVGMatrix = @import("interfaces").SVGMatrix;

pub const SVGTransform = struct {
    pub const Meta = struct {
        pub const name = "SVGTransform";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("SVGTransform", implemented, .{
            .{ "type", "get_type", null },
            .{ "matrix", "get_matrix", null },
            .{ "angle", "get_angle", null },
        });

        /// [SameObject] attributes whose child the owner keeps (in its State, its rare
        /// data or its impl): the binding ties the child's wrapper to the owner's.
        pub const same_object_attributes = .{
            "matrix",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "setMatrix", "call_setMatrix", 0 },
            .{ "setTranslate", "call_setTranslate", 2 },
            .{ "setScale", "call_setScale", 2 },
            .{ "setRotate", "call_setRotate", 3 },
            .{ "setSkewX", "call_setSkewX", 1 },
            .{ "setSkewY", "call_setSkewY", 1 },
        });

        /// Constants binding hints for V8Interface (JS name, getter fn name)
        pub const constants = .{
            .{ "SVG_TRANSFORM_UNKNOWN", "get_SVG_TRANSFORM_UNKNOWN" },
            .{ "SVG_TRANSFORM_MATRIX", "get_SVG_TRANSFORM_MATRIX" },
            .{ "SVG_TRANSFORM_TRANSLATE", "get_SVG_TRANSFORM_TRANSLATE" },
            .{ "SVG_TRANSFORM_SCALE", "get_SVG_TRANSFORM_SCALE" },
            .{ "SVG_TRANSFORM_ROTATE", "get_SVG_TRANSFORM_ROTATE" },
            .{ "SVG_TRANSFORM_SKEWX", "get_SVG_TRANSFORM_SKEWX" },
            .{ "SVG_TRANSFORM_SKEWY", "get_SVG_TRANSFORM_SKEWY" },
        };

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "setMatrix",
            "setTranslate",
            "setScale",
            "setRotate",
            "setSkewX",
            "setSkewY",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("SVGTransform", implemented, .{
            .{ "type", "get_type", null },
            .{ "matrix", "get_matrix", null },
            .{ "angle", "get_angle", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("SVGTransform", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            cached_matrix: ?*runtime.Instance = null,
            _internal: ?*SVGTransformImpl.InternalState = null,
        },
    );

    // ========================================
    // Constants (static getters)
    // ========================================

    /// WebIDL constant: const unsigned short SVG_TRANSFORM_UNKNOWN = 0;
    pub fn get_SVG_TRANSFORM_UNKNOWN() u16 {
        return 0;
    }

    /// WebIDL constant: const unsigned short SVG_TRANSFORM_MATRIX = 1;
    pub fn get_SVG_TRANSFORM_MATRIX() u16 {
        return 1;
    }

    /// WebIDL constant: const unsigned short SVG_TRANSFORM_TRANSLATE = 2;
    pub fn get_SVG_TRANSFORM_TRANSLATE() u16 {
        return 2;
    }

    /// WebIDL constant: const unsigned short SVG_TRANSFORM_SCALE = 3;
    pub fn get_SVG_TRANSFORM_SCALE() u16 {
        return 3;
    }

    /// WebIDL constant: const unsigned short SVG_TRANSFORM_ROTATE = 4;
    pub fn get_SVG_TRANSFORM_ROTATE() u16 {
        return 4;
    }

    /// WebIDL constant: const unsigned short SVG_TRANSFORM_SKEWX = 5;
    pub fn get_SVG_TRANSFORM_SKEWX() u16 {
        return 5;
    }

    /// WebIDL constant: const unsigned short SVG_TRANSFORM_SKEWY = 6;
    pub fn get_SVG_TRANSFORM_SKEWY() u16 {
        return 6;
    }

    const delegates = .{
        .get_SVG_TRANSFORM_MATRIX = &get_SVG_TRANSFORM_MATRIX,
        .get_SVG_TRANSFORM_ROTATE = &get_SVG_TRANSFORM_ROTATE,
        .get_SVG_TRANSFORM_SCALE = &get_SVG_TRANSFORM_SCALE,
        .get_SVG_TRANSFORM_SKEWX = &get_SVG_TRANSFORM_SKEWX,
        .get_SVG_TRANSFORM_SKEWY = &get_SVG_TRANSFORM_SKEWY,
        .get_SVG_TRANSFORM_TRANSLATE = &get_SVG_TRANSFORM_TRANSLATE,
        .get_SVG_TRANSFORM_UNKNOWN = &get_SVG_TRANSFORM_UNKNOWN,
        .get_angle = if (implemented.get_angle) &get_angle else null,
        .get_matrix = if (implemented.get_matrix) &get_matrix else null,
        .get_type = if (implemented.get_type) &get_type else null,

        .call_setMatrix = if (implemented.call_setMatrix) &call_setMatrix else null,
        .call_setRotate = if (implemented.call_setRotate) &call_setRotate else null,
        .call_setScale = if (implemented.call_setScale) &call_setScale else null,
        .call_setSkewX = if (implemented.call_setSkewX) &call_setSkewX else null,
        .call_setSkewY = if (implemented.call_setSkewY) &call_setSkewY else null,
        .call_setTranslate = if (implemented.call_setTranslate) &call_setTranslate else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("SVGTransform has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(SVGTransformImpl, "init") and @hasDecl(SVGTransformImpl, "initOwn")) @compileError("SVGTransformImpl defines both init and initOwn");
        if (comptime @hasDecl(SVGTransformImpl, "init")) return SVGTransformImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(SVGTransformImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try SVGTransformImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(SVGTransformImpl, "init")) return false;
        if (comptime @hasDecl(SVGTransformImpl, "construction_args")) {
            inline for (SVGTransformImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(SVGTransformImpl, "deinit") and @hasDecl(SVGTransformImpl, "deinitOwn")) @compileError("SVGTransformImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(SVGTransformImpl, "deinit")) return SVGTransformImpl.deinit(instance);
        if (comptime @hasDecl(SVGTransformImpl, "deinitOwn")) SVGTransformImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "SVGTransform")) {
            if (comptime @hasDecl(impls.SVGTransform, "installHooks")) impls.SVGTransform.installHooks();
        }
    }

    pub fn get_type(instance: *runtime.Instance) anyerror!u16 {
        if (comptime !implemented.get_type) @compileError("SVGTransformImpl declares no get_type: SVGTransform.type is not implemented");
        return try SVGTransformImpl.get_type(instance);
    }

    /// Extended attributes: [SameObject]
    pub fn get_matrix(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_matrix) @compileError("SVGTransformImpl declares no get_matrix: SVGTransform.matrix is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_matrix) |cached| {
            return cached;
        }
        const value = try SVGTransformImpl.get_matrix(instance);
        try @import("dom").same_object_cache.made(instance, value, "matrix", .per_miss);
        state.own.cached_matrix = value;
        return value;
    }

    pub fn get_angle(instance: *runtime.Instance) anyerror!f32 {
        if (comptime !implemented.get_angle) @compileError("SVGTransformImpl declares no get_angle: SVGTransform.angle is not implemented");
        return try SVGTransformImpl.get_angle(instance);
    }

    pub fn call_setMatrix(instance: *runtime.Instance, matrix: webidl.Opt(DOMMatrix2DInit)) anyerror!void {
        if (comptime !implemented.call_setMatrix) @compileError("SVGTransformImpl declares no call_setMatrix: SVGTransform.setMatrix is not implemented");

        return try SVGTransformImpl.call_setMatrix(instance, matrix);
    }

    pub fn call_setSkewY(instance: *runtime.Instance, angle: f32) anyerror!void {
        if (comptime !implemented.call_setSkewY) @compileError("SVGTransformImpl declares no call_setSkewY: SVGTransform.setSkewY is not implemented");

        return try SVGTransformImpl.call_setSkewY(instance, angle);
    }

    pub fn call_setTranslate(instance: *runtime.Instance, tx: f32, ty: f32) anyerror!void {
        if (comptime !implemented.call_setTranslate) @compileError("SVGTransformImpl declares no call_setTranslate: SVGTransform.setTranslate is not implemented");

        return try SVGTransformImpl.call_setTranslate(instance, tx, ty);
    }

    pub fn call_setScale(instance: *runtime.Instance, sx: f32, sy: f32) anyerror!void {
        if (comptime !implemented.call_setScale) @compileError("SVGTransformImpl declares no call_setScale: SVGTransform.setScale is not implemented");

        return try SVGTransformImpl.call_setScale(instance, sx, sy);
    }

    pub fn call_setSkewX(instance: *runtime.Instance, angle: f32) anyerror!void {
        if (comptime !implemented.call_setSkewX) @compileError("SVGTransformImpl declares no call_setSkewX: SVGTransform.setSkewX is not implemented");

        return try SVGTransformImpl.call_setSkewX(instance, angle);
    }

    pub fn call_setRotate(instance: *runtime.Instance, angle: f32, cx: f32, cy: f32) anyerror!void {
        if (comptime !implemented.call_setRotate) @compileError("SVGTransformImpl declares no call_setRotate: SVGTransform.setRotate is not implemented");

        return try SVGTransformImpl.call_setRotate(instance, angle, cx, cy);
    }

    /// WebIDL `double` and `float` (not `unrestricted`): the values NaN and
    /// the infinities throw a TypeError for (bit i = argument i; an attribute
    /// setter's value is bit 0).
    pub const restricted_floats = .{
        .{ "call_setSkewY", 0b1 },
        .{ "call_setTranslate", 0b11 },
        .{ "call_setScale", 0b11 },
        .{ "call_setSkewX", 0b1 },
        .{ "call_setRotate", 0b111 },
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_type = @hasDecl(SVGTransformImpl, "get_type"),
        .get_matrix = @hasDecl(SVGTransformImpl, "get_matrix"),
        .get_angle = @hasDecl(SVGTransformImpl, "get_angle"),
        .call_setMatrix = @hasDecl(SVGTransformImpl, "call_setMatrix"),
        .call_setSkewY = @hasDecl(SVGTransformImpl, "call_setSkewY"),
        .call_setTranslate = @hasDecl(SVGTransformImpl, "call_setTranslate"),
        .call_setScale = @hasDecl(SVGTransformImpl, "call_setScale"),
        .call_setSkewX = @hasDecl(SVGTransformImpl, "call_setSkewX"),
        .call_setRotate = @hasDecl(SVGTransformImpl, "call_setRotate"),
    };
};
