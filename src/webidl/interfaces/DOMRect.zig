//! Generated from: geometry.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const DOMRectImpl = @import("impls").DOMRect;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const DOMRectReadOnly = @import("interfaces").DOMRectReadOnly;
const DOMRectInit = @import("dictionaries").DOMRectInit;

pub const DOMRect = struct {
    pub const Meta = struct {
        pub const name = "DOMRect";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = DOMRectReadOnly.State;
        pub const ParentInterface = DOMRectReadOnly;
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
        pub const properties = webidl.exposure.attributes("DOMRect", implemented, .{
            .{ "x", "get_x", "set_x" },
            .{ "y", "get_y", "set_y" },
            .{ "width", "get_width", "set_width" },
            .{ "height", "get_height", "set_height" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Static method binding hints for V8Interface (JS name, Zig function name, arity)
        pub const static_methods = webidl.exposure.operations(implemented, .{
            .{ "fromRect", "call_static_fromRect", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "fromRect",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "toJSON",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("DOMRect", implemented, .{
            .{ "x", "get_x", "set_x" },
            .{ "y", "get_y", "set_y" },
            .{ "width", "get_width", "set_width" },
            .{ "height", "get_height", "set_height" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("DOMRect", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*DOMRectImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_height = if (implemented.get_height) &get_height else null,
        .get_width = if (implemented.get_width) &get_width else null,
        .get_x = if (implemented.get_x) &get_x else null,
        .get_y = if (implemented.get_y) &get_y else null,

        .set_height = if (implemented.set_height) &set_height else null,
        .set_width = if (implemented.set_width) &set_width else null,
        .set_x = if (implemented.set_x) &set_x else null,
        .set_y = if (implemented.set_y) &set_y else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("DOMRect has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(DOMRectImpl, "init") and @hasDecl(DOMRectImpl, "initOwn")) @compileError("DOMRectImpl defines both init and initOwn");
        if (comptime @hasDecl(DOMRectImpl, "init")) return DOMRectImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(DOMRectImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try DOMRectImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(DOMRectImpl, "init")) return false;
        if (comptime @hasDecl(DOMRectImpl, "construction_args")) {
            inline for (DOMRectImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(DOMRectImpl, "deinit") and @hasDecl(DOMRectImpl, "deinitOwn")) @compileError("DOMRectImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(DOMRectImpl, "deinit")) return DOMRectImpl.deinit(instance);
        if (comptime @hasDecl(DOMRectImpl, "deinitOwn")) DOMRectImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "DOMRect")) {
            if (comptime @hasDecl(impls.DOMRect, "installHooks")) impls.DOMRect.installHooks();
        }
    }

    // HTML 2.7.1 serializable objects: DOMRect is [Serializable].

    /// DOMRect's serialization steps, given `value` and `serialized`: its impl's.
    pub fn serializationSteps(value: *runtime.Instance, serialized: *runtime.SerializationRecord) anyerror!void {
        return @import("impls").DOMRect.serializationSteps(value, serialized);
    }

    /// DOMRect's deserialization steps, given `serialized`, `value` and
    /// `target_realm`: its impl's.
    pub fn deserializationSteps(serialized: *runtime.DeserializationRecord, value: *runtime.Instance, target_realm: runtime.Context) anyerror!void {
        return @import("impls").DOMRect.deserializationSteps(serialized, value, target_realm);
    }

    /// HTML StructuredDeserialize steps 22.3 and 24.4: a new instance of
    /// DOMRect, created in `target_realm`, set up by its deserialization steps.
    /// Unwrapped: the engine wraps it in `target_realm`.
    fn deserializeNew(serialized: *runtime.DeserializationRecord, target_realm: runtime.Context) anyerror!*runtime.Instance {
        const value = try init(target_realm.allocator, target_realm);
        const generation = runtime.SlabAllocator.generationOf(value);
        errdefer value.releaseIfUnwrapped(generation);
        try deserializationSteps(serialized, value, target_realm);
        return value;
    }

    /// DOMRect's serialization and deserialization steps, as an engine finds
    /// them by interface identifier; null while its impl defines none.
    pub const serializable_steps: ?runtime.SerializableSteps = if (has_serializable_steps) .{
        .serialize = &serializationSteps,
        .deserialize = &deserializeNew,
    } else null;

    const has_serializable_steps = blk: {
        const impls = @import("impls");
        if (!@hasDecl(impls, "DOMRect")) break :blk false;
        break :blk @hasDecl(impls.DOMRect, "serializationSteps") and @hasDecl(impls.DOMRect, "deserializationSteps");
    };

    pub const constructor_required_arguments: usize = 0;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, x: webidl.Opt(f64), y: webidl.Opt(f64), width: webidl.Opt(f64), height: webidl.Opt(f64)) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("DOMRectImpl declares no call_constructor: DOMRect's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(DOMRectImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try DOMRectImpl.call_constructor(instance, x, y, width, height);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try DOMRectImpl.call_constructor(ctx, x, y, width, height);
        }
    }

    pub fn get_x(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_x) @compileError("DOMRectImpl declares no get_x: DOMRect.x is not implemented");
        return try DOMRectImpl.get_x(instance);
    }

    pub fn set_x(instance: *runtime.Instance, value: f64) anyerror!void {
        if (comptime !implemented.set_x) @compileError("DOMRectImpl declares no set_x: DOMRect.x is not implemented");
        try DOMRectImpl.set_x(instance, value);
    }

    pub fn get_y(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_y) @compileError("DOMRectImpl declares no get_y: DOMRect.y is not implemented");
        return try DOMRectImpl.get_y(instance);
    }

    pub fn set_y(instance: *runtime.Instance, value: f64) anyerror!void {
        if (comptime !implemented.set_y) @compileError("DOMRectImpl declares no set_y: DOMRect.y is not implemented");
        try DOMRectImpl.set_y(instance, value);
    }

    pub fn get_width(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_width) @compileError("DOMRectImpl declares no get_width: DOMRect.width is not implemented");
        return try DOMRectImpl.get_width(instance);
    }

    pub fn set_width(instance: *runtime.Instance, value: f64) anyerror!void {
        if (comptime !implemented.set_width) @compileError("DOMRectImpl declares no set_width: DOMRect.width is not implemented");
        try DOMRectImpl.set_width(instance, value);
    }

    pub fn get_height(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_height) @compileError("DOMRectImpl declares no get_height: DOMRect.height is not implemented");
        return try DOMRectImpl.get_height(instance);
    }

    pub fn set_height(instance: *runtime.Instance, value: f64) anyerror!void {
        if (comptime !implemented.set_height) @compileError("DOMRectImpl declares no set_height: DOMRect.height is not implemented");
        try DOMRectImpl.set_height(instance, value);
    }

    /// Extended attributes: [NewObject]
    pub fn call_static_fromRect(instance: *runtime.Instance, other: webidl.Opt(DOMRectInit)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_static_fromRect) @compileError("DOMRectImpl declares no call_static_fromRect: DOMRect.fromRect is not implemented");
        // [NewObject] - Caller owns the returned object

        return try DOMRectImpl.call_static_fromRect(instance, other);
    }

    /// WebIDL [NewObject] operations: a new platform object per call, which
    /// the binding frees itself when it cannot wrap it.
    pub const new_object_operations = .{
        "call_static_fromRect",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_x = @hasDecl(DOMRectImpl, "get_x"),
        .set_x = @hasDecl(DOMRectImpl, "set_x"),
        .get_y = @hasDecl(DOMRectImpl, "get_y"),
        .set_y = @hasDecl(DOMRectImpl, "set_y"),
        .get_width = @hasDecl(DOMRectImpl, "get_width"),
        .set_width = @hasDecl(DOMRectImpl, "set_width"),
        .get_height = @hasDecl(DOMRectImpl, "get_height"),
        .set_height = @hasDecl(DOMRectImpl, "set_height"),
        .call_static_fromRect = @hasDecl(DOMRectImpl, "call_static_fromRect"),
        .call_constructor = @hasDecl(DOMRectImpl, "call_constructor"),
    };
};
