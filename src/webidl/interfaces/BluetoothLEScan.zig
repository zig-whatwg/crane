//! Generated from: bluetooth-scanning.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const BluetoothLEScanImpl = @import("impls").BluetoothLEScan;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const BluetoothLEScanFilter = @import("interfaces").BluetoothLEScanFilter;

pub const BluetoothLEScan = struct {
    pub const Meta = struct {
        pub const name = "BluetoothLEScan";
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

        /// Globals with no interface object for this interface (golden rule 2:
        /// src/webidl/codegen/interface_object_removals.zig); "*" is every global.
        pub const no_interface_object_in = .{"*"};

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("BluetoothLEScan", implemented, .{
            .{ "filters", "get_filters", null },
            .{ "keepRepeatedDevices", "get_keepRepeatedDevices", null },
            .{ "acceptAllAdvertisements", "get_acceptAllAdvertisements", null },
            .{ "active", "get_active", null },
        });

        /// FrozenArray<T> attributes: their getters return the array as a JSValue, and
        /// the binding gives each isolated world a frozen array of its own.
        pub const frozen_array_attributes = .{
            "filters",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "stop", "call_stop", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "stop",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("BluetoothLEScan", implemented, .{
            .{ "filters", "get_filters", null },
            .{ "keepRepeatedDevices", "get_keepRepeatedDevices", null },
            .{ "acceptAllAdvertisements", "get_acceptAllAdvertisements", null },
            .{ "active", "get_active", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("BluetoothLEScan", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*BluetoothLEScanImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_acceptAllAdvertisements = if (implemented.get_acceptAllAdvertisements) &get_acceptAllAdvertisements else null,
        .get_active = if (implemented.get_active) &get_active else null,
        .get_filters = if (implemented.get_filters) &get_filters else null,
        .get_keepRepeatedDevices = if (implemented.get_keepRepeatedDevices) &get_keepRepeatedDevices else null,

        .call_stop = if (implemented.call_stop) &call_stop else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("BluetoothLEScan has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(BluetoothLEScanImpl, "init") and @hasDecl(BluetoothLEScanImpl, "initOwn")) @compileError("BluetoothLEScanImpl defines both init and initOwn");
        if (comptime @hasDecl(BluetoothLEScanImpl, "init")) return BluetoothLEScanImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(BluetoothLEScanImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try BluetoothLEScanImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(BluetoothLEScanImpl, "init")) return false;
        if (comptime @hasDecl(BluetoothLEScanImpl, "construction_args")) {
            inline for (BluetoothLEScanImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(BluetoothLEScanImpl, "deinit") and @hasDecl(BluetoothLEScanImpl, "deinitOwn")) @compileError("BluetoothLEScanImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(BluetoothLEScanImpl, "deinit")) return BluetoothLEScanImpl.deinit(instance);
        if (comptime @hasDecl(BluetoothLEScanImpl, "deinitOwn")) BluetoothLEScanImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "BluetoothLEScan")) {
            if (comptime @hasDecl(impls.BluetoothLEScan, "installHooks")) impls.BluetoothLEScan.installHooks();
        }
    }

    pub fn get_filters(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_filters) @compileError("BluetoothLEScanImpl declares no get_filters: BluetoothLEScan.filters is not implemented");
        return try BluetoothLEScanImpl.get_filters(instance);
    }

    pub fn get_keepRepeatedDevices(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_keepRepeatedDevices) @compileError("BluetoothLEScanImpl declares no get_keepRepeatedDevices: BluetoothLEScan.keepRepeatedDevices is not implemented");
        return try BluetoothLEScanImpl.get_keepRepeatedDevices(instance);
    }

    pub fn get_acceptAllAdvertisements(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_acceptAllAdvertisements) @compileError("BluetoothLEScanImpl declares no get_acceptAllAdvertisements: BluetoothLEScan.acceptAllAdvertisements is not implemented");
        return try BluetoothLEScanImpl.get_acceptAllAdvertisements(instance);
    }

    pub fn get_active(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_active) @compileError("BluetoothLEScanImpl declares no get_active: BluetoothLEScan.active is not implemented");
        return try BluetoothLEScanImpl.get_active(instance);
    }

    pub fn call_stop(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_stop) @compileError("BluetoothLEScanImpl declares no call_stop: BluetoothLEScan.stop is not implemented");
        return try BluetoothLEScanImpl.call_stop(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_filters = false, // BluetoothLEScanImpl.get_filters is a NotImplemented stub
        .get_keepRepeatedDevices = false, // BluetoothLEScanImpl.get_keepRepeatedDevices is a NotImplemented stub
        .get_acceptAllAdvertisements = false, // BluetoothLEScanImpl.get_acceptAllAdvertisements is a NotImplemented stub
        .get_active = false, // BluetoothLEScanImpl.get_active is a NotImplemented stub
        .call_stop = false, // BluetoothLEScanImpl.call_stop is a NotImplemented stub
    };
};
