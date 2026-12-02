//! Generated from: geometry.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const DOMMatrixImpl = @import("impls").DOMMatrix;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const DOMMatrixReadOnly = @import("interfaces").DOMMatrixReadOnly;
const DOMPoint = @import("interfaces").DOMPoint;
const DOMMatrixInit = @import("dictionaries").DOMMatrixInit;
const DOMStringOrSequenceOfUnrestrictedDouble = @import("typedefs").DOMStringOrSequenceOfUnrestrictedDouble;
const DOMPointInit = @import("dictionaries").DOMPointInit;
const DOMString = @import("typedefs").DOMString;

pub const DOMMatrix = struct {
    pub const Meta = struct {
        pub const name = "DOMMatrix";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = DOMMatrixReadOnly.State;
        pub const ParentInterface = DOMMatrixReadOnly;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier_list = &.{ "Window", "Worker" } } },
            .{ .name = "Serializable" },
            .{ .name = "LegacyWindowAlias", .value = .{ .identifier_list = &.{ "SVGMatrix", "WebKitCSSMatrix" } } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{
            .Window = true,
            .Worker = true,
        };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties
        pub const properties = .{
            .{ "a", "get_a", "set_a" },
            .{ "b", "get_b", "set_b" },
            .{ "c", "get_c", "set_c" },
            .{ "d", "get_d", "set_d" },
            .{ "e", "get_e", "set_e" },
            .{ "f", "get_f", "set_f" },
            .{ "m11", "get_m11", "set_m11" },
            .{ "m12", "get_m12", "set_m12" },
            .{ "m13", "get_m13", "set_m13" },
            .{ "m14", "get_m14", "set_m14" },
            .{ "m21", "get_m21", "set_m21" },
            .{ "m22", "get_m22", "set_m22" },
            .{ "m23", "get_m23", "set_m23" },
            .{ "m24", "get_m24", "set_m24" },
            .{ "m31", "get_m31", "set_m31" },
            .{ "m32", "get_m32", "set_m32" },
            .{ "m33", "get_m33", "set_m33" },
            .{ "m34", "get_m34", "set_m34" },
            .{ "m41", "get_m41", "set_m41" },
            .{ "m42", "get_m42", "set_m42" },
            .{ "m43", "get_m43", "set_m43" },
            .{ "m44", "get_m44", "set_m44" },
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods
        pub const methods = .{
            .{ "multiplySelf", "call_multiplySelf", 0 },
            .{ "preMultiplySelf", "call_preMultiplySelf", 0 },
            .{ "translateSelf", "call_translateSelf", 0 },
            .{ "scaleSelf", "call_scaleSelf", 0 },
            .{ "scale3dSelf", "call_scale3dSelf", 0 },
            .{ "rotateSelf", "call_rotateSelf", 0 },
            .{ "rotateFromVectorSelf", "call_rotateFromVectorSelf", 0 },
            .{ "rotateAxisAngleSelf", "call_rotateAxisAngleSelf", 0 },
            .{ "skewXSelf", "call_skewXSelf", 0 },
            .{ "skewYSelf", "call_skewYSelf", 0 },
            .{ "invertSelf", "call_invertSelf", 0 },
            .{ "setMatrixValue", "call_setMatrixValue", 1 },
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
            "multiplySelf",
            "preMultiplySelf",
            "translateSelf",
            "scaleSelf",
            "scale3dSelf",
            "rotateSelf",
            "rotateFromVectorSelf",
            "rotateAxisAngleSelf",
            "skewXSelf",
            "skewYSelf",
            "invertSelf",
            "setMatrixValue",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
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
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = .{
            .{ "a", "get_a", "set_a" },
            .{ "b", "get_b", "set_b" },
            .{ "c", "get_c", "set_c" },
            .{ "d", "get_d", "set_d" },
            .{ "e", "get_e", "set_e" },
            .{ "f", "get_f", "set_f" },
            .{ "m11", "get_m11", "set_m11" },
            .{ "m12", "get_m12", "set_m12" },
            .{ "m13", "get_m13", "set_m13" },
            .{ "m14", "get_m14", "set_m14" },
            .{ "m21", "get_m21", "set_m21" },
            .{ "m22", "get_m22", "set_m22" },
            .{ "m23", "get_m23", "set_m23" },
            .{ "m24", "get_m24", "set_m24" },
            .{ "m31", "get_m31", "set_m31" },
            .{ "m32", "get_m32", "set_m32" },
            .{ "m33", "get_m33", "set_m33" },
            .{ "m34", "get_m34", "set_m34" },
            .{ "m41", "get_m41", "set_m41" },
            .{ "m42", "get_m42", "set_m42" },
            .{ "m43", "get_m43", "set_m43" },
            .{ "m44", "get_m44", "set_m44" },
        };

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = .{};

        pub const has_constructor = true;
        /// Member-level [Exposed] overrides; unlisted members inherit the interface.
        pub const exposed_members = .{
            .{ "setMatrixValue", .{"Window"} },
        };
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*DOMMatrixImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_a = &get_a,
        .get_b = &get_b,
        .get_c = &get_c,
        .get_d = &get_d,
        .get_e = &get_e,
        .get_f = &get_f,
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

        .set_a = &set_a,
        .set_b = &set_b,
        .set_c = &set_c,
        .set_d = &set_d,
        .set_e = &set_e,
        .set_f = &set_f,
        .set_m11 = &set_m11,
        .set_m12 = &set_m12,
        .set_m13 = &set_m13,
        .set_m14 = &set_m14,
        .set_m21 = &set_m21,
        .set_m22 = &set_m22,
        .set_m23 = &set_m23,
        .set_m24 = &set_m24,
        .set_m31 = &set_m31,
        .set_m32 = &set_m32,
        .set_m33 = &set_m33,
        .set_m34 = &set_m34,
        .set_m41 = &set_m41,
        .set_m42 = &set_m42,
        .set_m43 = &set_m43,
        .set_m44 = &set_m44,

        .call_invertSelf = &call_invertSelf,
        .call_multiplySelf = &call_multiplySelf,
        .call_preMultiplySelf = &call_preMultiplySelf,
        .call_rotateAxisAngleSelf = &call_rotateAxisAngleSelf,
        .call_rotateFromVectorSelf = &call_rotateFromVectorSelf,
        .call_rotateSelf = &call_rotateSelf,
        .call_scale3dSelf = &call_scale3dSelf,
        .call_scaleSelf = &call_scaleSelf,
        .call_setMatrixValue = &call_setMatrixValue,
        .call_skewXSelf = &call_skewXSelf,
        .call_skewYSelf = &call_skewYSelf,
        .call_translateSelf = &call_translateSelf,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("DOMMatrix has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(DOMMatrixImpl, "init") and @hasDecl(DOMMatrixImpl, "initOwn")) @compileError("DOMMatrixImpl defines both init and initOwn");
        if (comptime @hasDecl(DOMMatrixImpl, "init")) return DOMMatrixImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(DOMMatrixImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try DOMMatrixImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(DOMMatrixImpl, "init")) return false;
        if (comptime @hasDecl(DOMMatrixImpl, "construction_args")) {
            inline for (DOMMatrixImpl.construction_args) |arg| {
                if (comptime std.mem.eql(u8, arg, name)) return true;
            }
        }
        return Meta.ParentInterface.takesConstructionArg(name);
    }

    /// The vtable's destructor: the destruction chain.
    pub fn deinit(instance: *runtime.Instance) void {
        deinitChain(instance);
    }

    /// The destruction chain: the impl's own part (`deinitOwn`), then the
    /// parent interface's - construction in reverse. An impl that still
    /// defines `deinit` chains by hand.
    pub inline fn deinitChain(instance: *runtime.Instance) void {
        if (comptime @hasDecl(DOMMatrixImpl, "deinit") and @hasDecl(DOMMatrixImpl, "deinitOwn")) @compileError("DOMMatrixImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(DOMMatrixImpl, "deinit")) return DOMMatrixImpl.deinit(instance);
        if (comptime @hasDecl(DOMMatrixImpl, "deinitOwn")) DOMMatrixImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "DOMMatrix")) {
            if (comptime @hasDecl(impls.DOMMatrix, "installHooks")) impls.DOMMatrix.installHooks();
        }
    }

    // HTML 2.7.1 serializable objects: DOMMatrix is [Serializable].

    /// DOMMatrix's serialization steps, given `value` and `serialized`: its impl's.
    pub fn serializationSteps(value: *runtime.Instance, serialized: *runtime.SerializationRecord) anyerror!void {
        return @import("impls").DOMMatrix.serializationSteps(value, serialized);
    }

    /// DOMMatrix's deserialization steps, given `serialized`, `value` and
    /// `target_realm`: its impl's.
    pub fn deserializationSteps(serialized: *runtime.DeserializationRecord, value: *runtime.Instance, target_realm: runtime.Context) anyerror!void {
        return @import("impls").DOMMatrix.deserializationSteps(serialized, value, target_realm);
    }

    /// HTML StructuredDeserialize steps 22.3 and 24.4: a new instance of
    /// DOMMatrix, created in `target_realm`, set up by its deserialization steps.
    /// Unwrapped: the engine wraps it in `target_realm`.
    fn deserializeNew(serialized: *runtime.DeserializationRecord, target_realm: runtime.Context) anyerror!*runtime.Instance {
        const value = try init(target_realm.allocator, target_realm);
        const generation = runtime.SlabAllocator.generationOf(value);
        errdefer value.releaseIfUnwrapped(generation);
        try deserializationSteps(serialized, value, target_realm);
        return value;
    }

    /// DOMMatrix's serialization and deserialization steps, as an engine finds
    /// them by interface identifier; null while its impl defines none.
    pub const serializable_steps: ?runtime.SerializableSteps = if (has_serializable_steps) .{
        .serialize = &serializationSteps,
        .deserialize = &deserializeNew,
    } else null;

    const has_serializable_steps = blk: {
        const impls = @import("impls");
        if (!@hasDecl(impls, "DOMMatrix")) break :blk false;
        break :blk @hasDecl(impls.DOMMatrix, "serializationSteps") and @hasDecl(impls.DOMMatrix, "deserializationSteps");
    };

    pub const constructor_required_arguments: usize = 0;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, init_data: webidl.Opt(DOMStringOrSequenceOfUnrestrictedDouble)) !*runtime.Instance {
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(DOMMatrixImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try DOMMatrixImpl.call_constructor(instance, init_data);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try DOMMatrixImpl.call_constructor(ctx, init_data);
        }
    }

    pub fn get_a(instance: *runtime.Instance) anyerror!f64 {
        return try DOMMatrixImpl.get_a(instance);
    }

    pub fn set_a(instance: *runtime.Instance, value: f64) anyerror!void {
        try DOMMatrixImpl.set_a(instance, value);
    }

    pub fn get_b(instance: *runtime.Instance) anyerror!f64 {
        return try DOMMatrixImpl.get_b(instance);
    }

    pub fn set_b(instance: *runtime.Instance, value: f64) anyerror!void {
        try DOMMatrixImpl.set_b(instance, value);
    }

    pub fn get_c(instance: *runtime.Instance) anyerror!f64 {
        return try DOMMatrixImpl.get_c(instance);
    }

    pub fn set_c(instance: *runtime.Instance, value: f64) anyerror!void {
        try DOMMatrixImpl.set_c(instance, value);
    }

    pub fn get_d(instance: *runtime.Instance) anyerror!f64 {
        return try DOMMatrixImpl.get_d(instance);
    }

    pub fn set_d(instance: *runtime.Instance, value: f64) anyerror!void {
        try DOMMatrixImpl.set_d(instance, value);
    }

    pub fn get_e(instance: *runtime.Instance) anyerror!f64 {
        return try DOMMatrixImpl.get_e(instance);
    }

    pub fn set_e(instance: *runtime.Instance, value: f64) anyerror!void {
        try DOMMatrixImpl.set_e(instance, value);
    }

    pub fn get_f(instance: *runtime.Instance) anyerror!f64 {
        return try DOMMatrixImpl.get_f(instance);
    }

    pub fn set_f(instance: *runtime.Instance, value: f64) anyerror!void {
        try DOMMatrixImpl.set_f(instance, value);
    }

    pub fn get_m11(instance: *runtime.Instance) anyerror!f64 {
        return try DOMMatrixImpl.get_m11(instance);
    }

    pub fn set_m11(instance: *runtime.Instance, value: f64) anyerror!void {
        try DOMMatrixImpl.set_m11(instance, value);
    }

    pub fn get_m12(instance: *runtime.Instance) anyerror!f64 {
        return try DOMMatrixImpl.get_m12(instance);
    }

    pub fn set_m12(instance: *runtime.Instance, value: f64) anyerror!void {
        try DOMMatrixImpl.set_m12(instance, value);
    }

    pub fn get_m13(instance: *runtime.Instance) anyerror!f64 {
        return try DOMMatrixImpl.get_m13(instance);
    }

    pub fn set_m13(instance: *runtime.Instance, value: f64) anyerror!void {
        try DOMMatrixImpl.set_m13(instance, value);
    }

    pub fn get_m14(instance: *runtime.Instance) anyerror!f64 {
        return try DOMMatrixImpl.get_m14(instance);
    }

    pub fn set_m14(instance: *runtime.Instance, value: f64) anyerror!void {
        try DOMMatrixImpl.set_m14(instance, value);
    }

    pub fn get_m21(instance: *runtime.Instance) anyerror!f64 {
        return try DOMMatrixImpl.get_m21(instance);
    }

    pub fn set_m21(instance: *runtime.Instance, value: f64) anyerror!void {
        try DOMMatrixImpl.set_m21(instance, value);
    }

    pub fn get_m22(instance: *runtime.Instance) anyerror!f64 {
        return try DOMMatrixImpl.get_m22(instance);
    }

    pub fn set_m22(instance: *runtime.Instance, value: f64) anyerror!void {
        try DOMMatrixImpl.set_m22(instance, value);
    }

    pub fn get_m23(instance: *runtime.Instance) anyerror!f64 {
        return try DOMMatrixImpl.get_m23(instance);
    }

    pub fn set_m23(instance: *runtime.Instance, value: f64) anyerror!void {
        try DOMMatrixImpl.set_m23(instance, value);
    }

    pub fn get_m24(instance: *runtime.Instance) anyerror!f64 {
        return try DOMMatrixImpl.get_m24(instance);
    }

    pub fn set_m24(instance: *runtime.Instance, value: f64) anyerror!void {
        try DOMMatrixImpl.set_m24(instance, value);
    }

    pub fn get_m31(instance: *runtime.Instance) anyerror!f64 {
        return try DOMMatrixImpl.get_m31(instance);
    }

    pub fn set_m31(instance: *runtime.Instance, value: f64) anyerror!void {
        try DOMMatrixImpl.set_m31(instance, value);
    }

    pub fn get_m32(instance: *runtime.Instance) anyerror!f64 {
        return try DOMMatrixImpl.get_m32(instance);
    }

    pub fn set_m32(instance: *runtime.Instance, value: f64) anyerror!void {
        try DOMMatrixImpl.set_m32(instance, value);
    }

    pub fn get_m33(instance: *runtime.Instance) anyerror!f64 {
        return try DOMMatrixImpl.get_m33(instance);
    }

    pub fn set_m33(instance: *runtime.Instance, value: f64) anyerror!void {
        try DOMMatrixImpl.set_m33(instance, value);
    }

    pub fn get_m34(instance: *runtime.Instance) anyerror!f64 {
        return try DOMMatrixImpl.get_m34(instance);
    }

    pub fn set_m34(instance: *runtime.Instance, value: f64) anyerror!void {
        try DOMMatrixImpl.set_m34(instance, value);
    }

    pub fn get_m41(instance: *runtime.Instance) anyerror!f64 {
        return try DOMMatrixImpl.get_m41(instance);
    }

    pub fn set_m41(instance: *runtime.Instance, value: f64) anyerror!void {
        try DOMMatrixImpl.set_m41(instance, value);
    }

    pub fn get_m42(instance: *runtime.Instance) anyerror!f64 {
        return try DOMMatrixImpl.get_m42(instance);
    }

    pub fn set_m42(instance: *runtime.Instance, value: f64) anyerror!void {
        try DOMMatrixImpl.set_m42(instance, value);
    }

    pub fn get_m43(instance: *runtime.Instance) anyerror!f64 {
        return try DOMMatrixImpl.get_m43(instance);
    }

    pub fn set_m43(instance: *runtime.Instance, value: f64) anyerror!void {
        try DOMMatrixImpl.set_m43(instance, value);
    }

    pub fn get_m44(instance: *runtime.Instance) anyerror!f64 {
        return try DOMMatrixImpl.get_m44(instance);
    }

    pub fn set_m44(instance: *runtime.Instance, value: f64) anyerror!void {
        try DOMMatrixImpl.set_m44(instance, value);
    }

    /// Extended attributes: [Exposed=Window]
    pub fn call_setMatrixValue(instance: *runtime.Instance, transformList: runtime.DOMString) anyerror!*runtime.Instance {
        return try DOMMatrixImpl.call_setMatrixValue(instance, transformList);
    }

    pub fn call_scale3dSelf(instance: *runtime.Instance, scale: webidl.Opt(f64), originX: webidl.Opt(f64), originY: webidl.Opt(f64), originZ: webidl.Opt(f64)) anyerror!*runtime.Instance {
        return try DOMMatrixImpl.call_scale3dSelf(instance, scale, originX, originY, originZ);
    }

    pub fn call_rotateSelf(instance: *runtime.Instance, rotX: webidl.Opt(f64), rotY: webidl.Opt(f64), rotZ: webidl.Opt(f64)) anyerror!*runtime.Instance {
        return try DOMMatrixImpl.call_rotateSelf(instance, rotX, rotY, rotZ);
    }

    pub fn call_rotateFromVectorSelf(instance: *runtime.Instance, x: webidl.Opt(f64), y: webidl.Opt(f64)) anyerror!*runtime.Instance {
        return try DOMMatrixImpl.call_rotateFromVectorSelf(instance, x, y);
    }

    pub fn call_translateSelf(instance: *runtime.Instance, tx: webidl.Opt(f64), ty: webidl.Opt(f64), tz: webidl.Opt(f64)) anyerror!*runtime.Instance {
        return try DOMMatrixImpl.call_translateSelf(instance, tx, ty, tz);
    }

    pub fn call_skewXSelf(instance: *runtime.Instance, sx: webidl.Opt(f64)) anyerror!*runtime.Instance {
        return try DOMMatrixImpl.call_skewXSelf(instance, sx);
    }

    /// Extended attributes: [NewObject]
    pub fn call_static_fromMatrix(instance: *runtime.Instance, other: webidl.Opt(DOMMatrixInit)) anyerror!*runtime.Instance {
        // [NewObject] - Caller owns the returned object

        return try DOMMatrixImpl.call_static_fromMatrix(instance, other);
    }

    pub fn call_invertSelf(instance: *runtime.Instance) anyerror!*runtime.Instance {
        return try DOMMatrixImpl.call_invertSelf(instance);
    }

    /// Extended attributes: [NewObject]
    pub fn call_static_fromFloat32Array(instance: *runtime.Instance, array32: runtime.JSValue) anyerror!*runtime.Instance {
        // [NewObject] - Caller owns the returned object

        return try DOMMatrixImpl.call_static_fromFloat32Array(instance, array32);
    }

    pub fn call_preMultiplySelf(instance: *runtime.Instance, other: webidl.Opt(DOMMatrixInit)) anyerror!*runtime.Instance {
        return try DOMMatrixImpl.call_preMultiplySelf(instance, other);
    }

    /// Extended attributes: [NewObject]
    pub fn call_static_fromFloat64Array(instance: *runtime.Instance, array64: runtime.JSValue) anyerror!*runtime.Instance {
        // [NewObject] - Caller owns the returned object

        return try DOMMatrixImpl.call_static_fromFloat64Array(instance, array64);
    }

    pub fn call_multiplySelf(instance: *runtime.Instance, other: webidl.Opt(DOMMatrixInit)) anyerror!*runtime.Instance {
        return try DOMMatrixImpl.call_multiplySelf(instance, other);
    }

    pub fn call_rotateAxisAngleSelf(instance: *runtime.Instance, x: webidl.Opt(f64), y: webidl.Opt(f64), z: webidl.Opt(f64), angle: webidl.Opt(f64)) anyerror!*runtime.Instance {
        return try DOMMatrixImpl.call_rotateAxisAngleSelf(instance, x, y, z, angle);
    }

    pub fn call_skewYSelf(instance: *runtime.Instance, sy: webidl.Opt(f64)) anyerror!*runtime.Instance {
        return try DOMMatrixImpl.call_skewYSelf(instance, sy);
    }

    pub fn call_scaleSelf(instance: *runtime.Instance, scaleX: webidl.Opt(f64), scaleY: webidl.Opt(f64), scaleZ: webidl.Opt(f64), originX: webidl.Opt(f64), originY: webidl.Opt(f64), originZ: webidl.Opt(f64)) anyerror!*runtime.Instance {
        return try DOMMatrixImpl.call_scaleSelf(instance, scaleX, scaleY, scaleZ, originX, originY, originZ);
    }

    /// WebIDL [NewObject] operations: a new platform object per call, which
    /// the binding frees itself when it cannot wrap it.
    pub const new_object_operations = .{
        "call_static_fromMatrix",
        "call_static_fromFloat32Array",
        "call_static_fromFloat64Array",
    };
};
