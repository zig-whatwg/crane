//! Generated from: geometry.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const DOMQuadImpl = @import("impls").DOMQuad;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const DOMPoint = @import("interfaces").DOMPoint;
const DOMRect = @import("interfaces").DOMRect;
const DOMRectInit = @import("dictionaries").DOMRectInit;
const DOMQuadInit = @import("dictionaries").DOMQuadInit;
const DOMPointInit = @import("dictionaries").DOMPointInit;

pub const DOMQuad = struct {
    pub const Meta = struct {
        pub const name = "DOMQuad";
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
        pub const properties = webidl.exposure.attributes("DOMQuad", implemented, .{
            .{ "p1", "get_p1", null },
            .{ "p2", "get_p2", null },
            .{ "p3", "get_p3", null },
            .{ "p4", "get_p4", null },
        });

        /// [SameObject] attributes whose child the owner keeps (in its State, its rare
        /// data or its impl): the binding ties the child's wrapper to the owner's.
        pub const same_object_attributes = .{
            "p1",
            "p2",
            "p3",
            "p4",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "getBounds", "call_getBounds", 0 },
            .{ "toJSON", "call_toJSON", 0 },
        });

        /// Static method binding hints for V8Interface (JS name, Zig function name, arity)
        pub const static_methods = webidl.exposure.operations(implemented, .{
            .{ "fromRect", "call_static_fromRect", 0 },
            .{ "fromQuad", "call_static_fromQuad", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "fromRect",
            "fromQuad",
            "getBounds",
            "toJSON",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("DOMQuad", implemented, .{
            .{ "p1", "get_p1", null },
            .{ "p2", "get_p2", null },
            .{ "p3", "get_p3", null },
            .{ "p4", "get_p4", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("DOMQuad", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            p1: *runtime.Instance = undefined,
            p2: *runtime.Instance = undefined,
            p3: *runtime.Instance = undefined,
            p4: *runtime.Instance = undefined,
            cached_p1: ?*runtime.Instance = null,
            cached_p2: ?*runtime.Instance = null,
            cached_p3: ?*runtime.Instance = null,
            cached_p4: ?*runtime.Instance = null,
            _internal: ?*DOMQuadImpl.InternalState = null,
        },
    );

    /// WebIDL 3.7.7.1.1, the default toJSON steps: the attributes they read, in order -
    /// identifier, the interface whose getter runs, its getter. The binding runs them.
    pub const default_to_json = webidl.exposure.rows(.{
        .{ @import("interfaces").DOMQuad.implemented.get_p1, .{ "p1", @import("interfaces").DOMQuad, "get_p1" } },
        .{ @import("interfaces").DOMQuad.implemented.get_p2, .{ "p2", @import("interfaces").DOMQuad, "get_p2" } },
        .{ @import("interfaces").DOMQuad.implemented.get_p3, .{ "p3", @import("interfaces").DOMQuad, "get_p3" } },
        .{ @import("interfaces").DOMQuad.implemented.get_p4, .{ "p4", @import("interfaces").DOMQuad, "get_p4" } },
    });

    const delegates = .{
        .get_p1 = if (implemented.get_p1) &get_p1 else null,
        .get_p2 = if (implemented.get_p2) &get_p2 else null,
        .get_p3 = if (implemented.get_p3) &get_p3 else null,
        .get_p4 = if (implemented.get_p4) &get_p4 else null,

        .call_getBounds = if (implemented.call_getBounds) &call_getBounds else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("DOMQuad has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(DOMQuadImpl, "init") and @hasDecl(DOMQuadImpl, "initOwn")) @compileError("DOMQuadImpl defines both init and initOwn");
        if (comptime @hasDecl(DOMQuadImpl, "init")) return DOMQuadImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(DOMQuadImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try DOMQuadImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(DOMQuadImpl, "init")) return false;
        if (comptime @hasDecl(DOMQuadImpl, "construction_args")) {
            inline for (DOMQuadImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(DOMQuadImpl, "deinit") and @hasDecl(DOMQuadImpl, "deinitOwn")) @compileError("DOMQuadImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(DOMQuadImpl, "deinit")) return DOMQuadImpl.deinit(instance);
        if (comptime @hasDecl(DOMQuadImpl, "deinitOwn")) DOMQuadImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "DOMQuad")) {
            if (comptime @hasDecl(impls.DOMQuad, "installHooks")) impls.DOMQuad.installHooks();
        }
    }

    // HTML 2.7.1 serializable objects: DOMQuad is [Serializable].

    /// DOMQuad's serialization steps, given `value` and `serialized`: its impl's.
    pub fn serializationSteps(value: *runtime.Instance, serialized: *runtime.SerializationRecord) anyerror!void {
        return @import("impls").DOMQuad.serializationSteps(value, serialized);
    }

    /// DOMQuad's deserialization steps, given `serialized`, `value` and
    /// `target_realm`: its impl's.
    pub fn deserializationSteps(serialized: *runtime.DeserializationRecord, value: *runtime.Instance, target_realm: runtime.Context) anyerror!void {
        return @import("impls").DOMQuad.deserializationSteps(serialized, value, target_realm);
    }

    /// HTML StructuredDeserialize steps 22.3 and 24.4: a new instance of
    /// DOMQuad, created in `target_realm`, set up by its deserialization steps.
    /// Unwrapped: the engine wraps it in `target_realm`.
    fn deserializeNew(serialized: *runtime.DeserializationRecord, target_realm: runtime.Context) anyerror!*runtime.Instance {
        const value = try init(target_realm.allocator, target_realm);
        const generation = runtime.SlabAllocator.generationOf(value);
        errdefer value.releaseIfUnwrapped(generation);
        try deserializationSteps(serialized, value, target_realm);
        return value;
    }

    /// DOMQuad's serialization and deserialization steps, as an engine finds
    /// them by interface identifier; null while its impl defines none.
    pub const serializable_steps: ?runtime.SerializableSteps = if (has_serializable_steps) .{
        .serialize = &serializationSteps,
        .deserialize = &deserializeNew,
    } else null;

    const has_serializable_steps = blk: {
        const impls = @import("impls");
        if (!@hasDecl(impls, "DOMQuad")) break :blk false;
        break :blk @hasDecl(impls.DOMQuad, "serializationSteps") and @hasDecl(impls.DOMQuad, "deserializationSteps");
    };

    pub const constructor_required_arguments: usize = 0;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, p1: webidl.Opt(DOMPointInit), p2: webidl.Opt(DOMPointInit), p3: webidl.Opt(DOMPointInit), p4: webidl.Opt(DOMPointInit)) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("DOMQuadImpl declares no call_constructor: DOMQuad's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(DOMQuadImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try DOMQuadImpl.call_constructor(instance, p1, p2, p3, p4);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try DOMQuadImpl.call_constructor(ctx, p1, p2, p3, p4);
        }
    }

    /// Extended attributes: [SameObject]
    pub fn get_p1(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_p1) @compileError("DOMQuadImpl declares no get_p1: DOMQuad.p1 is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_p1) |cached| {
            return cached;
        }
        const value = try DOMQuadImpl.get_p1(instance);
        try @import("dom").same_object_cache.made(instance, value, "p1", .impl_keeps);
        state.own.cached_p1 = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_p2(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_p2) @compileError("DOMQuadImpl declares no get_p2: DOMQuad.p2 is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_p2) |cached| {
            return cached;
        }
        const value = try DOMQuadImpl.get_p2(instance);
        try @import("dom").same_object_cache.made(instance, value, "p2", .impl_keeps);
        state.own.cached_p2 = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_p3(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_p3) @compileError("DOMQuadImpl declares no get_p3: DOMQuad.p3 is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_p3) |cached| {
            return cached;
        }
        const value = try DOMQuadImpl.get_p3(instance);
        try @import("dom").same_object_cache.made(instance, value, "p3", .impl_keeps);
        state.own.cached_p3 = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_p4(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_p4) @compileError("DOMQuadImpl declares no get_p4: DOMQuad.p4 is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_p4) |cached| {
            return cached;
        }
        const value = try DOMQuadImpl.get_p4(instance);
        try @import("dom").same_object_cache.made(instance, value, "p4", .impl_keeps);
        state.own.cached_p4 = value;
        return value;
    }

    /// Extended attributes: [NewObject]
    pub fn call_getBounds(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_getBounds) @compileError("DOMQuadImpl declares no call_getBounds: DOMQuad.getBounds is not implemented");
        // [NewObject] - Caller owns the returned object
        return try DOMQuadImpl.call_getBounds(instance);
    }

    /// Extended attributes: [NewObject]
    pub fn call_static_fromRect(instance: *runtime.Instance, other: webidl.Opt(DOMRectInit)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_static_fromRect) @compileError("DOMQuadImpl declares no call_static_fromRect: DOMQuad.fromRect is not implemented");
        // [NewObject] - Caller owns the returned object

        return try DOMQuadImpl.call_static_fromRect(instance, other);
    }

    /// Extended attributes: [NewObject]
    pub fn call_static_fromQuad(instance: *runtime.Instance, other: webidl.Opt(DOMQuadInit)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_static_fromQuad) @compileError("DOMQuadImpl declares no call_static_fromQuad: DOMQuad.fromQuad is not implemented");
        // [NewObject] - Caller owns the returned object

        return try DOMQuadImpl.call_static_fromQuad(instance, other);
    }

    /// WebIDL [NewObject] operations: a new platform object per call, which
    /// the binding frees itself when it cannot wrap it.
    pub const new_object_operations = .{
        "call_getBounds",
        "call_static_fromRect",
        "call_static_fromQuad",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_p1 = @hasDecl(DOMQuadImpl, "get_p1"),
        .get_p2 = @hasDecl(DOMQuadImpl, "get_p2"),
        .get_p3 = @hasDecl(DOMQuadImpl, "get_p3"),
        .get_p4 = @hasDecl(DOMQuadImpl, "get_p4"),
        .call_getBounds = @hasDecl(DOMQuadImpl, "call_getBounds"),
        .call_toJSON = true,
        .call_static_fromRect = @hasDecl(DOMQuadImpl, "call_static_fromRect"),
        .call_static_fromQuad = @hasDecl(DOMQuadImpl, "call_static_fromQuad"),
        .call_constructor = @hasDecl(DOMQuadImpl, "call_constructor"),
    };
};
