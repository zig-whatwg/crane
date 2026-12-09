//! Generated from: geometry.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const DOMRectReadOnlyImpl = @import("impls").DOMRectReadOnly;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const DOMRectInit = @import("dictionaries").DOMRectInit;

pub const DOMRectReadOnly = struct {
    pub const Meta = struct {
        pub const name = "DOMRectReadOnly";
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
        pub const properties = webidl.exposure.attributes("DOMRectReadOnly", implemented, .{
            .{ "x", "get_x", null },
            .{ "y", "get_y", null },
            .{ "width", "get_width", null },
            .{ "height", "get_height", null },
            .{ "top", "get_top", null },
            .{ "right", "get_right", null },
            .{ "bottom", "get_bottom", null },
            .{ "left", "get_left", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "toJSON", "call_toJSON", 0 },
        });

        /// Static method binding hints for V8Interface (JS name, Zig function name, arity)
        pub const static_methods = webidl.exposure.operations(implemented, .{
            .{ "fromRect", "call_static_fromRect", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "fromRect",
            "toJSON",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("DOMRectReadOnly", implemented, .{
            .{ "x", "get_x", null },
            .{ "y", "get_y", null },
            .{ "width", "get_width", null },
            .{ "height", "get_height", null },
            .{ "top", "get_top", null },
            .{ "right", "get_right", null },
            .{ "bottom", "get_bottom", null },
            .{ "left", "get_left", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("DOMRectReadOnly", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            x: f64 = undefined,
            y: f64 = undefined,
            width: f64 = undefined,
            height: f64 = undefined,
            _internal: ?*DOMRectReadOnlyImpl.InternalState = null,
        },
    );

    /// WebIDL 3.7.7.1.1, the default toJSON steps: the attributes they read, in order -
    /// identifier, the interface whose getter runs, its getter. The binding runs them.
    pub const default_to_json = webidl.exposure.rows(.{
        .{ @import("interfaces").DOMRectReadOnly.implemented.get_x, .{ "x", @import("interfaces").DOMRectReadOnly, "get_x" } },
        .{ @import("interfaces").DOMRectReadOnly.implemented.get_y, .{ "y", @import("interfaces").DOMRectReadOnly, "get_y" } },
        .{ @import("interfaces").DOMRectReadOnly.implemented.get_width, .{ "width", @import("interfaces").DOMRectReadOnly, "get_width" } },
        .{ @import("interfaces").DOMRectReadOnly.implemented.get_height, .{ "height", @import("interfaces").DOMRectReadOnly, "get_height" } },
        .{ @import("interfaces").DOMRectReadOnly.implemented.get_top, .{ "top", @import("interfaces").DOMRectReadOnly, "get_top" } },
        .{ @import("interfaces").DOMRectReadOnly.implemented.get_right, .{ "right", @import("interfaces").DOMRectReadOnly, "get_right" } },
        .{ @import("interfaces").DOMRectReadOnly.implemented.get_bottom, .{ "bottom", @import("interfaces").DOMRectReadOnly, "get_bottom" } },
        .{ @import("interfaces").DOMRectReadOnly.implemented.get_left, .{ "left", @import("interfaces").DOMRectReadOnly, "get_left" } },
    });

    const delegates = .{
        .get_bottom = if (implemented.get_bottom) &get_bottom else null,
        .get_height = if (implemented.get_height) &get_height else null,
        .get_left = if (implemented.get_left) &get_left else null,
        .get_right = if (implemented.get_right) &get_right else null,
        .get_top = if (implemented.get_top) &get_top else null,
        .get_width = if (implemented.get_width) &get_width else null,
        .get_x = if (implemented.get_x) &get_x else null,
        .get_y = if (implemented.get_y) &get_y else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("DOMRectReadOnly has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(DOMRectReadOnlyImpl, "init") and @hasDecl(DOMRectReadOnlyImpl, "initOwn")) @compileError("DOMRectReadOnlyImpl defines both init and initOwn");
        if (comptime @hasDecl(DOMRectReadOnlyImpl, "init")) return DOMRectReadOnlyImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(DOMRectReadOnlyImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try DOMRectReadOnlyImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(DOMRectReadOnlyImpl, "init")) return false;
        if (comptime @hasDecl(DOMRectReadOnlyImpl, "construction_args")) {
            inline for (DOMRectReadOnlyImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(DOMRectReadOnlyImpl, "deinit") and @hasDecl(DOMRectReadOnlyImpl, "deinitOwn")) @compileError("DOMRectReadOnlyImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(DOMRectReadOnlyImpl, "deinit")) return DOMRectReadOnlyImpl.deinit(instance);
        if (comptime @hasDecl(DOMRectReadOnlyImpl, "deinitOwn")) DOMRectReadOnlyImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "DOMRectReadOnly")) {
            if (comptime @hasDecl(impls.DOMRectReadOnly, "installHooks")) impls.DOMRectReadOnly.installHooks();
        }
    }

    // HTML 2.7.1 serializable objects: DOMRectReadOnly is [Serializable].

    /// DOMRectReadOnly's serialization steps, given `value` and `serialized`: its impl's.
    pub fn serializationSteps(value: *runtime.Instance, serialized: *runtime.SerializationRecord) anyerror!void {
        return @import("impls").DOMRectReadOnly.serializationSteps(value, serialized);
    }

    /// DOMRectReadOnly's deserialization steps, given `serialized`, `value` and
    /// `target_realm`: its impl's.
    pub fn deserializationSteps(serialized: *runtime.DeserializationRecord, value: *runtime.Instance, target_realm: runtime.Context) anyerror!void {
        return @import("impls").DOMRectReadOnly.deserializationSteps(serialized, value, target_realm);
    }

    /// HTML StructuredDeserialize steps 22.3 and 24.4: a new instance of
    /// DOMRectReadOnly, created in `target_realm`, set up by its deserialization steps.
    /// Unwrapped: the engine wraps it in `target_realm`.
    fn deserializeNew(serialized: *runtime.DeserializationRecord, target_realm: runtime.Context) anyerror!*runtime.Instance {
        const value = try init(target_realm.allocator, target_realm);
        const generation = runtime.SlabAllocator.generationOf(value);
        errdefer value.releaseIfUnwrapped(generation);
        try deserializationSteps(serialized, value, target_realm);
        return value;
    }

    /// DOMRectReadOnly's serialization and deserialization steps, as an engine finds
    /// them by interface identifier; null while its impl defines none.
    pub const serializable_steps: ?runtime.SerializableSteps = if (has_serializable_steps) .{
        .serialize = &serializationSteps,
        .deserialize = &deserializeNew,
    } else null;

    const has_serializable_steps = blk: {
        const impls = @import("impls");
        if (!@hasDecl(impls, "DOMRectReadOnly")) break :blk false;
        break :blk @hasDecl(impls.DOMRectReadOnly, "serializationSteps") and @hasDecl(impls.DOMRectReadOnly, "deserializationSteps");
    };

    pub const constructor_required_arguments: usize = 0;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, x: webidl.Opt(f64), y: webidl.Opt(f64), width: webidl.Opt(f64), height: webidl.Opt(f64)) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("DOMRectReadOnlyImpl declares no call_constructor: DOMRectReadOnly's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(DOMRectReadOnlyImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try DOMRectReadOnlyImpl.call_constructor(instance, x, y, width, height);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try DOMRectReadOnlyImpl.call_constructor(ctx, x, y, width, height);
        }
    }

    pub fn get_x(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_x) @compileError("DOMRectReadOnlyImpl declares no get_x: DOMRectReadOnly.x is not implemented");
        return try DOMRectReadOnlyImpl.get_x(instance);
    }

    pub fn get_y(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_y) @compileError("DOMRectReadOnlyImpl declares no get_y: DOMRectReadOnly.y is not implemented");
        return try DOMRectReadOnlyImpl.get_y(instance);
    }

    pub fn get_width(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_width) @compileError("DOMRectReadOnlyImpl declares no get_width: DOMRectReadOnly.width is not implemented");
        return try DOMRectReadOnlyImpl.get_width(instance);
    }

    pub fn get_height(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_height) @compileError("DOMRectReadOnlyImpl declares no get_height: DOMRectReadOnly.height is not implemented");
        return try DOMRectReadOnlyImpl.get_height(instance);
    }

    pub fn get_top(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_top) @compileError("DOMRectReadOnlyImpl declares no get_top: DOMRectReadOnly.top is not implemented");
        return try DOMRectReadOnlyImpl.get_top(instance);
    }

    pub fn get_right(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_right) @compileError("DOMRectReadOnlyImpl declares no get_right: DOMRectReadOnly.right is not implemented");
        return try DOMRectReadOnlyImpl.get_right(instance);
    }

    pub fn get_bottom(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_bottom) @compileError("DOMRectReadOnlyImpl declares no get_bottom: DOMRectReadOnly.bottom is not implemented");
        return try DOMRectReadOnlyImpl.get_bottom(instance);
    }

    pub fn get_left(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_left) @compileError("DOMRectReadOnlyImpl declares no get_left: DOMRectReadOnly.left is not implemented");
        return try DOMRectReadOnlyImpl.get_left(instance);
    }

    /// Extended attributes: [NewObject]
    pub fn call_static_fromRect(instance: *runtime.Instance, other: webidl.Opt(DOMRectInit)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_static_fromRect) @compileError("DOMRectReadOnlyImpl declares no call_static_fromRect: DOMRectReadOnly.fromRect is not implemented");
        // [NewObject] - Caller owns the returned object

        return try DOMRectReadOnlyImpl.call_static_fromRect(instance, other);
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
        .get_x = @hasDecl(DOMRectReadOnlyImpl, "get_x"),
        .get_y = @hasDecl(DOMRectReadOnlyImpl, "get_y"),
        .get_width = @hasDecl(DOMRectReadOnlyImpl, "get_width"),
        .get_height = @hasDecl(DOMRectReadOnlyImpl, "get_height"),
        .get_top = @hasDecl(DOMRectReadOnlyImpl, "get_top"),
        .get_right = @hasDecl(DOMRectReadOnlyImpl, "get_right"),
        .get_bottom = @hasDecl(DOMRectReadOnlyImpl, "get_bottom"),
        .get_left = @hasDecl(DOMRectReadOnlyImpl, "get_left"),
        .call_toJSON = true,
        .call_static_fromRect = @hasDecl(DOMRectReadOnlyImpl, "call_static_fromRect"),
        .call_constructor = @hasDecl(DOMRectReadOnlyImpl, "call_constructor"),
    };
};
