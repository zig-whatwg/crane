//! Generated from: bluetooth-scanning.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const BluetoothLEScanPermissionResultImpl = @import("impls").BluetoothLEScanPermissionResult;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const PermissionStatus = @import("interfaces").PermissionStatus;
const PermissionState = @import("enums").PermissionState;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const DOMString = @import("typedefs").DOMString;
const Event = @import("interfaces").Event;
const BluetoothLEScan = @import("interfaces").BluetoothLEScan;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const EventListener = @import("interfaces").EventListener;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const EventHandler = @import("typedefs").EventHandler;
const Observable = @import("interfaces").Observable;

pub const BluetoothLEScanPermissionResult = struct {
    pub const Meta = struct {
        pub const name = "BluetoothLEScanPermissionResult";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = PermissionStatus.State;
        pub const ParentInterface = PermissionStatus;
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
        pub const properties = webidl.exposure.attributes("BluetoothLEScanPermissionResult", implemented, .{
            .{ "scans", "get_scans", "set_scans" },
        });

        /// FrozenArray<T> attributes: their getters return the array as a JSValue, and
        /// the binding gives each isolated world a frozen array of its own.
        pub const frozen_array_attributes = .{
            "scans",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "addEventListener",
            "removeEventListener",
            "dispatchEvent",
            "when",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("BluetoothLEScanPermissionResult", implemented, .{
            .{ "scans", "get_scans", "set_scans" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("BluetoothLEScanPermissionResult", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*BluetoothLEScanPermissionResultImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_scans = if (implemented.get_scans) &get_scans else null,

        .set_scans = if (implemented.set_scans) &set_scans else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("BluetoothLEScanPermissionResult has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(BluetoothLEScanPermissionResultImpl, "init") and @hasDecl(BluetoothLEScanPermissionResultImpl, "initOwn")) @compileError("BluetoothLEScanPermissionResultImpl defines both init and initOwn");
        if (comptime @hasDecl(BluetoothLEScanPermissionResultImpl, "init")) return BluetoothLEScanPermissionResultImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(BluetoothLEScanPermissionResultImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try BluetoothLEScanPermissionResultImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(BluetoothLEScanPermissionResultImpl, "init")) return false;
        if (comptime @hasDecl(BluetoothLEScanPermissionResultImpl, "construction_args")) {
            inline for (BluetoothLEScanPermissionResultImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(BluetoothLEScanPermissionResultImpl, "deinit") and @hasDecl(BluetoothLEScanPermissionResultImpl, "deinitOwn")) @compileError("BluetoothLEScanPermissionResultImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(BluetoothLEScanPermissionResultImpl, "deinit")) return BluetoothLEScanPermissionResultImpl.deinit(instance);
        if (comptime @hasDecl(BluetoothLEScanPermissionResultImpl, "deinitOwn")) BluetoothLEScanPermissionResultImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "BluetoothLEScanPermissionResult")) {
            if (comptime @hasDecl(impls.BluetoothLEScanPermissionResult, "installHooks")) impls.BluetoothLEScanPermissionResult.installHooks();
        }
    }

    pub fn get_scans(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_scans) @compileError("BluetoothLEScanPermissionResultImpl declares no get_scans: BluetoothLEScanPermissionResult.scans is not implemented");
        return try BluetoothLEScanPermissionResultImpl.get_scans(instance);
    }

    pub fn set_scans(instance: *runtime.Instance, value: runtime.JSValue) anyerror!void {
        if (comptime !implemented.set_scans) @compileError("BluetoothLEScanPermissionResultImpl declares no set_scans: BluetoothLEScanPermissionResult.scans is not implemented");
        try BluetoothLEScanPermissionResultImpl.set_scans(instance, value);
    }

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "set_scans", 0, "BluetoothLEScan" },
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_scans = false, // BluetoothLEScanPermissionResultImpl.get_scans is a NotImplemented stub
        .set_scans = false, // BluetoothLEScanPermissionResultImpl.set_scans is a NotImplemented stub
    };
};
