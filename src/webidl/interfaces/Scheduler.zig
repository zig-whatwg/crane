//! Generated from: scheduling-apis.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const SchedulerImpl = @import("impls").Scheduler;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const SchedulerPostTaskCallback = @import("callbacks").SchedulerPostTaskCallback;
const SchedulerPostTaskOptions = @import("dictionaries").SchedulerPostTaskOptions;

pub const Scheduler = struct {
    pub const Meta = struct {
        pub const name = "Scheduler";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier_list = &.{ "Window", "Worker" } } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{
            .Window = true,
            .Worker = true,
        };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("Scheduler", implemented, .{});

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "postTask", "call_postTask", 1 },
            .{ "yield", "call_yield", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "postTask",
            "yield",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("Scheduler", implemented, .{});

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("Scheduler", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*SchedulerImpl.InternalState = null,
        },
    );

    const delegates = .{
        .call_postTask = if (implemented.call_postTask) &call_postTask else null,
        .call_yield = if (implemented.call_yield) &call_yield else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("Scheduler has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(SchedulerImpl, "init") and @hasDecl(SchedulerImpl, "initOwn")) @compileError("SchedulerImpl defines both init and initOwn");
        if (comptime @hasDecl(SchedulerImpl, "init")) return SchedulerImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(SchedulerImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try SchedulerImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(SchedulerImpl, "init")) return false;
        if (comptime @hasDecl(SchedulerImpl, "construction_args")) {
            inline for (SchedulerImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(SchedulerImpl, "deinit") and @hasDecl(SchedulerImpl, "deinitOwn")) @compileError("SchedulerImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(SchedulerImpl, "deinit")) return SchedulerImpl.deinit(instance);
        if (comptime @hasDecl(SchedulerImpl, "deinitOwn")) SchedulerImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "Scheduler")) {
            if (comptime @hasDecl(impls.Scheduler, "installHooks")) impls.Scheduler.installHooks();
        }
    }

    pub fn call_yield(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_yield) @compileError("SchedulerImpl declares no call_yield: Scheduler.yield is not implemented");
        return try SchedulerImpl.call_yield(instance);
    }

    pub fn call_postTask(instance: *runtime.Instance, callback: SchedulerPostTaskCallback, options: webidl.Opt(SchedulerPostTaskOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_postTask) @compileError("SchedulerImpl declares no call_postTask: Scheduler.postTask is not implemented");

        return try SchedulerImpl.call_postTask(instance, callback, options);
    }

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_yield",
        "call_postTask",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .call_yield = false, // SchedulerImpl.call_yield is a NotImplemented stub
        .call_postTask = false, // SchedulerImpl.call_postTask is a NotImplemented stub
    };
};
