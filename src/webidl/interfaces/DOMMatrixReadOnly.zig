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

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties
        pub const properties = .{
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
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods
        pub const methods = .{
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
        };

        /// Static method binding hints for V8Interface (JS name, Zig function name, arity)
        pub const static_methods = .{
            .{ "fromMatrix", "call_static_fromMatrix", 0 },
            .{ "fromFloat32Array", "call_static_fromFloat32Array", 1 },
            .{ "fromFloat64Array", "call_static_fromFloat64Array", 1 },
        };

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
        pub const eager_properties = .{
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
        };

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = .{};

        pub const has_constructor = true;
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
    pub const default_to_json = .{
        .{ "a", @import("interfaces").DOMMatrixReadOnly, "get_a" },
        .{ "b", @import("interfaces").DOMMatrixReadOnly, "get_b" },
        .{ "c", @import("interfaces").DOMMatrixReadOnly, "get_c" },
        .{ "d", @import("interfaces").DOMMatrixReadOnly, "get_d" },
        .{ "e", @import("interfaces").DOMMatrixReadOnly, "get_e" },
        .{ "f", @import("interfaces").DOMMatrixReadOnly, "get_f" },
        .{ "m11", @import("interfaces").DOMMatrixReadOnly, "get_m11" },
        .{ "m12", @import("interfaces").DOMMatrixReadOnly, "get_m12" },
        .{ "m13", @import("interfaces").DOMMatrixReadOnly, "get_m13" },
        .{ "m14", @import("interfaces").DOMMatrixReadOnly, "get_m14" },
        .{ "m21", @import("interfaces").DOMMatrixReadOnly, "get_m21" },
        .{ "m22", @import("interfaces").DOMMatrixReadOnly, "get_m22" },
        .{ "m23", @import("interfaces").DOMMatrixReadOnly, "get_m23" },
        .{ "m24", @import("interfaces").DOMMatrixReadOnly, "get_m24" },
        .{ "m31", @import("interfaces").DOMMatrixReadOnly, "get_m31" },
        .{ "m32", @import("interfaces").DOMMatrixReadOnly, "get_m32" },
        .{ "m33", @import("interfaces").DOMMatrixReadOnly, "get_m33" },
        .{ "m34", @import("interfaces").DOMMatrixReadOnly, "get_m34" },
        .{ "m41", @import("interfaces").DOMMatrixReadOnly, "get_m41" },
        .{ "m42", @import("interfaces").DOMMatrixReadOnly, "get_m42" },
        .{ "m43", @import("interfaces").DOMMatrixReadOnly, "get_m43" },
        .{ "m44", @import("interfaces").DOMMatrixReadOnly, "get_m44" },
        .{ "is2D", @import("interfaces").DOMMatrixReadOnly, "get_is2D" },
        .{ "isIdentity", @import("interfaces").DOMMatrixReadOnly, "get_isIdentity" },
    };

    const delegates = .{
        .get_a = &get_a,
        .get_b = &get_b,
        .get_c = &get_c,
        .get_d = &get_d,
        .get_e = &get_e,
        .get_f = &get_f,
        .get_is2D = &get_is2D,
        .get_isIdentity = &get_isIdentity,
        .get_m11 = &get_m11,
        .get_m12 = &get_m12,
        .get_m13 = &get_m13,
        .get_m14 = &get_m14,
        .get_m21 = &get_m21,
        .get_m22 = &get_m22,
        .get_m23 = &get_m23,
        .get_m24 = &get_m24,
        .get_m31 = &get_m31,
        .get_m32 = &get_m32,
        .get_m33 = &get_m33,
        .get_m34 = &get_m34,
        .get_m41 = &get_m41,
        .get_m42 = &get_m42,
        .get_m43 = &get_m43,
        .get_m44 = &get_m44,

        .call_flipX = &call_flipX,
        .call_flipY = &call_flipY,
        .call_inverse = &call_inverse,
        .call_multiply = &call_multiply,
        .call_rotate = &call_rotate,
        .call_rotateAxisAngle = &call_rotateAxisAngle,
        .call_rotateFromVector = &call_rotateFromVector,
        .call_scale = &call_scale,
        .call_scale3d = &call_scale3d,
        .call_scaleNonUniform = &call_scaleNonUniform,
        .call_skewX = &call_skewX,
        .call_skewY = &call_skewY,
        .call_toFloat32Array = &call_toFloat32Array,
        .call_toFloat64Array = &call_toFloat64Array,
        .call_transformPoint = &call_transformPoint,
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
        return try DOMMatrixReadOnlyImpl.get_a(instance);
    }

    pub fn get_b(instance: *runtime.Instance) anyerror!f64 {
        return try DOMMatrixReadOnlyImpl.get_b(instance);
    }

    pub fn get_c(instance: *runtime.Instance) anyerror!f64 {
        return try DOMMatrixReadOnlyImpl.get_c(instance);
    }

    pub fn get_d(instance: *runtime.Instance) anyerror!f64 {
        return try DOMMatrixReadOnlyImpl.get_d(instance);
    }

    pub fn get_e(instance: *runtime.Instance) anyerror!f64 {
        return try DOMMatrixReadOnlyImpl.get_e(instance);
    }

    pub fn get_f(instance: *runtime.Instance) anyerror!f64 {
        return try DOMMatrixReadOnlyImpl.get_f(instance);
    }

    pub fn get_m11(instance: *runtime.Instance) anyerror!f64 {
        return try DOMMatrixReadOnlyImpl.get_m11(instance);
    }

    pub fn get_m12(instance: *runtime.Instance) anyerror!f64 {
        return try DOMMatrixReadOnlyImpl.get_m12(instance);
    }

    pub fn get_m13(instance: *runtime.Instance) anyerror!f64 {
        return try DOMMatrixReadOnlyImpl.get_m13(instance);
    }

    pub fn get_m14(instance: *runtime.Instance) anyerror!f64 {
        return try DOMMatrixReadOnlyImpl.get_m14(instance);
    }

    pub fn get_m21(instance: *runtime.Instance) anyerror!f64 {
        return try DOMMatrixReadOnlyImpl.get_m21(instance);
    }

    pub fn get_m22(instance: *runtime.Instance) anyerror!f64 {
        return try DOMMatrixReadOnlyImpl.get_m22(instance);
    }

    pub fn get_m23(instance: *runtime.Instance) anyerror!f64 {
        return try DOMMatrixReadOnlyImpl.get_m23(instance);
    }

    pub fn get_m24(instance: *runtime.Instance) anyerror!f64 {
        return try DOMMatrixReadOnlyImpl.get_m24(instance);
    }

    pub fn get_m31(instance: *runtime.Instance) anyerror!f64 {
        return try DOMMatrixReadOnlyImpl.get_m31(instance);
    }

    pub fn get_m32(instance: *runtime.Instance) anyerror!f64 {
        return try DOMMatrixReadOnlyImpl.get_m32(instance);
    }

    pub fn get_m33(instance: *runtime.Instance) anyerror!f64 {
        return try DOMMatrixReadOnlyImpl.get_m33(instance);
    }

    pub fn get_m34(instance: *runtime.Instance) anyerror!f64 {
        return try DOMMatrixReadOnlyImpl.get_m34(instance);
    }

    pub fn get_m41(instance: *runtime.Instance) anyerror!f64 {
        return try DOMMatrixReadOnlyImpl.get_m41(instance);
    }

    pub fn get_m42(instance: *runtime.Instance) anyerror!f64 {
        return try DOMMatrixReadOnlyImpl.get_m42(instance);
    }

    pub fn get_m43(instance: *runtime.Instance) anyerror!f64 {
        return try DOMMatrixReadOnlyImpl.get_m43(instance);
    }

    pub fn get_m44(instance: *runtime.Instance) anyerror!f64 {
        return try DOMMatrixReadOnlyImpl.get_m44(instance);
    }

    pub fn get_is2D(instance: *runtime.Instance) anyerror!bool {
        return try DOMMatrixReadOnlyImpl.get_is2D(instance);
    }

    pub fn get_isIdentity(instance: *runtime.Instance) anyerror!bool {
        return try DOMMatrixReadOnlyImpl.get_isIdentity(instance);
    }

    /// Extended attributes: [NewObject]
    pub fn call_rotate(instance: *runtime.Instance, rotX: webidl.Opt(f64), rotY: webidl.Opt(f64), rotZ: webidl.Opt(f64)) anyerror!*runtime.Instance {
        // [NewObject] - Caller owns the returned object

        return try DOMMatrixReadOnlyImpl.call_rotate(instance, rotX, rotY, rotZ);
    }

    /// Extended attributes: [NewObject]
    pub fn call_flipX(instance: *runtime.Instance) anyerror!*runtime.Instance {
        // [NewObject] - Caller owns the returned object
        return try DOMMatrixReadOnlyImpl.call_flipX(instance);
    }

    /// Extended attributes: [NewObject]
    pub fn call_multiply(instance: *runtime.Instance, other: webidl.Opt(DOMMatrixInit)) anyerror!*runtime.Instance {
        // [NewObject] - Caller owns the returned object

        return try DOMMatrixReadOnlyImpl.call_multiply(instance, other);
    }

    /// Extended attributes: [NewObject]
    pub fn call_transformPoint(instance: *runtime.Instance, point: webidl.Opt(DOMPointInit)) anyerror!*runtime.Instance {
        // [NewObject] - Caller owns the returned object

        return try DOMMatrixReadOnlyImpl.call_transformPoint(instance, point);
    }

    /// Extended attributes: [NewObject]
    pub fn call_inverse(instance: *runtime.Instance) anyerror!*runtime.Instance {
        // [NewObject] - Caller owns the returned object
        return try DOMMatrixReadOnlyImpl.call_inverse(instance);
    }

    /// Extended attributes: [NewObject]
    pub fn call_scale(instance: *runtime.Instance, scaleX: webidl.Opt(f64), scaleY: webidl.Opt(f64), scaleZ: webidl.Opt(f64), originX: webidl.Opt(f64), originY: webidl.Opt(f64), originZ: webidl.Opt(f64)) anyerror!*runtime.Instance {
        // [NewObject] - Caller owns the returned object

        return try DOMMatrixReadOnlyImpl.call_scale(instance, scaleX, scaleY, scaleZ, originX, originY, originZ);
    }

    /// Extended attributes: [NewObject]
    pub fn call_rotateFromVector(instance: *runtime.Instance, x: webidl.Opt(f64), y: webidl.Opt(f64)) anyerror!*runtime.Instance {
        // [NewObject] - Caller owns the returned object

        return try DOMMatrixReadOnlyImpl.call_rotateFromVector(instance, x, y);
    }

    /// Extended attributes: [NewObject]
    pub fn call_translate(instance: *runtime.Instance, tx: webidl.Opt(f64), ty: webidl.Opt(f64), tz: webidl.Opt(f64)) anyerror!*runtime.Instance {
        // [NewObject] - Caller owns the returned object

        return try DOMMatrixReadOnlyImpl.call_translate(instance, tx, ty, tz);
    }

    /// Extended attributes: [Exposed=Window]
    pub fn call_stringifier(instance: *runtime.Instance) anyerror!runtime.DOMString {
        return try DOMMatrixReadOnlyImpl.call_stringifier(instance);
    }

    /// Extended attributes: [NewObject]
    pub fn call_flipY(instance: *runtime.Instance) anyerror!*runtime.Instance {
        // [NewObject] - Caller owns the returned object
        return try DOMMatrixReadOnlyImpl.call_flipY(instance);
    }

    /// Extended attributes: [NewObject]
    pub fn call_skewY(instance: *runtime.Instance, sy: webidl.Opt(f64)) anyerror!*runtime.Instance {
        // [NewObject] - Caller owns the returned object

        return try DOMMatrixReadOnlyImpl.call_skewY(instance, sy);
    }

    /// Extended attributes: [NewObject]
    pub fn call_toFloat64Array(instance: *runtime.Instance) anyerror!runtime.JSValue {
        // [NewObject] - Caller owns the returned object
        return try DOMMatrixReadOnlyImpl.call_toFloat64Array(instance);
    }

    /// Extended attributes: [NewObject]
    pub fn call_scale3d(instance: *runtime.Instance, scale: webidl.Opt(f64), originX: webidl.Opt(f64), originY: webidl.Opt(f64), originZ: webidl.Opt(f64)) anyerror!*runtime.Instance {
        // [NewObject] - Caller owns the returned object

        return try DOMMatrixReadOnlyImpl.call_scale3d(instance, scale, originX, originY, originZ);
    }

    /// Extended attributes: [NewObject]
    pub fn call_static_fromMatrix(instance: *runtime.Instance, other: webidl.Opt(DOMMatrixInit)) anyerror!*runtime.Instance {
        // [NewObject] - Caller owns the returned object

        return try DOMMatrixReadOnlyImpl.call_static_fromMatrix(instance, other);
    }

    /// Extended attributes: [NewObject]
    pub fn call_skewX(instance: *runtime.Instance, sx: webidl.Opt(f64)) anyerror!*runtime.Instance {
        // [NewObject] - Caller owns the returned object

        return try DOMMatrixReadOnlyImpl.call_skewX(instance, sx);
    }

    /// Extended attributes: [NewObject]
    pub fn call_static_fromFloat32Array(instance: *runtime.Instance, array32: runtime.JSValue) anyerror!*runtime.Instance {
        // [NewObject] - Caller owns the returned object

        return try DOMMatrixReadOnlyImpl.call_static_fromFloat32Array(instance, array32);
    }

    /// Extended attributes: [NewObject]
    pub fn call_static_fromFloat64Array(instance: *runtime.Instance, array64: runtime.JSValue) anyerror!*runtime.Instance {
        // [NewObject] - Caller owns the returned object

        return try DOMMatrixReadOnlyImpl.call_static_fromFloat64Array(instance, array64);
    }

    /// Extended attributes: [NewObject]
    pub fn call_toFloat32Array(instance: *runtime.Instance) anyerror!runtime.JSValue {
        // [NewObject] - Caller owns the returned object
        return try DOMMatrixReadOnlyImpl.call_toFloat32Array(instance);
    }

    /// Extended attributes: [NewObject]
    pub fn call_rotateAxisAngle(instance: *runtime.Instance, x: webidl.Opt(f64), y: webidl.Opt(f64), z: webidl.Opt(f64), angle: webidl.Opt(f64)) anyerror!*runtime.Instance {
        // [NewObject] - Caller owns the returned object

        return try DOMMatrixReadOnlyImpl.call_rotateAxisAngle(instance, x, y, z, angle);
    }

    /// Extended attributes: [NewObject]
    pub fn call_scaleNonUniform(instance: *runtime.Instance, scaleX: webidl.Opt(f64), scaleY: webidl.Opt(f64)) anyerror!*runtime.Instance {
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
        return try DOMMatrixReadOnlyImpl.serialize(instance);
    }
};
