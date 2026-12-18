//! Generated from: cookiestore.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const CookieStoreManagerImpl = @import("impls").CookieStoreManager;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const CookieStoreGetOptions = @import("dictionaries").CookieStoreGetOptions;

pub const CookieStoreManager = struct {
    pub const Meta = struct {
        pub const name = "CookieStoreManager";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier_list = &.{ "ServiceWorker", "Window" } } },
            .{ .name = "SecureContext" },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{
            .ServiceWorker = true,
            .Window = true,
        };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("CookieStoreManager", implemented, .{});

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "subscribe", "call_subscribe", 1 },
            .{ "getSubscriptions", "call_getSubscriptions", 0 },
            .{ "unsubscribe", "call_unsubscribe", 1 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "subscribe",
            "getSubscriptions",
            "unsubscribe",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("CookieStoreManager", implemented, .{});

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("CookieStoreManager", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*CookieStoreManagerImpl.InternalState = null,
        },
    );

    const delegates = .{
        .call_getSubscriptions = if (implemented.call_getSubscriptions) &call_getSubscriptions else null,
        .call_subscribe = if (implemented.call_subscribe) &call_subscribe else null,
        .call_unsubscribe = if (implemented.call_unsubscribe) &call_unsubscribe else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("CookieStoreManager has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(CookieStoreManagerImpl, "init") and @hasDecl(CookieStoreManagerImpl, "initOwn")) @compileError("CookieStoreManagerImpl defines both init and initOwn");
        if (comptime @hasDecl(CookieStoreManagerImpl, "init")) return CookieStoreManagerImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(CookieStoreManagerImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try CookieStoreManagerImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(CookieStoreManagerImpl, "init")) return false;
        if (comptime @hasDecl(CookieStoreManagerImpl, "construction_args")) {
            inline for (CookieStoreManagerImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(CookieStoreManagerImpl, "deinit") and @hasDecl(CookieStoreManagerImpl, "deinitOwn")) @compileError("CookieStoreManagerImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(CookieStoreManagerImpl, "deinit")) return CookieStoreManagerImpl.deinit(instance);
        if (comptime @hasDecl(CookieStoreManagerImpl, "deinitOwn")) CookieStoreManagerImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "CookieStoreManager")) {
            if (comptime @hasDecl(impls.CookieStoreManager, "installHooks")) impls.CookieStoreManager.installHooks();
        }
    }

    pub fn call_subscribe(instance: *runtime.Instance, subscriptions: []const CookieStoreGetOptions) anyerror!runtime.JSValue {
        if (comptime !implemented.call_subscribe) @compileError("CookieStoreManagerImpl declares no call_subscribe: CookieStoreManager.subscribe is not implemented");

        return try CookieStoreManagerImpl.call_subscribe(instance, subscriptions);
    }

    pub fn call_unsubscribe(instance: *runtime.Instance, subscriptions: []const CookieStoreGetOptions) anyerror!runtime.JSValue {
        if (comptime !implemented.call_unsubscribe) @compileError("CookieStoreManagerImpl declares no call_unsubscribe: CookieStoreManager.unsubscribe is not implemented");

        return try CookieStoreManagerImpl.call_unsubscribe(instance, subscriptions);
    }

    pub fn call_getSubscriptions(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getSubscriptions) @compileError("CookieStoreManagerImpl declares no call_getSubscriptions: CookieStoreManager.getSubscriptions is not implemented");
        return try CookieStoreManagerImpl.call_getSubscriptions(instance);
    }

    /// WebIDL sequence arguments: the slice parameters that are one sequence
    /// argument, converted in their place, never a variadic (bit i = argument i).
    pub const sequence_arguments = .{
        .{ "call_subscribe", 0b1 },
        .{ "call_unsubscribe", 0b1 },
    };

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_subscribe",
        "call_unsubscribe",
        "call_getSubscriptions",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .call_subscribe = @hasDecl(CookieStoreManagerImpl, "call_subscribe"),
        .call_unsubscribe = @hasDecl(CookieStoreManagerImpl, "call_unsubscribe"),
        .call_getSubscriptions = @hasDecl(CookieStoreManagerImpl, "call_getSubscriptions"),
    };
};
