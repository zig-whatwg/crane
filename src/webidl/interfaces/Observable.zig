//! Generated from: observable.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const ObservableImpl = @import("impls").Observable;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const Mapper = @import("callbacks").Mapper;
const Predicate = @import("callbacks").Predicate;
const VoidFunction = @import("callbacks").VoidFunction;
const Visitor = @import("callbacks").Visitor;
const ObserverUnion = @import("typedefs").ObserverUnion;
const SubscribeCallback = @import("callbacks").SubscribeCallback;
const CatchCallback = @import("callbacks").CatchCallback;
const ObservableInspectorUnion = @import("typedefs").ObservableInspectorUnion;
const SubscribeOptions = @import("dictionaries").SubscribeOptions;
const Reducer = @import("callbacks").Reducer;

pub const Observable = struct {
    pub const Meta = struct {
        pub const name = "Observable";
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
        pub const properties = webidl.exposure.attributes("Observable", implemented, .{});

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "subscribe", "call_subscribe", 0 },
            .{ "takeUntil", "call_takeUntil", 1 },
            .{ "map", "call_map", 1 },
            .{ "filter", "call_filter", 1 },
            .{ "take", "call_take", 1 },
            .{ "drop", "call_drop", 1 },
            .{ "flatMap", "call_flatMap", 1 },
            .{ "switchMap", "call_switchMap", 1 },
            .{ "inspect", "call_inspect", 0 },
            .{ "catch", "call_catch", 1 },
            .{ "finally", "call_finally", 1 },
            .{ "toArray", "call_toArray", 0 },
            .{ "forEach", "call_forEach", 1 },
            .{ "every", "call_every", 1 },
            .{ "first", "call_first", 0 },
            .{ "last", "call_last", 0 },
            .{ "find", "call_find", 1 },
            .{ "some", "call_some", 1 },
            .{ "reduce", "call_reduce", 1 },
        });

        /// Static method binding hints for V8Interface (JS name, Zig function name, arity)
        pub const static_methods = webidl.exposure.operations(implemented, .{
            .{ "from", "call_static_from", 1 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "subscribe",
            "from",
            "takeUntil",
            "map",
            "filter",
            "take",
            "drop",
            "flatMap",
            "switchMap",
            "inspect",
            "catch",
            "finally",
            "toArray",
            "forEach",
            "every",
            "first",
            "last",
            "find",
            "some",
            "reduce",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("Observable", implemented, .{});

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("Observable", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*ObservableImpl.InternalState = null,
        },
    );

    const delegates = .{
        .call_catch = if (implemented.call_catch) &call_catch else null,
        .call_drop = if (implemented.call_drop) &call_drop else null,
        .call_every = if (implemented.call_every) &call_every else null,
        .call_filter = if (implemented.call_filter) &call_filter else null,
        .call_finally = if (implemented.call_finally) &call_finally else null,
        .call_find = if (implemented.call_find) &call_find else null,
        .call_first = if (implemented.call_first) &call_first else null,
        .call_flatMap = if (implemented.call_flatMap) &call_flatMap else null,
        .call_forEach = if (implemented.call_forEach) &call_forEach else null,
        .call_inspect = if (implemented.call_inspect) &call_inspect else null,
        .call_last = if (implemented.call_last) &call_last else null,
        .call_map = if (implemented.call_map) &call_map else null,
        .call_reduce = if (implemented.call_reduce) &call_reduce else null,
        .call_some = if (implemented.call_some) &call_some else null,
        .call_subscribe = if (implemented.call_subscribe) &call_subscribe else null,
        .call_switchMap = if (implemented.call_switchMap) &call_switchMap else null,
        .call_take = if (implemented.call_take) &call_take else null,
        .call_takeUntil = if (implemented.call_takeUntil) &call_takeUntil else null,
        .call_toArray = if (implemented.call_toArray) &call_toArray else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("Observable has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(ObservableImpl, "init") and @hasDecl(ObservableImpl, "initOwn")) @compileError("ObservableImpl defines both init and initOwn");
        if (comptime @hasDecl(ObservableImpl, "init")) return ObservableImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(ObservableImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try ObservableImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(ObservableImpl, "init")) return false;
        if (comptime @hasDecl(ObservableImpl, "construction_args")) {
            inline for (ObservableImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(ObservableImpl, "deinit") and @hasDecl(ObservableImpl, "deinitOwn")) @compileError("ObservableImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(ObservableImpl, "deinit")) return ObservableImpl.deinit(instance);
        if (comptime @hasDecl(ObservableImpl, "deinitOwn")) ObservableImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "Observable")) {
            if (comptime @hasDecl(impls.Observable, "installHooks")) impls.Observable.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 1;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, callback: SubscribeCallback) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("ObservableImpl declares no call_constructor: Observable's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(ObservableImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try ObservableImpl.call_constructor(instance, callback);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try ObservableImpl.call_constructor(ctx, callback);
        }
    }

    pub fn call_toArray(instance: *runtime.Instance, options: webidl.Opt(SubscribeOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_toArray) @compileError("ObservableImpl declares no call_toArray: Observable.toArray is not implemented");

        return try ObservableImpl.call_toArray(instance, options);
    }

    pub fn call_filter(instance: *runtime.Instance, predicate: Predicate) anyerror!*runtime.Instance {
        if (comptime !implemented.call_filter) @compileError("ObservableImpl declares no call_filter: Observable.filter is not implemented");

        return try ObservableImpl.call_filter(instance, predicate);
    }

    pub fn call_drop(instance: *runtime.Instance, amount: u64) anyerror!*runtime.Instance {
        if (comptime !implemented.call_drop) @compileError("ObservableImpl declares no call_drop: Observable.drop is not implemented");

        return try ObservableImpl.call_drop(instance, amount);
    }

    pub fn call_catch(instance: *runtime.Instance, callback: CatchCallback) anyerror!*runtime.Instance {
        if (comptime !implemented.call_catch) @compileError("ObservableImpl declares no call_catch: Observable.catch is not implemented");

        return try ObservableImpl.call_catch(instance, callback);
    }

    pub fn call_forEach(instance: *runtime.Instance, callback: Visitor, options: webidl.Opt(SubscribeOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_forEach) @compileError("ObservableImpl declares no call_forEach: Observable.forEach is not implemented");

        return try ObservableImpl.call_forEach(instance, callback, options);
    }

    pub fn call_reduce(instance: *runtime.Instance, reducer: Reducer, initialValue: webidl.Opt(runtime.JSValue), options: webidl.Opt(SubscribeOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_reduce) @compileError("ObservableImpl declares no call_reduce: Observable.reduce is not implemented");

        return try ObservableImpl.call_reduce(instance, reducer, initialValue, options);
    }

    pub fn call_takeUntil(instance: *runtime.Instance, value: runtime.JSValue) anyerror!*runtime.Instance {
        if (comptime !implemented.call_takeUntil) @compileError("ObservableImpl declares no call_takeUntil: Observable.takeUntil is not implemented");

        return try ObservableImpl.call_takeUntil(instance, value);
    }

    pub fn call_map(instance: *runtime.Instance, mapper: Mapper) anyerror!*runtime.Instance {
        if (comptime !implemented.call_map) @compileError("ObservableImpl declares no call_map: Observable.map is not implemented");

        return try ObservableImpl.call_map(instance, mapper);
    }

    pub fn call_take(instance: *runtime.Instance, amount: u64) anyerror!*runtime.Instance {
        if (comptime !implemented.call_take) @compileError("ObservableImpl declares no call_take: Observable.take is not implemented");

        return try ObservableImpl.call_take(instance, amount);
    }

    pub fn call_last(instance: *runtime.Instance, options: webidl.Opt(SubscribeOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_last) @compileError("ObservableImpl declares no call_last: Observable.last is not implemented");

        return try ObservableImpl.call_last(instance, options);
    }

    pub fn call_every(instance: *runtime.Instance, predicate: Predicate, options: webidl.Opt(SubscribeOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_every) @compileError("ObservableImpl declares no call_every: Observable.every is not implemented");

        return try ObservableImpl.call_every(instance, predicate, options);
    }

    pub fn call_some(instance: *runtime.Instance, predicate: Predicate, options: webidl.Opt(SubscribeOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_some) @compileError("ObservableImpl declares no call_some: Observable.some is not implemented");

        return try ObservableImpl.call_some(instance, predicate, options);
    }

    pub fn call_find(instance: *runtime.Instance, predicate: Predicate, options: webidl.Opt(SubscribeOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_find) @compileError("ObservableImpl declares no call_find: Observable.find is not implemented");

        return try ObservableImpl.call_find(instance, predicate, options);
    }

    pub fn call_finally(instance: *runtime.Instance, callback: VoidFunction) anyerror!*runtime.Instance {
        if (comptime !implemented.call_finally) @compileError("ObservableImpl declares no call_finally: Observable.finally is not implemented");

        return try ObservableImpl.call_finally(instance, callback);
    }

    pub fn call_first(instance: *runtime.Instance, options: webidl.Opt(SubscribeOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_first) @compileError("ObservableImpl declares no call_first: Observable.first is not implemented");

        return try ObservableImpl.call_first(instance, options);
    }

    pub fn call_subscribe(instance: *runtime.Instance, observer: webidl.Opt(ObserverUnion), options: webidl.Opt(SubscribeOptions)) anyerror!void {
        if (comptime !implemented.call_subscribe) @compileError("ObservableImpl declares no call_subscribe: Observable.subscribe is not implemented");

        return try ObservableImpl.call_subscribe(instance, observer, options);
    }

    pub fn call_static_from(instance: *runtime.Instance, value: runtime.JSValue) anyerror!*runtime.Instance {
        if (comptime !implemented.call_static_from) @compileError("ObservableImpl declares no call_static_from: Observable.from is not implemented");

        return try ObservableImpl.call_static_from(instance, value);
    }

    pub fn call_switchMap(instance: *runtime.Instance, mapper: Mapper) anyerror!*runtime.Instance {
        if (comptime !implemented.call_switchMap) @compileError("ObservableImpl declares no call_switchMap: Observable.switchMap is not implemented");

        return try ObservableImpl.call_switchMap(instance, mapper);
    }

    pub fn call_inspect(instance: *runtime.Instance, inspectorUnion: webidl.Opt(ObservableInspectorUnion)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_inspect) @compileError("ObservableImpl declares no call_inspect: Observable.inspect is not implemented");

        return try ObservableImpl.call_inspect(instance, inspectorUnion);
    }

    pub fn call_flatMap(instance: *runtime.Instance, mapper: Mapper) anyerror!*runtime.Instance {
        if (comptime !implemented.call_flatMap) @compileError("ObservableImpl declares no call_flatMap: Observable.flatMap is not implemented");

        return try ObservableImpl.call_flatMap(instance, mapper);
    }

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_toArray",
        "call_forEach",
        "call_reduce",
        "call_last",
        "call_every",
        "call_some",
        "call_find",
        "call_first",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .call_toArray = false, // ObservableImpl.call_toArray is a NotImplemented stub
        .call_filter = false, // ObservableImpl.call_filter is a NotImplemented stub
        .call_drop = false, // ObservableImpl.call_drop is a NotImplemented stub
        .call_catch = false, // ObservableImpl.call_catch is a NotImplemented stub
        .call_forEach = false, // ObservableImpl.call_forEach is a NotImplemented stub
        .call_reduce = false, // ObservableImpl.call_reduce is a NotImplemented stub
        .call_takeUntil = false, // ObservableImpl.call_takeUntil is a NotImplemented stub
        .call_map = false, // ObservableImpl.call_map is a NotImplemented stub
        .call_take = false, // ObservableImpl.call_take is a NotImplemented stub
        .call_last = false, // ObservableImpl.call_last is a NotImplemented stub
        .call_every = false, // ObservableImpl.call_every is a NotImplemented stub
        .call_some = false, // ObservableImpl.call_some is a NotImplemented stub
        .call_find = false, // ObservableImpl.call_find is a NotImplemented stub
        .call_finally = false, // ObservableImpl.call_finally is a NotImplemented stub
        .call_first = false, // ObservableImpl.call_first is a NotImplemented stub
        .call_subscribe = false, // ObservableImpl.call_subscribe is a NotImplemented stub
        .call_static_from = false, // ObservableImpl.call_static_from is a NotImplemented stub
        .call_switchMap = false, // ObservableImpl.call_switchMap is a NotImplemented stub
        .call_inspect = false, // ObservableImpl.call_inspect is a NotImplemented stub
        .call_flatMap = false, // ObservableImpl.call_flatMap is a NotImplemented stub
        .call_constructor = @hasDecl(ObservableImpl, "call_constructor"),
    };
};
