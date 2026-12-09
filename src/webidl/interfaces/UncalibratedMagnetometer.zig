//! Generated from: magnetometer.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const UncalibratedMagnetometerImpl = @import("impls").UncalibratedMagnetometer;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const Sensor = @import("interfaces").Sensor;
const MagnetometerSensorOptions = @import("dictionaries").MagnetometerSensorOptions;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const DOMString = @import("typedefs").DOMString;
const Event = @import("interfaces").Event;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const EventListener = @import("interfaces").EventListener;
const DOMHighResTimeStamp = @import("typedefs").DOMHighResTimeStamp;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const EventHandler = @import("typedefs").EventHandler;
const Observable = @import("interfaces").Observable;

pub const UncalibratedMagnetometer = struct {
    pub const Meta = struct {
        pub const name = "UncalibratedMagnetometer";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = Sensor.State;
        pub const ParentInterface = Sensor;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "SecureContext" },
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Globals with no interface object for this interface (golden rule 2:
        /// src/webidl/codegen/interface_object_removals.zig); "*" is every global.
        pub const no_interface_object_in = .{"*"};

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("UncalibratedMagnetometer", implemented, .{
            .{ "x", "get_x", null },
            .{ "y", "get_y", null },
            .{ "z", "get_z", null },
            .{ "xBias", "get_xBias", null },
            .{ "yBias", "get_yBias", null },
            .{ "zBias", "get_zBias", null },
        });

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
            "start",
            "stop",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("UncalibratedMagnetometer", implemented, .{
            .{ "x", "get_x", null },
            .{ "y", "get_y", null },
            .{ "z", "get_z", null },
            .{ "xBias", "get_xBias", null },
            .{ "yBias", "get_yBias", null },
            .{ "zBias", "get_zBias", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("UncalibratedMagnetometer", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*UncalibratedMagnetometerImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_x = if (implemented.get_x) &get_x else null,
        .get_xBias = if (implemented.get_xBias) &get_xBias else null,
        .get_y = if (implemented.get_y) &get_y else null,
        .get_yBias = if (implemented.get_yBias) &get_yBias else null,
        .get_z = if (implemented.get_z) &get_z else null,
        .get_zBias = if (implemented.get_zBias) &get_zBias else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("UncalibratedMagnetometer has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(UncalibratedMagnetometerImpl, "init") and @hasDecl(UncalibratedMagnetometerImpl, "initOwn")) @compileError("UncalibratedMagnetometerImpl defines both init and initOwn");
        if (comptime @hasDecl(UncalibratedMagnetometerImpl, "init")) return UncalibratedMagnetometerImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(UncalibratedMagnetometerImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try UncalibratedMagnetometerImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(UncalibratedMagnetometerImpl, "init")) return false;
        if (comptime @hasDecl(UncalibratedMagnetometerImpl, "construction_args")) {
            inline for (UncalibratedMagnetometerImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(UncalibratedMagnetometerImpl, "deinit") and @hasDecl(UncalibratedMagnetometerImpl, "deinitOwn")) @compileError("UncalibratedMagnetometerImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(UncalibratedMagnetometerImpl, "deinit")) return UncalibratedMagnetometerImpl.deinit(instance);
        if (comptime @hasDecl(UncalibratedMagnetometerImpl, "deinitOwn")) UncalibratedMagnetometerImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "UncalibratedMagnetometer")) {
            if (comptime @hasDecl(impls.UncalibratedMagnetometer, "installHooks")) impls.UncalibratedMagnetometer.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 0;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, sensorOptions: webidl.Opt(MagnetometerSensorOptions)) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("UncalibratedMagnetometerImpl declares no call_constructor: UncalibratedMagnetometer's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(UncalibratedMagnetometerImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try UncalibratedMagnetometerImpl.call_constructor(instance, sensorOptions);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try UncalibratedMagnetometerImpl.call_constructor(ctx, sensorOptions);
        }
    }

    pub fn get_x(instance: *runtime.Instance) anyerror!?f64 {
        if (comptime !implemented.get_x) @compileError("UncalibratedMagnetometerImpl declares no get_x: UncalibratedMagnetometer.x is not implemented");
        return try UncalibratedMagnetometerImpl.get_x(instance);
    }

    pub fn get_y(instance: *runtime.Instance) anyerror!?f64 {
        if (comptime !implemented.get_y) @compileError("UncalibratedMagnetometerImpl declares no get_y: UncalibratedMagnetometer.y is not implemented");
        return try UncalibratedMagnetometerImpl.get_y(instance);
    }

    pub fn get_z(instance: *runtime.Instance) anyerror!?f64 {
        if (comptime !implemented.get_z) @compileError("UncalibratedMagnetometerImpl declares no get_z: UncalibratedMagnetometer.z is not implemented");
        return try UncalibratedMagnetometerImpl.get_z(instance);
    }

    pub fn get_xBias(instance: *runtime.Instance) anyerror!?f64 {
        if (comptime !implemented.get_xBias) @compileError("UncalibratedMagnetometerImpl declares no get_xBias: UncalibratedMagnetometer.xBias is not implemented");
        return try UncalibratedMagnetometerImpl.get_xBias(instance);
    }

    pub fn get_yBias(instance: *runtime.Instance) anyerror!?f64 {
        if (comptime !implemented.get_yBias) @compileError("UncalibratedMagnetometerImpl declares no get_yBias: UncalibratedMagnetometer.yBias is not implemented");
        return try UncalibratedMagnetometerImpl.get_yBias(instance);
    }

    pub fn get_zBias(instance: *runtime.Instance) anyerror!?f64 {
        if (comptime !implemented.get_zBias) @compileError("UncalibratedMagnetometerImpl declares no get_zBias: UncalibratedMagnetometer.zBias is not implemented");
        return try UncalibratedMagnetometerImpl.get_zBias(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_x = @hasDecl(UncalibratedMagnetometerImpl, "get_x"),
        .get_y = @hasDecl(UncalibratedMagnetometerImpl, "get_y"),
        .get_z = @hasDecl(UncalibratedMagnetometerImpl, "get_z"),
        .get_xBias = @hasDecl(UncalibratedMagnetometerImpl, "get_xBias"),
        .get_yBias = @hasDecl(UncalibratedMagnetometerImpl, "get_yBias"),
        .get_zBias = @hasDecl(UncalibratedMagnetometerImpl, "get_zBias"),
        .call_constructor = @hasDecl(UncalibratedMagnetometerImpl, "call_constructor"),
    };
};
