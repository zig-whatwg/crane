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

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("SVGMatrix", implemented, .{
            .{ "a", "get_a", "set_a" },
            .{ "b", "get_b", "set_b" },
            .{ "c", "get_c", "set_c" },
            .{ "d", "get_d", "set_d" },
            .{ "e", "get_e", "set_e" },
            .{ "f", "get_f", "set_f" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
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
        });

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
        pub const eager_properties = webidl.exposure.attributes("SVGMatrix", implemented, .{
            .{ "a", "get_a", "set_a" },
            .{ "b", "get_b", "set_b" },
            .{ "c", "get_c", "set_c" },
            .{ "d", "get_d", "set_d" },
            .{ "e", "get_e", "set_e" },
            .{ "f", "get_f", "set_f" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("SVGMatrix", implemented, .{});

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
        .get_a = if (implemented.get_a) &get_a else null,
        .get_b = if (implemented.get_b) &get_b else null,
        .get_c = if (implemented.get_c) &get_c else null,
        .get_d = if (implemented.get_d) &get_d else null,
        .get_e = if (implemented.get_e) &get_e else null,
        .get_f = if (implemented.get_f) &get_f else null,

        .set_a = if (implemented.set_a) &set_a else null,
        .set_b = if (implemented.set_b) &set_b else null,
        .set_c = if (implemented.set_c) &set_c else null,
        .set_d = if (implemented.set_d) &set_d else null,
        .set_e = if (implemented.set_e) &set_e else null,
        .set_f = if (implemented.set_f) &set_f else null,

        .call_flipX = if (implemented.call_flipX) &call_flipX else null,
        .call_flipY = if (implemented.call_flipY) &call_flipY else null,
        .call_inverse = if (implemented.call_inverse) &call_inverse else null,
        .call_multiply = if (implemented.call_multiply) &call_multiply else null,
        .call_rotate = if (implemented.call_rotate) &call_rotate else null,
        .call_rotateFromVector = if (implemented.call_rotateFromVector) &call_rotateFromVector else null,
        .call_scale = if (implemented.call_scale) &call_scale else null,
        .call_scaleNonUniform = if (implemented.call_scaleNonUniform) &call_scaleNonUniform else null,
        .call_skewX = if (implemented.call_skewX) &call_skewX else null,
        .call_skewY = if (implemented.call_skewY) &call_skewY else null,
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
        if (comptime !implemented.get_a) @compileError("SVGMatrixImpl declares no get_a: SVGMatrix.a is not implemented");
        return try SVGMatrixImpl.get_a(instance);
    }

    pub fn set_a(instance: *runtime.Instance, value: f32) anyerror!void {
        if (comptime !implemented.set_a) @compileError("SVGMatrixImpl declares no set_a: SVGMatrix.a is not implemented");
        try SVGMatrixImpl.set_a(instance, value);
    }

    pub fn get_b(instance: *runtime.Instance) anyerror!f32 {
        if (comptime !implemented.get_b) @compileError("SVGMatrixImpl declares no get_b: SVGMatrix.b is not implemented");
        return try SVGMatrixImpl.get_b(instance);
    }

    pub fn set_b(instance: *runtime.Instance, value: f32) anyerror!void {
        if (comptime !implemented.set_b) @compileError("SVGMatrixImpl declares no set_b: SVGMatrix.b is not implemented");
        try SVGMatrixImpl.set_b(instance, value);
    }

    pub fn get_c(instance: *runtime.Instance) anyerror!f32 {
        if (comptime !implemented.get_c) @compileError("SVGMatrixImpl declares no get_c: SVGMatrix.c is not implemented");
        return try SVGMatrixImpl.get_c(instance);
    }

    pub fn set_c(instance: *runtime.Instance, value: f32) anyerror!void {
        if (comptime !implemented.set_c) @compileError("SVGMatrixImpl declares no set_c: SVGMatrix.c is not implemented");
        try SVGMatrixImpl.set_c(instance, value);
    }

    pub fn get_d(instance: *runtime.Instance) anyerror!f32 {
        if (comptime !implemented.get_d) @compileError("SVGMatrixImpl declares no get_d: SVGMatrix.d is not implemented");
        return try SVGMatrixImpl.get_d(instance);
    }

    pub fn set_d(instance: *runtime.Instance, value: f32) anyerror!void {
        if (comptime !implemented.set_d) @compileError("SVGMatrixImpl declares no set_d: SVGMatrix.d is not implemented");
        try SVGMatrixImpl.set_d(instance, value);
    }

    pub fn get_e(instance: *runtime.Instance) anyerror!f32 {
        if (comptime !implemented.get_e) @compileError("SVGMatrixImpl declares no get_e: SVGMatrix.e is not implemented");
        return try SVGMatrixImpl.get_e(instance);
    }

    pub fn set_e(instance: *runtime.Instance, value: f32) anyerror!void {
        if (comptime !implemented.set_e) @compileError("SVGMatrixImpl declares no set_e: SVGMatrix.e is not implemented");
        try SVGMatrixImpl.set_e(instance, value);
    }

    pub fn get_f(instance: *runtime.Instance) anyerror!f32 {
        if (comptime !implemented.get_f) @compileError("SVGMatrixImpl declares no get_f: SVGMatrix.f is not implemented");
        return try SVGMatrixImpl.get_f(instance);
    }

    pub fn set_f(instance: *runtime.Instance, value: f32) anyerror!void {
        if (comptime !implemented.set_f) @compileError("SVGMatrixImpl declares no set_f: SVGMatrix.f is not implemented");
        try SVGMatrixImpl.set_f(instance, value);
    }

    /// Extended attributes: [NewObject]
    pub fn call_rotate(instance: *runtime.Instance, angle: f32) anyerror!*runtime.Instance {
        if (comptime !implemented.call_rotate) @compileError("SVGMatrixImpl declares no call_rotate: SVGMatrix.rotate is not implemented");
        // [NewObject] - Caller owns the returned object

        return try SVGMatrixImpl.call_rotate(instance, angle);
    }

    /// Extended attributes: [NewObject]
    pub fn call_flipX(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_flipX) @compileError("SVGMatrixImpl declares no call_flipX: SVGMatrix.flipX is not implemented");
        // [NewObject] - Caller owns the returned object
        return try SVGMatrixImpl.call_flipX(instance);
    }

    /// Extended attributes: [NewObject]
    pub fn call_skewX(instance: *runtime.Instance, angle: f32) anyerror!*runtime.Instance {
        if (comptime !implemented.call_skewX) @compileError("SVGMatrixImpl declares no call_skewX: SVGMatrix.skewX is not implemented");
        // [NewObject] - Caller owns the returned object

        return try SVGMatrixImpl.call_skewX(instance, angle);
    }

    /// Extended attributes: [NewObject]
    pub fn call_multiply(instance: *runtime.Instance, secondMatrix: webidl.Opt(DOMMatrix2DInit)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_multiply) @compileError("SVGMatrixImpl declares no call_multiply: SVGMatrix.multiply is not implemented");
        // [NewObject] - Caller owns the returned object

        return try SVGMatrixImpl.call_multiply(instance, secondMatrix);
    }

    /// Extended attributes: [NewObject]
    pub fn call_inverse(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_inverse) @compileError("SVGMatrixImpl declares no call_inverse: SVGMatrix.inverse is not implemented");
        // [NewObject] - Caller owns the returned object
        return try SVGMatrixImpl.call_inverse(instance);
    }

    /// Extended attributes: [NewObject]
    pub fn call_scale(instance: *runtime.Instance, scaleFactor: f32) anyerror!*runtime.Instance {
        if (comptime !implemented.call_scale) @compileError("SVGMatrixImpl declares no call_scale: SVGMatrix.scale is not implemented");
        // [NewObject] - Caller owns the returned object

        return try SVGMatrixImpl.call_scale(instance, scaleFactor);
    }

    /// Extended attributes: [NewObject]
    pub fn call_rotateFromVector(instance: *runtime.Instance, x: f32, y: f32) anyerror!*runtime.Instance {
        if (comptime !implemented.call_rotateFromVector) @compileError("SVGMatrixImpl declares no call_rotateFromVector: SVGMatrix.rotateFromVector is not implemented");
        // [NewObject] - Caller owns the returned object

        return try SVGMatrixImpl.call_rotateFromVector(instance, x, y);
    }

    /// Extended attributes: [NewObject]
    pub fn call_translate(instance: *runtime.Instance, x: f32, y: f32) anyerror!*runtime.Instance {
        if (comptime !implemented.call_translate) @compileError("SVGMatrixImpl declares no call_translate: SVGMatrix.translate is not implemented");
        // [NewObject] - Caller owns the returned object

        return try SVGMatrixImpl.call_translate(instance, x, y);
    }

    /// Extended attributes: [NewObject]
    pub fn call_flipY(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_flipY) @compileError("SVGMatrixImpl declares no call_flipY: SVGMatrix.flipY is not implemented");
        // [NewObject] - Caller owns the returned object
        return try SVGMatrixImpl.call_flipY(instance);
    }

    /// Extended attributes: [NewObject]
    pub fn call_scaleNonUniform(instance: *runtime.Instance, scaleFactorX: f32, scaleFactorY: f32) anyerror!*runtime.Instance {
        if (comptime !implemented.call_scaleNonUniform) @compileError("SVGMatrixImpl declares no call_scaleNonUniform: SVGMatrix.scaleNonUniform is not implemented");
        // [NewObject] - Caller owns the returned object

        return try SVGMatrixImpl.call_scaleNonUniform(instance, scaleFactorX, scaleFactorY);
    }

    /// Extended attributes: [NewObject]
    pub fn call_skewY(instance: *runtime.Instance, angle: f32) anyerror!*runtime.Instance {
        if (comptime !implemented.call_skewY) @compileError("SVGMatrixImpl declares no call_skewY: SVGMatrix.skewY is not implemented");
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

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_a = @hasDecl(SVGMatrixImpl, "get_a"),
        .set_a = @hasDecl(SVGMatrixImpl, "set_a"),
        .get_b = @hasDecl(SVGMatrixImpl, "get_b"),
        .set_b = @hasDecl(SVGMatrixImpl, "set_b"),
        .get_c = @hasDecl(SVGMatrixImpl, "get_c"),
        .set_c = @hasDecl(SVGMatrixImpl, "set_c"),
        .get_d = @hasDecl(SVGMatrixImpl, "get_d"),
        .set_d = @hasDecl(SVGMatrixImpl, "set_d"),
        .get_e = @hasDecl(SVGMatrixImpl, "get_e"),
        .set_e = @hasDecl(SVGMatrixImpl, "set_e"),
        .get_f = @hasDecl(SVGMatrixImpl, "get_f"),
        .set_f = @hasDecl(SVGMatrixImpl, "set_f"),
        .call_rotate = @hasDecl(SVGMatrixImpl, "call_rotate"),
        .call_flipX = @hasDecl(SVGMatrixImpl, "call_flipX"),
        .call_skewX = @hasDecl(SVGMatrixImpl, "call_skewX"),
        .call_multiply = @hasDecl(SVGMatrixImpl, "call_multiply"),
        .call_inverse = @hasDecl(SVGMatrixImpl, "call_inverse"),
        .call_scale = @hasDecl(SVGMatrixImpl, "call_scale"),
        .call_rotateFromVector = @hasDecl(SVGMatrixImpl, "call_rotateFromVector"),
        .call_translate = @hasDecl(SVGMatrixImpl, "call_translate"),
        .call_flipY = @hasDecl(SVGMatrixImpl, "call_flipY"),
        .call_scaleNonUniform = @hasDecl(SVGMatrixImpl, "call_scaleNonUniform"),
        .call_skewY = @hasDecl(SVGMatrixImpl, "call_skewY"),
    };
};
