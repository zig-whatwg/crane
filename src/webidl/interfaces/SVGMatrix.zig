//! Generated from: svg-geometry-interfaces.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const SVGMatrixImpl = @import("impls").SVGMatrix;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const DOMMatrix2DInit = @import("dictionaries").DOMMatrix2DInit;

pub const SVGMatrix = struct {
    pub const Meta = struct {
        pub const name = "SVGMatrix";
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

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties
        pub const properties = .{
            .{ "a", "get_a", "set_a" },
            .{ "b", "get_b", "set_b" },
            .{ "c", "get_c", "set_c" },
            .{ "d", "get_d", "set_d" },
            .{ "e", "get_e", "set_e" },
            .{ "f", "get_f", "set_f" },
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods
        pub const methods = .{
            .{ "multiply", "call_multiply", 0 },
            .{ "inverse", "call_inverse", 0 },
            .{ "translate", "call_translate", 2 },
            .{ "scale", "call_scale", 1 },
            .{ "scaleNonUniform", "call_scaleNonUniform", 2 },
            .{ "rotate", "call_rotate", 1 },
            .{ "rotateFromVector", "call_rotateFromVector", 2 },
            .{ "flipX", "call_flipX", 0 },
            .{ "flipY", "call_flipY", 0 },
            .{ "skewX", "call_skewX", 1 },
            .{ "skewY", "call_skewY", 1 },
        };

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "multiply",
            "inverse",
            "translate",
            "scale",
            "scaleNonUniform",
            "rotate",
            "rotateFromVector",
            "flipX",
            "flipY",
            "skewX",
            "skewY",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = .{
            .{ "a", "get_a", "set_a" },
            .{ "b", "get_b", "set_b" },
            .{ "c", "get_c", "set_c" },
            .{ "d", "get_d", "set_d" },
            .{ "e", "get_e", "set_e" },
            .{ "f", "get_f", "set_f" },
        };

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = .{};

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*SVGMatrixImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_a = &get_a,
        .get_b = &get_b,
        .get_c = &get_c,
        .get_d = &get_d,
        .get_e = &get_e,
        .get_f = &get_f,

        .set_a = &set_a,
        .set_b = &set_b,
        .set_c = &set_c,
        .set_d = &set_d,
        .set_e = &set_e,
        .set_f = &set_f,

        .call_flipX = &call_flipX,
        .call_flipY = &call_flipY,
        .call_inverse = &call_inverse,
        .call_multiply = &call_multiply,
        .call_rotate = &call_rotate,
        .call_rotateFromVector = &call_rotateFromVector,
        .call_scale = &call_scale,
        .call_scaleNonUniform = &call_scaleNonUniform,
        .call_skewX = &call_skewX,
        .call_skewY = &call_skewY,
        .call_translate = &call_translate,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("SVGMatrix has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(SVGMatrixImpl, "init") and @hasDecl(SVGMatrixImpl, "initOwn")) @compileError("SVGMatrixImpl defines both init and initOwn");
        if (comptime @hasDecl(SVGMatrixImpl, "init")) return SVGMatrixImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(SVGMatrixImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try SVGMatrixImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(SVGMatrixImpl, "init")) return false;
        if (comptime @hasDecl(SVGMatrixImpl, "construction_args")) {
            inline for (SVGMatrixImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(SVGMatrixImpl, "deinit") and @hasDecl(SVGMatrixImpl, "deinitOwn")) @compileError("SVGMatrixImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(SVGMatrixImpl, "deinit")) return SVGMatrixImpl.deinit(instance);
        if (comptime @hasDecl(SVGMatrixImpl, "deinitOwn")) SVGMatrixImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "SVGMatrix")) {
            if (comptime @hasDecl(impls.SVGMatrix, "installHooks")) impls.SVGMatrix.installHooks();
        }
    }

    pub fn get_a(instance: *runtime.Instance) anyerror!f32 {
        return try SVGMatrixImpl.get_a(instance);
    }

    pub fn set_a(instance: *runtime.Instance, value: f32) anyerror!void {
        try SVGMatrixImpl.set_a(instance, value);
    }

    pub fn get_b(instance: *runtime.Instance) anyerror!f32 {
        return try SVGMatrixImpl.get_b(instance);
    }

    pub fn set_b(instance: *runtime.Instance, value: f32) anyerror!void {
        try SVGMatrixImpl.set_b(instance, value);
    }

    pub fn get_c(instance: *runtime.Instance) anyerror!f32 {
        return try SVGMatrixImpl.get_c(instance);
    }

    pub fn set_c(instance: *runtime.Instance, value: f32) anyerror!void {
        try SVGMatrixImpl.set_c(instance, value);
    }

    pub fn get_d(instance: *runtime.Instance) anyerror!f32 {
        return try SVGMatrixImpl.get_d(instance);
    }

    pub fn set_d(instance: *runtime.Instance, value: f32) anyerror!void {
        try SVGMatrixImpl.set_d(instance, value);
    }

    pub fn get_e(instance: *runtime.Instance) anyerror!f32 {
        return try SVGMatrixImpl.get_e(instance);
    }

    pub fn set_e(instance: *runtime.Instance, value: f32) anyerror!void {
        try SVGMatrixImpl.set_e(instance, value);
    }

    pub fn get_f(instance: *runtime.Instance) anyerror!f32 {
        return try SVGMatrixImpl.get_f(instance);
    }

    pub fn set_f(instance: *runtime.Instance, value: f32) anyerror!void {
        try SVGMatrixImpl.set_f(instance, value);
    }

    /// Extended attributes: [NewObject]
    pub fn call_rotate(instance: *runtime.Instance, angle: f32) anyerror!*runtime.Instance {
        // [NewObject] - Caller owns the returned object

        return try SVGMatrixImpl.call_rotate(instance, angle);
    }

    /// Extended attributes: [NewObject]
    pub fn call_flipX(instance: *runtime.Instance) anyerror!*runtime.Instance {
        // [NewObject] - Caller owns the returned object
        return try SVGMatrixImpl.call_flipX(instance);
    }

    /// Extended attributes: [NewObject]
    pub fn call_skewX(instance: *runtime.Instance, angle: f32) anyerror!*runtime.Instance {
        // [NewObject] - Caller owns the returned object

        return try SVGMatrixImpl.call_skewX(instance, angle);
    }

    /// Extended attributes: [NewObject]
    pub fn call_multiply(instance: *runtime.Instance, secondMatrix: webidl.Opt(DOMMatrix2DInit)) anyerror!*runtime.Instance {
        // [NewObject] - Caller owns the returned object

        return try SVGMatrixImpl.call_multiply(instance, secondMatrix);
    }

    /// Extended attributes: [NewObject]
    pub fn call_inverse(instance: *runtime.Instance) anyerror!*runtime.Instance {
        // [NewObject] - Caller owns the returned object
        return try SVGMatrixImpl.call_inverse(instance);
    }

    /// Extended attributes: [NewObject]
    pub fn call_scale(instance: *runtime.Instance, scaleFactor: f32) anyerror!*runtime.Instance {
        // [NewObject] - Caller owns the returned object

        return try SVGMatrixImpl.call_scale(instance, scaleFactor);
    }

    /// Extended attributes: [NewObject]
    pub fn call_rotateFromVector(instance: *runtime.Instance, x: f32, y: f32) anyerror!*runtime.Instance {
        // [NewObject] - Caller owns the returned object

        return try SVGMatrixImpl.call_rotateFromVector(instance, x, y);
    }

    /// Extended attributes: [NewObject]
    pub fn call_translate(instance: *runtime.Instance, x: f32, y: f32) anyerror!*runtime.Instance {
        // [NewObject] - Caller owns the returned object

        return try SVGMatrixImpl.call_translate(instance, x, y);
    }

    /// Extended attributes: [NewObject]
    pub fn call_flipY(instance: *runtime.Instance) anyerror!*runtime.Instance {
        // [NewObject] - Caller owns the returned object
        return try SVGMatrixImpl.call_flipY(instance);
    }

    /// Extended attributes: [NewObject]
    pub fn call_scaleNonUniform(instance: *runtime.Instance, scaleFactorX: f32, scaleFactorY: f32) anyerror!*runtime.Instance {
        // [NewObject] - Caller owns the returned object

        return try SVGMatrixImpl.call_scaleNonUniform(instance, scaleFactorX, scaleFactorY);
    }

    /// Extended attributes: [NewObject]
    pub fn call_skewY(instance: *runtime.Instance, angle: f32) anyerror!*runtime.Instance {
        // [NewObject] - Caller owns the returned object

        return try SVGMatrixImpl.call_skewY(instance, angle);
    }

    /// WebIDL `double` and `float` (not `unrestricted`): the values NaN and
    /// the infinities throw a TypeError for (bit i = argument i; an attribute
    /// setter's value is bit 0).
    pub const restricted_floats = .{
        .{ "set_a", 0b1 },
        .{ "set_b", 0b1 },
        .{ "set_c", 0b1 },
        .{ "set_d", 0b1 },
        .{ "set_e", 0b1 },
        .{ "set_f", 0b1 },
        .{ "call_rotate", 0b1 },
        .{ "call_skewX", 0b1 },
        .{ "call_scale", 0b1 },
        .{ "call_rotateFromVector", 0b11 },
        .{ "call_translate", 0b11 },
        .{ "call_scaleNonUniform", 0b11 },
        .{ "call_skewY", 0b1 },
    };

    /// WebIDL [NewObject] operations: a new platform object per call, which
    /// the binding frees itself when it cannot wrap it.
    pub const new_object_operations = .{
        "call_rotate",
        "call_flipX",
        "call_skewX",
        "call_multiply",
        "call_inverse",
        "call_scale",
        "call_rotateFromVector",
        "call_translate",
        "call_flipY",
        "call_scaleNonUniform",
        "call_skewY",
    };
};
