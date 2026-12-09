//! Generated from: bluetooth.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const BluetoothRemoteGATTCharacteristicImpl = @import("impls").BluetoothRemoteGATTCharacteristic;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const EventTarget = @import("interfaces").EventTarget;
const CharacteristicEventHandlers = @import("mixins").CharacteristicEventHandlers;
const DOMString = @import("typedefs").DOMString;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const UUID = @import("typedefs").UUID;
const BluetoothCharacteristicProperties = @import("interfaces").BluetoothCharacteristicProperties;
const Observable = @import("interfaces").Observable;
const Event = @import("interfaces").Event;
const BluetoothRemoteGATTDescriptor = @import("interfaces").BluetoothRemoteGATTDescriptor;
const BufferSource = @import("typedefs").BufferSource;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const EventListener = @import("interfaces").EventListener;
const BluetoothDescriptorUUID = @import("typedefs").BluetoothDescriptorUUID;
const BluetoothRemoteGATTService = @import("interfaces").BluetoothRemoteGATTService;
const EventHandler = @import("typedefs").EventHandler;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;

pub const BluetoothRemoteGATTCharacteristic = struct {
    pub const Meta = struct {
        pub const name = "BluetoothRemoteGATTCharacteristic";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = EventTarget.State;
        pub const ParentInterface = EventTarget;
        pub const MixinTypes = &.{
            CharacteristicEventHandlers,
        };
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
            .{ .name = "SecureContext" },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("BluetoothRemoteGATTCharacteristic", implemented, .{
            .{ "service", "get_service", null },
            .{ "uuid", "get_uuid", null },
            .{ "properties", "get_properties", null },
            .{ "value", "get_value", null },
            .{ "oncharacteristicvaluechanged", "get_oncharacteristicvaluechanged", "set_oncharacteristicvaluechanged" },
        });

        /// [SameObject] attributes whose child the owner keeps (in its State, its rare
        /// data or its impl): the binding ties the child's wrapper to the owner's.
        pub const same_object_attributes = .{
            "service",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "getDescriptor", "call_getDescriptor", 1 },
            .{ "getDescriptors", "call_getDescriptors", 0 },
            .{ "readValue", "call_readValue", 0 },
            .{ "writeValue", "call_writeValue", 1 },
            .{ "writeValueWithResponse", "call_writeValueWithResponse", 1 },
            .{ "writeValueWithoutResponse", "call_writeValueWithoutResponse", 1 },
            .{ "startNotifications", "call_startNotifications", 0 },
            .{ "stopNotifications", "call_stopNotifications", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "getDescriptor",
            "getDescriptors",
            "readValue",
            "writeValue",
            "writeValueWithResponse",
            "writeValueWithoutResponse",
            "startNotifications",
            "stopNotifications",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "addEventListener",
            "removeEventListener",
            "dispatchEvent",
            "when",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("BluetoothRemoteGATTCharacteristic", implemented, .{
            .{ "service", "get_service", null },
            .{ "uuid", "get_uuid", null },
            .{ "properties", "get_properties", null },
            .{ "value", "get_value", null },
            .{ "oncharacteristicvaluechanged", "get_oncharacteristicvaluechanged", "set_oncharacteristicvaluechanged" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("BluetoothRemoteGATTCharacteristic", implemented, .{});

        pub const has_constructor = false;

        /// [SecureContext] members - their own, their partial interface's or
        /// their mixin's: hidden in a realm that is not a secure context
        /// (WebIDL 3.3.13).
        pub const secure_context_members = .{
            "oncharacteristicvaluechanged",
        };
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            cached_service: ?*runtime.Instance = null,
            _internal: ?*BluetoothRemoteGATTCharacteristicImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_oncharacteristicvaluechanged = if (implemented.get_oncharacteristicvaluechanged) &get_oncharacteristicvaluechanged else null,
        .get_properties = if (implemented.get_properties) &get_properties else null,
        .get_service = if (implemented.get_service) &get_service else null,
        .get_uuid = if (implemented.get_uuid) &get_uuid else null,
        .get_value = if (implemented.get_value) &get_value else null,

        .set_oncharacteristicvaluechanged = if (implemented.set_oncharacteristicvaluechanged) &set_oncharacteristicvaluechanged else null,

        .call_getDescriptor = if (implemented.call_getDescriptor) &call_getDescriptor else null,
        .call_getDescriptors = if (implemented.call_getDescriptors) &call_getDescriptors else null,
        .call_readValue = if (implemented.call_readValue) &call_readValue else null,
        .call_startNotifications = if (implemented.call_startNotifications) &call_startNotifications else null,
        .call_stopNotifications = if (implemented.call_stopNotifications) &call_stopNotifications else null,
        .call_writeValue = if (implemented.call_writeValue) &call_writeValue else null,
        .call_writeValueWithResponse = if (implemented.call_writeValueWithResponse) &call_writeValueWithResponse else null,
        .call_writeValueWithoutResponse = if (implemented.call_writeValueWithoutResponse) &call_writeValueWithoutResponse else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("BluetoothRemoteGATTCharacteristic has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(BluetoothRemoteGATTCharacteristicImpl, "init") and @hasDecl(BluetoothRemoteGATTCharacteristicImpl, "initOwn")) @compileError("BluetoothRemoteGATTCharacteristicImpl defines both init and initOwn");
        if (comptime @hasDecl(BluetoothRemoteGATTCharacteristicImpl, "init")) return BluetoothRemoteGATTCharacteristicImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(BluetoothRemoteGATTCharacteristicImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try BluetoothRemoteGATTCharacteristicImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(BluetoothRemoteGATTCharacteristicImpl, "init")) return false;
        if (comptime @hasDecl(BluetoothRemoteGATTCharacteristicImpl, "construction_args")) {
            inline for (BluetoothRemoteGATTCharacteristicImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(BluetoothRemoteGATTCharacteristicImpl, "deinit") and @hasDecl(BluetoothRemoteGATTCharacteristicImpl, "deinitOwn")) @compileError("BluetoothRemoteGATTCharacteristicImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(BluetoothRemoteGATTCharacteristicImpl, "deinit")) return BluetoothRemoteGATTCharacteristicImpl.deinit(instance);
        if (comptime @hasDecl(BluetoothRemoteGATTCharacteristicImpl, "deinitOwn")) BluetoothRemoteGATTCharacteristicImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "BluetoothRemoteGATTCharacteristic")) {
            if (comptime @hasDecl(impls.BluetoothRemoteGATTCharacteristic, "installHooks")) impls.BluetoothRemoteGATTCharacteristic.installHooks();
        }
    }

    /// Extended attributes: [SameObject]
    pub fn get_service(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_service) @compileError("BluetoothRemoteGATTCharacteristicImpl declares no get_service: BluetoothRemoteGATTCharacteristic.service is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_service) |cached| {
            return cached;
        }
        const value = try BluetoothRemoteGATTCharacteristicImpl.get_service(instance);
        try @import("dom").same_object_cache.made(instance, value, "service", .impl_keeps);
        state.own.cached_service = value;
        return value;
    }

    pub fn get_uuid(instance: *runtime.Instance) anyerror!UUID {
        if (comptime !implemented.get_uuid) @compileError("BluetoothRemoteGATTCharacteristicImpl declares no get_uuid: BluetoothRemoteGATTCharacteristic.uuid is not implemented");
        return try BluetoothRemoteGATTCharacteristicImpl.get_uuid(instance);
    }

    pub fn get_properties(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_properties) @compileError("BluetoothRemoteGATTCharacteristicImpl declares no get_properties: BluetoothRemoteGATTCharacteristic.properties is not implemented");
        return try BluetoothRemoteGATTCharacteristicImpl.get_properties(instance);
    }

    pub fn get_value(instance: *runtime.Instance) anyerror!?runtime.JSValue {
        if (comptime !implemented.get_value) @compileError("BluetoothRemoteGATTCharacteristicImpl declares no get_value: BluetoothRemoteGATTCharacteristic.value is not implemented");
        return try BluetoothRemoteGATTCharacteristicImpl.get_value(instance);
    }

    /// Extended attributes: [SecureContext]
    pub const get_oncharacteristicvaluechanged = mixins.CharacteristicEventHandlers.get_oncharacteristicvaluechanged;
    pub const set_oncharacteristicvaluechanged = mixins.CharacteristicEventHandlers.set_oncharacteristicvaluechanged;

    pub fn call_stopNotifications(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_stopNotifications) @compileError("BluetoothRemoteGATTCharacteristicImpl declares no call_stopNotifications: BluetoothRemoteGATTCharacteristic.stopNotifications is not implemented");
        return try BluetoothRemoteGATTCharacteristicImpl.call_stopNotifications(instance);
    }

    pub fn call_getDescriptors(instance: *runtime.Instance, descriptor: webidl.Opt(BluetoothDescriptorUUID)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getDescriptors) @compileError("BluetoothRemoteGATTCharacteristicImpl declares no call_getDescriptors: BluetoothRemoteGATTCharacteristic.getDescriptors is not implemented");

        return try BluetoothRemoteGATTCharacteristicImpl.call_getDescriptors(instance, descriptor);
    }

    pub fn call_writeValueWithoutResponse(instance: *runtime.Instance, value: BufferSource) anyerror!runtime.JSValue {
        if (comptime !implemented.call_writeValueWithoutResponse) @compileError("BluetoothRemoteGATTCharacteristicImpl declares no call_writeValueWithoutResponse: BluetoothRemoteGATTCharacteristic.writeValueWithoutResponse is not implemented");

        return try BluetoothRemoteGATTCharacteristicImpl.call_writeValueWithoutResponse(instance, value);
    }

    pub fn call_writeValue(instance: *runtime.Instance, value: BufferSource) anyerror!runtime.JSValue {
        if (comptime !implemented.call_writeValue) @compileError("BluetoothRemoteGATTCharacteristicImpl declares no call_writeValue: BluetoothRemoteGATTCharacteristic.writeValue is not implemented");

        return try BluetoothRemoteGATTCharacteristicImpl.call_writeValue(instance, value);
    }

    pub fn call_getDescriptor(instance: *runtime.Instance, descriptor: BluetoothDescriptorUUID) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getDescriptor) @compileError("BluetoothRemoteGATTCharacteristicImpl declares no call_getDescriptor: BluetoothRemoteGATTCharacteristic.getDescriptor is not implemented");

        return try BluetoothRemoteGATTCharacteristicImpl.call_getDescriptor(instance, descriptor);
    }

    pub fn call_readValue(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_readValue) @compileError("BluetoothRemoteGATTCharacteristicImpl declares no call_readValue: BluetoothRemoteGATTCharacteristic.readValue is not implemented");
        return try BluetoothRemoteGATTCharacteristicImpl.call_readValue(instance);
    }

    pub fn call_writeValueWithResponse(instance: *runtime.Instance, value: BufferSource) anyerror!runtime.JSValue {
        if (comptime !implemented.call_writeValueWithResponse) @compileError("BluetoothRemoteGATTCharacteristicImpl declares no call_writeValueWithResponse: BluetoothRemoteGATTCharacteristic.writeValueWithResponse is not implemented");

        return try BluetoothRemoteGATTCharacteristicImpl.call_writeValueWithResponse(instance, value);
    }

    pub fn call_startNotifications(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_startNotifications) @compileError("BluetoothRemoteGATTCharacteristicImpl declares no call_startNotifications: BluetoothRemoteGATTCharacteristic.startNotifications is not implemented");
        return try BluetoothRemoteGATTCharacteristicImpl.call_startNotifications(instance);
    }

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{"set_oncharacteristicvaluechanged"};

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_stopNotifications",
        "call_getDescriptors",
        "call_writeValueWithoutResponse",
        "call_writeValue",
        "call_getDescriptor",
        "call_readValue",
        "call_writeValueWithResponse",
        "call_startNotifications",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_service = false, // BluetoothRemoteGATTCharacteristicImpl.get_service is a NotImplemented stub
        .get_uuid = false, // BluetoothRemoteGATTCharacteristicImpl.get_uuid is a NotImplemented stub
        .get_properties = false, // BluetoothRemoteGATTCharacteristicImpl.get_properties is a NotImplemented stub
        .get_value = @hasDecl(BluetoothRemoteGATTCharacteristicImpl, "get_value"),
        .get_oncharacteristicvaluechanged = mixins.CharacteristicEventHandlers.implemented.get_oncharacteristicvaluechanged,
        .set_oncharacteristicvaluechanged = mixins.CharacteristicEventHandlers.implemented.set_oncharacteristicvaluechanged,
        .call_stopNotifications = false, // BluetoothRemoteGATTCharacteristicImpl.call_stopNotifications is a NotImplemented stub
        .call_getDescriptors = false, // BluetoothRemoteGATTCharacteristicImpl.call_getDescriptors is a NotImplemented stub
        .call_writeValueWithoutResponse = false, // BluetoothRemoteGATTCharacteristicImpl.call_writeValueWithoutResponse is a NotImplemented stub
        .call_writeValue = false, // BluetoothRemoteGATTCharacteristicImpl.call_writeValue is a NotImplemented stub
        .call_getDescriptor = false, // BluetoothRemoteGATTCharacteristicImpl.call_getDescriptor is a NotImplemented stub
        .call_readValue = false, // BluetoothRemoteGATTCharacteristicImpl.call_readValue is a NotImplemented stub
        .call_writeValueWithResponse = false, // BluetoothRemoteGATTCharacteristicImpl.call_writeValueWithResponse is a NotImplemented stub
        .call_startNotifications = false, // BluetoothRemoteGATTCharacteristicImpl.call_startNotifications is a NotImplemented stub
    };
};
