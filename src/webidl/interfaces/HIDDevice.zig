//! Generated from: hid.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const HIDDeviceImpl = @import("impls").HIDDevice;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const EventTarget = @import("interfaces").EventTarget;
const HIDCollectionInfo = @import("dictionaries").HIDCollectionInfo;
const Observable = @import("interfaces").Observable;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const Event = @import("interfaces").Event;
const BufferSource = @import("typedefs").BufferSource;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const EventListener = @import("interfaces").EventListener;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const DOMString = @import("typedefs").DOMString;
const EventHandler = @import("typedefs").EventHandler;

pub const HIDDevice = struct {
    pub const Meta = struct {
        pub const name = "HIDDevice";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = EventTarget.State;
        pub const ParentInterface = EventTarget;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier_list = &.{ "DedicatedWorker", "ServiceWorker", "Window" } } },
            .{ .name = "SecureContext" },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{
            .DedicatedWorker = true,
            .ServiceWorker = true,
            .Window = true,
        };

        /// Globals with no interface object for this interface (golden rule 2:
        /// src/webidl/codegen/interface_object_removals.zig); "*" is every global.
        pub const no_interface_object_in = .{"ServiceWorker"};

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("HIDDevice", implemented, .{
            .{ "oninputreport", "get_oninputreport", "set_oninputreport" },
            .{ "opened", "get_opened", null },
            .{ "vendorId", "get_vendorId", null },
            .{ "productId", "get_productId", null },
            .{ "productName", "get_productName", null },
            .{ "collections", "get_collections", null },
        });

        /// FrozenArray<T> attributes: their getters return the array as a JSValue, and
        /// the binding gives each isolated world a frozen array of its own.
        pub const frozen_array_attributes = .{
            "collections",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "open", "call_open", 0 },
            .{ "close", "call_close", 0 },
            .{ "forget", "call_forget", 0 },
            .{ "sendReport", "call_sendReport", 2 },
            .{ "sendFeatureReport", "call_sendFeatureReport", 2 },
            .{ "receiveFeatureReport", "call_receiveFeatureReport", 1 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "open",
            "close",
            "forget",
            "sendReport",
            "sendFeatureReport",
            "receiveFeatureReport",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "addEventListener",
            "removeEventListener",
            "dispatchEvent",
            "when",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("HIDDevice", implemented, .{
            .{ "oninputreport", "get_oninputreport", "set_oninputreport" },
            .{ "opened", "get_opened", null },
            .{ "vendorId", "get_vendorId", null },
            .{ "productId", "get_productId", null },
            .{ "productName", "get_productName", null },
            .{ "collections", "get_collections", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("HIDDevice", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*HIDDeviceImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_collections = if (implemented.get_collections) &get_collections else null,
        .get_oninputreport = if (implemented.get_oninputreport) &get_oninputreport else null,
        .get_opened = if (implemented.get_opened) &get_opened else null,
        .get_productId = if (implemented.get_productId) &get_productId else null,
        .get_productName = if (implemented.get_productName) &get_productName else null,
        .get_vendorId = if (implemented.get_vendorId) &get_vendorId else null,

        .set_oninputreport = if (implemented.set_oninputreport) &set_oninputreport else null,

        .call_close = if (implemented.call_close) &call_close else null,
        .call_forget = if (implemented.call_forget) &call_forget else null,
        .call_open = if (implemented.call_open) &call_open else null,
        .call_receiveFeatureReport = if (implemented.call_receiveFeatureReport) &call_receiveFeatureReport else null,
        .call_sendFeatureReport = if (implemented.call_sendFeatureReport) &call_sendFeatureReport else null,
        .call_sendReport = if (implemented.call_sendReport) &call_sendReport else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("HIDDevice has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(HIDDeviceImpl, "init") and @hasDecl(HIDDeviceImpl, "initOwn")) @compileError("HIDDeviceImpl defines both init and initOwn");
        if (comptime @hasDecl(HIDDeviceImpl, "init")) return HIDDeviceImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(HIDDeviceImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try HIDDeviceImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(HIDDeviceImpl, "init")) return false;
        if (comptime @hasDecl(HIDDeviceImpl, "construction_args")) {
            inline for (HIDDeviceImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(HIDDeviceImpl, "deinit") and @hasDecl(HIDDeviceImpl, "deinitOwn")) @compileError("HIDDeviceImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(HIDDeviceImpl, "deinit")) return HIDDeviceImpl.deinit(instance);
        if (comptime @hasDecl(HIDDeviceImpl, "deinitOwn")) HIDDeviceImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "HIDDevice")) {
            if (comptime @hasDecl(impls.HIDDevice, "installHooks")) impls.HIDDevice.installHooks();
        }
    }

    const event_handlers = @import("dom").event_handlers;

    pub fn get_oninputreport(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(HIDDeviceImpl, "get_oninputreport")) @compileError("HIDDeviceImpl.get_oninputreport was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "oninputreport");
    }

    pub fn set_oninputreport(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(HIDDeviceImpl, "set_oninputreport")) @compileError("HIDDeviceImpl.set_oninputreport was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "oninputreport", value);
    }

    pub fn get_opened(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_opened) @compileError("HIDDeviceImpl declares no get_opened: HIDDevice.opened is not implemented");
        return try HIDDeviceImpl.get_opened(instance);
    }

    pub fn get_vendorId(instance: *runtime.Instance) anyerror!u16 {
        if (comptime !implemented.get_vendorId) @compileError("HIDDeviceImpl declares no get_vendorId: HIDDevice.vendorId is not implemented");
        return try HIDDeviceImpl.get_vendorId(instance);
    }

    pub fn get_productId(instance: *runtime.Instance) anyerror!u16 {
        if (comptime !implemented.get_productId) @compileError("HIDDeviceImpl declares no get_productId: HIDDevice.productId is not implemented");
        return try HIDDeviceImpl.get_productId(instance);
    }

    pub fn get_productName(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_productName) @compileError("HIDDeviceImpl declares no get_productName: HIDDevice.productName is not implemented");
        return try HIDDeviceImpl.get_productName(instance);
    }

    pub fn get_collections(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_collections) @compileError("HIDDeviceImpl declares no get_collections: HIDDevice.collections is not implemented");
        return try HIDDeviceImpl.get_collections(instance);
    }

    pub fn call_sendFeatureReport(instance: *runtime.Instance, reportId: u8, data: BufferSource) anyerror!runtime.JSValue {
        if (comptime !implemented.call_sendFeatureReport) @compileError("HIDDeviceImpl declares no call_sendFeatureReport: HIDDevice.sendFeatureReport is not implemented");

        return try HIDDeviceImpl.call_sendFeatureReport(instance, reportId, data);
    }

    pub fn call_receiveFeatureReport(instance: *runtime.Instance, reportId: u8) anyerror!runtime.JSValue {
        if (comptime !implemented.call_receiveFeatureReport) @compileError("HIDDeviceImpl declares no call_receiveFeatureReport: HIDDevice.receiveFeatureReport is not implemented");

        return try HIDDeviceImpl.call_receiveFeatureReport(instance, reportId);
    }

    pub fn call_close(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_close) @compileError("HIDDeviceImpl declares no call_close: HIDDevice.close is not implemented");
        return try HIDDeviceImpl.call_close(instance);
    }

    pub fn call_forget(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_forget) @compileError("HIDDeviceImpl declares no call_forget: HIDDevice.forget is not implemented");
        return try HIDDeviceImpl.call_forget(instance);
    }

    pub fn call_open(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_open) @compileError("HIDDeviceImpl declares no call_open: HIDDevice.open is not implemented");
        return try HIDDeviceImpl.call_open(instance);
    }

    pub fn call_sendReport(instance: *runtime.Instance, reportId: u8, data: BufferSource) anyerror!runtime.JSValue {
        if (comptime !implemented.call_sendReport) @compileError("HIDDeviceImpl declares no call_sendReport: HIDDevice.sendReport is not implemented");

        return try HIDDeviceImpl.call_sendReport(instance, reportId, data);
    }

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{"set_oninputreport"};

    /// WebIDL [EnforceRange]: the integer arguments and attribute values
    /// whose conversion takes that branch of ConvertToInt (bit i = argument i;
    /// an attribute setter's value is bit 0).
    pub const enforce_range = .{
        .{ "call_sendFeatureReport", 0b1 },
        .{ "call_receiveFeatureReport", 0b1 },
        .{ "call_sendReport", 0b1 },
    };

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_sendFeatureReport",
        "call_receiveFeatureReport",
        "call_close",
        "call_forget",
        "call_open",
        "call_sendReport",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_oninputreport = true,
        .set_oninputreport = true,
        .get_opened = false, // HIDDeviceImpl.get_opened is a NotImplemented stub
        .get_vendorId = false, // HIDDeviceImpl.get_vendorId is a NotImplemented stub
        .get_productId = false, // HIDDeviceImpl.get_productId is a NotImplemented stub
        .get_productName = false, // HIDDeviceImpl.get_productName is a NotImplemented stub
        .get_collections = false, // HIDDeviceImpl.get_collections is a NotImplemented stub
        .call_sendFeatureReport = false, // HIDDeviceImpl.call_sendFeatureReport is a NotImplemented stub
        .call_receiveFeatureReport = false, // HIDDeviceImpl.call_receiveFeatureReport is a NotImplemented stub
        .call_close = false, // HIDDeviceImpl.call_close is a NotImplemented stub
        .call_forget = false, // HIDDeviceImpl.call_forget is a NotImplemented stub
        .call_open = false, // HIDDeviceImpl.call_open is a NotImplemented stub
        .call_sendReport = false, // HIDDeviceImpl.call_sendReport is a NotImplemented stub
    };
};
