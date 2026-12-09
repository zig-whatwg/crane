//! Generated from: streams.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const CountQueuingStrategyImpl = @import("impls").CountQueuingStrategy;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const Function = @import("callbacks").Function;
const QueuingStrategyInit = @import("dictionaries").QueuingStrategyInit;

pub const CountQueuingStrategy = struct {
    pub const Meta = struct {
        pub const name = "CountQueuingStrategy";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "*" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in_all_contexts = true;

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("CountQueuingStrategy", implemented, .{
            .{ "highWaterMark", "get_highWaterMark", null },
            .{ "size", "get_size", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("CountQueuingStrategy", implemented, .{
            .{ "highWaterMark", "get_highWaterMark", null },
            .{ "size", "get_size", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("CountQueuingStrategy", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*CountQueuingStrategyImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_highWaterMark = if (implemented.get_highWaterMark) &get_highWaterMark else null,
        .get_size = if (implemented.get_size) &get_size else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("CountQueuingStrategy has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(CountQueuingStrategyImpl, "init") and @hasDecl(CountQueuingStrategyImpl, "initOwn")) @compileError("CountQueuingStrategyImpl defines both init and initOwn");
        if (comptime @hasDecl(CountQueuingStrategyImpl, "init")) return CountQueuingStrategyImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(CountQueuingStrategyImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try CountQueuingStrategyImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(CountQueuingStrategyImpl, "init")) return false;
        if (comptime @hasDecl(CountQueuingStrategyImpl, "construction_args")) {
            inline for (CountQueuingStrategyImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(CountQueuingStrategyImpl, "deinit") and @hasDecl(CountQueuingStrategyImpl, "deinitOwn")) @compileError("CountQueuingStrategyImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(CountQueuingStrategyImpl, "deinit")) return CountQueuingStrategyImpl.deinit(instance);
        if (comptime @hasDecl(CountQueuingStrategyImpl, "deinitOwn")) CountQueuingStrategyImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "CountQueuingStrategy")) {
            if (comptime @hasDecl(impls.CountQueuingStrategy, "installHooks")) impls.CountQueuingStrategy.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 1;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, init_data: QueuingStrategyInit) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("CountQueuingStrategyImpl declares no call_constructor: CountQueuingStrategy's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(CountQueuingStrategyImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try CountQueuingStrategyImpl.call_constructor(instance, init_data);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try CountQueuingStrategyImpl.call_constructor(ctx, init_data);
        }
    }

    pub fn get_highWaterMark(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_highWaterMark) @compileError("CountQueuingStrategyImpl declares no get_highWaterMark: CountQueuingStrategy.highWaterMark is not implemented");
        return try CountQueuingStrategyImpl.get_highWaterMark(instance);
    }

    pub fn get_size(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_size) @compileError("CountQueuingStrategyImpl declares no get_size: CountQueuingStrategy.size is not implemented");
        return try CountQueuingStrategyImpl.get_size(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_highWaterMark = @hasDecl(CountQueuingStrategyImpl, "get_highWaterMark"),
        .get_size = @hasDecl(CountQueuingStrategyImpl, "get_size"),
        .call_constructor = @hasDecl(CountQueuingStrategyImpl, "call_constructor"),
    };
};
