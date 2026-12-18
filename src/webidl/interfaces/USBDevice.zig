//! Generated from: usb.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const USBDeviceImpl = @import("impls").USBDevice;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const USBDirection = @import("enums").USBDirection;
const USBOutTransferResult = @import("interfaces").USBOutTransferResult;
const BufferSource = @import("typedefs").BufferSource;
const USBInTransferResult = @import("interfaces").USBInTransferResult;
const USBConfiguration = @import("interfaces").USBConfiguration;
const USBControlTransferParameters = @import("dictionaries").USBControlTransferParameters;
const USBIsochronousOutTransferResult = @import("interfaces").USBIsochronousOutTransferResult;
const USBIsochronousInTransferResult = @import("interfaces").USBIsochronousInTransferResult;
const DOMString = @import("typedefs").DOMString;

pub const USBDevice = struct {
    pub const Meta = struct {
        pub const name = "USBDevice";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier_list = &.{ "Worker", "Window" } } },
            .{ .name = "SecureContext" },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{
            .Worker = true,
            .Window = true,
        };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("USBDevice", implemented, .{
            .{ "usbVersionMajor", "get_usbVersionMajor", null },
            .{ "usbVersionMinor", "get_usbVersionMinor", null },
            .{ "usbVersionSubminor", "get_usbVersionSubminor", null },
            .{ "deviceClass", "get_deviceClass", null },
            .{ "deviceSubclass", "get_deviceSubclass", null },
            .{ "deviceProtocol", "get_deviceProtocol", null },
            .{ "vendorId", "get_vendorId", null },
            .{ "productId", "get_productId", null },
            .{ "deviceVersionMajor", "get_deviceVersionMajor", null },
            .{ "deviceVersionMinor", "get_deviceVersionMinor", null },
            .{ "deviceVersionSubminor", "get_deviceVersionSubminor", null },
            .{ "manufacturerName", "get_manufacturerName", null },
            .{ "productName", "get_productName", null },
            .{ "serialNumber", "get_serialNumber", null },
            .{ "configuration", "get_configuration", null },
            .{ "configurations", "get_configurations", null },
            .{ "opened", "get_opened", null },
        });

        /// FrozenArray<T> attributes: their getters return the array as a JSValue, and
        /// the binding gives each isolated world a frozen array of its own.
        pub const frozen_array_attributes = .{
            "configurations",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "open", "call_open", 0 },
            .{ "close", "call_close", 0 },
            .{ "forget", "call_forget", 0 },
            .{ "selectConfiguration", "call_selectConfiguration", 1 },
            .{ "claimInterface", "call_claimInterface", 1 },
            .{ "releaseInterface", "call_releaseInterface", 1 },
            .{ "selectAlternateInterface", "call_selectAlternateInterface", 2 },
            .{ "controlTransferIn", "call_controlTransferIn", 2 },
            .{ "controlTransferOut", "call_controlTransferOut", 1 },
            .{ "clearHalt", "call_clearHalt", 2 },
            .{ "transferIn", "call_transferIn", 2 },
            .{ "transferOut", "call_transferOut", 2 },
            .{ "isochronousTransferIn", "call_isochronousTransferIn", 2 },
            .{ "isochronousTransferOut", "call_isochronousTransferOut", 3 },
            .{ "reset", "call_reset", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "open",
            "close",
            "forget",
            "selectConfiguration",
            "claimInterface",
            "releaseInterface",
            "selectAlternateInterface",
            "controlTransferIn",
            "controlTransferOut",
            "clearHalt",
            "transferIn",
            "transferOut",
            "isochronousTransferIn",
            "isochronousTransferOut",
            "reset",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("USBDevice", implemented, .{
            .{ "usbVersionMajor", "get_usbVersionMajor", null },
            .{ "usbVersionMinor", "get_usbVersionMinor", null },
            .{ "usbVersionSubminor", "get_usbVersionSubminor", null },
            .{ "deviceClass", "get_deviceClass", null },
            .{ "deviceSubclass", "get_deviceSubclass", null },
            .{ "deviceProtocol", "get_deviceProtocol", null },
            .{ "vendorId", "get_vendorId", null },
            .{ "productId", "get_productId", null },
            .{ "deviceVersionMajor", "get_deviceVersionMajor", null },
            .{ "deviceVersionMinor", "get_deviceVersionMinor", null },
            .{ "deviceVersionSubminor", "get_deviceVersionSubminor", null },
            .{ "manufacturerName", "get_manufacturerName", null },
            .{ "productName", "get_productName", null },
            .{ "serialNumber", "get_serialNumber", null },
            .{ "configuration", "get_configuration", null },
            .{ "configurations", "get_configurations", null },
            .{ "opened", "get_opened", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("USBDevice", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*USBDeviceImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_configuration = if (implemented.get_configuration) &get_configuration else null,
        .get_configurations = if (implemented.get_configurations) &get_configurations else null,
        .get_deviceClass = if (implemented.get_deviceClass) &get_deviceClass else null,
        .get_deviceProtocol = if (implemented.get_deviceProtocol) &get_deviceProtocol else null,
        .get_deviceSubclass = if (implemented.get_deviceSubclass) &get_deviceSubclass else null,
        .get_deviceVersionMajor = if (implemented.get_deviceVersionMajor) &get_deviceVersionMajor else null,
        .get_deviceVersionMinor = if (implemented.get_deviceVersionMinor) &get_deviceVersionMinor else null,
        .get_deviceVersionSubminor = if (implemented.get_deviceVersionSubminor) &get_deviceVersionSubminor else null,
        .get_manufacturerName = if (implemented.get_manufacturerName) &get_manufacturerName else null,
        .get_opened = if (implemented.get_opened) &get_opened else null,
        .get_productId = if (implemented.get_productId) &get_productId else null,
        .get_productName = if (implemented.get_productName) &get_productName else null,
        .get_serialNumber = if (implemented.get_serialNumber) &get_serialNumber else null,
        .get_usbVersionMajor = if (implemented.get_usbVersionMajor) &get_usbVersionMajor else null,
        .get_usbVersionMinor = if (implemented.get_usbVersionMinor) &get_usbVersionMinor else null,
        .get_usbVersionSubminor = if (implemented.get_usbVersionSubminor) &get_usbVersionSubminor else null,
        .get_vendorId = if (implemented.get_vendorId) &get_vendorId else null,

        .call_claimInterface = if (implemented.call_claimInterface) &call_claimInterface else null,
        .call_clearHalt = if (implemented.call_clearHalt) &call_clearHalt else null,
        .call_close = if (implemented.call_close) &call_close else null,
        .call_controlTransferIn = if (implemented.call_controlTransferIn) &call_controlTransferIn else null,
        .call_controlTransferOut = if (implemented.call_controlTransferOut) &call_controlTransferOut else null,
        .call_forget = if (implemented.call_forget) &call_forget else null,
        .call_isochronousTransferIn = if (implemented.call_isochronousTransferIn) &call_isochronousTransferIn else null,
        .call_isochronousTransferOut = if (implemented.call_isochronousTransferOut) &call_isochronousTransferOut else null,
        .call_open = if (implemented.call_open) &call_open else null,
        .call_releaseInterface = if (implemented.call_releaseInterface) &call_releaseInterface else null,
        .call_reset = if (implemented.call_reset) &call_reset else null,
        .call_selectAlternateInterface = if (implemented.call_selectAlternateInterface) &call_selectAlternateInterface else null,
        .call_selectConfiguration = if (implemented.call_selectConfiguration) &call_selectConfiguration else null,
        .call_transferIn = if (implemented.call_transferIn) &call_transferIn else null,
        .call_transferOut = if (implemented.call_transferOut) &call_transferOut else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("USBDevice has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(USBDeviceImpl, "init") and @hasDecl(USBDeviceImpl, "initOwn")) @compileError("USBDeviceImpl defines both init and initOwn");
        if (comptime @hasDecl(USBDeviceImpl, "init")) return USBDeviceImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(USBDeviceImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try USBDeviceImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(USBDeviceImpl, "init")) return false;
        if (comptime @hasDecl(USBDeviceImpl, "construction_args")) {
            inline for (USBDeviceImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(USBDeviceImpl, "deinit") and @hasDecl(USBDeviceImpl, "deinitOwn")) @compileError("USBDeviceImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(USBDeviceImpl, "deinit")) return USBDeviceImpl.deinit(instance);
        if (comptime @hasDecl(USBDeviceImpl, "deinitOwn")) USBDeviceImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "USBDevice")) {
            if (comptime @hasDecl(impls.USBDevice, "installHooks")) impls.USBDevice.installHooks();
        }
    }

    pub fn get_usbVersionMajor(instance: *runtime.Instance) anyerror!u8 {
        if (comptime !implemented.get_usbVersionMajor) @compileError("USBDeviceImpl declares no get_usbVersionMajor: USBDevice.usbVersionMajor is not implemented");
        return try USBDeviceImpl.get_usbVersionMajor(instance);
    }

    pub fn get_usbVersionMinor(instance: *runtime.Instance) anyerror!u8 {
        if (comptime !implemented.get_usbVersionMinor) @compileError("USBDeviceImpl declares no get_usbVersionMinor: USBDevice.usbVersionMinor is not implemented");
        return try USBDeviceImpl.get_usbVersionMinor(instance);
    }

    pub fn get_usbVersionSubminor(instance: *runtime.Instance) anyerror!u8 {
        if (comptime !implemented.get_usbVersionSubminor) @compileError("USBDeviceImpl declares no get_usbVersionSubminor: USBDevice.usbVersionSubminor is not implemented");
        return try USBDeviceImpl.get_usbVersionSubminor(instance);
    }

    pub fn get_deviceClass(instance: *runtime.Instance) anyerror!u8 {
        if (comptime !implemented.get_deviceClass) @compileError("USBDeviceImpl declares no get_deviceClass: USBDevice.deviceClass is not implemented");
        return try USBDeviceImpl.get_deviceClass(instance);
    }

    pub fn get_deviceSubclass(instance: *runtime.Instance) anyerror!u8 {
        if (comptime !implemented.get_deviceSubclass) @compileError("USBDeviceImpl declares no get_deviceSubclass: USBDevice.deviceSubclass is not implemented");
        return try USBDeviceImpl.get_deviceSubclass(instance);
    }

    pub fn get_deviceProtocol(instance: *runtime.Instance) anyerror!u8 {
        if (comptime !implemented.get_deviceProtocol) @compileError("USBDeviceImpl declares no get_deviceProtocol: USBDevice.deviceProtocol is not implemented");
        return try USBDeviceImpl.get_deviceProtocol(instance);
    }

    pub fn get_vendorId(instance: *runtime.Instance) anyerror!u16 {
        if (comptime !implemented.get_vendorId) @compileError("USBDeviceImpl declares no get_vendorId: USBDevice.vendorId is not implemented");
        return try USBDeviceImpl.get_vendorId(instance);
    }

    pub fn get_productId(instance: *runtime.Instance) anyerror!u16 {
        if (comptime !implemented.get_productId) @compileError("USBDeviceImpl declares no get_productId: USBDevice.productId is not implemented");
        return try USBDeviceImpl.get_productId(instance);
    }

    pub fn get_deviceVersionMajor(instance: *runtime.Instance) anyerror!u8 {
        if (comptime !implemented.get_deviceVersionMajor) @compileError("USBDeviceImpl declares no get_deviceVersionMajor: USBDevice.deviceVersionMajor is not implemented");
        return try USBDeviceImpl.get_deviceVersionMajor(instance);
    }

    pub fn get_deviceVersionMinor(instance: *runtime.Instance) anyerror!u8 {
        if (comptime !implemented.get_deviceVersionMinor) @compileError("USBDeviceImpl declares no get_deviceVersionMinor: USBDevice.deviceVersionMinor is not implemented");
        return try USBDeviceImpl.get_deviceVersionMinor(instance);
    }

    pub fn get_deviceVersionSubminor(instance: *runtime.Instance) anyerror!u8 {
        if (comptime !implemented.get_deviceVersionSubminor) @compileError("USBDeviceImpl declares no get_deviceVersionSubminor: USBDevice.deviceVersionSubminor is not implemented");
        return try USBDeviceImpl.get_deviceVersionSubminor(instance);
    }

    pub fn get_manufacturerName(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_manufacturerName) @compileError("USBDeviceImpl declares no get_manufacturerName: USBDevice.manufacturerName is not implemented");
        return try USBDeviceImpl.get_manufacturerName(instance);
    }

    pub fn get_productName(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_productName) @compileError("USBDeviceImpl declares no get_productName: USBDevice.productName is not implemented");
        return try USBDeviceImpl.get_productName(instance);
    }

    pub fn get_serialNumber(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_serialNumber) @compileError("USBDeviceImpl declares no get_serialNumber: USBDevice.serialNumber is not implemented");
        return try USBDeviceImpl.get_serialNumber(instance);
    }

    pub fn get_configuration(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_configuration) @compileError("USBDeviceImpl declares no get_configuration: USBDevice.configuration is not implemented");
        return try USBDeviceImpl.get_configuration(instance);
    }

    pub fn get_configurations(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_configurations) @compileError("USBDeviceImpl declares no get_configurations: USBDevice.configurations is not implemented");
        return try USBDeviceImpl.get_configurations(instance);
    }

    pub fn get_opened(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_opened) @compileError("USBDeviceImpl declares no get_opened: USBDevice.opened is not implemented");
        return try USBDeviceImpl.get_opened(instance);
    }

    pub fn call_selectAlternateInterface(instance: *runtime.Instance, interfaceNumber: u8, alternateSetting: u8) anyerror!runtime.JSValue {
        if (comptime !implemented.call_selectAlternateInterface) @compileError("USBDeviceImpl declares no call_selectAlternateInterface: USBDevice.selectAlternateInterface is not implemented");

        return try USBDeviceImpl.call_selectAlternateInterface(instance, interfaceNumber, alternateSetting);
    }

    pub fn call_open(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_open) @compileError("USBDeviceImpl declares no call_open: USBDevice.open is not implemented");
        return try USBDeviceImpl.call_open(instance);
    }

    pub fn call_reset(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_reset) @compileError("USBDeviceImpl declares no call_reset: USBDevice.reset is not implemented");
        return try USBDeviceImpl.call_reset(instance);
    }

    pub fn call_transferIn(instance: *runtime.Instance, endpointNumber: u8, length: u32) anyerror!runtime.JSValue {
        if (comptime !implemented.call_transferIn) @compileError("USBDeviceImpl declares no call_transferIn: USBDevice.transferIn is not implemented");

        return try USBDeviceImpl.call_transferIn(instance, endpointNumber, length);
    }

    pub fn call_isochronousTransferOut(instance: *runtime.Instance, endpointNumber: u8, data: BufferSource, packetLengths: []const u32) anyerror!runtime.JSValue {
        if (comptime !implemented.call_isochronousTransferOut) @compileError("USBDeviceImpl declares no call_isochronousTransferOut: USBDevice.isochronousTransferOut is not implemented");

        return try USBDeviceImpl.call_isochronousTransferOut(instance, endpointNumber, data, packetLengths);
    }

    pub fn call_controlTransferOut(instance: *runtime.Instance, setup: USBControlTransferParameters, data: webidl.Opt(BufferSource)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_controlTransferOut) @compileError("USBDeviceImpl declares no call_controlTransferOut: USBDevice.controlTransferOut is not implemented");

        return try USBDeviceImpl.call_controlTransferOut(instance, setup, data);
    }

    pub fn call_transferOut(instance: *runtime.Instance, endpointNumber: u8, data: BufferSource) anyerror!runtime.JSValue {
        if (comptime !implemented.call_transferOut) @compileError("USBDeviceImpl declares no call_transferOut: USBDevice.transferOut is not implemented");

        return try USBDeviceImpl.call_transferOut(instance, endpointNumber, data);
    }

    pub fn call_isochronousTransferIn(instance: *runtime.Instance, endpointNumber: u8, packetLengths: []const u32) anyerror!runtime.JSValue {
        if (comptime !implemented.call_isochronousTransferIn) @compileError("USBDeviceImpl declares no call_isochronousTransferIn: USBDevice.isochronousTransferIn is not implemented");

        return try USBDeviceImpl.call_isochronousTransferIn(instance, endpointNumber, packetLengths);
    }

    pub fn call_clearHalt(instance: *runtime.Instance, direction: USBDirection, endpointNumber: u8) anyerror!runtime.JSValue {
        if (comptime !implemented.call_clearHalt) @compileError("USBDeviceImpl declares no call_clearHalt: USBDevice.clearHalt is not implemented");

        return try USBDeviceImpl.call_clearHalt(instance, direction, endpointNumber);
    }

    pub fn call_claimInterface(instance: *runtime.Instance, interfaceNumber: u8) anyerror!runtime.JSValue {
        if (comptime !implemented.call_claimInterface) @compileError("USBDeviceImpl declares no call_claimInterface: USBDevice.claimInterface is not implemented");

        return try USBDeviceImpl.call_claimInterface(instance, interfaceNumber);
    }

    pub fn call_selectConfiguration(instance: *runtime.Instance, configurationValue: u8) anyerror!runtime.JSValue {
        if (comptime !implemented.call_selectConfiguration) @compileError("USBDeviceImpl declares no call_selectConfiguration: USBDevice.selectConfiguration is not implemented");

        return try USBDeviceImpl.call_selectConfiguration(instance, configurationValue);
    }

    pub fn call_releaseInterface(instance: *runtime.Instance, interfaceNumber: u8) anyerror!runtime.JSValue {
        if (comptime !implemented.call_releaseInterface) @compileError("USBDeviceImpl declares no call_releaseInterface: USBDevice.releaseInterface is not implemented");

        return try USBDeviceImpl.call_releaseInterface(instance, interfaceNumber);
    }

    pub fn call_close(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_close) @compileError("USBDeviceImpl declares no call_close: USBDevice.close is not implemented");
        return try USBDeviceImpl.call_close(instance);
    }

    pub fn call_forget(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_forget) @compileError("USBDeviceImpl declares no call_forget: USBDevice.forget is not implemented");
        return try USBDeviceImpl.call_forget(instance);
    }

    pub fn call_controlTransferIn(instance: *runtime.Instance, setup: USBControlTransferParameters, length: u16) anyerror!runtime.JSValue {
        if (comptime !implemented.call_controlTransferIn) @compileError("USBDeviceImpl declares no call_controlTransferIn: USBDevice.controlTransferIn is not implemented");

        return try USBDeviceImpl.call_controlTransferIn(instance, setup, length);
    }

    /// WebIDL sequence arguments: the slice parameters that are one sequence
    /// argument, converted in their place, never a variadic (bit i = argument i).
    pub const sequence_arguments = .{
        .{ "call_isochronousTransferOut", 0b100 },
        .{ "call_isochronousTransferIn", 0b10 },
    };

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_selectAlternateInterface",
        "call_open",
        "call_reset",
        "call_transferIn",
        "call_isochronousTransferOut",
        "call_controlTransferOut",
        "call_transferOut",
        "call_isochronousTransferIn",
        "call_clearHalt",
        "call_claimInterface",
        "call_selectConfiguration",
        "call_releaseInterface",
        "call_close",
        "call_forget",
        "call_controlTransferIn",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_usbVersionMajor = false, // USBDeviceImpl.get_usbVersionMajor is a NotImplemented stub
        .get_usbVersionMinor = false, // USBDeviceImpl.get_usbVersionMinor is a NotImplemented stub
        .get_usbVersionSubminor = false, // USBDeviceImpl.get_usbVersionSubminor is a NotImplemented stub
        .get_deviceClass = false, // USBDeviceImpl.get_deviceClass is a NotImplemented stub
        .get_deviceSubclass = false, // USBDeviceImpl.get_deviceSubclass is a NotImplemented stub
        .get_deviceProtocol = false, // USBDeviceImpl.get_deviceProtocol is a NotImplemented stub
        .get_vendorId = false, // USBDeviceImpl.get_vendorId is a NotImplemented stub
        .get_productId = false, // USBDeviceImpl.get_productId is a NotImplemented stub
        .get_deviceVersionMajor = false, // USBDeviceImpl.get_deviceVersionMajor is a NotImplemented stub
        .get_deviceVersionMinor = false, // USBDeviceImpl.get_deviceVersionMinor is a NotImplemented stub
        .get_deviceVersionSubminor = false, // USBDeviceImpl.get_deviceVersionSubminor is a NotImplemented stub
        .get_manufacturerName = @hasDecl(USBDeviceImpl, "get_manufacturerName"),
        .get_productName = @hasDecl(USBDeviceImpl, "get_productName"),
        .get_serialNumber = @hasDecl(USBDeviceImpl, "get_serialNumber"),
        .get_configuration = @hasDecl(USBDeviceImpl, "get_configuration"),
        .get_configurations = false, // USBDeviceImpl.get_configurations is a NotImplemented stub
        .get_opened = false, // USBDeviceImpl.get_opened is a NotImplemented stub
        .call_selectAlternateInterface = false, // USBDeviceImpl.call_selectAlternateInterface is a NotImplemented stub
        .call_open = false, // USBDeviceImpl.call_open is a NotImplemented stub
        .call_reset = false, // USBDeviceImpl.call_reset is a NotImplemented stub
        .call_transferIn = false, // USBDeviceImpl.call_transferIn is a NotImplemented stub
        .call_isochronousTransferOut = false, // USBDeviceImpl.call_isochronousTransferOut is a NotImplemented stub
        .call_controlTransferOut = false, // USBDeviceImpl.call_controlTransferOut is a NotImplemented stub
        .call_transferOut = false, // USBDeviceImpl.call_transferOut is a NotImplemented stub
        .call_isochronousTransferIn = false, // USBDeviceImpl.call_isochronousTransferIn is a NotImplemented stub
        .call_clearHalt = false, // USBDeviceImpl.call_clearHalt is a NotImplemented stub
        .call_claimInterface = false, // USBDeviceImpl.call_claimInterface is a NotImplemented stub
        .call_selectConfiguration = false, // USBDeviceImpl.call_selectConfiguration is a NotImplemented stub
        .call_releaseInterface = false, // USBDeviceImpl.call_releaseInterface is a NotImplemented stub
        .call_close = false, // USBDeviceImpl.call_close is a NotImplemented stub
        .call_forget = false, // USBDeviceImpl.call_forget is a NotImplemented stub
        .call_controlTransferIn = false, // USBDeviceImpl.call_controlTransferIn is a NotImplemented stub
    };
};
