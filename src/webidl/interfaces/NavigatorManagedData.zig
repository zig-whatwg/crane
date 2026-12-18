//! Generated from: managed-configuration.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const NavigatorManagedDataImpl = @import("impls").NavigatorManagedData;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const EventTarget = @import("interfaces").EventTarget;
const EventHandler = @import("typedefs").EventHandler;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const Event = @import("interfaces").Event;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const EventListener = @import("interfaces").EventListener;
const DOMString = @import("typedefs").DOMString;
const Observable = @import("interfaces").Observable;

pub const NavigatorManagedData = struct {
    pub const Meta = struct {
        pub const name = "NavigatorManagedData";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = EventTarget.State;
        pub const ParentInterface = EventTarget;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "SecureContext" },
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("NavigatorManagedData", implemented, .{
            .{ "onmanagedconfigurationchange", "get_onmanagedconfigurationchange", "set_onmanagedconfigurationchange" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "getManagedConfiguration", "call_getManagedConfiguration", 1 },
            .{ "getAnnotatedAssetId", "call_getAnnotatedAssetId", 0 },
            .{ "getAnnotatedLocation", "call_getAnnotatedLocation", 0 },
            .{ "getDirectoryId", "call_getDirectoryId", 0 },
            .{ "getHostname", "call_getHostname", 0 },
            .{ "getSerialNumber", "call_getSerialNumber", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "getManagedConfiguration",
            "getAnnotatedAssetId",
            "getAnnotatedLocation",
            "getDirectoryId",
            "getHostname",
            "getSerialNumber",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "addEventListener",
            "removeEventListener",
            "dispatchEvent",
            "when",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("NavigatorManagedData", implemented, .{
            .{ "onmanagedconfigurationchange", "get_onmanagedconfigurationchange", "set_onmanagedconfigurationchange" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("NavigatorManagedData", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*NavigatorManagedDataImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_onmanagedconfigurationchange = if (implemented.get_onmanagedconfigurationchange) &get_onmanagedconfigurationchange else null,

        .set_onmanagedconfigurationchange = if (implemented.set_onmanagedconfigurationchange) &set_onmanagedconfigurationchange else null,

        .call_getAnnotatedAssetId = if (implemented.call_getAnnotatedAssetId) &call_getAnnotatedAssetId else null,
        .call_getAnnotatedLocation = if (implemented.call_getAnnotatedLocation) &call_getAnnotatedLocation else null,
        .call_getDirectoryId = if (implemented.call_getDirectoryId) &call_getDirectoryId else null,
        .call_getHostname = if (implemented.call_getHostname) &call_getHostname else null,
        .call_getManagedConfiguration = if (implemented.call_getManagedConfiguration) &call_getManagedConfiguration else null,
        .call_getSerialNumber = if (implemented.call_getSerialNumber) &call_getSerialNumber else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("NavigatorManagedData has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(NavigatorManagedDataImpl, "init") and @hasDecl(NavigatorManagedDataImpl, "initOwn")) @compileError("NavigatorManagedDataImpl defines both init and initOwn");
        if (comptime @hasDecl(NavigatorManagedDataImpl, "init")) return NavigatorManagedDataImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(NavigatorManagedDataImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try NavigatorManagedDataImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(NavigatorManagedDataImpl, "init")) return false;
        if (comptime @hasDecl(NavigatorManagedDataImpl, "construction_args")) {
            inline for (NavigatorManagedDataImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(NavigatorManagedDataImpl, "deinit") and @hasDecl(NavigatorManagedDataImpl, "deinitOwn")) @compileError("NavigatorManagedDataImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(NavigatorManagedDataImpl, "deinit")) return NavigatorManagedDataImpl.deinit(instance);
        if (comptime @hasDecl(NavigatorManagedDataImpl, "deinitOwn")) NavigatorManagedDataImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "NavigatorManagedData")) {
            if (comptime @hasDecl(impls.NavigatorManagedData, "installHooks")) impls.NavigatorManagedData.installHooks();
        }
    }

    const event_handlers = @import("dom").event_handlers;

    pub fn get_onmanagedconfigurationchange(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(NavigatorManagedDataImpl, "get_onmanagedconfigurationchange")) @compileError("NavigatorManagedDataImpl.get_onmanagedconfigurationchange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onmanagedconfigurationchange");
    }

    pub fn set_onmanagedconfigurationchange(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(NavigatorManagedDataImpl, "set_onmanagedconfigurationchange")) @compileError("NavigatorManagedDataImpl.set_onmanagedconfigurationchange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onmanagedconfigurationchange", value);
    }

    pub fn call_getManagedConfiguration(instance: *runtime.Instance, keys: []const runtime.DOMString) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getManagedConfiguration) @compileError("NavigatorManagedDataImpl declares no call_getManagedConfiguration: NavigatorManagedData.getManagedConfiguration is not implemented");

        return try NavigatorManagedDataImpl.call_getManagedConfiguration(instance, keys);
    }

    pub fn call_getAnnotatedLocation(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getAnnotatedLocation) @compileError("NavigatorManagedDataImpl declares no call_getAnnotatedLocation: NavigatorManagedData.getAnnotatedLocation is not implemented");
        return try NavigatorManagedDataImpl.call_getAnnotatedLocation(instance);
    }

    pub fn call_getAnnotatedAssetId(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getAnnotatedAssetId) @compileError("NavigatorManagedDataImpl declares no call_getAnnotatedAssetId: NavigatorManagedData.getAnnotatedAssetId is not implemented");
        return try NavigatorManagedDataImpl.call_getAnnotatedAssetId(instance);
    }

    pub fn call_getDirectoryId(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getDirectoryId) @compileError("NavigatorManagedDataImpl declares no call_getDirectoryId: NavigatorManagedData.getDirectoryId is not implemented");
        return try NavigatorManagedDataImpl.call_getDirectoryId(instance);
    }

    pub fn call_getHostname(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getHostname) @compileError("NavigatorManagedDataImpl declares no call_getHostname: NavigatorManagedData.getHostname is not implemented");
        return try NavigatorManagedDataImpl.call_getHostname(instance);
    }

    pub fn call_getSerialNumber(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getSerialNumber) @compileError("NavigatorManagedDataImpl declares no call_getSerialNumber: NavigatorManagedData.getSerialNumber is not implemented");
        return try NavigatorManagedDataImpl.call_getSerialNumber(instance);
    }

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{"set_onmanagedconfigurationchange"};

    /// WebIDL sequence arguments: the slice parameters that are one sequence
    /// argument, converted in their place, never a variadic (bit i = argument i).
    pub const sequence_arguments = .{
        .{ "call_getManagedConfiguration", 0b1 },
    };

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_getManagedConfiguration",
        "call_getAnnotatedLocation",
        "call_getAnnotatedAssetId",
        "call_getDirectoryId",
        "call_getHostname",
        "call_getSerialNumber",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_onmanagedconfigurationchange = true,
        .set_onmanagedconfigurationchange = true,
        .call_getManagedConfiguration = false, // NavigatorManagedDataImpl.call_getManagedConfiguration is a NotImplemented stub
        .call_getAnnotatedLocation = false, // NavigatorManagedDataImpl.call_getAnnotatedLocation is a NotImplemented stub
        .call_getAnnotatedAssetId = false, // NavigatorManagedDataImpl.call_getAnnotatedAssetId is a NotImplemented stub
        .call_getDirectoryId = false, // NavigatorManagedDataImpl.call_getDirectoryId is a NotImplemented stub
        .call_getHostname = false, // NavigatorManagedDataImpl.call_getHostname is a NotImplemented stub
        .call_getSerialNumber = false, // NavigatorManagedDataImpl.call_getSerialNumber is a NotImplemented stub
    };
};
