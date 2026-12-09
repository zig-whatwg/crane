//! Generated from: usb.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const USBConfigurationImpl = @import("impls").USBConfiguration;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const USBInterface = @import("interfaces").USBInterface;
const USBDevice = @import("interfaces").USBDevice;
const DOMString = @import("typedefs").DOMString;

pub const USBConfiguration = struct {
    pub const Meta = struct {
        pub const name = "USBConfiguration";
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

        /// Globals with no interface object for this interface (golden rule 2:
        /// src/webidl/codegen/interface_object_removals.zig); "*" is every global.
        pub const no_interface_object_in = .{ "SharedWorker", "ServiceWorker" };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("USBConfiguration", implemented, .{
            .{ "configurationValue", "get_configurationValue", null },
            .{ "configurationName", "get_configurationName", null },
            .{ "interfaces", "get_interfaces", null },
        });

        /// FrozenArray<T> attributes: their getters return the array as a JSValue, and
        /// the binding gives each isolated world a frozen array of its own.
        pub const frozen_array_attributes = .{
            "interfaces",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("USBConfiguration", implemented, .{
            .{ "configurationValue", "get_configurationValue", null },
            .{ "configurationName", "get_configurationName", null },
            .{ "interfaces", "get_interfaces", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("USBConfiguration", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*USBConfigurationImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_configurationName = if (implemented.get_configurationName) &get_configurationName else null,
        .get_configurationValue = if (implemented.get_configurationValue) &get_configurationValue else null,
        .get_interfaces = if (implemented.get_interfaces) &get_interfaces else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("USBConfiguration has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(USBConfigurationImpl, "init") and @hasDecl(USBConfigurationImpl, "initOwn")) @compileError("USBConfigurationImpl defines both init and initOwn");
        if (comptime @hasDecl(USBConfigurationImpl, "init")) return USBConfigurationImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(USBConfigurationImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try USBConfigurationImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(USBConfigurationImpl, "init")) return false;
        if (comptime @hasDecl(USBConfigurationImpl, "construction_args")) {
            inline for (USBConfigurationImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(USBConfigurationImpl, "deinit") and @hasDecl(USBConfigurationImpl, "deinitOwn")) @compileError("USBConfigurationImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(USBConfigurationImpl, "deinit")) return USBConfigurationImpl.deinit(instance);
        if (comptime @hasDecl(USBConfigurationImpl, "deinitOwn")) USBConfigurationImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "USBConfiguration")) {
            if (comptime @hasDecl(impls.USBConfiguration, "installHooks")) impls.USBConfiguration.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 2;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, device: *runtime.Instance, configurationValue: u8) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("USBConfigurationImpl declares no call_constructor: USBConfiguration's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(USBConfigurationImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try USBConfigurationImpl.call_constructor(instance, device, configurationValue);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try USBConfigurationImpl.call_constructor(ctx, device, configurationValue);
        }
    }

    /// WebIDL interface types: the interface each interface-typed constructor
    /// argument converts to (ConstructorArgs variant - "" for a sole
    /// constructor -, argument index, interface).
    pub const constructor_interface_arguments = .{
        .{ "", 0, "USBDevice" },
    };

    pub fn get_configurationValue(instance: *runtime.Instance) anyerror!u8 {
        if (comptime !implemented.get_configurationValue) @compileError("USBConfigurationImpl declares no get_configurationValue: USBConfiguration.configurationValue is not implemented");
        return try USBConfigurationImpl.get_configurationValue(instance);
    }

    pub fn get_configurationName(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_configurationName) @compileError("USBConfigurationImpl declares no get_configurationName: USBConfiguration.configurationName is not implemented");
        return try USBConfigurationImpl.get_configurationName(instance);
    }

    pub fn get_interfaces(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_interfaces) @compileError("USBConfigurationImpl declares no get_interfaces: USBConfiguration.interfaces is not implemented");
        return try USBConfigurationImpl.get_interfaces(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_configurationValue = false, // USBConfigurationImpl.get_configurationValue is a NotImplemented stub
        .get_configurationName = @hasDecl(USBConfigurationImpl, "get_configurationName"),
        .get_interfaces = false, // USBConfigurationImpl.get_interfaces is a NotImplemented stub
        .call_constructor = @hasDecl(USBConfigurationImpl, "call_constructor"),
    };
};
