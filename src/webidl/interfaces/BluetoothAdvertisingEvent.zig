//! Generated from: bluetooth.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const BluetoothAdvertisingEventImpl = @import("impls").BluetoothAdvertisingEvent;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const Event = @import("interfaces").Event;
const BluetoothDevice = @import("interfaces").BluetoothDevice;
const BluetoothManufacturerDataMap = @import("interfaces").BluetoothManufacturerDataMap;
const UUID = @import("typedefs").UUID;
const EventTarget = @import("interfaces").EventTarget;
const BluetoothAdvertisingEventInit = @import("dictionaries").BluetoothAdvertisingEventInit;
const DOMHighResTimeStamp = @import("typedefs").DOMHighResTimeStamp;
const EventInit = @import("dictionaries").EventInit;
const DOMString = @import("typedefs").DOMString;
const BluetoothServiceDataMap = @import("interfaces").BluetoothServiceDataMap;

pub const BluetoothAdvertisingEvent = struct {
    pub const Meta = struct {
        pub const name = "BluetoothAdvertisingEvent";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = Event.State;
        pub const ParentInterface = Event;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
            .{ .name = "SecureContext" },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Globals with no interface object for this interface (golden rule 2:
        /// src/webidl/codegen/interface_object_removals.zig); "*" is every global.
        pub const no_interface_object_in = .{"*"};

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("BluetoothAdvertisingEvent", implemented, .{
            .{ "device", "get_device", null },
            .{ "uuids", "get_uuids", null },
            .{ "name", "get_name", null },
            .{ "appearance", "get_appearance", null },
            .{ "txPower", "get_txPower", null },
            .{ "rssi", "get_rssi", null },
            .{ "manufacturerData", "get_manufacturerData", null },
            .{ "serviceData", "get_serviceData", null },
        });

        /// [SameObject] attributes whose child the owner keeps (in its State, its rare
        /// data or its impl): the binding ties the child's wrapper to the owner's.
        pub const same_object_attributes = .{
            "device",
            "manufacturerData",
            "serviceData",
        };

        /// FrozenArray<T> attributes: their getters return the array as a JSValue, and
        /// the binding gives each isolated world a frozen array of its own.
        pub const frozen_array_attributes = .{
            "uuids",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "composedPath",
            "stopPropagation",
            "stopImmediatePropagation",
            "preventDefault",
            "initEvent",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("BluetoothAdvertisingEvent", implemented, .{
            .{ "device", "get_device", null },
            .{ "uuids", "get_uuids", null },
            .{ "name", "get_name", null },
            .{ "appearance", "get_appearance", null },
            .{ "txPower", "get_txPower", null },
            .{ "rssi", "get_rssi", null },
            .{ "manufacturerData", "get_manufacturerData", null },
            .{ "serviceData", "get_serviceData", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("BluetoothAdvertisingEvent", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            cached_device: ?*runtime.Instance = null,
            cached_manufacturerData: ?*runtime.Instance = null,
            cached_serviceData: ?*runtime.Instance = null,
            _internal: ?*BluetoothAdvertisingEventImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_appearance = if (implemented.get_appearance) &get_appearance else null,
        .get_device = if (implemented.get_device) &get_device else null,
        .get_manufacturerData = if (implemented.get_manufacturerData) &get_manufacturerData else null,
        .get_name = if (implemented.get_name) &get_name else null,
        .get_rssi = if (implemented.get_rssi) &get_rssi else null,
        .get_serviceData = if (implemented.get_serviceData) &get_serviceData else null,
        .get_txPower = if (implemented.get_txPower) &get_txPower else null,
        .get_uuids = if (implemented.get_uuids) &get_uuids else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("BluetoothAdvertisingEvent has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(BluetoothAdvertisingEventImpl, "init") and @hasDecl(BluetoothAdvertisingEventImpl, "initOwn")) @compileError("BluetoothAdvertisingEventImpl defines both init and initOwn");
        if (comptime @hasDecl(BluetoothAdvertisingEventImpl, "init")) return BluetoothAdvertisingEventImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(BluetoothAdvertisingEventImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try BluetoothAdvertisingEventImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(BluetoothAdvertisingEventImpl, "init")) return false;
        if (comptime @hasDecl(BluetoothAdvertisingEventImpl, "construction_args")) {
            inline for (BluetoothAdvertisingEventImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(BluetoothAdvertisingEventImpl, "deinit") and @hasDecl(BluetoothAdvertisingEventImpl, "deinitOwn")) @compileError("BluetoothAdvertisingEventImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(BluetoothAdvertisingEventImpl, "deinit")) return BluetoothAdvertisingEventImpl.deinit(instance);
        if (comptime @hasDecl(BluetoothAdvertisingEventImpl, "deinitOwn")) BluetoothAdvertisingEventImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "BluetoothAdvertisingEvent")) {
            if (comptime @hasDecl(impls.BluetoothAdvertisingEvent, "installHooks")) impls.BluetoothAdvertisingEvent.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 2;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, @"type": runtime.DOMString, init_data: BluetoothAdvertisingEventInit) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("BluetoothAdvertisingEventImpl declares no call_constructor: BluetoothAdvertisingEvent's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(BluetoothAdvertisingEventImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try BluetoothAdvertisingEventImpl.call_constructor(instance, @"type", init_data);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try BluetoothAdvertisingEventImpl.call_constructor(ctx, @"type", init_data);
        }
    }

    /// Extended attributes: [SameObject]
    pub fn get_device(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_device) @compileError("BluetoothAdvertisingEventImpl declares no get_device: BluetoothAdvertisingEvent.device is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_device) |cached| {
            return cached;
        }
        const value = try BluetoothAdvertisingEventImpl.get_device(instance);
        try @import("dom").same_object_cache.made(instance, value, "device", .impl_keeps);
        state.own.cached_device = value;
        return value;
    }

    pub fn get_uuids(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_uuids) @compileError("BluetoothAdvertisingEventImpl declares no get_uuids: BluetoothAdvertisingEvent.uuids is not implemented");
        return try BluetoothAdvertisingEventImpl.get_uuids(instance);
    }

    pub fn get_name(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_name) @compileError("BluetoothAdvertisingEventImpl declares no get_name: BluetoothAdvertisingEvent.name is not implemented");
        return try BluetoothAdvertisingEventImpl.get_name(instance);
    }

    pub fn get_appearance(instance: *runtime.Instance) anyerror!?u16 {
        if (comptime !implemented.get_appearance) @compileError("BluetoothAdvertisingEventImpl declares no get_appearance: BluetoothAdvertisingEvent.appearance is not implemented");
        return try BluetoothAdvertisingEventImpl.get_appearance(instance);
    }

    pub fn get_txPower(instance: *runtime.Instance) anyerror!?i8 {
        if (comptime !implemented.get_txPower) @compileError("BluetoothAdvertisingEventImpl declares no get_txPower: BluetoothAdvertisingEvent.txPower is not implemented");
        return try BluetoothAdvertisingEventImpl.get_txPower(instance);
    }

    pub fn get_rssi(instance: *runtime.Instance) anyerror!?i8 {
        if (comptime !implemented.get_rssi) @compileError("BluetoothAdvertisingEventImpl declares no get_rssi: BluetoothAdvertisingEvent.rssi is not implemented");
        return try BluetoothAdvertisingEventImpl.get_rssi(instance);
    }

    /// Extended attributes: [SameObject]
    pub fn get_manufacturerData(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_manufacturerData) @compileError("BluetoothAdvertisingEventImpl declares no get_manufacturerData: BluetoothAdvertisingEvent.manufacturerData is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_manufacturerData) |cached| {
            return cached;
        }
        const value = try BluetoothAdvertisingEventImpl.get_manufacturerData(instance);
        try @import("dom").same_object_cache.made(instance, value, "manufacturerData", .impl_keeps);
        state.own.cached_manufacturerData = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_serviceData(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_serviceData) @compileError("BluetoothAdvertisingEventImpl declares no get_serviceData: BluetoothAdvertisingEvent.serviceData is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_serviceData) |cached| {
            return cached;
        }
        const value = try BluetoothAdvertisingEventImpl.get_serviceData(instance);
        try @import("dom").same_object_cache.made(instance, value, "serviceData", .impl_keeps);
        state.own.cached_serviceData = value;
        return value;
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_device = false, // BluetoothAdvertisingEventImpl.get_device is a NotImplemented stub
        .get_uuids = false, // BluetoothAdvertisingEventImpl.get_uuids is a NotImplemented stub
        .get_name = @hasDecl(BluetoothAdvertisingEventImpl, "get_name"),
        .get_appearance = @hasDecl(BluetoothAdvertisingEventImpl, "get_appearance"),
        .get_txPower = @hasDecl(BluetoothAdvertisingEventImpl, "get_txPower"),
        .get_rssi = @hasDecl(BluetoothAdvertisingEventImpl, "get_rssi"),
        .get_manufacturerData = false, // BluetoothAdvertisingEventImpl.get_manufacturerData is a NotImplemented stub
        .get_serviceData = false, // BluetoothAdvertisingEventImpl.get_serviceData is a NotImplemented stub
        .call_constructor = @hasDecl(BluetoothAdvertisingEventImpl, "call_constructor"),
    };
};
