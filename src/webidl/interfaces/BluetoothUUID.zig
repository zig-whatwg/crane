//! Generated from: bluetooth.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const BluetoothUUIDImpl = @import("impls").BluetoothUUID;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const DOMStringOrUnsignedLong = @import("typedefs").DOMStringOrUnsignedLong;
const UUID = @import("typedefs").UUID;

pub const BluetoothUUID = struct {
    pub const Meta = struct {
        pub const name = "BluetoothUUID";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("BluetoothUUID", implemented, .{});

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Static method binding hints for V8Interface (JS name, Zig function name, arity)
        pub const static_methods = webidl.exposure.operations(implemented, .{
            .{ "getService", "call_static_getService", 1 },
            .{ "getCharacteristic", "call_static_getCharacteristic", 1 },
            .{ "getDescriptor", "call_static_getDescriptor", 1 },
            .{ "canonicalUUID", "call_static_canonicalUUID", 1 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "getService",
            "getCharacteristic",
            "getDescriptor",
            "canonicalUUID",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("BluetoothUUID", implemented, .{});

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("BluetoothUUID", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*BluetoothUUIDImpl.InternalState = null,
        },
    );

    const delegates = .{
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
            if (comptime !takesConstructionArg(field_name)) @compileError("BluetoothUUID has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(BluetoothUUIDImpl, "init") and @hasDecl(BluetoothUUIDImpl, "initOwn")) @compileError("BluetoothUUIDImpl defines both init and initOwn");
        if (comptime @hasDecl(BluetoothUUIDImpl, "init")) return BluetoothUUIDImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(BluetoothUUIDImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try BluetoothUUIDImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(BluetoothUUIDImpl, "init")) return false;
        if (comptime @hasDecl(BluetoothUUIDImpl, "construction_args")) {
            inline for (BluetoothUUIDImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(BluetoothUUIDImpl, "deinit") and @hasDecl(BluetoothUUIDImpl, "deinitOwn")) @compileError("BluetoothUUIDImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(BluetoothUUIDImpl, "deinit")) return BluetoothUUIDImpl.deinit(instance);
        if (comptime @hasDecl(BluetoothUUIDImpl, "deinitOwn")) BluetoothUUIDImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "BluetoothUUID")) {
            if (comptime @hasDecl(impls.BluetoothUUID, "installHooks")) impls.BluetoothUUID.installHooks();
        }
    }

    pub fn call_static_getService(instance: *runtime.Instance, name: DOMStringOrUnsignedLong) anyerror!UUID {
        if (comptime !implemented.call_static_getService) @compileError("BluetoothUUIDImpl declares no call_static_getService: BluetoothUUID.getService is not implemented");

        return try BluetoothUUIDImpl.call_static_getService(instance, name);
    }

    pub fn call_static_canonicalUUID(instance: *runtime.Instance, alias: u32) anyerror!UUID {
        if (comptime !implemented.call_static_canonicalUUID) @compileError("BluetoothUUIDImpl declares no call_static_canonicalUUID: BluetoothUUID.canonicalUUID is not implemented");

        return try BluetoothUUIDImpl.call_static_canonicalUUID(instance, alias);
    }

    pub fn call_static_getCharacteristic(instance: *runtime.Instance, name: DOMStringOrUnsignedLong) anyerror!UUID {
        if (comptime !implemented.call_static_getCharacteristic) @compileError("BluetoothUUIDImpl declares no call_static_getCharacteristic: BluetoothUUID.getCharacteristic is not implemented");

        return try BluetoothUUIDImpl.call_static_getCharacteristic(instance, name);
    }

    pub fn call_static_getDescriptor(instance: *runtime.Instance, name: DOMStringOrUnsignedLong) anyerror!UUID {
        if (comptime !implemented.call_static_getDescriptor) @compileError("BluetoothUUIDImpl declares no call_static_getDescriptor: BluetoothUUID.getDescriptor is not implemented");

        return try BluetoothUUIDImpl.call_static_getDescriptor(instance, name);
    }

    /// WebIDL [EnforceRange]: the integer arguments and attribute values
    /// whose conversion takes that branch of ConvertToInt (bit i = argument i;
    /// an attribute setter's value is bit 0).
    pub const enforce_range = .{
        .{ "call_static_canonicalUUID", 0b1 },
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .call_static_getService = false, // BluetoothUUIDImpl.call_static_getService is a NotImplemented stub
        .call_static_canonicalUUID = false, // BluetoothUUIDImpl.call_static_canonicalUUID is a NotImplemented stub
        .call_static_getCharacteristic = false, // BluetoothUUIDImpl.call_static_getCharacteristic is a NotImplemented stub
        .call_static_getDescriptor = false, // BluetoothUUIDImpl.call_static_getDescriptor is a NotImplemented stub
    };
};
