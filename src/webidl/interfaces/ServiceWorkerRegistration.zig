//! Generated from: service-workers.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const ServiceWorkerRegistrationImpl = @import("impls").ServiceWorkerRegistration;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const EventTarget = @import("interfaces").EventTarget;
const PushManagerAttribute = @import("mixins").PushManagerAttribute;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const ContentIndex = @import("interfaces").ContentIndex;
const USVString = @import("typedefs").USVString;
const CookieStoreManager = @import("interfaces").CookieStoreManager;
const GetNotificationOptions = @import("dictionaries").GetNotificationOptions;
const PushManager = @import("interfaces").PushManager;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const EventListener = @import("interfaces").EventListener;
const EventHandler = @import("typedefs").EventHandler;
const SyncManager = @import("interfaces").SyncManager;
const ServiceWorker = @import("interfaces").ServiceWorker;
const PeriodicSyncManager = @import("interfaces").PeriodicSyncManager;
const ServiceWorkerUpdateViaCache = @import("enums").ServiceWorkerUpdateViaCache;
const NotificationOptions = @import("dictionaries").NotificationOptions;
const BackgroundFetchManager = @import("interfaces").BackgroundFetchManager;
const NavigationPreloadManager = @import("interfaces").NavigationPreloadManager;
const PaymentManager = @import("interfaces").PaymentManager;
const Observable = @import("interfaces").Observable;
const Event = @import("interfaces").Event;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const DOMString = @import("typedefs").DOMString;

pub const ServiceWorkerRegistration = struct {
    pub const Meta = struct {
        pub const name = "ServiceWorkerRegistration";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = EventTarget.State;
        pub const ParentInterface = EventTarget;
        pub const MixinTypes = &.{
            PushManagerAttribute,
        };
        pub const extended_attributes = .{
            .{ .name = "SecureContext" },
            .{ .name = "Exposed", .value = .{ .identifier_list = &.{ "Window", "Worker" } } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{
            .Window = true,
            .Worker = true,
        };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("ServiceWorkerRegistration", implemented, .{
            .{ "installing", "get_installing", null },
            .{ "waiting", "get_waiting", null },
            .{ "active", "get_active", null },
            .{ "navigationPreload", "get_navigationPreload", null },
            .{ "scope", "get_scope", null },
            .{ "updateViaCache", "get_updateViaCache", null },
            .{ "onupdatefound", "get_onupdatefound", "set_onupdatefound" },
            .{ "backgroundFetch", "get_backgroundFetch", null },
            .{ "sync", "get_sync", null },
            .{ "index", "get_index", null },
            .{ "cookies", "get_cookies", null },
            .{ "periodicSync", "get_periodicSync", null },
            .{ "paymentManager", "get_paymentManager", null },
            .{ "pushManager", "get_pushManager", null },
        });

        /// [SameObject] attributes whose child the owner keeps (in its State, its rare
        /// data or its impl): the binding ties the child's wrapper to the owner's.
        pub const same_object_attributes = .{
            "navigationPreload",
            "index",
            "cookies",
            "paymentManager",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "update", "call_update", 0 },
            .{ "unregister", "call_unregister", 0 },
            .{ "showNotification", "call_showNotification", 1 },
            .{ "getNotifications", "call_getNotifications", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "update",
            "unregister",
            "showNotification",
            "getNotifications",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "addEventListener",
            "removeEventListener",
            "dispatchEvent",
            "when",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("ServiceWorkerRegistration", implemented, .{
            .{ "installing", "get_installing", null },
            .{ "waiting", "get_waiting", null },
            .{ "active", "get_active", null },
            .{ "navigationPreload", "get_navigationPreload", null },
            .{ "scope", "get_scope", null },
            .{ "updateViaCache", "get_updateViaCache", null },
            .{ "onupdatefound", "get_onupdatefound", "set_onupdatefound" },
            .{ "backgroundFetch", "get_backgroundFetch", null },
            .{ "sync", "get_sync", null },
            .{ "index", "get_index", null },
            .{ "cookies", "get_cookies", null },
            .{ "periodicSync", "get_periodicSync", null },
            .{ "paymentManager", "get_paymentManager", null },
            .{ "pushManager", "get_pushManager", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("ServiceWorkerRegistration", implemented, .{});

        pub const has_constructor = false;

        /// [SecureContext] members - their own, their partial interface's or
        /// their mixin's: hidden in a realm that is not a secure context
        /// (WebIDL 3.3.13).
        pub const secure_context_members = .{
            "pushManager",
        };
        /// Member-level [Exposed] overrides; unlisted members inherit the interface.
        pub const exposed_members = .{
            .{ "cookies", .{ "ServiceWorker", "Window" } },
            .{ "periodicSync", .{ "Window", "Worker" } },
        };
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            cached_navigationPreload: ?*runtime.Instance = null,
            cached_index: ?*runtime.Instance = null,
            cached_cookies: ?*runtime.Instance = null,
            cached_paymentManager: ?*runtime.Instance = null,
            _internal: ?*ServiceWorkerRegistrationImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_active = if (implemented.get_active) &get_active else null,
        .get_backgroundFetch = if (implemented.get_backgroundFetch) &get_backgroundFetch else null,
        .get_cookies = if (implemented.get_cookies) &get_cookies else null,
        .get_index = if (implemented.get_index) &get_index else null,
        .get_installing = if (implemented.get_installing) &get_installing else null,
        .get_navigationPreload = if (implemented.get_navigationPreload) &get_navigationPreload else null,
        .get_onupdatefound = if (implemented.get_onupdatefound) &get_onupdatefound else null,
        .get_paymentManager = if (implemented.get_paymentManager) &get_paymentManager else null,
        .get_periodicSync = if (implemented.get_periodicSync) &get_periodicSync else null,
        .get_pushManager = if (implemented.get_pushManager) &get_pushManager else null,
        .get_scope = if (implemented.get_scope) &get_scope else null,
        .get_sync = if (implemented.get_sync) &get_sync else null,
        .get_updateViaCache = if (implemented.get_updateViaCache) &get_updateViaCache else null,
        .get_waiting = if (implemented.get_waiting) &get_waiting else null,

        .set_onupdatefound = if (implemented.set_onupdatefound) &set_onupdatefound else null,

        .call_getNotifications = if (implemented.call_getNotifications) &call_getNotifications else null,
        .call_showNotification = if (implemented.call_showNotification) &call_showNotification else null,
        .call_unregister = if (implemented.call_unregister) &call_unregister else null,
        .call_update = if (implemented.call_update) &call_update else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("ServiceWorkerRegistration has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(ServiceWorkerRegistrationImpl, "init") and @hasDecl(ServiceWorkerRegistrationImpl, "initOwn")) @compileError("ServiceWorkerRegistrationImpl defines both init and initOwn");
        if (comptime @hasDecl(ServiceWorkerRegistrationImpl, "init")) return ServiceWorkerRegistrationImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(ServiceWorkerRegistrationImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try ServiceWorkerRegistrationImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(ServiceWorkerRegistrationImpl, "init")) return false;
        if (comptime @hasDecl(ServiceWorkerRegistrationImpl, "construction_args")) {
            inline for (ServiceWorkerRegistrationImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(ServiceWorkerRegistrationImpl, "deinit") and @hasDecl(ServiceWorkerRegistrationImpl, "deinitOwn")) @compileError("ServiceWorkerRegistrationImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(ServiceWorkerRegistrationImpl, "deinit")) return ServiceWorkerRegistrationImpl.deinit(instance);
        if (comptime @hasDecl(ServiceWorkerRegistrationImpl, "deinitOwn")) ServiceWorkerRegistrationImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "ServiceWorkerRegistration")) {
            if (comptime @hasDecl(impls.ServiceWorkerRegistration, "installHooks")) impls.ServiceWorkerRegistration.installHooks();
        }
    }

    pub fn get_installing(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_installing) @compileError("ServiceWorkerRegistrationImpl declares no get_installing: ServiceWorkerRegistration.installing is not implemented");
        return try ServiceWorkerRegistrationImpl.get_installing(instance);
    }

    pub fn get_waiting(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_waiting) @compileError("ServiceWorkerRegistrationImpl declares no get_waiting: ServiceWorkerRegistration.waiting is not implemented");
        return try ServiceWorkerRegistrationImpl.get_waiting(instance);
    }

    pub fn get_active(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_active) @compileError("ServiceWorkerRegistrationImpl declares no get_active: ServiceWorkerRegistration.active is not implemented");
        return try ServiceWorkerRegistrationImpl.get_active(instance);
    }

    /// Extended attributes: [SameObject]
    pub fn get_navigationPreload(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_navigationPreload) @compileError("ServiceWorkerRegistrationImpl declares no get_navigationPreload: ServiceWorkerRegistration.navigationPreload is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_navigationPreload) |cached| {
            return cached;
        }
        const value = try ServiceWorkerRegistrationImpl.get_navigationPreload(instance);
        try @import("dom").same_object_cache.made(instance, value, "navigationPreload", .per_miss);
        state.own.cached_navigationPreload = value;
        return value;
    }

    pub fn get_scope(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_scope) @compileError("ServiceWorkerRegistrationImpl declares no get_scope: ServiceWorkerRegistration.scope is not implemented");
        return try ServiceWorkerRegistrationImpl.get_scope(instance);
    }

    pub fn get_updateViaCache(instance: *runtime.Instance) anyerror!ServiceWorkerUpdateViaCache {
        if (comptime !implemented.get_updateViaCache) @compileError("ServiceWorkerRegistrationImpl declares no get_updateViaCache: ServiceWorkerRegistration.updateViaCache is not implemented");
        return try ServiceWorkerRegistrationImpl.get_updateViaCache(instance);
    }

    const event_handlers = @import("dom").event_handlers;

    pub fn get_onupdatefound(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(ServiceWorkerRegistrationImpl, "get_onupdatefound")) return try ServiceWorkerRegistrationImpl.get_onupdatefound(instance);
        return event_handlers.value(EventHandler, instance, "onupdatefound");
    }

    pub fn set_onupdatefound(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(ServiceWorkerRegistrationImpl, "set_onupdatefound")) return try ServiceWorkerRegistrationImpl.set_onupdatefound(instance, value);
        try event_handlers.setValue(EventHandler, instance, "onupdatefound", value);
    }

    pub fn get_backgroundFetch(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_backgroundFetch) @compileError("ServiceWorkerRegistrationImpl declares no get_backgroundFetch: ServiceWorkerRegistration.backgroundFetch is not implemented");
        return try ServiceWorkerRegistrationImpl.get_backgroundFetch(instance);
    }

    pub fn get_sync(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_sync) @compileError("ServiceWorkerRegistrationImpl declares no get_sync: ServiceWorkerRegistration.sync is not implemented");
        return try ServiceWorkerRegistrationImpl.get_sync(instance);
    }

    /// Extended attributes: [SameObject]
    pub fn get_index(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_index) @compileError("ServiceWorkerRegistrationImpl declares no get_index: ServiceWorkerRegistration.index is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_index) |cached| {
            return cached;
        }
        const value = try ServiceWorkerRegistrationImpl.get_index(instance);
        try @import("dom").same_object_cache.made(instance, value, "index", .impl_keeps);
        state.own.cached_index = value;
        return value;
    }

    /// Extended attributes: [SameObject], [Exposed=(ServiceWorker,Window)]
    pub fn get_cookies(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_cookies) @compileError("ServiceWorkerRegistrationImpl declares no get_cookies: ServiceWorkerRegistration.cookies is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_cookies) |cached| {
            return cached;
        }
        const value = try ServiceWorkerRegistrationImpl.get_cookies(instance);
        try @import("dom").same_object_cache.made(instance, value, "cookies", .per_miss);
        state.own.cached_cookies = value;
        return value;
    }

    /// Extended attributes: [Exposed=(Window,Worker)]
    pub fn get_periodicSync(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_periodicSync) @compileError("ServiceWorkerRegistrationImpl declares no get_periodicSync: ServiceWorkerRegistration.periodicSync is not implemented");
        return try ServiceWorkerRegistrationImpl.get_periodicSync(instance);
    }

    /// Extended attributes: [SameObject]
    pub fn get_paymentManager(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_paymentManager) @compileError("ServiceWorkerRegistrationImpl declares no get_paymentManager: ServiceWorkerRegistration.paymentManager is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_paymentManager) |cached| {
            return cached;
        }
        const value = try ServiceWorkerRegistrationImpl.get_paymentManager(instance);
        try @import("dom").same_object_cache.made(instance, value, "paymentManager", .impl_keeps);
        state.own.cached_paymentManager = value;
        return value;
    }

    /// Extended attributes: [SecureContext]
    pub const get_pushManager = mixins.PushManagerAttribute.get_pushManager;

    /// Extended attributes: [NewObject]
    pub fn call_unregister(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_unregister) @compileError("ServiceWorkerRegistrationImpl declares no call_unregister: ServiceWorkerRegistration.unregister is not implemented");
        // [NewObject] - Caller owns the returned object
        return try ServiceWorkerRegistrationImpl.call_unregister(instance);
    }

    pub fn call_getNotifications(instance: *runtime.Instance, filter: webidl.Opt(GetNotificationOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getNotifications) @compileError("ServiceWorkerRegistrationImpl declares no call_getNotifications: ServiceWorkerRegistration.getNotifications is not implemented");

        return try ServiceWorkerRegistrationImpl.call_getNotifications(instance, filter);
    }

    /// Extended attributes: [NewObject]
    pub fn call_update(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_update) @compileError("ServiceWorkerRegistrationImpl declares no call_update: ServiceWorkerRegistration.update is not implemented");
        // [NewObject] - Caller owns the returned object
        return try ServiceWorkerRegistrationImpl.call_update(instance);
    }

    pub fn call_showNotification(instance: *runtime.Instance, title: runtime.DOMString, options: webidl.Opt(NotificationOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_showNotification) @compileError("ServiceWorkerRegistrationImpl declares no call_showNotification: ServiceWorkerRegistration.showNotification is not implemented");

        return try ServiceWorkerRegistrationImpl.call_showNotification(instance, title, options);
    }

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{"set_onupdatefound"};

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_unregister",
        "call_getNotifications",
        "call_update",
        "call_showNotification",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_installing = @hasDecl(ServiceWorkerRegistrationImpl, "get_installing"),
        .get_waiting = @hasDecl(ServiceWorkerRegistrationImpl, "get_waiting"),
        .get_active = @hasDecl(ServiceWorkerRegistrationImpl, "get_active"),
        .get_navigationPreload = @hasDecl(ServiceWorkerRegistrationImpl, "get_navigationPreload"),
        .get_scope = @hasDecl(ServiceWorkerRegistrationImpl, "get_scope"),
        .get_updateViaCache = @hasDecl(ServiceWorkerRegistrationImpl, "get_updateViaCache"),
        .get_onupdatefound = true,
        .set_onupdatefound = true,
        .get_backgroundFetch = false, // ServiceWorkerRegistrationImpl.get_backgroundFetch is a NotImplemented stub
        .get_sync = false, // ServiceWorkerRegistrationImpl.get_sync is a NotImplemented stub
        .get_index = false, // ServiceWorkerRegistrationImpl.get_index is a NotImplemented stub
        .get_cookies = @hasDecl(ServiceWorkerRegistrationImpl, "get_cookies"),
        .get_periodicSync = false, // ServiceWorkerRegistrationImpl.get_periodicSync is a NotImplemented stub
        .get_paymentManager = false, // ServiceWorkerRegistrationImpl.get_paymentManager is a NotImplemented stub
        .get_pushManager = mixins.PushManagerAttribute.implemented.get_pushManager,
        .call_unregister = @hasDecl(ServiceWorkerRegistrationImpl, "call_unregister"),
        .call_getNotifications = false, // ServiceWorkerRegistrationImpl.call_getNotifications is a NotImplemented stub
        .call_update = @hasDecl(ServiceWorkerRegistrationImpl, "call_update"),
        .call_showNotification = false, // ServiceWorkerRegistrationImpl.call_showNotification is a NotImplemented stub
    };
};
