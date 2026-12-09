//! Generated from: html.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const WorkerGlobalScopeImpl = @import("impls").WorkerGlobalScope;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const EventTarget = @import("interfaces").EventTarget;
const FontFaceSource = @import("mixins").FontFaceSource;
const WindowOrWorkerGlobalScope = @import("mixins").WindowOrWorkerGlobalScope;
const OnErrorEventHandler = @import("typedefs").OnErrorEventHandler;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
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
const TrustedScriptURLOrUSVString = @import("typedefs").TrustedScriptURLOrUSVString;
const VoidFunction = @import("callbacks").VoidFunction;
const RequestInfo = @import("typedefs").RequestInfo;
const IDBFactory = @import("interfaces").IDBFactory;
const Performance = @import("interfaces").Performance;
const CacheStorage = @import("interfaces").CacheStorage;
const RequestInit = @import("dictionaries").RequestInit;
const TrustedTypePolicyFactory = @import("interfaces").TrustedTypePolicyFactory;
const Observable = @import("interfaces").Observable;
const Event = @import("interfaces").Event;
const Response = @import("interfaces").Response;
const DOMString = @import("typedefs").DOMString;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;

pub const WorkerGlobalScope = struct {
    pub const Meta = struct {
        pub const name = "WorkerGlobalScope";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = EventTarget.State;
        pub const ParentInterface = EventTarget;
        pub const MixinTypes = &.{
            FontFaceSource,
            WindowOrWorkerGlobalScope,
        };
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Worker" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Worker = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("WorkerGlobalScope", implemented, .{
            .{ "self", "get_self", null },
            .{ "location", "get_location", null },
            .{ "navigator", "get_navigator", null },
            .{ "onerror", "get_onerror", "set_onerror" },
            .{ "onlanguagechange", "get_onlanguagechange", "set_onlanguagechange" },
            .{ "onoffline", "get_onoffline", "set_onoffline" },
            .{ "ononline", "get_ononline", "set_ononline" },
            .{ "onrejectionhandled", "get_onrejectionhandled", "set_onrejectionhandled" },
            .{ "onunhandledrejection", "get_onunhandledrejection", "set_onunhandledrejection" },
            .{ "fonts", "get_fonts", null },
            .{ "origin", "get_origin", "set_origin" },
            .{ "isSecureContext", "get_isSecureContext", null },
            .{ "crossOriginIsolated", "get_crossOriginIsolated", null },
            .{ "indexedDB", "get_indexedDB", null },
            .{ "performance", "get_performance", "set_performance" },
            .{ "scheduler", "get_scheduler", "set_scheduler" },
            .{ "caches", "get_caches", null },
            .{ "trustedTypes", "get_trustedTypes", null },
            .{ "crypto", "get_crypto", null },
        });

        /// [SameObject] attributes whose child the owner keeps (in its State, its rare
        /// data or its impl): the binding ties the child's wrapper to the owner's.
        pub const same_object_attributes = .{
            "indexedDB",
            "caches",
            "crypto",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "importScripts", "call_importScripts", 0 },
            .{ "reportError", "call_reportError", 1 },
            .{ "btoa", "call_btoa", 1 },
            .{ "atob", "call_atob", 1 },
            .{ "setTimeout", "call_setTimeout", 1 },
            .{ "clearTimeout", "call_clearTimeout", 0 },
            .{ "setInterval", "call_setInterval", 1 },
            .{ "clearInterval", "call_clearInterval", 0 },
            .{ "queueMicrotask", "call_queueMicrotask", 1 },
            .{ "createImageBitmap", "call_createImageBitmap", 1 },
            .{ "structuredClone", "call_structuredClone", 1 },
            .{ "fetch", "call_fetch", 1 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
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
            "structuredClone",
            "fetch",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "addEventListener",
            "removeEventListener",
            "dispatchEvent",
            "when",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("WorkerGlobalScope", implemented, .{
            .{ "self", "get_self", null },
            .{ "location", "get_location", null },
            .{ "navigator", "get_navigator", null },
            .{ "onerror", "get_onerror", "set_onerror" },
            .{ "onlanguagechange", "get_onlanguagechange", "set_onlanguagechange" },
            .{ "onoffline", "get_onoffline", "set_onoffline" },
            .{ "ononline", "get_ononline", "set_ononline" },
            .{ "onrejectionhandled", "get_onrejectionhandled", "set_onrejectionhandled" },
            .{ "onunhandledrejection", "get_onunhandledrejection", "set_onunhandledrejection" },
            .{ "fonts", "get_fonts", null },
            .{ "origin", "get_origin", "set_origin" },
            .{ "isSecureContext", "get_isSecureContext", null },
            .{ "crossOriginIsolated", "get_crossOriginIsolated", null },
            .{ "indexedDB", "get_indexedDB", null },
            .{ "performance", "get_performance", "set_performance" },
            .{ "scheduler", "get_scheduler", "set_scheduler" },
            .{ "caches", "get_caches", null },
            .{ "trustedTypes", "get_trustedTypes", null },
            .{ "crypto", "get_crypto", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("WorkerGlobalScope", implemented, .{});

        pub const has_constructor = false;

        /// [SecureContext] members - their own, their partial interface's or
        /// their mixin's: hidden in a realm that is not a secure context
        /// (WebIDL 3.3.13).
        pub const secure_context_members = .{
            "caches",
        };
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            cached_indexedDB: ?*runtime.Instance = null,
            cached_caches: ?*runtime.Instance = null,
            cached_crypto: ?*runtime.Instance = null,
            _internal: ?*WorkerGlobalScopeImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_caches = if (implemented.get_caches) &get_caches else null,
        .get_crossOriginIsolated = if (implemented.get_crossOriginIsolated) &get_crossOriginIsolated else null,
        .get_crypto = if (implemented.get_crypto) &get_crypto else null,
        .get_fonts = if (implemented.get_fonts) &get_fonts else null,
        .get_indexedDB = if (implemented.get_indexedDB) &get_indexedDB else null,
        .get_isSecureContext = if (implemented.get_isSecureContext) &get_isSecureContext else null,
        .get_location = if (implemented.get_location) &get_location else null,
        .get_navigator = if (implemented.get_navigator) &get_navigator else null,
        .get_onerror = if (implemented.get_onerror) &get_onerror else null,
        .get_onlanguagechange = if (implemented.get_onlanguagechange) &get_onlanguagechange else null,
        .get_onoffline = if (implemented.get_onoffline) &get_onoffline else null,
        .get_ononline = if (implemented.get_ononline) &get_ononline else null,
        .get_onrejectionhandled = if (implemented.get_onrejectionhandled) &get_onrejectionhandled else null,
        .get_onunhandledrejection = if (implemented.get_onunhandledrejection) &get_onunhandledrejection else null,
        .get_origin = if (implemented.get_origin) &get_origin else null,
        .get_performance = if (implemented.get_performance) &get_performance else null,
        .get_scheduler = if (implemented.get_scheduler) &get_scheduler else null,
        .get_self = if (implemented.get_self) &get_self else null,
        .get_trustedTypes = if (implemented.get_trustedTypes) &get_trustedTypes else null,

        .set_onerror = if (implemented.set_onerror) &set_onerror else null,
        .set_onlanguagechange = if (implemented.set_onlanguagechange) &set_onlanguagechange else null,
        .set_onoffline = if (implemented.set_onoffline) &set_onoffline else null,
        .set_ononline = if (implemented.set_ononline) &set_ononline else null,
        .set_onrejectionhandled = if (implemented.set_onrejectionhandled) &set_onrejectionhandled else null,
        .set_onunhandledrejection = if (implemented.set_onunhandledrejection) &set_onunhandledrejection else null,
        .set_origin = if (implemented.set_origin) &set_origin else null,
        .set_performance = if (implemented.set_performance) &set_performance else null,
        .set_scheduler = if (implemented.set_scheduler) &set_scheduler else null,

        .call_atob = if (implemented.call_atob) &call_atob else null,
        .call_btoa = if (implemented.call_btoa) &call_btoa else null,
        .call_clearInterval = if (implemented.call_clearInterval) &call_clearInterval else null,
        .call_clearTimeout = if (implemented.call_clearTimeout) &call_clearTimeout else null,
        .call_createImageBitmap = if (implemented.call_createImageBitmap) &call_createImageBitmap else null,
        .call_fetch = if (implemented.call_fetch) &call_fetch else null,
        .call_importScripts = if (implemented.call_importScripts) &call_importScripts else null,
        .call_queueMicrotask = if (implemented.call_queueMicrotask) &call_queueMicrotask else null,
        .call_reportError = if (implemented.call_reportError) &call_reportError else null,
        .call_setInterval = if (implemented.call_setInterval) &call_setInterval else null,
        .call_setTimeout = if (implemented.call_setTimeout) &call_setTimeout else null,
        .call_structuredClone = if (implemented.call_structuredClone) &call_structuredClone else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("WorkerGlobalScope has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(WorkerGlobalScopeImpl, "init") and @hasDecl(WorkerGlobalScopeImpl, "initOwn")) @compileError("WorkerGlobalScopeImpl defines both init and initOwn");
        if (comptime @hasDecl(WorkerGlobalScopeImpl, "init")) return WorkerGlobalScopeImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(WorkerGlobalScopeImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try WorkerGlobalScopeImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(WorkerGlobalScopeImpl, "init")) return false;
        if (comptime @hasDecl(WorkerGlobalScopeImpl, "construction_args")) {
            inline for (WorkerGlobalScopeImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(WorkerGlobalScopeImpl, "deinit") and @hasDecl(WorkerGlobalScopeImpl, "deinitOwn")) @compileError("WorkerGlobalScopeImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(WorkerGlobalScopeImpl, "deinit")) return WorkerGlobalScopeImpl.deinit(instance);
        if (comptime @hasDecl(WorkerGlobalScopeImpl, "deinitOwn")) WorkerGlobalScopeImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "WorkerGlobalScope")) {
            if (comptime @hasDecl(impls.WorkerGlobalScope, "installHooks")) impls.WorkerGlobalScope.installHooks();
        }
    }

    pub fn get_self(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_self) @compileError("WorkerGlobalScopeImpl declares no get_self: WorkerGlobalScope.self is not implemented");
        return try WorkerGlobalScopeImpl.get_self(instance);
    }

    pub fn get_location(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_location) @compileError("WorkerGlobalScopeImpl declares no get_location: WorkerGlobalScope.location is not implemented");
        return try WorkerGlobalScopeImpl.get_location(instance);
    }

    pub fn get_navigator(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_navigator) @compileError("WorkerGlobalScopeImpl declares no get_navigator: WorkerGlobalScope.navigator is not implemented");
        return try WorkerGlobalScopeImpl.get_navigator(instance);
    }

    const event_handlers = @import("dom").event_handlers;

    pub fn get_onerror(instance: *runtime.Instance) anyerror!OnErrorEventHandler {
        if (comptime @hasDecl(WorkerGlobalScopeImpl, "get_onerror")) return try WorkerGlobalScopeImpl.get_onerror(instance);
        return event_handlers.value(OnErrorEventHandler, instance, "onerror");
    }

    pub fn set_onerror(instance: *runtime.Instance, value: OnErrorEventHandler) anyerror!void {
        if (comptime @hasDecl(WorkerGlobalScopeImpl, "set_onerror")) return try WorkerGlobalScopeImpl.set_onerror(instance, value);
        try event_handlers.setValue(OnErrorEventHandler, instance, "onerror", value);
    }

    pub fn get_onlanguagechange(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(WorkerGlobalScopeImpl, "get_onlanguagechange")) return try WorkerGlobalScopeImpl.get_onlanguagechange(instance);
        return event_handlers.value(EventHandler, instance, "onlanguagechange");
    }

    pub fn set_onlanguagechange(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(WorkerGlobalScopeImpl, "set_onlanguagechange")) return try WorkerGlobalScopeImpl.set_onlanguagechange(instance, value);
        try event_handlers.setValue(EventHandler, instance, "onlanguagechange", value);
    }

    pub fn get_onoffline(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(WorkerGlobalScopeImpl, "get_onoffline")) return try WorkerGlobalScopeImpl.get_onoffline(instance);
        return event_handlers.value(EventHandler, instance, "onoffline");
    }

    pub fn set_onoffline(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(WorkerGlobalScopeImpl, "set_onoffline")) return try WorkerGlobalScopeImpl.set_onoffline(instance, value);
        try event_handlers.setValue(EventHandler, instance, "onoffline", value);
    }

    pub fn get_ononline(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(WorkerGlobalScopeImpl, "get_ononline")) return try WorkerGlobalScopeImpl.get_ononline(instance);
        return event_handlers.value(EventHandler, instance, "ononline");
    }

    pub fn set_ononline(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(WorkerGlobalScopeImpl, "set_ononline")) return try WorkerGlobalScopeImpl.set_ononline(instance, value);
        try event_handlers.setValue(EventHandler, instance, "ononline", value);
    }

    pub fn get_onrejectionhandled(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(WorkerGlobalScopeImpl, "get_onrejectionhandled")) return try WorkerGlobalScopeImpl.get_onrejectionhandled(instance);
        return event_handlers.value(EventHandler, instance, "onrejectionhandled");
    }

    pub fn set_onrejectionhandled(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(WorkerGlobalScopeImpl, "set_onrejectionhandled")) return try WorkerGlobalScopeImpl.set_onrejectionhandled(instance, value);
        try event_handlers.setValue(EventHandler, instance, "onrejectionhandled", value);
    }

    pub fn get_onunhandledrejection(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(WorkerGlobalScopeImpl, "get_onunhandledrejection")) return try WorkerGlobalScopeImpl.get_onunhandledrejection(instance);
        return event_handlers.value(EventHandler, instance, "onunhandledrejection");
    }

    pub fn set_onunhandledrejection(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(WorkerGlobalScopeImpl, "set_onunhandledrejection")) return try WorkerGlobalScopeImpl.set_onunhandledrejection(instance, value);
        try event_handlers.setValue(EventHandler, instance, "onunhandledrejection", value);
    }

    pub const get_fonts = mixins.FontFaceSource.get_fonts;

    /// Extended attributes: [Replaceable]
    pub const get_origin = mixins.WindowOrWorkerGlobalScope.get_origin;
    pub const set_origin = mixins.WindowOrWorkerGlobalScope.set_origin;

    pub const get_isSecureContext = mixins.WindowOrWorkerGlobalScope.get_isSecureContext;

    pub const get_crossOriginIsolated = mixins.WindowOrWorkerGlobalScope.get_crossOriginIsolated;

    /// Extended attributes: [SameObject]
    pub fn get_indexedDB(instance: *runtime.Instance) anyerror!*runtime.Instance {
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_indexedDB) |cached| {
            return cached;
        }
        const value = try mixins.WindowOrWorkerGlobalScope.get_indexedDB(instance);
        try @import("dom").same_object_cache.made(instance, value, "indexedDB", .impl_keeps);
        state.own.cached_indexedDB = value;
        return value;
    }

    /// Extended attributes: [Replaceable]
    pub const get_performance = mixins.WindowOrWorkerGlobalScope.get_performance;
    pub const set_performance = mixins.WindowOrWorkerGlobalScope.set_performance;

    /// Extended attributes: [Replaceable]
    pub const get_scheduler = mixins.WindowOrWorkerGlobalScope.get_scheduler;
    pub const set_scheduler = mixins.WindowOrWorkerGlobalScope.set_scheduler;

    /// Extended attributes: [SecureContext], [SameObject]
    pub fn get_caches(instance: *runtime.Instance) anyerror!*runtime.Instance {
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_caches) |cached| {
            return cached;
        }
        const value = try mixins.WindowOrWorkerGlobalScope.get_caches(instance);
        try @import("dom").same_object_cache.made(instance, value, "caches", .impl_keeps);
        state.own.cached_caches = value;
        return value;
    }

    pub const get_trustedTypes = mixins.WindowOrWorkerGlobalScope.get_trustedTypes;

    /// Extended attributes: [SameObject]
    pub fn get_crypto(instance: *runtime.Instance) anyerror!*runtime.Instance {
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_crypto) |cached| {
            return cached;
        }
        const value = try mixins.WindowOrWorkerGlobalScope.get_crypto(instance);
        try @import("dom").same_object_cache.made(instance, value, "crypto", .impl_keeps);
        state.own.cached_crypto = value;
        return value;
    }

    pub const call_setTimeout = mixins.WindowOrWorkerGlobalScope.call_setTimeout;

    pub const call_structuredClone = mixins.WindowOrWorkerGlobalScope.call_structuredClone;

    pub const call_atob = mixins.WindowOrWorkerGlobalScope.call_atob;

    pub const call_btoa = mixins.WindowOrWorkerGlobalScope.call_btoa;

    pub const call_reportError = mixins.WindowOrWorkerGlobalScope.call_reportError;

    pub const call_setInterval = mixins.WindowOrWorkerGlobalScope.call_setInterval;

    pub const call_queueMicrotask = mixins.WindowOrWorkerGlobalScope.call_queueMicrotask;

    pub const call_createImageBitmap = mixins.WindowOrWorkerGlobalScope.call_createImageBitmap;

    pub fn call_importScripts(instance: *runtime.Instance, urls: []const TrustedScriptURLOrUSVString) anyerror!void {
        if (comptime !implemented.call_importScripts) @compileError("WorkerGlobalScopeImpl declares no call_importScripts: WorkerGlobalScope.importScripts is not implemented");

        return try WorkerGlobalScopeImpl.call_importScripts(instance, urls);
    }

    pub const call_fetch = mixins.WindowOrWorkerGlobalScope.call_fetch;

    pub const call_clearInterval = mixins.WindowOrWorkerGlobalScope.call_clearInterval;

    pub const call_clearTimeout = mixins.WindowOrWorkerGlobalScope.call_clearTimeout;

    pub const call_createImageBitmap__1 = mixins.WindowOrWorkerGlobalScope.call_createImageBitmap__1;

    /// WebIDL overload sets: every overload of each overloaded operation,
    /// in IDL order, for the overload resolution algorithm
    /// (webidl.overload_resolution). The binding is installed for the first
    /// overload and forwards to the one the arguments select.
    pub const overloads = .{
        .{ "createImageBitmap", &[_]webidl.overload_resolution.Overload{
            .{ .function = "call_createImageBitmap", .args = &.{ .{ .kinds = &.{ (if (@hasDecl(@import("interfaces"), "HTMLImageElement")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").HTMLImageElement.State) } else .other), (if (@hasDecl(@import("interfaces"), "SVGImageElement")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").SVGImageElement.State) } else .other), (if (@hasDecl(@import("interfaces"), "HTMLVideoElement")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").HTMLVideoElement.State) } else .other), (if (@hasDecl(@import("interfaces"), "HTMLCanvasElement")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").HTMLCanvasElement.State) } else .other), (if (@hasDecl(@import("interfaces"), "ImageBitmap")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").ImageBitmap.State) } else .other), (if (@hasDecl(@import("interfaces"), "OffscreenCanvas")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").OffscreenCanvas.State) } else .other), (if (@hasDecl(@import("interfaces"), "VideoFrame")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").VideoFrame.State) } else .other), (if (@hasDecl(@import("interfaces"), "Blob")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").Blob.State) } else .other), (if (@hasDecl(@import("interfaces"), "ImageData")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").ImageData.State) } else .other) } }, .{ .kinds = &.{.dictionary}, .optionality = .optional } } },
            .{ .function = "call_createImageBitmap__1", .implemented = @hasDecl(@import("impls").WindowOrWorkerGlobalScope, "call_createImageBitmap__1"), .args = &.{ .{ .kinds = &.{ (if (@hasDecl(@import("interfaces"), "HTMLImageElement")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").HTMLImageElement.State) } else .other), (if (@hasDecl(@import("interfaces"), "SVGImageElement")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").SVGImageElement.State) } else .other), (if (@hasDecl(@import("interfaces"), "HTMLVideoElement")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").HTMLVideoElement.State) } else .other), (if (@hasDecl(@import("interfaces"), "HTMLCanvasElement")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").HTMLCanvasElement.State) } else .other), (if (@hasDecl(@import("interfaces"), "ImageBitmap")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").ImageBitmap.State) } else .other), (if (@hasDecl(@import("interfaces"), "OffscreenCanvas")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").OffscreenCanvas.State) } else .other), (if (@hasDecl(@import("interfaces"), "VideoFrame")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").VideoFrame.State) } else .other), (if (@hasDecl(@import("interfaces"), "Blob")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").Blob.State) } else .other), (if (@hasDecl(@import("interfaces"), "ImageData")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").ImageData.State) } else .other) } }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.dictionary}, .optionality = .optional } } },
        } },
    };

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{ "set_onerror", "set_onlanguagechange", "set_onoffline", "set_ononline", "set_onrejectionhandled", "set_onunhandledrejection" };

    /// WebIDL ByteString results: each byte becomes the code unit of its value.
    pub const byte_string_returns = .{
        "call_atob",
    };

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_createImageBitmap",
        "call_createImageBitmap__1",
        "call_fetch",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_self = @hasDecl(WorkerGlobalScopeImpl, "get_self"),
        .get_location = @hasDecl(WorkerGlobalScopeImpl, "get_location"),
        .get_navigator = @hasDecl(WorkerGlobalScopeImpl, "get_navigator"),
        .get_onerror = true,
        .set_onerror = true,
        .get_onlanguagechange = true,
        .set_onlanguagechange = true,
        .get_onoffline = true,
        .set_onoffline = true,
        .get_ononline = true,
        .set_ononline = true,
        .get_onrejectionhandled = true,
        .set_onrejectionhandled = true,
        .get_onunhandledrejection = true,
        .set_onunhandledrejection = true,
        .get_fonts = mixins.FontFaceSource.implemented.get_fonts,
        .get_origin = mixins.WindowOrWorkerGlobalScope.implemented.get_origin,
        .set_origin = mixins.WindowOrWorkerGlobalScope.implemented.set_origin,
        .get_isSecureContext = mixins.WindowOrWorkerGlobalScope.implemented.get_isSecureContext,
        .get_crossOriginIsolated = mixins.WindowOrWorkerGlobalScope.implemented.get_crossOriginIsolated,
        .get_indexedDB = mixins.WindowOrWorkerGlobalScope.implemented.get_indexedDB,
        .get_performance = mixins.WindowOrWorkerGlobalScope.implemented.get_performance,
        .set_performance = mixins.WindowOrWorkerGlobalScope.implemented.set_performance,
        .get_scheduler = mixins.WindowOrWorkerGlobalScope.implemented.get_scheduler,
        .set_scheduler = mixins.WindowOrWorkerGlobalScope.implemented.set_scheduler,
        .get_caches = mixins.WindowOrWorkerGlobalScope.implemented.get_caches,
        .get_trustedTypes = mixins.WindowOrWorkerGlobalScope.implemented.get_trustedTypes,
        .get_crypto = mixins.WindowOrWorkerGlobalScope.implemented.get_crypto,
        .call_setTimeout = mixins.WindowOrWorkerGlobalScope.implemented.call_setTimeout,
        .call_structuredClone = mixins.WindowOrWorkerGlobalScope.implemented.call_structuredClone,
        .call_atob = mixins.WindowOrWorkerGlobalScope.implemented.call_atob,
        .call_btoa = mixins.WindowOrWorkerGlobalScope.implemented.call_btoa,
        .call_reportError = mixins.WindowOrWorkerGlobalScope.implemented.call_reportError,
        .call_setInterval = mixins.WindowOrWorkerGlobalScope.implemented.call_setInterval,
        .call_queueMicrotask = mixins.WindowOrWorkerGlobalScope.implemented.call_queueMicrotask,
        .call_createImageBitmap = mixins.WindowOrWorkerGlobalScope.implemented.call_createImageBitmap,
        .call_importScripts = @hasDecl(WorkerGlobalScopeImpl, "call_importScripts"),
        .call_fetch = mixins.WindowOrWorkerGlobalScope.implemented.call_fetch,
        .call_clearInterval = mixins.WindowOrWorkerGlobalScope.implemented.call_clearInterval,
        .call_clearTimeout = mixins.WindowOrWorkerGlobalScope.implemented.call_clearTimeout,
    };
};
