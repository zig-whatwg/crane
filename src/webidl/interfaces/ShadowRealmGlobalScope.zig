//! Generated from: ShadowRealmGlobalScope.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const ShadowRealmGlobalScopeImpl = @import("impls").ShadowRealmGlobalScope;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const EventTarget = @import("interfaces").EventTarget;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const ByteString = @import("typedefs").ByteString;
const VoidFunction = @import("callbacks").VoidFunction;
const StructuredSerializeOptions = @import("dictionaries").StructuredSerializeOptions;
const USVString = @import("typedefs").USVString;
const Observable = @import("interfaces").Observable;
const Event = @import("interfaces").Event;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const EventListener = @import("interfaces").EventListener;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const DOMString = @import("typedefs").DOMString;

pub const ShadowRealmGlobalScope = struct {
    pub const Meta = struct {
        pub const name = "ShadowRealmGlobalScope";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = EventTarget.State;
        pub const ParentInterface = EventTarget;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Global", .value = .{ .identifier = "ShadowRealm" } },
            .{ .name = "Exposed", .value = .{ .identifier = "ShadowRealm" } },
            .{ .name = "LegacyNoInterfaceObject" },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .ShadowRealm = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("ShadowRealmGlobalScope", implemented, .{
            .{ "self", "get_self", "set_self" },
            .{ "name", "get_name", null },
            .{ "origin", "get_origin", null },
            .{ "isSecureContext", "get_isSecureContext", null },
            .{ "crossOriginIsolated", "get_crossOriginIsolated", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "btoa", "call_btoa", 1 },
            .{ "atob", "call_atob", 1 },
            .{ "structuredClone", "call_structuredClone", 1 },
            .{ "queueMicrotask", "call_queueMicrotask", 1 },
            .{ "reportError", "call_reportError", 1 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "btoa",
            "atob",
            "structuredClone",
            "queueMicrotask",
            "reportError",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "addEventListener",
            "removeEventListener",
            "dispatchEvent",
            "when",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("ShadowRealmGlobalScope", implemented, .{
            .{ "self", "get_self", "set_self" },
            .{ "name", "get_name", null },
            .{ "origin", "get_origin", null },
            .{ "isSecureContext", "get_isSecureContext", null },
            .{ "crossOriginIsolated", "get_crossOriginIsolated", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("ShadowRealmGlobalScope", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*ShadowRealmGlobalScopeImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_crossOriginIsolated = if (implemented.get_crossOriginIsolated) &get_crossOriginIsolated else null,
        .get_isSecureContext = if (implemented.get_isSecureContext) &get_isSecureContext else null,
        .get_name = if (implemented.get_name) &get_name else null,
        .get_origin = if (implemented.get_origin) &get_origin else null,
        .get_self = if (implemented.get_self) &get_self else null,

        .set_self = if (implemented.set_self) &set_self else null,

        .call_atob = if (implemented.call_atob) &call_atob else null,
        .call_btoa = if (implemented.call_btoa) &call_btoa else null,
        .call_queueMicrotask = if (implemented.call_queueMicrotask) &call_queueMicrotask else null,
        .call_reportError = if (implemented.call_reportError) &call_reportError else null,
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
            if (comptime !takesConstructionArg(field_name)) @compileError("ShadowRealmGlobalScope has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(ShadowRealmGlobalScopeImpl, "init") and @hasDecl(ShadowRealmGlobalScopeImpl, "initOwn")) @compileError("ShadowRealmGlobalScopeImpl defines both init and initOwn");
        if (comptime @hasDecl(ShadowRealmGlobalScopeImpl, "init")) return ShadowRealmGlobalScopeImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(ShadowRealmGlobalScopeImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try ShadowRealmGlobalScopeImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(ShadowRealmGlobalScopeImpl, "init")) return false;
        if (comptime @hasDecl(ShadowRealmGlobalScopeImpl, "construction_args")) {
            inline for (ShadowRealmGlobalScopeImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(ShadowRealmGlobalScopeImpl, "deinit") and @hasDecl(ShadowRealmGlobalScopeImpl, "deinitOwn")) @compileError("ShadowRealmGlobalScopeImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(ShadowRealmGlobalScopeImpl, "deinit")) return ShadowRealmGlobalScopeImpl.deinit(instance);
        if (comptime @hasDecl(ShadowRealmGlobalScopeImpl, "deinitOwn")) ShadowRealmGlobalScopeImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "ShadowRealmGlobalScope")) {
            if (comptime @hasDecl(impls.ShadowRealmGlobalScope, "installHooks")) impls.ShadowRealmGlobalScope.installHooks();
        }
    }

    /// Extended attributes: [Replaceable]
    pub fn get_self(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_self) @compileError("ShadowRealmGlobalScopeImpl declares no get_self: ShadowRealmGlobalScope.self is not implemented");
        return try ShadowRealmGlobalScopeImpl.get_self(instance);
    }

    /// Extended attributes: [Replaceable]
    pub fn set_self(instance: *runtime.Instance, value: runtime.JSValue) anyerror!void {
        // [Replaceable] - Create own property on the object using [[DefineOwnProperty]]
        // Per WebIDL spec: PropertyDescriptor{[[Value]]: V, [[Writable]]: true,
        //                                     [[Enumerable]]: true, [[Configurable]]: true}
        try runtime.defineOwnProperty(instance, "self", value);
    }

    pub fn get_name(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_name) @compileError("ShadowRealmGlobalScopeImpl declares no get_name: ShadowRealmGlobalScope.name is not implemented");
        return try ShadowRealmGlobalScopeImpl.get_name(instance);
    }

    pub fn get_origin(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_origin) @compileError("ShadowRealmGlobalScopeImpl declares no get_origin: ShadowRealmGlobalScope.origin is not implemented");
        return try ShadowRealmGlobalScopeImpl.get_origin(instance);
    }

    pub fn get_isSecureContext(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_isSecureContext) @compileError("ShadowRealmGlobalScopeImpl declares no get_isSecureContext: ShadowRealmGlobalScope.isSecureContext is not implemented");
        return try ShadowRealmGlobalScopeImpl.get_isSecureContext(instance);
    }

    pub fn get_crossOriginIsolated(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_crossOriginIsolated) @compileError("ShadowRealmGlobalScopeImpl declares no get_crossOriginIsolated: ShadowRealmGlobalScope.crossOriginIsolated is not implemented");
        return try ShadowRealmGlobalScopeImpl.get_crossOriginIsolated(instance);
    }

    pub fn call_queueMicrotask(instance: *runtime.Instance, callback: VoidFunction) anyerror!void {
        if (comptime !implemented.call_queueMicrotask) @compileError("ShadowRealmGlobalScopeImpl declares no call_queueMicrotask: ShadowRealmGlobalScope.queueMicrotask is not implemented");

        return try ShadowRealmGlobalScopeImpl.call_queueMicrotask(instance, callback);
    }

    pub fn call_structuredClone(instance: *runtime.Instance, value: runtime.JSValue, options: webidl.Opt(StructuredSerializeOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_structuredClone) @compileError("ShadowRealmGlobalScopeImpl declares no call_structuredClone: ShadowRealmGlobalScope.structuredClone is not implemented");

        return try ShadowRealmGlobalScopeImpl.call_structuredClone(instance, value, options);
    }

    pub fn call_atob(instance: *runtime.Instance, data: runtime.DOMString) anyerror!runtime.ByteString {
        if (comptime !implemented.call_atob) @compileError("ShadowRealmGlobalScopeImpl declares no call_atob: ShadowRealmGlobalScope.atob is not implemented");

        return try ShadowRealmGlobalScopeImpl.call_atob(instance, data);
    }

    pub fn call_btoa(instance: *runtime.Instance, data: runtime.DOMString) anyerror!runtime.DOMString {
        if (comptime !implemented.call_btoa) @compileError("ShadowRealmGlobalScopeImpl declares no call_btoa: ShadowRealmGlobalScope.btoa is not implemented");

        return try ShadowRealmGlobalScopeImpl.call_btoa(instance, data);
    }

    pub fn call_reportError(instance: *runtime.Instance, e: runtime.JSValue) anyerror!void {
        if (comptime !implemented.call_reportError) @compileError("ShadowRealmGlobalScopeImpl declares no call_reportError: ShadowRealmGlobalScope.reportError is not implemented");

        return try ShadowRealmGlobalScopeImpl.call_reportError(instance, e);
    }

    /// WebIDL ByteString results: each byte becomes the code unit of its value.
    pub const byte_string_returns = .{
        "call_atob",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_self = false, // ShadowRealmGlobalScopeImpl.get_self is a NotImplemented stub
        .set_self = false, // hidden: ShadowRealmGlobalScopeImpl.get_self is a NotImplemented stub
        .get_name = false, // ShadowRealmGlobalScopeImpl.get_name is a NotImplemented stub
        .get_origin = false, // ShadowRealmGlobalScopeImpl.get_origin is a NotImplemented stub
        .get_isSecureContext = false, // ShadowRealmGlobalScopeImpl.get_isSecureContext is a NotImplemented stub
        .get_crossOriginIsolated = false, // ShadowRealmGlobalScopeImpl.get_crossOriginIsolated is a NotImplemented stub
        .call_queueMicrotask = false, // ShadowRealmGlobalScopeImpl.call_queueMicrotask is a NotImplemented stub
        .call_structuredClone = false, // ShadowRealmGlobalScopeImpl.call_structuredClone is a NotImplemented stub
        .call_atob = false, // ShadowRealmGlobalScopeImpl.call_atob is a NotImplemented stub
        .call_btoa = false, // ShadowRealmGlobalScopeImpl.call_btoa is a NotImplemented stub
        .call_reportError = false, // ShadowRealmGlobalScopeImpl.call_reportError is a NotImplemented stub
    };
};
