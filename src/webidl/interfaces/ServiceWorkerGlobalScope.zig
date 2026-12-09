//! Generated from: service-workers.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const ServiceWorkerGlobalScopeImpl = @import("impls").ServiceWorkerGlobalScope;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const WorkerGlobalScope = @import("interfaces").WorkerGlobalScope;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const OnErrorEventHandler = @import("typedefs").OnErrorEventHandler;
const ByteString = @import("typedefs").ByteString;
const FontFaceSet = @import("interfaces").FontFaceSet;
const StructuredSerializeOptions = @import("dictionaries").StructuredSerializeOptions;
const WorkerNavigator = @import("interfaces").WorkerNavigator;
const ImageBitmapSource = @import("typedefs").ImageBitmapSource;
const TimerHandler = @import("typedefs").TimerHandler;
const USVString = @import("typedefs").USVString;
const Scheduler = @import("interfaces").Scheduler;
const Crypto = @import("interfaces").Crypto;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const EventListener = @import("interfaces").EventListener;
const ImageBitmapOptions = @import("dictionaries").ImageBitmapOptions;
const WorkerLocation = @import("interfaces").WorkerLocation;
const EventHandler = @import("typedefs").EventHandler;
const ImageBitmap = @import("interfaces").ImageBitmap;
const ServiceWorker = @import("interfaces").ServiceWorker;
const CookieStore = @import("interfaces").CookieStore;
const Clients = @import("interfaces").Clients;
const TrustedScriptURLOrUSVString = @import("typedefs").TrustedScriptURLOrUSVString;
const VoidFunction = @import("callbacks").VoidFunction;
const RequestInfo = @import("typedefs").RequestInfo;
const IDBFactory = @import("interfaces").IDBFactory;
const Performance = @import("interfaces").Performance;
const CacheStorage = @import("interfaces").CacheStorage;
const RequestInit = @import("dictionaries").RequestInit;
const TrustedTypePolicyFactory = @import("interfaces").TrustedTypePolicyFactory;
const Observable = @import("interfaces").Observable;
const ServiceWorkerRegistration = @import("interfaces").ServiceWorkerRegistration;
const Event = @import("interfaces").Event;
const Response = @import("interfaces").Response;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const DOMString = @import("typedefs").DOMString;

pub const ServiceWorkerGlobalScope = struct {
    pub const Meta = struct {
        pub const name = "ServiceWorkerGlobalScope";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = WorkerGlobalScope.State;
        pub const ParentInterface = WorkerGlobalScope;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Global", .value = .{ .identifier_list = &.{ "Worker", "ServiceWorker" } } },
            .{ .name = "Exposed", .value = .{ .identifier = "ServiceWorker" } },
            .{ .name = "SecureContext" },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .ServiceWorker = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("ServiceWorkerGlobalScope", implemented, .{
            .{ "clients", "get_clients", null },
            .{ "registration", "get_registration", null },
            .{ "serviceWorker", "get_serviceWorker", null },
            .{ "oninstall", "get_oninstall", "set_oninstall" },
            .{ "onactivate", "get_onactivate", "set_onactivate" },
            .{ "onfetch", "get_onfetch", "set_onfetch" },
            .{ "onmessage", "get_onmessage", "set_onmessage" },
            .{ "onmessageerror", "get_onmessageerror", "set_onmessageerror" },
            .{ "onbackgroundfetchsuccess", "get_onbackgroundfetchsuccess", "set_onbackgroundfetchsuccess" },
            .{ "onbackgroundfetchfail", "get_onbackgroundfetchfail", "set_onbackgroundfetchfail" },
            .{ "onbackgroundfetchabort", "get_onbackgroundfetchabort", "set_onbackgroundfetchabort" },
            .{ "onbackgroundfetchclick", "get_onbackgroundfetchclick", "set_onbackgroundfetchclick" },
            .{ "onsync", "get_onsync", "set_onsync" },
            .{ "oncontentdelete", "get_oncontentdelete", "set_oncontentdelete" },
            .{ "cookieStore", "get_cookieStore", null },
            .{ "oncookiechange", "get_oncookiechange", "set_oncookiechange" },
            .{ "onnotificationclick", "get_onnotificationclick", "set_onnotificationclick" },
            .{ "onnotificationclose", "get_onnotificationclose", "set_onnotificationclose" },
            .{ "onperiodicsync", "get_onperiodicsync", "set_onperiodicsync" },
            .{ "onpush", "get_onpush", "set_onpush" },
            .{ "onpushsubscriptionchange", "get_onpushsubscriptionchange", "set_onpushsubscriptionchange" },
            .{ "oncanmakepayment", "get_oncanmakepayment", "set_oncanmakepayment" },
            .{ "onpaymentrequest", "get_onpaymentrequest", "set_onpaymentrequest" },
        });

        /// [SameObject] attributes whose child the owner keeps (in its State, its rare
        /// data or its impl): the binding ties the child's wrapper to the owner's.
        pub const same_object_attributes = .{
            "clients",
            "registration",
            "serviceWorker",
            "cookieStore",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "skipWaiting", "call_skipWaiting", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "skipWaiting",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "addEventListener",
            "removeEventListener",
            "dispatchEvent",
            "when",
            "importScripts",
            "reportError",
            "btoa",
            "atob",
            "setTimeout",
            "clearTimeout",
            "setInterval",
            "clearInterval",
            "queueMicrotask",
            "createImageBitmap",
            "createImageBitmap",
            "structuredClone",
            "fetch",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("ServiceWorkerGlobalScope", implemented, .{
            .{ "clients", "get_clients", null },
            .{ "registration", "get_registration", null },
            .{ "serviceWorker", "get_serviceWorker", null },
            .{ "oninstall", "get_oninstall", "set_oninstall" },
            .{ "onactivate", "get_onactivate", "set_onactivate" },
            .{ "onfetch", "get_onfetch", "set_onfetch" },
            .{ "onmessage", "get_onmessage", "set_onmessage" },
            .{ "onmessageerror", "get_onmessageerror", "set_onmessageerror" },
            .{ "onbackgroundfetchsuccess", "get_onbackgroundfetchsuccess", "set_onbackgroundfetchsuccess" },
            .{ "onbackgroundfetchfail", "get_onbackgroundfetchfail", "set_onbackgroundfetchfail" },
            .{ "onbackgroundfetchabort", "get_onbackgroundfetchabort", "set_onbackgroundfetchabort" },
            .{ "onbackgroundfetchclick", "get_onbackgroundfetchclick", "set_onbackgroundfetchclick" },
            .{ "onsync", "get_onsync", "set_onsync" },
            .{ "oncontentdelete", "get_oncontentdelete", "set_oncontentdelete" },
            .{ "cookieStore", "get_cookieStore", null },
            .{ "oncookiechange", "get_oncookiechange", "set_oncookiechange" },
            .{ "onnotificationclick", "get_onnotificationclick", "set_onnotificationclick" },
            .{ "onnotificationclose", "get_onnotificationclose", "set_onnotificationclose" },
            .{ "onperiodicsync", "get_onperiodicsync", "set_onperiodicsync" },
            .{ "onpush", "get_onpush", "set_onpush" },
            .{ "onpushsubscriptionchange", "get_onpushsubscriptionchange", "set_onpushsubscriptionchange" },
            .{ "oncanmakepayment", "get_oncanmakepayment", "set_oncanmakepayment" },
            .{ "onpaymentrequest", "get_onpaymentrequest", "set_onpaymentrequest" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("ServiceWorkerGlobalScope", implemented, .{});

        pub const has_constructor = false;

        /// [SecureContext] members - their own, their partial interface's or
        /// their mixin's: hidden in a realm that is not a secure context
        /// (WebIDL 3.3.13).
        pub const secure_context_members = .{
            "onpush",
            "onpushsubscriptionchange",
        };
        /// Member-level [Exposed] overrides; unlisted members inherit the interface.
        pub const exposed_members = .{
            .{ "onpush", .{"ServiceWorker"} },
            .{ "onpushsubscriptionchange", .{"ServiceWorker"} },
        };
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            cached_clients: ?*runtime.Instance = null,
            cached_registration: ?*runtime.Instance = null,
            cached_serviceWorker: ?*runtime.Instance = null,
            cached_cookieStore: ?*runtime.Instance = null,
            _internal: ?*ServiceWorkerGlobalScopeImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_clients = if (implemented.get_clients) &get_clients else null,
        .get_cookieStore = if (implemented.get_cookieStore) &get_cookieStore else null,
        .get_onactivate = if (implemented.get_onactivate) &get_onactivate else null,
        .get_onbackgroundfetchabort = if (implemented.get_onbackgroundfetchabort) &get_onbackgroundfetchabort else null,
        .get_onbackgroundfetchclick = if (implemented.get_onbackgroundfetchclick) &get_onbackgroundfetchclick else null,
        .get_onbackgroundfetchfail = if (implemented.get_onbackgroundfetchfail) &get_onbackgroundfetchfail else null,
        .get_onbackgroundfetchsuccess = if (implemented.get_onbackgroundfetchsuccess) &get_onbackgroundfetchsuccess else null,
        .get_oncanmakepayment = if (implemented.get_oncanmakepayment) &get_oncanmakepayment else null,
        .get_oncontentdelete = if (implemented.get_oncontentdelete) &get_oncontentdelete else null,
        .get_oncookiechange = if (implemented.get_oncookiechange) &get_oncookiechange else null,
        .get_onfetch = if (implemented.get_onfetch) &get_onfetch else null,
        .get_oninstall = if (implemented.get_oninstall) &get_oninstall else null,
        .get_onmessage = if (implemented.get_onmessage) &get_onmessage else null,
        .get_onmessageerror = if (implemented.get_onmessageerror) &get_onmessageerror else null,
        .get_onnotificationclick = if (implemented.get_onnotificationclick) &get_onnotificationclick else null,
        .get_onnotificationclose = if (implemented.get_onnotificationclose) &get_onnotificationclose else null,
        .get_onpaymentrequest = if (implemented.get_onpaymentrequest) &get_onpaymentrequest else null,
        .get_onperiodicsync = if (implemented.get_onperiodicsync) &get_onperiodicsync else null,
        .get_onpush = if (implemented.get_onpush) &get_onpush else null,
        .get_onpushsubscriptionchange = if (implemented.get_onpushsubscriptionchange) &get_onpushsubscriptionchange else null,
        .get_onsync = if (implemented.get_onsync) &get_onsync else null,
        .get_registration = if (implemented.get_registration) &get_registration else null,
        .get_serviceWorker = if (implemented.get_serviceWorker) &get_serviceWorker else null,

        .set_onactivate = if (implemented.set_onactivate) &set_onactivate else null,
        .set_onbackgroundfetchabort = if (implemented.set_onbackgroundfetchabort) &set_onbackgroundfetchabort else null,
        .set_onbackgroundfetchclick = if (implemented.set_onbackgroundfetchclick) &set_onbackgroundfetchclick else null,
        .set_onbackgroundfetchfail = if (implemented.set_onbackgroundfetchfail) &set_onbackgroundfetchfail else null,
        .set_onbackgroundfetchsuccess = if (implemented.set_onbackgroundfetchsuccess) &set_onbackgroundfetchsuccess else null,
        .set_oncanmakepayment = if (implemented.set_oncanmakepayment) &set_oncanmakepayment else null,
        .set_oncontentdelete = if (implemented.set_oncontentdelete) &set_oncontentdelete else null,
        .set_oncookiechange = if (implemented.set_oncookiechange) &set_oncookiechange else null,
        .set_onfetch = if (implemented.set_onfetch) &set_onfetch else null,
        .set_oninstall = if (implemented.set_oninstall) &set_oninstall else null,
        .set_onmessage = if (implemented.set_onmessage) &set_onmessage else null,
        .set_onmessageerror = if (implemented.set_onmessageerror) &set_onmessageerror else null,
        .set_onnotificationclick = if (implemented.set_onnotificationclick) &set_onnotificationclick else null,
        .set_onnotificationclose = if (implemented.set_onnotificationclose) &set_onnotificationclose else null,
        .set_onpaymentrequest = if (implemented.set_onpaymentrequest) &set_onpaymentrequest else null,
        .set_onperiodicsync = if (implemented.set_onperiodicsync) &set_onperiodicsync else null,
        .set_onpush = if (implemented.set_onpush) &set_onpush else null,
        .set_onpushsubscriptionchange = if (implemented.set_onpushsubscriptionchange) &set_onpushsubscriptionchange else null,
        .set_onsync = if (implemented.set_onsync) &set_onsync else null,

        .call_skipWaiting = if (implemented.call_skipWaiting) &call_skipWaiting else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("ServiceWorkerGlobalScope has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(ServiceWorkerGlobalScopeImpl, "init") and @hasDecl(ServiceWorkerGlobalScopeImpl, "initOwn")) @compileError("ServiceWorkerGlobalScopeImpl defines both init and initOwn");
        if (comptime @hasDecl(ServiceWorkerGlobalScopeImpl, "init")) return ServiceWorkerGlobalScopeImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(ServiceWorkerGlobalScopeImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try ServiceWorkerGlobalScopeImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(ServiceWorkerGlobalScopeImpl, "init")) return false;
        if (comptime @hasDecl(ServiceWorkerGlobalScopeImpl, "construction_args")) {
            inline for (ServiceWorkerGlobalScopeImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(ServiceWorkerGlobalScopeImpl, "deinit") and @hasDecl(ServiceWorkerGlobalScopeImpl, "deinitOwn")) @compileError("ServiceWorkerGlobalScopeImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(ServiceWorkerGlobalScopeImpl, "deinit")) return ServiceWorkerGlobalScopeImpl.deinit(instance);
        if (comptime @hasDecl(ServiceWorkerGlobalScopeImpl, "deinitOwn")) ServiceWorkerGlobalScopeImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "ServiceWorkerGlobalScope")) {
            if (comptime @hasDecl(impls.ServiceWorkerGlobalScope, "installHooks")) impls.ServiceWorkerGlobalScope.installHooks();
        }
    }

    /// Extended attributes: [SameObject]
    pub fn get_clients(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_clients) @compileError("ServiceWorkerGlobalScopeImpl declares no get_clients: ServiceWorkerGlobalScope.clients is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_clients) |cached| {
            return cached;
        }
        const value = try ServiceWorkerGlobalScopeImpl.get_clients(instance);
        try @import("dom").same_object_cache.made(instance, value, "clients", .per_miss);
        state.own.cached_clients = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_registration(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_registration) @compileError("ServiceWorkerGlobalScopeImpl declares no get_registration: ServiceWorkerGlobalScope.registration is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_registration) |cached| {
            return cached;
        }
        const value = try ServiceWorkerGlobalScopeImpl.get_registration(instance);
        try @import("dom").same_object_cache.made(instance, value, "registration", .impl_keeps);
        state.own.cached_registration = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_serviceWorker(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_serviceWorker) @compileError("ServiceWorkerGlobalScopeImpl declares no get_serviceWorker: ServiceWorkerGlobalScope.serviceWorker is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_serviceWorker) |cached| {
            return cached;
        }
        const value = try ServiceWorkerGlobalScopeImpl.get_serviceWorker(instance);
        try @import("dom").same_object_cache.made(instance, value, "serviceWorker", .impl_keeps);
        state.own.cached_serviceWorker = value;
        return value;
    }

    const event_handlers = @import("dom").event_handlers;

    pub fn get_oninstall(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(ServiceWorkerGlobalScopeImpl, "get_oninstall")) return try ServiceWorkerGlobalScopeImpl.get_oninstall(instance);
        return event_handlers.value(EventHandler, instance, "oninstall");
    }

    pub fn set_oninstall(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(ServiceWorkerGlobalScopeImpl, "set_oninstall")) return try ServiceWorkerGlobalScopeImpl.set_oninstall(instance, value);
        try event_handlers.setValue(EventHandler, instance, "oninstall", value);
    }

    pub fn get_onactivate(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(ServiceWorkerGlobalScopeImpl, "get_onactivate")) return try ServiceWorkerGlobalScopeImpl.get_onactivate(instance);
        return event_handlers.value(EventHandler, instance, "onactivate");
    }

    pub fn set_onactivate(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(ServiceWorkerGlobalScopeImpl, "set_onactivate")) return try ServiceWorkerGlobalScopeImpl.set_onactivate(instance, value);
        try event_handlers.setValue(EventHandler, instance, "onactivate", value);
    }

    pub fn get_onfetch(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(ServiceWorkerGlobalScopeImpl, "get_onfetch")) return try ServiceWorkerGlobalScopeImpl.get_onfetch(instance);
        return event_handlers.value(EventHandler, instance, "onfetch");
    }

    pub fn set_onfetch(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(ServiceWorkerGlobalScopeImpl, "set_onfetch")) return try ServiceWorkerGlobalScopeImpl.set_onfetch(instance, value);
        try event_handlers.setValue(EventHandler, instance, "onfetch", value);
    }

    pub fn get_onmessage(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(ServiceWorkerGlobalScopeImpl, "get_onmessage")) return try ServiceWorkerGlobalScopeImpl.get_onmessage(instance);
        return event_handlers.value(EventHandler, instance, "onmessage");
    }

    pub fn set_onmessage(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(ServiceWorkerGlobalScopeImpl, "set_onmessage")) return try ServiceWorkerGlobalScopeImpl.set_onmessage(instance, value);
        try event_handlers.setValue(EventHandler, instance, "onmessage", value);
    }

    pub fn get_onmessageerror(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(ServiceWorkerGlobalScopeImpl, "get_onmessageerror")) return try ServiceWorkerGlobalScopeImpl.get_onmessageerror(instance);
        return event_handlers.value(EventHandler, instance, "onmessageerror");
    }

    pub fn set_onmessageerror(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(ServiceWorkerGlobalScopeImpl, "set_onmessageerror")) return try ServiceWorkerGlobalScopeImpl.set_onmessageerror(instance, value);
        try event_handlers.setValue(EventHandler, instance, "onmessageerror", value);
    }

    pub fn get_onbackgroundfetchsuccess(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(ServiceWorkerGlobalScopeImpl, "get_onbackgroundfetchsuccess")) return try ServiceWorkerGlobalScopeImpl.get_onbackgroundfetchsuccess(instance);
        return event_handlers.value(EventHandler, instance, "onbackgroundfetchsuccess");
    }

    pub fn set_onbackgroundfetchsuccess(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(ServiceWorkerGlobalScopeImpl, "set_onbackgroundfetchsuccess")) return try ServiceWorkerGlobalScopeImpl.set_onbackgroundfetchsuccess(instance, value);
        try event_handlers.setValue(EventHandler, instance, "onbackgroundfetchsuccess", value);
    }

    pub fn get_onbackgroundfetchfail(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(ServiceWorkerGlobalScopeImpl, "get_onbackgroundfetchfail")) return try ServiceWorkerGlobalScopeImpl.get_onbackgroundfetchfail(instance);
        return event_handlers.value(EventHandler, instance, "onbackgroundfetchfail");
    }

    pub fn set_onbackgroundfetchfail(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(ServiceWorkerGlobalScopeImpl, "set_onbackgroundfetchfail")) return try ServiceWorkerGlobalScopeImpl.set_onbackgroundfetchfail(instance, value);
        try event_handlers.setValue(EventHandler, instance, "onbackgroundfetchfail", value);
    }

    pub fn get_onbackgroundfetchabort(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(ServiceWorkerGlobalScopeImpl, "get_onbackgroundfetchabort")) return try ServiceWorkerGlobalScopeImpl.get_onbackgroundfetchabort(instance);
        return event_handlers.value(EventHandler, instance, "onbackgroundfetchabort");
    }

    pub fn set_onbackgroundfetchabort(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(ServiceWorkerGlobalScopeImpl, "set_onbackgroundfetchabort")) return try ServiceWorkerGlobalScopeImpl.set_onbackgroundfetchabort(instance, value);
        try event_handlers.setValue(EventHandler, instance, "onbackgroundfetchabort", value);
    }

    pub fn get_onbackgroundfetchclick(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(ServiceWorkerGlobalScopeImpl, "get_onbackgroundfetchclick")) return try ServiceWorkerGlobalScopeImpl.get_onbackgroundfetchclick(instance);
        return event_handlers.value(EventHandler, instance, "onbackgroundfetchclick");
    }

    pub fn set_onbackgroundfetchclick(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(ServiceWorkerGlobalScopeImpl, "set_onbackgroundfetchclick")) return try ServiceWorkerGlobalScopeImpl.set_onbackgroundfetchclick(instance, value);
        try event_handlers.setValue(EventHandler, instance, "onbackgroundfetchclick", value);
    }

    pub fn get_onsync(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(ServiceWorkerGlobalScopeImpl, "get_onsync")) return try ServiceWorkerGlobalScopeImpl.get_onsync(instance);
        return event_handlers.value(EventHandler, instance, "onsync");
    }

    pub fn set_onsync(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(ServiceWorkerGlobalScopeImpl, "set_onsync")) return try ServiceWorkerGlobalScopeImpl.set_onsync(instance, value);
        try event_handlers.setValue(EventHandler, instance, "onsync", value);
    }

    pub fn get_oncontentdelete(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(ServiceWorkerGlobalScopeImpl, "get_oncontentdelete")) return try ServiceWorkerGlobalScopeImpl.get_oncontentdelete(instance);
        return event_handlers.value(EventHandler, instance, "oncontentdelete");
    }

    pub fn set_oncontentdelete(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(ServiceWorkerGlobalScopeImpl, "set_oncontentdelete")) return try ServiceWorkerGlobalScopeImpl.set_oncontentdelete(instance, value);
        try event_handlers.setValue(EventHandler, instance, "oncontentdelete", value);
    }

    /// Extended attributes: [SameObject]
    pub fn get_cookieStore(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_cookieStore) @compileError("ServiceWorkerGlobalScopeImpl declares no get_cookieStore: ServiceWorkerGlobalScope.cookieStore is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_cookieStore) |cached| {
            return cached;
        }
        const value = try ServiceWorkerGlobalScopeImpl.get_cookieStore(instance);
        try @import("dom").same_object_cache.made(instance, value, "cookieStore", .per_miss);
        state.own.cached_cookieStore = value;
        return value;
    }

    pub fn get_oncookiechange(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(ServiceWorkerGlobalScopeImpl, "get_oncookiechange")) return try ServiceWorkerGlobalScopeImpl.get_oncookiechange(instance);
        return event_handlers.value(EventHandler, instance, "oncookiechange");
    }

    pub fn set_oncookiechange(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(ServiceWorkerGlobalScopeImpl, "set_oncookiechange")) return try ServiceWorkerGlobalScopeImpl.set_oncookiechange(instance, value);
        try event_handlers.setValue(EventHandler, instance, "oncookiechange", value);
    }

    pub fn get_onnotificationclick(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(ServiceWorkerGlobalScopeImpl, "get_onnotificationclick")) return try ServiceWorkerGlobalScopeImpl.get_onnotificationclick(instance);
        return event_handlers.value(EventHandler, instance, "onnotificationclick");
    }

    pub fn set_onnotificationclick(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(ServiceWorkerGlobalScopeImpl, "set_onnotificationclick")) return try ServiceWorkerGlobalScopeImpl.set_onnotificationclick(instance, value);
        try event_handlers.setValue(EventHandler, instance, "onnotificationclick", value);
    }

    pub fn get_onnotificationclose(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(ServiceWorkerGlobalScopeImpl, "get_onnotificationclose")) return try ServiceWorkerGlobalScopeImpl.get_onnotificationclose(instance);
        return event_handlers.value(EventHandler, instance, "onnotificationclose");
    }

    pub fn set_onnotificationclose(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(ServiceWorkerGlobalScopeImpl, "set_onnotificationclose")) return try ServiceWorkerGlobalScopeImpl.set_onnotificationclose(instance, value);
        try event_handlers.setValue(EventHandler, instance, "onnotificationclose", value);
    }

    pub fn get_onperiodicsync(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(ServiceWorkerGlobalScopeImpl, "get_onperiodicsync")) return try ServiceWorkerGlobalScopeImpl.get_onperiodicsync(instance);
        return event_handlers.value(EventHandler, instance, "onperiodicsync");
    }

    pub fn set_onperiodicsync(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(ServiceWorkerGlobalScopeImpl, "set_onperiodicsync")) return try ServiceWorkerGlobalScopeImpl.set_onperiodicsync(instance, value);
        try event_handlers.setValue(EventHandler, instance, "onperiodicsync", value);
    }

    /// Extended attributes: [Exposed=ServiceWorker], [SecureContext]
    pub fn get_onpush(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(ServiceWorkerGlobalScopeImpl, "get_onpush")) return try ServiceWorkerGlobalScopeImpl.get_onpush(instance);
        return event_handlers.value(EventHandler, instance, "onpush");
    }

    /// Extended attributes: [Exposed=ServiceWorker], [SecureContext]
    pub fn set_onpush(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(ServiceWorkerGlobalScopeImpl, "set_onpush")) return try ServiceWorkerGlobalScopeImpl.set_onpush(instance, value);
        try event_handlers.setValue(EventHandler, instance, "onpush", value);
    }

    /// Extended attributes: [Exposed=ServiceWorker], [SecureContext]
    pub fn get_onpushsubscriptionchange(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(ServiceWorkerGlobalScopeImpl, "get_onpushsubscriptionchange")) return try ServiceWorkerGlobalScopeImpl.get_onpushsubscriptionchange(instance);
        return event_handlers.value(EventHandler, instance, "onpushsubscriptionchange");
    }

    /// Extended attributes: [Exposed=ServiceWorker], [SecureContext]
    pub fn set_onpushsubscriptionchange(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(ServiceWorkerGlobalScopeImpl, "set_onpushsubscriptionchange")) return try ServiceWorkerGlobalScopeImpl.set_onpushsubscriptionchange(instance, value);
        try event_handlers.setValue(EventHandler, instance, "onpushsubscriptionchange", value);
    }

    pub fn get_oncanmakepayment(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(ServiceWorkerGlobalScopeImpl, "get_oncanmakepayment")) return try ServiceWorkerGlobalScopeImpl.get_oncanmakepayment(instance);
        return event_handlers.value(EventHandler, instance, "oncanmakepayment");
    }

    pub fn set_oncanmakepayment(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(ServiceWorkerGlobalScopeImpl, "set_oncanmakepayment")) return try ServiceWorkerGlobalScopeImpl.set_oncanmakepayment(instance, value);
        try event_handlers.setValue(EventHandler, instance, "oncanmakepayment", value);
    }

    pub fn get_onpaymentrequest(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(ServiceWorkerGlobalScopeImpl, "get_onpaymentrequest")) return try ServiceWorkerGlobalScopeImpl.get_onpaymentrequest(instance);
        return event_handlers.value(EventHandler, instance, "onpaymentrequest");
    }

    pub fn set_onpaymentrequest(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(ServiceWorkerGlobalScopeImpl, "set_onpaymentrequest")) return try ServiceWorkerGlobalScopeImpl.set_onpaymentrequest(instance, value);
        try event_handlers.setValue(EventHandler, instance, "onpaymentrequest", value);
    }

    /// Extended attributes: [NewObject]
    pub fn call_skipWaiting(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_skipWaiting) @compileError("ServiceWorkerGlobalScopeImpl declares no call_skipWaiting: ServiceWorkerGlobalScope.skipWaiting is not implemented");
        // [NewObject] - Caller owns the returned object
        return try ServiceWorkerGlobalScopeImpl.call_skipWaiting(instance);
    }

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{ "set_oninstall", "set_onactivate", "set_onfetch", "set_onmessage", "set_onmessageerror", "set_onbackgroundfetchsuccess", "set_onbackgroundfetchfail", "set_onbackgroundfetchabort", "set_onbackgroundfetchclick", "set_onsync", "set_oncontentdelete", "set_oncookiechange", "set_onnotificationclick", "set_onnotificationclose", "set_onperiodicsync", "set_onpush", "set_onpushsubscriptionchange", "set_oncanmakepayment", "set_onpaymentrequest" };

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_skipWaiting",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_clients = @hasDecl(ServiceWorkerGlobalScopeImpl, "get_clients"),
        .get_registration = @hasDecl(ServiceWorkerGlobalScopeImpl, "get_registration"),
        .get_serviceWorker = @hasDecl(ServiceWorkerGlobalScopeImpl, "get_serviceWorker"),
        .get_oninstall = true,
        .set_oninstall = true,
        .get_onactivate = true,
        .set_onactivate = true,
        .get_onfetch = true,
        .set_onfetch = true,
        .get_onmessage = true,
        .set_onmessage = true,
        .get_onmessageerror = true,
        .set_onmessageerror = true,
        .get_onbackgroundfetchsuccess = true,
        .set_onbackgroundfetchsuccess = true,
        .get_onbackgroundfetchfail = true,
        .set_onbackgroundfetchfail = true,
        .get_onbackgroundfetchabort = true,
        .set_onbackgroundfetchabort = true,
        .get_onbackgroundfetchclick = true,
        .set_onbackgroundfetchclick = true,
        .get_onsync = true,
        .set_onsync = true,
        .get_oncontentdelete = true,
        .set_oncontentdelete = true,
        .get_cookieStore = @hasDecl(ServiceWorkerGlobalScopeImpl, "get_cookieStore"),
        .get_oncookiechange = true,
        .set_oncookiechange = true,
        .get_onnotificationclick = true,
        .set_onnotificationclick = true,
        .get_onnotificationclose = true,
        .set_onnotificationclose = true,
        .get_onperiodicsync = true,
        .set_onperiodicsync = true,
        .get_onpush = true,
        .set_onpush = true,
        .get_onpushsubscriptionchange = true,
        .set_onpushsubscriptionchange = true,
        .get_oncanmakepayment = true,
        .set_oncanmakepayment = true,
        .get_onpaymentrequest = true,
        .set_onpaymentrequest = true,
        .call_skipWaiting = @hasDecl(ServiceWorkerGlobalScopeImpl, "call_skipWaiting"),
    };
};
