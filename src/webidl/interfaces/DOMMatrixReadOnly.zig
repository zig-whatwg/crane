//! Generated from: geometry.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const DOMMatrixReadOnlyImpl = @import("impls").DOMMatrixReadOnly;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const DOMPoint = @import("interfaces").DOMPoint;
const DOMMatrixInit = @import("dictionaries").DOMMatrixInit;
const DOMStringOrSequenceOfUnrestrictedDouble = @import("typedefs").DOMStringOrSequenceOfUnrestrictedDouble;
const DOMMatrix = @import("interfaces").DOMMatrix;
const DOMPointInit = @import("dictionaries").DOMPointInit;
const DOMString = @import("typedefs").DOMString;

pub const DOMMatrixReadOnly = struct {
    pub const Meta = struct {
        pub const name = "DOMMatrixReadOnly";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier_list = &.{ "Window", "Worker" } } },
            .{ .name = "Serializable" },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{
            .Window = true,
            .Worker = true,
        };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("DOMMatrixReadOnly", implemented, .{
            .{ "a", "get_a", null },
            .{ "b", "get_b", null },
            .{ "c", "get_c", null },
            .{ "d", "get_d", null },
            .{ "e", "get_e", null },
            .{ "f", "get_f", null },
            .{ "m11", "get_m11", null },
            .{ "m12", "get_m12", null },
            .{ "m13", "get_m13", null },
            .{ "m14", "get_m14", null },
            .{ "m21", "get_m21", null },
            .{ "m22", "get_m22", null },
            .{ "m23", "get_m23", null },
            .{ "m24", "get_m24", null },
            .{ "m31", "get_m31", null },
            .{ "m32", "get_m32", null },
            .{ "m33", "get_m33", null },
            .{ "m34", "get_m34", null },
            .{ "m41", "get_m41", null },
            .{ "m42", "get_m42", null },
            .{ "m43", "get_m43", null },
            .{ "m44", "get_m44", null },
            .{ "is2D", "get_is2D", null },
            .{ "isIdentity", "get_isIdentity", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "translate", "call_translate", 0 },
            .{ "scale", "call_scale", 0 },
            .{ "scaleNonUniform", "call_scaleNonUniform", 0 },
            .{ "scale3d", "call_scale3d", 0 },
            .{ "rotate", "call_rotate", 0 },
            .{ "rotateFromVector", "call_rotateFromVector", 0 },
            .{ "rotateAxisAngle", "call_rotateAxisAngle", 0 },
            .{ "skewX", "call_skewX", 0 },
            .{ "skewY", "call_skewY", 0 },
            .{ "multiply", "call_multiply", 0 },
            .{ "flipX", "call_flipX", 0 },
            .{ "flipY", "call_flipY", 0 },
            .{ "inverse", "call_inverse", 0 },
            .{ "transformPoint", "call_transformPoint", 0 },
            .{ "toFloat32Array", "call_toFloat32Array", 0 },
            .{ "toFloat64Array", "call_toFloat64Array", 0 },
            .{ "toJSON", "call_toJSON", 0 },
            .{ "toString", "serialize", 0 },
        });

        /// Static method binding hints for V8Interface (JS name, Zig function name, arity)
        pub const static_methods = webidl.exposure.operations(implemented, .{
            .{ "fromMatrix", "call_static_fromMatrix", 0 },
            .{ "fromFloat32Array", "call_static_fromFloat32Array", 1 },
            .{ "fromFloat64Array", "call_static_fromFloat64Array", 1 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "fromMatrix",
            "fromFloat32Array",
            "fromFloat64Array",
            "translate",
            "scale",
            "scaleNonUniform",
            "scale3d",
            "rotate",
            "rotateFromVector",
            "rotateAxisAngle",
            "skewX",
            "skewY",
            "multiply",
            "flipX",
            "flipY",
            "inverse",
            "transformPoint",
            "toFloat32Array",
            "toFloat64Array",
            "toJSON",
            "toString",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("DOMMatrixReadOnly", implemented, .{
            .{ "a", "get_a", null },
            .{ "b", "get_b", null },
            .{ "c", "get_c", null },
            .{ "d", "get_d", null },
            .{ "e", "get_e", null },
            .{ "f", "get_f", null },
            .{ "m11", "get_m11", null },
            .{ "m12", "get_m12", null },
            .{ "m13", "get_m13", null },
            .{ "m14", "get_m14", null },
            .{ "m21", "get_m21", null },
            .{ "m22", "get_m22", null },
            .{ "m23", "get_m23", null },
            .{ "m24", "get_m24", null },
            .{ "m31", "get_m31", null },
            .{ "m32", "get_m32", null },
            .{ "m33", "get_m33", null },
            .{ "m34", "get_m34", null },
            .{ "m41", "get_m41", null },
            .{ "m42", "get_m42", null },
            .{ "m43", "get_m43", null },
            .{ "m44", "get_m44", null },
            .{ "is2D", "get_is2D", null },
            .{ "isIdentity", "get_isIdentity", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("DOMMatrixReadOnly", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
        /// Member-level [Exposed] overrides; unlisted members inherit the interface.
        pub const exposed_members = .{
            .{ "toString", .{"Window"} },
        };
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            m11: f64 = undefined,
            m12: f64 = undefined,
            m13: f64 = undefined,
            m14: f64 = undefined,
            m21: f64 = undefined,
            m22: f64 = undefined,
            m23: f64 = undefined,
            m24: f64 = undefined,
            m31: f64 = undefined,
            m32: f64 = undefined,
            m33: f64 = undefined,
            m34: f64 = undefined,
            m41: f64 = undefined,
            m42: f64 = undefined,
            m43: f64 = undefined,
            m44: f64 = undefined,
            is2D: bool = undefined,
            _internal: ?*DOMMatrixReadOnlyImpl.InternalState = null,
        },
    );

    /// WebIDL 3.7.7.1.1, the default toJSON steps: the attributes they read, in order -
    /// identifier, the interface whose getter runs, its getter. The binding runs them.
    pub const default_to_json = webidl.exposure.rows(.{
        .{ @import("interfaces").DOMMatrixReadOnly.implemented.get_a, .{ "a", @import("interfaces").DOMMatrixReadOnly, "get_a" } },
        .{ @import("interfaces").DOMMatrixReadOnly.implemented.get_b, .{ "b", @import("interfaces").DOMMatrixReadOnly, "get_b" } },
        .{ @import("interfaces").DOMMatrixReadOnly.implemented.get_c, .{ "c", @import("interfaces").DOMMatrixReadOnly, "get_c" } },
        .{ @import("interfaces").DOMMatrixReadOnly.implemented.get_d, .{ "d", @import("interfaces").DOMMatrixReadOnly, "get_d" } },
        .{ @import("interfaces").DOMMatrixReadOnly.implemented.get_e, .{ "e", @import("interfaces").DOMMatrixReadOnly, "get_e" } },
        .{ @import("interfaces").DOMMatrixReadOnly.implemented.get_f, .{ "f", @import("interfaces").DOMMatrixReadOnly, "get_f" } },
        .{ @import("interfaces").DOMMatrixReadOnly.implemented.get_m11, .{ "m11", @import("interfaces").DOMMatrixReadOnly, "get_m11" } },
        .{ @import("interfaces").DOMMatrixReadOnly.implemented.get_m12, .{ "m12", @import("interfaces").DOMMatrixReadOnly, "get_m12" } },
        .{ @import("interfaces").DOMMatrixReadOnly.implemented.get_m13, .{ "m13", @import("interfaces").DOMMatrixReadOnly, "get_m13" } },
        .{ @import("interfaces").DOMMatrixReadOnly.implemented.get_m14, .{ "m14", @import("interfaces").DOMMatrixReadOnly, "get_m14" } },
        .{ @import("interfaces").DOMMatrixReadOnly.implemented.get_m21, .{ "m21", @import("interfaces").DOMMatrixReadOnly, "get_m21" } },
        .{ @import("interfaces").DOMMatrixReadOnly.implemented.get_m22, .{ "m22", @import("interfaces").DOMMatrixReadOnly, "get_m22" } },
        .{ @import("interfaces").DOMMatrixReadOnly.implemented.get_m23, .{ "m23", @import("interfaces").DOMMatrixReadOnly, "get_m23" } },
        .{ @import("interfaces").DOMMatrixReadOnly.implemented.get_m24, .{ "m24", @import("interfaces").DOMMatrixReadOnly, "get_m24" } },
        .{ @import("interfaces").DOMMatrixReadOnly.implemented.get_m31, .{ "m31", @import("interfaces").DOMMatrixReadOnly, "get_m31" } },
        .{ @import("interfaces").DOMMatrixReadOnly.implemented.get_m32, .{ "m32", @import("interfaces").DOMMatrixReadOnly, "get_m32" } },
        .{ @import("interfaces").DOMMatrixReadOnly.implemented.get_m33, .{ "m33", @import("interfaces").DOMMatrixReadOnly, "get_m33" } },
        .{ @import("interfaces").DOMMatrixReadOnly.implemented.get_m34, .{ "m34", @import("interfaces").DOMMatrixReadOnly, "get_m34" } },
        .{ @import("interfaces").DOMMatrixReadOnly.implemented.get_m41, .{ "m41", @import("interfaces").DOMMatrixReadOnly, "get_m41" } },
        .{ @import("interfaces").DOMMatrixReadOnly.implemented.get_m42, .{ "m42", @import("interfaces").DOMMatrixReadOnly, "get_m42" } },
        .{ @import("interfaces").DOMMatrixReadOnly.implemented.get_m43, .{ "m43", @import("interfaces").DOMMatrixReadOnly, "get_m43" } },
        .{ @import("interfaces").DOMMatrixReadOnly.implemented.get_m44, .{ "m44", @import("interfaces").DOMMatrixReadOnly, "get_m44" } },
        .{ @import("interfaces").DOMMatrixReadOnly.implemented.get_is2D, .{ "is2D", @import("interfaces").DOMMatrixReadOnly, "get_is2D" } },
        .{ @import("interfaces").DOMMatrixReadOnly.implemented.get_isIdentity, .{ "isIdentity", @import("interfaces").DOMMatrixReadOnly, "get_isIdentity" } },
    });

    const delegates = .{
        .get_a = if (implemented.get_a) &get_a else null,
        .get_b = if (implemented.get_b) &get_b else null,
        .get_c = if (implemented.get_c) &get_c else null,
        .get_d = if (implemented.get_d) &get_d else null,
        .get_e = if (implemented.get_e) &get_e else null,
        .get_f = if (implemented.get_f) &get_f else null,
        .get_is2D = if (implemented.get_is2D) &get_is2D else null,
        .get_isIdentity = if (implemented.get_isIdentity) &get_isIdentity else null,
        .get_m11 = if (implemented.get_m11) &get_m11 else null,
        .get_m12 = if (implemented.get_m12) &get_m12 else null,
        .get_m13 = if (implemented.get_m13) &get_m13 else null,
        .get_m14 = if (implemented.get_m14) &get_m14 else null,
        .get_m21 = if (implemented.get_m21) &get_m21 else null,
        .get_m22 = if (implemented.get_m22) &get_m22 else null,
        .get_m23 = if (implemented.get_m23) &get_m23 else null,
        .get_m24 = if (implemented.get_m24) &get_m24 else null,
        .get_m31 = if (implemented.get_m31) &get_m31 else null,
        .get_m32 = if (implemented.get_m32) &get_m32 else null,
        .get_m33 = if (implemented.get_m33) &get_m33 else null,
        .get_m34 = if (implemented.get_m34) &get_m34 else null,
        .get_m41 = if (implemented.get_m41) &get_m41 else null,
        .get_m42 = if (implemented.get_m42) &get_m42 else null,
        .get_m43 = if (implemented.get_m43) &get_m43 else null,
        .get_m44 = if (implemented.get_m44) &get_m44 else null,

        .call_flipX = if (implemented.call_flipX) &call_flipX else null,
        .call_flipY = if (implemented.call_flipY) &call_flipY else null,
        .call_inverse = if (implemented.call_inverse) &call_inverse else null,
        .call_multiply = if (implemented.call_multiply) &call_multiply else null,
        .call_rotate = if (implemented.call_rotate) &call_rotate else null,
        .call_rotateAxisAngle = if (implemented.call_rotateAxisAngle) &call_rotateAxisAngle else null,
        .call_rotateFromVector = if (implemented.call_rotateFromVector) &call_rotateFromVector else null,
        .call_scale = if (implemented.call_scale) &call_scale else null,
        .call_scale3d = if (implemented.call_scale3d) &call_scale3d else null,
        .call_scaleNonUniform = if (implemented.call_scaleNonUniform) &call_scaleNonUniform else null,
        .call_skewX = if (implemented.call_skewX) &call_skewX else null,
        .call_skewY = if (implemented.call_skewY) &call_skewY else null,
        .call_toFloat32Array = if (implemented.call_toFloat32Array) &call_toFloat32Array else null,
        .call_toFloat64Array = if (implemented.call_toFloat64Array) &call_toFloat64Array else null,
        .call_transformPoint = if (implemented.call_transformPoint) &call_transformPoint else null,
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
            if (comptime !takesConstructionArg(field_name)) @compileError("DOMMatrixReadOnly has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(DOMMatrixReadOnlyImpl, "init") and @hasDecl(DOMMatrixReadOnlyImpl, "initOwn")) @compileError("DOMMatrixReadOnlyImpl defines both init and initOwn");
        if (comptime @hasDecl(DOMMatrixReadOnlyImpl, "init")) return DOMMatrixReadOnlyImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(DOMMatrixReadOnlyImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try DOMMatrixReadOnlyImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(DOMMatrixReadOnlyImpl, "init")) return false;
        if (comptime @hasDecl(DOMMatrixReadOnlyImpl, "construction_args")) {
            inline for (DOMMatrixReadOnlyImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(DOMMatrixReadOnlyImpl, "deinit") and @hasDecl(DOMMatrixReadOnlyImpl, "deinitOwn")) @compileError("DOMMatrixReadOnlyImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(DOMMatrixReadOnlyImpl, "deinit")) return DOMMatrixReadOnlyImpl.deinit(instance);
        if (comptime @hasDecl(DOMMatrixReadOnlyImpl, "deinitOwn")) DOMMatrixReadOnlyImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "DOMMatrixReadOnly")) {
            if (comptime @hasDecl(impls.DOMMatrixReadOnly, "installHooks")) impls.DOMMatrixReadOnly.installHooks();
        }
    }

    // HTML 2.7.1 serializable objects: DOMMatrixReadOnly is [Serializable].

    /// DOMMatrixReadOnly's serialization steps, given `value` and `serialized`: its impl's.
    pub fn serializationSteps(value: *runtime.Instance, serialized: *runtime.SerializationRecord) anyerror!void {
        return @import("impls").DOMMatrixReadOnly.serializationSteps(value, serialized);
    }

    /// DOMMatrixReadOnly's deserialization steps, given `serialized`, `value` and
    /// `target_realm`: its impl's.
    pub fn deserializationSteps(serialized: *runtime.DeserializationRecord, value: *runtime.Instance, target_realm: runtime.Context) anyerror!void {
        return @import("impls").DOMMatrixReadOnly.deserializationSteps(serialized, value, target_realm);
    }

    /// HTML StructuredDeserialize steps 22.3 and 24.4: a new instance of
    /// DOMMatrixReadOnly, created in `target_realm`, set up by its deserialization steps.
    /// Unwrapped: the engine wraps it in `target_realm`.
    fn deserializeNew(serialized: *runtime.DeserializationRecord, target_realm: runtime.Context) anyerror!*runtime.Instance {
        const value = try init(target_realm.allocator, target_realm);
        const generation = runtime.SlabAllocator.generationOf(value);
        errdefer value.releaseIfUnwrapped(generation);
        try deserializationSteps(serialized, value, target_realm);
        return value;
    }

    /// DOMMatrixReadOnly's serialization and deserialization steps, as an engine finds
    /// them by interface identifier; null while its impl defines none.
    pub const serializable_steps: ?runtime.SerializableSteps = if (has_serializable_steps) .{
        .serialize = &serializationSteps,
        .deserialize = &deserializeNew,
    } else null;

    const has_serializable_steps = blk: {
        const impls = @import("impls");
        if (!@hasDecl(impls, "DOMMatrixReadOnly")) break :blk false;
        break :blk @hasDecl(impls.DOMMatrixReadOnly, "serializationSteps") and @hasDecl(impls.DOMMatrixReadOnly, "deserializationSteps");
    };

    pub const constructor_required_arguments: usize = 0;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, init_data: webidl.Opt(DOMStringOrSequenceOfUnrestrictedDouble)) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("DOMMatrixReadOnlyImpl declares no call_constructor: DOMMatrixReadOnly's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(DOMMatrixReadOnlyImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try DOMMatrixReadOnlyImpl.call_constructor(instance, init_data);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try DOMMatrixReadOnlyImpl.call_constructor(ctx, init_data);
        }
    }

    pub fn get_a(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_a) @compileError("DOMMatrixReadOnlyImpl declares no get_a: DOMMatrixReadOnly.a is not implemented");
        return try DOMMatrixReadOnlyImpl.get_a(instance);
    }

    pub fn get_b(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_b) @compileError("DOMMatrixReadOnlyImpl declares no get_b: DOMMatrixReadOnly.b is not implemented");
        return try DOMMatrixReadOnlyImpl.get_b(instance);
    }

    pub fn get_c(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_c) @compileError("DOMMatrixReadOnlyImpl declares no get_c: DOMMatrixReadOnly.c is not implemented");
        return try DOMMatrixReadOnlyImpl.get_c(instance);
    }

    pub fn get_d(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_d) @compileError("DOMMatrixReadOnlyImpl declares no get_d: DOMMatrixReadOnly.d is not implemented");
        return try DOMMatrixReadOnlyImpl.get_d(instance);
    }

    pub fn get_e(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_e) @compileError("DOMMatrixReadOnlyImpl declares no get_e: DOMMatrixReadOnly.e is not implemented");
        return try DOMMatrixReadOnlyImpl.get_e(instance);
    }

    pub fn get_f(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_f) @compileError("DOMMatrixReadOnlyImpl declares no get_f: DOMMatrixReadOnly.f is not implemented");
        return try DOMMatrixReadOnlyImpl.get_f(instance);
    }

    pub fn get_m11(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_m11) @compileError("DOMMatrixReadOnlyImpl declares no get_m11: DOMMatrixReadOnly.m11 is not implemented");
        return try DOMMatrixReadOnlyImpl.get_m11(instance);
    }

    pub fn get_m12(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_m12) @compileError("DOMMatrixReadOnlyImpl declares no get_m12: DOMMatrixReadOnly.m12 is not implemented");
        return try DOMMatrixReadOnlyImpl.get_m12(instance);
    }

    pub fn get_m13(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_m13) @compileError("DOMMatrixReadOnlyImpl declares no get_m13: DOMMatrixReadOnly.m13 is not implemented");
        return try DOMMatrixReadOnlyImpl.get_m13(instance);
    }

    pub fn get_m14(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_m14) @compileError("DOMMatrixReadOnlyImpl declares no get_m14: DOMMatrixReadOnly.m14 is not implemented");
        return try DOMMatrixReadOnlyImpl.get_m14(instance);
    }

    pub fn get_m21(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_m21) @compileError("DOMMatrixReadOnlyImpl declares no get_m21: DOMMatrixReadOnly.m21 is not implemented");
        return try DOMMatrixReadOnlyImpl.get_m21(instance);
    }

    pub fn get_m22(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_m22) @compileError("DOMMatrixReadOnlyImpl declares no get_m22: DOMMatrixReadOnly.m22 is not implemented");
        return try DOMMatrixReadOnlyImpl.get_m22(instance);
    }

    pub fn get_m23(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_m23) @compileError("DOMMatrixReadOnlyImpl declares no get_m23: DOMMatrixReadOnly.m23 is not implemented");
        return try DOMMatrixReadOnlyImpl.get_m23(instance);
    }

    pub fn get_m24(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_m24) @compileError("DOMMatrixReadOnlyImpl declares no get_m24: DOMMatrixReadOnly.m24 is not implemented");
        return try DOMMatrixReadOnlyImpl.get_m24(instance);
    }

    pub fn get_m31(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_m31) @compileError("DOMMatrixReadOnlyImpl declares no get_m31: DOMMatrixReadOnly.m31 is not implemented");
        return try DOMMatrixReadOnlyImpl.get_m31(instance);
    }

    pub fn get_m32(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_m32) @compileError("DOMMatrixReadOnlyImpl declares no get_m32: DOMMatrixReadOnly.m32 is not implemented");
        return try DOMMatrixReadOnlyImpl.get_m32(instance);
    }

    pub fn get_m33(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_m33) @compileError("DOMMatrixReadOnlyImpl declares no get_m33: DOMMatrixReadOnly.m33 is not implemented");
        return try DOMMatrixReadOnlyImpl.get_m33(instance);
    }

    pub fn get_m34(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_m34) @compileError("DOMMatrixReadOnlyImpl declares no get_m34: DOMMatrixReadOnly.m34 is not implemented");
        return try DOMMatrixReadOnlyImpl.get_m34(instance);
    }

    pub fn get_m41(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_m41) @compileError("DOMMatrixReadOnlyImpl declares no get_m41: DOMMatrixReadOnly.m41 is not implemented");
        return try DOMMatrixReadOnlyImpl.get_m41(instance);
    }

    pub fn get_m42(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_m42) @compileError("DOMMatrixReadOnlyImpl declares no get_m42: DOMMatrixReadOnly.m42 is not implemented");
        return try DOMMatrixReadOnlyImpl.get_m42(instance);
    }

    pub fn get_m43(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_m43) @compileError("DOMMatrixReadOnlyImpl declares no get_m43: DOMMatrixReadOnly.m43 is not implemented");
        return try DOMMatrixReadOnlyImpl.get_m43(instance);
    }

    pub fn get_m44(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_m44) @compileError("DOMMatrixReadOnlyImpl declares no get_m44: DOMMatrixReadOnly.m44 is not implemented");
        return try DOMMatrixReadOnlyImpl.get_m44(instance);
    }

    pub fn get_is2D(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_is2D) @compileError("DOMMatrixReadOnlyImpl declares no get_is2D: DOMMatrixReadOnly.is2D is not implemented");
        return try DOMMatrixReadOnlyImpl.get_is2D(instance);
    }

    pub fn get_isIdentity(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_isIdentity) @compileError("DOMMatrixReadOnlyImpl declares no get_isIdentity: DOMMatrixReadOnly.isIdentity is not implemented");
        return try DOMMatrixReadOnlyImpl.get_isIdentity(instance);
    }

    /// Extended attributes: [NewObject]
    pub fn call_rotate(instance: *runtime.Instance, rotX: webidl.Opt(f64), rotY: webidl.Opt(f64), rotZ: webidl.Opt(f64)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_rotate) @compileError("DOMMatrixReadOnlyImpl declares no call_rotate: DOMMatrixReadOnly.rotate is not implemented");
        // [NewObject] - Caller owns the returned object

        return try DOMMatrixReadOnlyImpl.call_rotate(instance, rotX, rotY, rotZ);
    }

    /// Extended attributes: [NewObject]
    pub fn call_flipX(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_flipX) @compileError("DOMMatrixReadOnlyImpl declares no call_flipX: DOMMatrixReadOnly.flipX is not implemented");
        // [NewObject] - Caller owns the returned object
        return try DOMMatrixReadOnlyImpl.call_flipX(instance);
    }

    /// Extended attributes: [NewObject]
    pub fn call_multiply(instance: *runtime.Instance, other: webidl.Opt(DOMMatrixInit)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_multiply) @compileError("DOMMatrixReadOnlyImpl declares no call_multiply: DOMMatrixReadOnly.multiply is not implemented");
        // [NewObject] - Caller owns the returned object

        return try DOMMatrixReadOnlyImpl.call_multiply(instance, other);
    }

    /// Extended attributes: [NewObject]
    pub fn call_transformPoint(instance: *runtime.Instance, point: webidl.Opt(DOMPointInit)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_transformPoint) @compileError("DOMMatrixReadOnlyImpl declares no call_transformPoint: DOMMatrixReadOnly.transformPoint is not implemented");
        // [NewObject] - Caller owns the returned object

        return try DOMMatrixReadOnlyImpl.call_transformPoint(instance, point);
    }

    /// Extended attributes: [NewObject]
    pub fn call_inverse(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_inverse) @compileError("DOMMatrixReadOnlyImpl declares no call_inverse: DOMMatrixReadOnly.inverse is not implemented");
        // [NewObject] - Caller owns the returned object
        return try DOMMatrixReadOnlyImpl.call_inverse(instance);
    }

    /// Extended attributes: [NewObject]
    pub fn call_scale(instance: *runtime.Instance, scaleX: webidl.Opt(f64), scaleY: webidl.Opt(f64), scaleZ: webidl.Opt(f64), originX: webidl.Opt(f64), originY: webidl.Opt(f64), originZ: webidl.Opt(f64)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_scale) @compileError("DOMMatrixReadOnlyImpl declares no call_scale: DOMMatrixReadOnly.scale is not implemented");
        // [NewObject] - Caller owns the returned object

        return try DOMMatrixReadOnlyImpl.call_scale(instance, scaleX, scaleY, scaleZ, originX, originY, originZ);
    }

    /// Extended attributes: [NewObject]
    pub fn call_rotateFromVector(instance: *runtime.Instance, x: webidl.Opt(f64), y: webidl.Opt(f64)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_rotateFromVector) @compileError("DOMMatrixReadOnlyImpl declares no call_rotateFromVector: DOMMatrixReadOnly.rotateFromVector is not implemented");
        // [NewObject] - Caller owns the returned object

        return try DOMMatrixReadOnlyImpl.call_rotateFromVector(instance, x, y);
    }

    /// Extended attributes: [NewObject]
    pub fn call_translate(instance: *runtime.Instance, tx: webidl.Opt(f64), ty: webidl.Opt(f64), tz: webidl.Opt(f64)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_translate) @compileError("DOMMatrixReadOnlyImpl declares no call_translate: DOMMatrixReadOnly.translate is not implemented");
        // [NewObject] - Caller owns the returned object

        return try DOMMatrixReadOnlyImpl.call_translate(instance, tx, ty, tz);
    }

    /// Extended attributes: [Exposed=Window]
    pub fn call_stringifier(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.call_stringifier) @compileError("DOMMatrixReadOnlyImpl declares no call_stringifier: DOMMatrixReadOnly.stringifier is not implemented");
        return try DOMMatrixReadOnlyImpl.call_stringifier(instance);
    }

    /// Extended attributes: [NewObject]
    pub fn call_flipY(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_flipY) @compileError("DOMMatrixReadOnlyImpl declares no call_flipY: DOMMatrixReadOnly.flipY is not implemented");
        // [NewObject] - Caller owns the returned object
        return try DOMMatrixReadOnlyImpl.call_flipY(instance);
    }

    /// Extended attributes: [NewObject]
    pub fn call_skewY(instance: *runtime.Instance, sy: webidl.Opt(f64)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_skewY) @compileError("DOMMatrixReadOnlyImpl declares no call_skewY: DOMMatrixReadOnly.skewY is not implemented");
        // [NewObject] - Caller owns the returned object

        return try DOMMatrixReadOnlyImpl.call_skewY(instance, sy);
    }

    /// Extended attributes: [NewObject]
    pub fn call_toFloat64Array(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_toFloat64Array) @compileError("DOMMatrixReadOnlyImpl declares no call_toFloat64Array: DOMMatrixReadOnly.toFloat64Array is not implemented");
        // [NewObject] - Caller owns the returned object
        return try DOMMatrixReadOnlyImpl.call_toFloat64Array(instance);
    }

    /// Extended attributes: [NewObject]
    pub fn call_scale3d(instance: *runtime.Instance, scale: webidl.Opt(f64), originX: webidl.Opt(f64), originY: webidl.Opt(f64), originZ: webidl.Opt(f64)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_scale3d) @compileError("DOMMatrixReadOnlyImpl declares no call_scale3d: DOMMatrixReadOnly.scale3d is not implemented");
        // [NewObject] - Caller owns the returned object

        return try DOMMatrixReadOnlyImpl.call_scale3d(instance, scale, originX, originY, originZ);
    }

    /// Extended attributes: [NewObject]
    pub fn call_static_fromMatrix(instance: *runtime.Instance, other: webidl.Opt(DOMMatrixInit)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_static_fromMatrix) @compileError("DOMMatrixReadOnlyImpl declares no call_static_fromMatrix: DOMMatrixReadOnly.fromMatrix is not implemented");
        // [NewObject] - Caller owns the returned object

        return try DOMMatrixReadOnlyImpl.call_static_fromMatrix(instance, other);
    }

    /// Extended attributes: [NewObject]
    pub fn call_skewX(instance: *runtime.Instance, sx: webidl.Opt(f64)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_skewX) @compileError("DOMMatrixReadOnlyImpl declares no call_skewX: DOMMatrixReadOnly.skewX is not implemented");
        // [NewObject] - Caller owns the returned object

        return try DOMMatrixReadOnlyImpl.call_skewX(instance, sx);
    }

    /// Extended attributes: [NewObject]
    pub fn call_static_fromFloat32Array(instance: *runtime.Instance, array32: runtime.JSValue) anyerror!*runtime.Instance {
        if (comptime !implemented.call_static_fromFloat32Array) @compileError("DOMMatrixReadOnlyImpl declares no call_static_fromFloat32Array: DOMMatrixReadOnly.fromFloat32Array is not implemented");
        // [NewObject] - Caller owns the returned object

        return try DOMMatrixReadOnlyImpl.call_static_fromFloat32Array(instance, array32);
    }

    /// Extended attributes: [NewObject]
    pub fn call_static_fromFloat64Array(instance: *runtime.Instance, array64: runtime.JSValue) anyerror!*runtime.Instance {
        if (comptime !implemented.call_static_fromFloat64Array) @compileError("DOMMatrixReadOnlyImpl declares no call_static_fromFloat64Array: DOMMatrixReadOnly.fromFloat64Array is not implemented");
        // [NewObject] - Caller owns the returned object

        return try DOMMatrixReadOnlyImpl.call_static_fromFloat64Array(instance, array64);
    }

    /// Extended attributes: [NewObject]
    pub fn call_toFloat32Array(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_toFloat32Array) @compileError("DOMMatrixReadOnlyImpl declares no call_toFloat32Array: DOMMatrixReadOnly.toFloat32Array is not implemented");
        // [NewObject] - Caller owns the returned object
        return try DOMMatrixReadOnlyImpl.call_toFloat32Array(instance);
    }

    /// Extended attributes: [NewObject]
    pub fn call_rotateAxisAngle(instance: *runtime.Instance, x: webidl.Opt(f64), y: webidl.Opt(f64), z: webidl.Opt(f64), angle: webidl.Opt(f64)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_rotateAxisAngle) @compileError("DOMMatrixReadOnlyImpl declares no call_rotateAxisAngle: DOMMatrixReadOnly.rotateAxisAngle is not implemented");
        // [NewObject] - Caller owns the returned object

        return try DOMMatrixReadOnlyImpl.call_rotateAxisAngle(instance, x, y, z, angle);
    }

    /// Extended attributes: [NewObject]
    pub fn call_scaleNonUniform(instance: *runtime.Instance, scaleX: webidl.Opt(f64), scaleY: webidl.Opt(f64)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_scaleNonUniform) @compileError("DOMMatrixReadOnlyImpl declares no call_scaleNonUniform: DOMMatrixReadOnly.scaleNonUniform is not implemented");
        // [NewObject] - Caller owns the returned object

        return try DOMMatrixReadOnlyImpl.call_scaleNonUniform(instance, scaleX, scaleY);
    }

    /// WebIDL [NewObject] operations: a new platform object per call, which
    /// the binding frees itself when it cannot wrap it.
    pub const new_object_operations = .{
        "call_rotate",
        "call_flipX",
        "call_multiply",
        "call_transformPoint",
        "call_inverse",
        "call_scale",
        "call_rotateFromVector",
        "call_translate",
        "call_flipY",
        "call_skewY",
        "call_toFloat64Array",
        "call_scale3d",
        "call_static_fromMatrix",
        "call_skewX",
        "call_static_fromFloat32Array",
        "call_static_fromFloat64Array",
        "call_toFloat32Array",
        "call_rotateAxisAngle",
        "call_scaleNonUniform",
    };

    /// Stringifier delegate - toString() implementation
    /// Per WebIDL spec: https://webidl.spec.whatwg.org/#es-stringifier
    pub fn serialize(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.serialize) @compileError("DOMMatrixReadOnlyImpl declares no serialize: DOMMatrixReadOnly.toString is not implemented");
        return try DOMMatrixReadOnlyImpl.serialize(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_a = @hasDecl(DOMMatrixReadOnlyImpl, "get_a"),
        .get_b = @hasDecl(DOMMatrixReadOnlyImpl, "get_b"),
        .get_c = @hasDecl(DOMMatrixReadOnlyImpl, "get_c"),
        .get_d = @hasDecl(DOMMatrixReadOnlyImpl, "get_d"),
        .get_e = @hasDecl(DOMMatrixReadOnlyImpl, "get_e"),
        .get_f = @hasDecl(DOMMatrixReadOnlyImpl, "get_f"),
        .get_m11 = @hasDecl(DOMMatrixReadOnlyImpl, "get_m11"),
        .get_m12 = @hasDecl(DOMMatrixReadOnlyImpl, "get_m12"),
        .get_m13 = @hasDecl(DOMMatrixReadOnlyImpl, "get_m13"),
        .get_m14 = @hasDecl(DOMMatrixReadOnlyImpl, "get_m14"),
        .get_m21 = @hasDecl(DOMMatrixReadOnlyImpl, "get_m21"),
        .get_m22 = @hasDecl(DOMMatrixReadOnlyImpl, "get_m22"),
        .get_m23 = @hasDecl(DOMMatrixReadOnlyImpl, "get_m23"),
        .get_m24 = @hasDecl(DOMMatrixReadOnlyImpl, "get_m24"),
        .get_m31 = @hasDecl(DOMMatrixReadOnlyImpl, "get_m31"),
        .get_m32 = @hasDecl(DOMMatrixReadOnlyImpl, "get_m32"),
        .get_m33 = @hasDecl(DOMMatrixReadOnlyImpl, "get_m33"),
        .get_m34 = @hasDecl(DOMMatrixReadOnlyImpl, "get_m34"),
        .get_m41 = @hasDecl(DOMMatrixReadOnlyImpl, "get_m41"),
        .get_m42 = @hasDecl(DOMMatrixReadOnlyImpl, "get_m42"),
        .get_m43 = @hasDecl(DOMMatrixReadOnlyImpl, "get_m43"),
        .get_m44 = @hasDecl(DOMMatrixReadOnlyImpl, "get_m44"),
        .get_is2D = @hasDecl(DOMMatrixReadOnlyImpl, "get_is2D"),
        .get_isIdentity = @hasDecl(DOMMatrixReadOnlyImpl, "get_isIdentity"),
        .call_rotate = @hasDecl(DOMMatrixReadOnlyImpl, "call_rotate"),
        .call_flipX = @hasDecl(DOMMatrixReadOnlyImpl, "call_flipX"),
        .call_multiply = @hasDecl(DOMMatrixReadOnlyImpl, "call_multiply"),
        .call_transformPoint = @hasDecl(DOMMatrixReadOnlyImpl, "call_transformPoint"),
        .call_inverse = @hasDecl(DOMMatrixReadOnlyImpl, "call_inverse"),
        .call_scale = @hasDecl(DOMMatrixReadOnlyImpl, "call_scale"),
        .call_rotateFromVector = @hasDecl(DOMMatrixReadOnlyImpl, "call_rotateFromVector"),
        .call_translate = @hasDecl(DOMMatrixReadOnlyImpl, "call_translate"),
        .call_flipY = @hasDecl(DOMMatrixReadOnlyImpl, "call_flipY"),
        .call_skewY = @hasDecl(DOMMatrixReadOnlyImpl, "call_skewY"),
        .call_toFloat64Array = @hasDecl(DOMMatrixReadOnlyImpl, "call_toFloat64Array"),
        .call_scale3d = @hasDecl(DOMMatrixReadOnlyImpl, "call_scale3d"),
        .call_static_fromMatrix = @hasDecl(DOMMatrixReadOnlyImpl, "call_static_fromMatrix"),
        .call_skewX = @hasDecl(DOMMatrixReadOnlyImpl, "call_skewX"),
        .call_static_fromFloat32Array = @hasDecl(DOMMatrixReadOnlyImpl, "call_static_fromFloat32Array"),
        .call_static_fromFloat64Array = @hasDecl(DOMMatrixReadOnlyImpl, "call_static_fromFloat64Array"),
        .call_toJSON = true,
        .call_toFloat32Array = @hasDecl(DOMMatrixReadOnlyImpl, "call_toFloat32Array"),
        .call_rotateAxisAngle = @hasDecl(DOMMatrixReadOnlyImpl, "call_rotateAxisAngle"),
        .call_scaleNonUniform = @hasDecl(DOMMatrixReadOnlyImpl, "call_scaleNonUniform"),
        .serialize = @hasDecl(DOMMatrixReadOnlyImpl, "serialize"),
        .call_constructor = @hasDecl(DOMMatrixReadOnlyImpl, "call_constructor"),
    };
};
