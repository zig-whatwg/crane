//! Generated from: html.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const WindowOrWorkerGlobalScopeImpl = @import("impls").WindowOrWorkerGlobalScope;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const ByteString = @import("typedefs").ByteString;
const RequestInfo = @import("typedefs").RequestInfo;
const Performance = @import("interfaces").Performance;
const VoidFunction = @import("callbacks").VoidFunction;
const StructuredSerializeOptions = @import("dictionaries").StructuredSerializeOptions;
const IDBFactory = @import("interfaces").IDBFactory;
const ImageBitmapSource = @import("typedefs").ImageBitmapSource;
const RequestInit = @import("dictionaries").RequestInit;
const TimerHandler = @import("typedefs").TimerHandler;
const USVString = @import("typedefs").USVString;
const CacheStorage = @import("interfaces").CacheStorage;
const TrustedTypePolicyFactory = @import("interfaces").TrustedTypePolicyFactory;
const Scheduler = @import("interfaces").Scheduler;
const Crypto = @import("interfaces").Crypto;
const ImageBitmapOptions = @import("dictionaries").ImageBitmapOptions;
const Response = @import("interfaces").Response;
const DOMString = @import("typedefs").DOMString;
const ImageBitmap = @import("interfaces").ImageBitmap;

pub const WindowOrWorkerGlobalScope = struct {
    pub const Meta = struct {
        pub const name = "WindowOrWorkerGlobalScope";
        pub const is_mixin = true;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{};

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("WindowOrWorkerGlobalScope", implemented, .{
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

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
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
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("WindowOrWorkerGlobalScope", implemented, .{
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
        pub const lazy_properties = webidl.exposure.attributes("WindowOrWorkerGlobalScope", implemented, .{});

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
            _internal: ?*WindowOrWorkerGlobalScopeImpl.InternalState = null,
        },
    );

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "WindowOrWorkerGlobalScope")) {
            if (comptime @hasDecl(impls.WindowOrWorkerGlobalScope, "installHooks")) impls.WindowOrWorkerGlobalScope.installHooks();
        }
    }

    /// Extended attributes: [Replaceable]
    pub fn get_origin(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_origin) @compileError("WindowOrWorkerGlobalScopeImpl declares no get_origin: WindowOrWorkerGlobalScope.origin is not implemented");
        return try WindowOrWorkerGlobalScopeImpl.get_origin(instance);
    }

    /// Extended attributes: [Replaceable]
    pub fn set_origin(instance: *runtime.Instance, value: runtime.JSValue) anyerror!void {
        // [Replaceable] - Create own property on the object using [[DefineOwnProperty]]
        // Per WebIDL spec: PropertyDescriptor{[[Value]]: V, [[Writable]]: true,
        //                                     [[Enumerable]]: true, [[Configurable]]: true}
        try runtime.defineOwnProperty(instance, "origin", value);
    }

    pub fn get_isSecureContext(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_isSecureContext) @compileError("WindowOrWorkerGlobalScopeImpl declares no get_isSecureContext: WindowOrWorkerGlobalScope.isSecureContext is not implemented");
        return try WindowOrWorkerGlobalScopeImpl.get_isSecureContext(instance);
    }

    pub fn get_crossOriginIsolated(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_crossOriginIsolated) @compileError("WindowOrWorkerGlobalScopeImpl declares no get_crossOriginIsolated: WindowOrWorkerGlobalScope.crossOriginIsolated is not implemented");
        return try WindowOrWorkerGlobalScopeImpl.get_crossOriginIsolated(instance);
    }

    /// Extended attributes: [SameObject]
    pub fn get_indexedDB(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_indexedDB) @compileError("WindowOrWorkerGlobalScopeImpl declares no get_indexedDB: WindowOrWorkerGlobalScope.indexedDB is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_indexedDB) |cached| {
            return cached;
        }
        const value = try WindowOrWorkerGlobalScopeImpl.get_indexedDB(instance);
        try @import("dom").same_object_cache.made(instance, value, "indexedDB", .impl_keeps);
        state.own.cached_indexedDB = value;
        return value;
    }

    /// Extended attributes: [Replaceable]
    pub fn get_performance(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_performance) @compileError("WindowOrWorkerGlobalScopeImpl declares no get_performance: WindowOrWorkerGlobalScope.performance is not implemented");
        return try WindowOrWorkerGlobalScopeImpl.get_performance(instance);
    }

    /// Extended attributes: [Replaceable]
    pub fn set_performance(instance: *runtime.Instance, value: runtime.JSValue) anyerror!void {
        // [Replaceable] - Create own property on the object using [[DefineOwnProperty]]
        // Per WebIDL spec: PropertyDescriptor{[[Value]]: V, [[Writable]]: true,
        //                                     [[Enumerable]]: true, [[Configurable]]: true}
        try runtime.defineOwnProperty(instance, "performance", value);
    }

    /// Extended attributes: [Replaceable]
    pub fn get_scheduler(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_scheduler) @compileError("WindowOrWorkerGlobalScopeImpl declares no get_scheduler: WindowOrWorkerGlobalScope.scheduler is not implemented");
        return try WindowOrWorkerGlobalScopeImpl.get_scheduler(instance);
    }

    /// Extended attributes: [Replaceable]
    pub fn set_scheduler(instance: *runtime.Instance, value: runtime.JSValue) anyerror!void {
        // [Replaceable] - Create own property on the object using [[DefineOwnProperty]]
        // Per WebIDL spec: PropertyDescriptor{[[Value]]: V, [[Writable]]: true,
        //                                     [[Enumerable]]: true, [[Configurable]]: true}
        try runtime.defineOwnProperty(instance, "scheduler", value);
    }

    /// Extended attributes: [SecureContext], [SameObject]
    pub fn get_caches(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_caches) @compileError("WindowOrWorkerGlobalScopeImpl declares no get_caches: WindowOrWorkerGlobalScope.caches is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_caches) |cached| {
            return cached;
        }
        const value = try WindowOrWorkerGlobalScopeImpl.get_caches(instance);
        try @import("dom").same_object_cache.made(instance, value, "caches", .impl_keeps);
        state.own.cached_caches = value;
        return value;
    }

    pub fn get_trustedTypes(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_trustedTypes) @compileError("WindowOrWorkerGlobalScopeImpl declares no get_trustedTypes: WindowOrWorkerGlobalScope.trustedTypes is not implemented");
        return try WindowOrWorkerGlobalScopeImpl.get_trustedTypes(instance);
    }

    /// Extended attributes: [SameObject]
    pub fn get_crypto(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_crypto) @compileError("WindowOrWorkerGlobalScopeImpl declares no get_crypto: WindowOrWorkerGlobalScope.crypto is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_crypto) |cached| {
            return cached;
        }
        const value = try WindowOrWorkerGlobalScopeImpl.get_crypto(instance);
        try @import("dom").same_object_cache.made(instance, value, "crypto", .impl_keeps);
        state.own.cached_crypto = value;
        return value;
    }

    pub fn call_setTimeout(instance: *runtime.Instance, handler: TimerHandler, timeout: webidl.Opt(i32), arguments: []const runtime.JSValue) anyerror!i32 {
        if (comptime !implemented.call_setTimeout) @compileError("WindowOrWorkerGlobalScopeImpl declares no call_setTimeout: WindowOrWorkerGlobalScope.setTimeout is not implemented");

        return try WindowOrWorkerGlobalScopeImpl.call_setTimeout(instance, handler, timeout, arguments);
    }

    pub fn call_structuredClone(instance: *runtime.Instance, value: runtime.JSValue, options: webidl.Opt(StructuredSerializeOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_structuredClone) @compileError("WindowOrWorkerGlobalScopeImpl declares no call_structuredClone: WindowOrWorkerGlobalScope.structuredClone is not implemented");

        return try WindowOrWorkerGlobalScopeImpl.call_structuredClone(instance, value, options);
    }

    pub fn call_atob(instance: *runtime.Instance, data: runtime.DOMString) anyerror!runtime.ByteString {
        if (comptime !implemented.call_atob) @compileError("WindowOrWorkerGlobalScopeImpl declares no call_atob: WindowOrWorkerGlobalScope.atob is not implemented");

        return try WindowOrWorkerGlobalScopeImpl.call_atob(instance, data);
    }

    pub fn call_setInterval(instance: *runtime.Instance, handler: TimerHandler, timeout: webidl.Opt(i32), arguments: []const runtime.JSValue) anyerror!i32 {
        if (comptime !implemented.call_setInterval) @compileError("WindowOrWorkerGlobalScopeImpl declares no call_setInterval: WindowOrWorkerGlobalScope.setInterval is not implemented");

        return try WindowOrWorkerGlobalScopeImpl.call_setInterval(instance, handler, timeout, arguments);
    }

    pub fn call_btoa(instance: *runtime.Instance, data: runtime.DOMString) anyerror!runtime.DOMString {
        if (comptime !implemented.call_btoa) @compileError("WindowOrWorkerGlobalScopeImpl declares no call_btoa: WindowOrWorkerGlobalScope.btoa is not implemented");

        return try WindowOrWorkerGlobalScopeImpl.call_btoa(instance, data);
    }

    pub fn call_reportError(instance: *runtime.Instance, e: runtime.JSValue) anyerror!void {
        if (comptime !implemented.call_reportError) @compileError("WindowOrWorkerGlobalScopeImpl declares no call_reportError: WindowOrWorkerGlobalScope.reportError is not implemented");

        return try WindowOrWorkerGlobalScopeImpl.call_reportError(instance, e);
    }

    pub fn call_queueMicrotask(instance: *runtime.Instance, callback: VoidFunction) anyerror!void {
        if (comptime !implemented.call_queueMicrotask) @compileError("WindowOrWorkerGlobalScopeImpl declares no call_queueMicrotask: WindowOrWorkerGlobalScope.queueMicrotask is not implemented");

        return try WindowOrWorkerGlobalScopeImpl.call_queueMicrotask(instance, callback);
    }

    pub fn call_createImageBitmap(instance: *runtime.Instance, image: ImageBitmapSource, options: webidl.Opt(ImageBitmapOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_createImageBitmap) @compileError("WindowOrWorkerGlobalScopeImpl declares no call_createImageBitmap: WindowOrWorkerGlobalScope.createImageBitmap is not implemented");

        return try WindowOrWorkerGlobalScopeImpl.call_createImageBitmap(instance, image, options);
    }

    /// Extended attributes: [NewObject]
    pub fn call_fetch(instance: *runtime.Instance, input: RequestInfo, init_data: webidl.Opt(RequestInit)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_fetch) @compileError("WindowOrWorkerGlobalScopeImpl declares no call_fetch: WindowOrWorkerGlobalScope.fetch is not implemented");
        // [NewObject] - Caller owns the returned object

        return try WindowOrWorkerGlobalScopeImpl.call_fetch(instance, input, init_data);
    }

    pub fn call_clearInterval(instance: *runtime.Instance, id: webidl.Opt(i32)) anyerror!void {
        if (comptime !implemented.call_clearInterval) @compileError("WindowOrWorkerGlobalScopeImpl declares no call_clearInterval: WindowOrWorkerGlobalScope.clearInterval is not implemented");

        return try WindowOrWorkerGlobalScopeImpl.call_clearInterval(instance, id);
    }

    pub fn call_clearTimeout(instance: *runtime.Instance, id: webidl.Opt(i32)) anyerror!void {
        if (comptime !implemented.call_clearTimeout) @compileError("WindowOrWorkerGlobalScopeImpl declares no call_clearTimeout: WindowOrWorkerGlobalScope.clearTimeout is not implemented");

        return try WindowOrWorkerGlobalScopeImpl.call_clearTimeout(instance, id);
    }

    pub fn call_createImageBitmap__1(instance: *runtime.Instance, image: ImageBitmapSource, sx: i32, sy: i32, sw: i32, sh: i32, options: webidl.Opt(ImageBitmapOptions)) anyerror!runtime.JSValue {
        if (comptime @hasDecl(WindowOrWorkerGlobalScopeImpl, "call_createImageBitmap__1")) {
            return try WindowOrWorkerGlobalScopeImpl.call_createImageBitmap__1(instance, image, sx, sy, sw, sh, options);
        } else {
            return error.NotImplemented;
        }
    }

    /// WebIDL overload sets: every overload of each overloaded operation,
    /// in IDL order, for the overload resolution algorithm
    /// (webidl.overload_resolution). The binding is installed for the first
    /// overload and forwards to the one the arguments select.
    pub const overloads = .{
        .{ "createImageBitmap", &[_]webidl.overload_resolution.Overload{
            .{ .function = "call_createImageBitmap", .args = &.{ .{ .kinds = &.{ (if (@hasDecl(@import("interfaces"), "HTMLImageElement")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").HTMLImageElement.State) } else .other), (if (@hasDecl(@import("interfaces"), "SVGImageElement")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").SVGImageElement.State) } else .other), (if (@hasDecl(@import("interfaces"), "HTMLVideoElement")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").HTMLVideoElement.State) } else .other), (if (@hasDecl(@import("interfaces"), "HTMLCanvasElement")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").HTMLCanvasElement.State) } else .other), (if (@hasDecl(@import("interfaces"), "ImageBitmap")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").ImageBitmap.State) } else .other), (if (@hasDecl(@import("interfaces"), "OffscreenCanvas")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").OffscreenCanvas.State) } else .other), (if (@hasDecl(@import("interfaces"), "VideoFrame")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").VideoFrame.State) } else .other), (if (@hasDecl(@import("interfaces"), "Blob")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").Blob.State) } else .other), (if (@hasDecl(@import("interfaces"), "ImageData")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").ImageData.State) } else .other) } }, .{ .kinds = &.{.dictionary}, .optionality = .optional } } },
            .{ .function = "call_createImageBitmap__1", .implemented = @hasDecl(WindowOrWorkerGlobalScopeImpl, "call_createImageBitmap__1"), .args = &.{ .{ .kinds = &.{ (if (@hasDecl(@import("interfaces"), "HTMLImageElement")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").HTMLImageElement.State) } else .other), (if (@hasDecl(@import("interfaces"), "SVGImageElement")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").SVGImageElement.State) } else .other), (if (@hasDecl(@import("interfaces"), "HTMLVideoElement")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").HTMLVideoElement.State) } else .other), (if (@hasDecl(@import("interfaces"), "HTMLCanvasElement")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").HTMLCanvasElement.State) } else .other), (if (@hasDecl(@import("interfaces"), "ImageBitmap")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").ImageBitmap.State) } else .other), (if (@hasDecl(@import("interfaces"), "OffscreenCanvas")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").OffscreenCanvas.State) } else .other), (if (@hasDecl(@import("interfaces"), "VideoFrame")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").VideoFrame.State) } else .other), (if (@hasDecl(@import("interfaces"), "Blob")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").Blob.State) } else .other), (if (@hasDecl(@import("interfaces"), "ImageData")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").ImageData.State) } else .other) } }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.dictionary}, .optionality = .optional } } },
        } },
    };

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
        .get_origin = @hasDecl(WindowOrWorkerGlobalScopeImpl, "get_origin"),
        .set_origin = @hasDecl(WindowOrWorkerGlobalScopeImpl, "get_origin"),
        .get_isSecureContext = @hasDecl(WindowOrWorkerGlobalScopeImpl, "get_isSecureContext"),
        .get_crossOriginIsolated = @hasDecl(WindowOrWorkerGlobalScopeImpl, "get_crossOriginIsolated"),
        .get_indexedDB = @hasDecl(WindowOrWorkerGlobalScopeImpl, "get_indexedDB"),
        .get_performance = @hasDecl(WindowOrWorkerGlobalScopeImpl, "get_performance"),
        .set_performance = @hasDecl(WindowOrWorkerGlobalScopeImpl, "get_performance"),
        .get_scheduler = false, // WindowOrWorkerGlobalScopeImpl.get_scheduler is a NotImplemented stub
        .set_scheduler = false, // hidden: WindowOrWorkerGlobalScopeImpl.get_scheduler is a NotImplemented stub
        .get_caches = @hasDecl(WindowOrWorkerGlobalScopeImpl, "get_caches"),
        .get_trustedTypes = @hasDecl(WindowOrWorkerGlobalScopeImpl, "get_trustedTypes"),
        .get_crypto = @hasDecl(WindowOrWorkerGlobalScopeImpl, "get_crypto"),
        .call_setTimeout = @hasDecl(WindowOrWorkerGlobalScopeImpl, "call_setTimeout"),
        .call_structuredClone = @hasDecl(WindowOrWorkerGlobalScopeImpl, "call_structuredClone"),
        .call_atob = @hasDecl(WindowOrWorkerGlobalScopeImpl, "call_atob"),
        .call_setInterval = @hasDecl(WindowOrWorkerGlobalScopeImpl, "call_setInterval"),
        .call_btoa = @hasDecl(WindowOrWorkerGlobalScopeImpl, "call_btoa"),
        .call_reportError = @hasDecl(WindowOrWorkerGlobalScopeImpl, "call_reportError"),
        .call_queueMicrotask = @hasDecl(WindowOrWorkerGlobalScopeImpl, "call_queueMicrotask"),
        .call_createImageBitmap = webidl.exposure.overloadSet("WindowOrWorkerGlobalScope", "createImageBitmap", .{ @hasDecl(WindowOrWorkerGlobalScopeImpl, "call_createImageBitmap"), @hasDecl(WindowOrWorkerGlobalScopeImpl, "call_createImageBitmap__1") }),
        .call_fetch = @hasDecl(WindowOrWorkerGlobalScopeImpl, "call_fetch"),
        .call_clearInterval = @hasDecl(WindowOrWorkerGlobalScopeImpl, "call_clearInterval"),
        .call_clearTimeout = @hasDecl(WindowOrWorkerGlobalScopeImpl, "call_clearTimeout"),
    };
};
