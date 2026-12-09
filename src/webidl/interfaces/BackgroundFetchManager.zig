//! Generated from: background-fetch.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const BackgroundFetchManagerImpl = @import("impls").BackgroundFetchManager;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const BackgroundFetchRegistration = @import("interfaces").BackgroundFetchRegistration;
const RequestInfoOrSequenceOfRequestInfo = @import("typedefs").RequestInfoOrSequenceOfRequestInfo;
const DOMString = @import("typedefs").DOMString;
const BackgroundFetchOptions = @import("dictionaries").BackgroundFetchOptions;

pub const BackgroundFetchManager = struct {
    pub const Meta = struct {
        pub const name = "BackgroundFetchManager";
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
        pub const properties = webidl.exposure.attributes("BackgroundFetchManager", implemented, .{});

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "fetch", "call_fetch", 2 },
            .{ "get", "call_get", 1 },
            .{ "getIds", "call_getIds", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "fetch",
            "get",
            "getIds",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("BackgroundFetchManager", implemented, .{});

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("BackgroundFetchManager", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*BackgroundFetchManagerImpl.InternalState = null,
        },
    );

    const delegates = .{
        .call_fetch = if (implemented.call_fetch) &call_fetch else null,
        .call_get = if (implemented.call_get) &call_get else null,
        .call_getIds = if (implemented.call_getIds) &call_getIds else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("BackgroundFetchManager has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(BackgroundFetchManagerImpl, "init") and @hasDecl(BackgroundFetchManagerImpl, "initOwn")) @compileError("BackgroundFetchManagerImpl defines both init and initOwn");
        if (comptime @hasDecl(BackgroundFetchManagerImpl, "init")) return BackgroundFetchManagerImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(BackgroundFetchManagerImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try BackgroundFetchManagerImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(BackgroundFetchManagerImpl, "init")) return false;
        if (comptime @hasDecl(BackgroundFetchManagerImpl, "construction_args")) {
            inline for (BackgroundFetchManagerImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(BackgroundFetchManagerImpl, "deinit") and @hasDecl(BackgroundFetchManagerImpl, "deinitOwn")) @compileError("BackgroundFetchManagerImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(BackgroundFetchManagerImpl, "deinit")) return BackgroundFetchManagerImpl.deinit(instance);
        if (comptime @hasDecl(BackgroundFetchManagerImpl, "deinitOwn")) BackgroundFetchManagerImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "BackgroundFetchManager")) {
            if (comptime @hasDecl(impls.BackgroundFetchManager, "installHooks")) impls.BackgroundFetchManager.installHooks();
        }
    }

    pub fn call_get(instance: *runtime.Instance, id: runtime.DOMString) anyerror!runtime.JSValue {
        if (comptime !implemented.call_get) @compileError("BackgroundFetchManagerImpl declares no call_get: BackgroundFetchManager.get is not implemented");

        return try BackgroundFetchManagerImpl.call_get(instance, id);
    }

    pub fn call_getIds(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getIds) @compileError("BackgroundFetchManagerImpl declares no call_getIds: BackgroundFetchManager.getIds is not implemented");
        return try BackgroundFetchManagerImpl.call_getIds(instance);
    }

    pub fn call_fetch(instance: *runtime.Instance, id: runtime.DOMString, requests: RequestInfoOrSequenceOfRequestInfo, options: webidl.Opt(BackgroundFetchOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_fetch) @compileError("BackgroundFetchManagerImpl declares no call_fetch: BackgroundFetchManager.fetch is not implemented");

        return try BackgroundFetchManagerImpl.call_fetch(instance, id, requests, options);
    }

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_get",
        "call_getIds",
        "call_fetch",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .call_get = false, // BackgroundFetchManagerImpl.call_get is a NotImplemented stub
        .call_getIds = false, // BackgroundFetchManagerImpl.call_getIds is a NotImplemented stub
        .call_fetch = false, // BackgroundFetchManagerImpl.call_fetch is a NotImplemented stub
    };
};
