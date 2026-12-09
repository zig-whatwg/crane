//! Generated from: bluetooth.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const BluetoothCharacteristicPropertiesImpl = @import("impls").BluetoothCharacteristicProperties;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");

pub const BluetoothCharacteristicProperties = struct {
    pub const Meta = struct {
        pub const name = "BluetoothCharacteristicProperties";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
            .{ .name = "SecureContext" },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("BluetoothCharacteristicProperties", implemented, .{
            .{ "broadcast", "get_broadcast", null },
            .{ "read", "get_read", null },
            .{ "writeWithoutResponse", "get_writeWithoutResponse", null },
            .{ "write", "get_write", null },
            .{ "notify", "get_notify", null },
            .{ "indicate", "get_indicate", null },
            .{ "authenticatedSignedWrites", "get_authenticatedSignedWrites", null },
            .{ "reliableWrite", "get_reliableWrite", null },
            .{ "writableAuxiliaries", "get_writableAuxiliaries", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("BluetoothCharacteristicProperties", implemented, .{
            .{ "broadcast", "get_broadcast", null },
            .{ "read", "get_read", null },
            .{ "writeWithoutResponse", "get_writeWithoutResponse", null },
            .{ "write", "get_write", null },
            .{ "notify", "get_notify", null },
            .{ "indicate", "get_indicate", null },
            .{ "authenticatedSignedWrites", "get_authenticatedSignedWrites", null },
            .{ "reliableWrite", "get_reliableWrite", null },
            .{ "writableAuxiliaries", "get_writableAuxiliaries", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("BluetoothCharacteristicProperties", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*BluetoothCharacteristicPropertiesImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_authenticatedSignedWrites = if (implemented.get_authenticatedSignedWrites) &get_authenticatedSignedWrites else null,
        .get_broadcast = if (implemented.get_broadcast) &get_broadcast else null,
        .get_indicate = if (implemented.get_indicate) &get_indicate else null,
        .get_notify = if (implemented.get_notify) &get_notify else null,
        .get_read = if (implemented.get_read) &get_read else null,
        .get_reliableWrite = if (implemented.get_reliableWrite) &get_reliableWrite else null,
        .get_writableAuxiliaries = if (implemented.get_writableAuxiliaries) &get_writableAuxiliaries else null,
        .get_write = if (implemented.get_write) &get_write else null,
        .get_writeWithoutResponse = if (implemented.get_writeWithoutResponse) &get_writeWithoutResponse else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("BluetoothCharacteristicProperties has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(BluetoothCharacteristicPropertiesImpl, "init") and @hasDecl(BluetoothCharacteristicPropertiesImpl, "initOwn")) @compileError("BluetoothCharacteristicPropertiesImpl defines both init and initOwn");
        if (comptime @hasDecl(BluetoothCharacteristicPropertiesImpl, "init")) return BluetoothCharacteristicPropertiesImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(BluetoothCharacteristicPropertiesImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try BluetoothCharacteristicPropertiesImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(BluetoothCharacteristicPropertiesImpl, "init")) return false;
        if (comptime @hasDecl(BluetoothCharacteristicPropertiesImpl, "construction_args")) {
            inline for (BluetoothCharacteristicPropertiesImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(BluetoothCharacteristicPropertiesImpl, "deinit") and @hasDecl(BluetoothCharacteristicPropertiesImpl, "deinitOwn")) @compileError("BluetoothCharacteristicPropertiesImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(BluetoothCharacteristicPropertiesImpl, "deinit")) return BluetoothCharacteristicPropertiesImpl.deinit(instance);
        if (comptime @hasDecl(BluetoothCharacteristicPropertiesImpl, "deinitOwn")) BluetoothCharacteristicPropertiesImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "BluetoothCharacteristicProperties")) {
            if (comptime @hasDecl(impls.BluetoothCharacteristicProperties, "installHooks")) impls.BluetoothCharacteristicProperties.installHooks();
        }
    }

    pub fn get_broadcast(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_broadcast) @compileError("BluetoothCharacteristicPropertiesImpl declares no get_broadcast: BluetoothCharacteristicProperties.broadcast is not implemented");
        return try BluetoothCharacteristicPropertiesImpl.get_broadcast(instance);
    }

    pub fn get_read(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_read) @compileError("BluetoothCharacteristicPropertiesImpl declares no get_read: BluetoothCharacteristicProperties.read is not implemented");
        return try BluetoothCharacteristicPropertiesImpl.get_read(instance);
    }

    pub fn get_writeWithoutResponse(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_writeWithoutResponse) @compileError("BluetoothCharacteristicPropertiesImpl declares no get_writeWithoutResponse: BluetoothCharacteristicProperties.writeWithoutResponse is not implemented");
        return try BluetoothCharacteristicPropertiesImpl.get_writeWithoutResponse(instance);
    }

    pub fn get_write(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_write) @compileError("BluetoothCharacteristicPropertiesImpl declares no get_write: BluetoothCharacteristicProperties.write is not implemented");
        return try BluetoothCharacteristicPropertiesImpl.get_write(instance);
    }

    pub fn get_notify(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_notify) @compileError("BluetoothCharacteristicPropertiesImpl declares no get_notify: BluetoothCharacteristicProperties.notify is not implemented");
        return try BluetoothCharacteristicPropertiesImpl.get_notify(instance);
    }

    pub fn get_indicate(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_indicate) @compileError("BluetoothCharacteristicPropertiesImpl declares no get_indicate: BluetoothCharacteristicProperties.indicate is not implemented");
        return try BluetoothCharacteristicPropertiesImpl.get_indicate(instance);
    }

    pub fn get_authenticatedSignedWrites(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_authenticatedSignedWrites) @compileError("BluetoothCharacteristicPropertiesImpl declares no get_authenticatedSignedWrites: BluetoothCharacteristicProperties.authenticatedSignedWrites is not implemented");
        return try BluetoothCharacteristicPropertiesImpl.get_authenticatedSignedWrites(instance);
    }

    pub fn get_reliableWrite(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_reliableWrite) @compileError("BluetoothCharacteristicPropertiesImpl declares no get_reliableWrite: BluetoothCharacteristicProperties.reliableWrite is not implemented");
        return try BluetoothCharacteristicPropertiesImpl.get_reliableWrite(instance);
    }

    pub fn get_writableAuxiliaries(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_writableAuxiliaries) @compileError("BluetoothCharacteristicPropertiesImpl declares no get_writableAuxiliaries: BluetoothCharacteristicProperties.writableAuxiliaries is not implemented");
        return try BluetoothCharacteristicPropertiesImpl.get_writableAuxiliaries(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_broadcast = false, // BluetoothCharacteristicPropertiesImpl.get_broadcast is a NotImplemented stub
        .get_read = false, // BluetoothCharacteristicPropertiesImpl.get_read is a NotImplemented stub
        .get_writeWithoutResponse = false, // BluetoothCharacteristicPropertiesImpl.get_writeWithoutResponse is a NotImplemented stub
        .get_write = false, // BluetoothCharacteristicPropertiesImpl.get_write is a NotImplemented stub
        .get_notify = false, // BluetoothCharacteristicPropertiesImpl.get_notify is a NotImplemented stub
        .get_indicate = false, // BluetoothCharacteristicPropertiesImpl.get_indicate is a NotImplemented stub
        .get_authenticatedSignedWrites = false, // BluetoothCharacteristicPropertiesImpl.get_authenticatedSignedWrites is a NotImplemented stub
        .get_reliableWrite = false, // BluetoothCharacteristicPropertiesImpl.get_reliableWrite is a NotImplemented stub
        .get_writableAuxiliaries = false, // BluetoothCharacteristicPropertiesImpl.get_writableAuxiliaries is a NotImplemented stub
    };
};
