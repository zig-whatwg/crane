//! Generated from: proximity.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const ProximitySensorImpl = @import("impls").ProximitySensor;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const Sensor = @import("interfaces").Sensor;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const SensorOptions = @import("dictionaries").SensorOptions;
const DOMString = @import("typedefs").DOMString;
const Event = @import("interfaces").Event;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const EventListener = @import("interfaces").EventListener;
const DOMHighResTimeStamp = @import("typedefs").DOMHighResTimeStamp;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const EventHandler = @import("typedefs").EventHandler;
const Observable = @import("interfaces").Observable;

pub const ProximitySensor = struct {
    pub const Meta = struct {
        pub const name = "ProximitySensor";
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
        pub const properties = webidl.exposure.attributes("ProximitySensor", implemented, .{
            .{ "distance", "get_distance", null },
            .{ "max", "get_max", null },
            .{ "near", "get_near", null },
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
        pub const eager_properties = webidl.exposure.attributes("ProximitySensor", implemented, .{
            .{ "distance", "get_distance", null },
            .{ "max", "get_max", null },
            .{ "near", "get_near", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("ProximitySensor", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*ProximitySensorImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_distance = if (implemented.get_distance) &get_distance else null,
        .get_max = if (implemented.get_max) &get_max else null,
        .get_near = if (implemented.get_near) &get_near else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("ProximitySensor has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(ProximitySensorImpl, "init") and @hasDecl(ProximitySensorImpl, "initOwn")) @compileError("ProximitySensorImpl defines both init and initOwn");
        if (comptime @hasDecl(ProximitySensorImpl, "init")) return ProximitySensorImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(ProximitySensorImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try ProximitySensorImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(ProximitySensorImpl, "init")) return false;
        if (comptime @hasDecl(ProximitySensorImpl, "construction_args")) {
            inline for (ProximitySensorImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(ProximitySensorImpl, "deinit") and @hasDecl(ProximitySensorImpl, "deinitOwn")) @compileError("ProximitySensorImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(ProximitySensorImpl, "deinit")) return ProximitySensorImpl.deinit(instance);
        if (comptime @hasDecl(ProximitySensorImpl, "deinitOwn")) ProximitySensorImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "ProximitySensor")) {
            if (comptime @hasDecl(impls.ProximitySensor, "installHooks")) impls.ProximitySensor.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 0;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, sensorOptions: webidl.Opt(SensorOptions)) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("ProximitySensorImpl declares no call_constructor: ProximitySensor's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(ProximitySensorImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try ProximitySensorImpl.call_constructor(instance, sensorOptions);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try ProximitySensorImpl.call_constructor(ctx, sensorOptions);
        }
    }

    pub fn get_distance(instance: *runtime.Instance) anyerror!?f64 {
        if (comptime !implemented.get_distance) @compileError("ProximitySensorImpl declares no get_distance: ProximitySensor.distance is not implemented");
        return try ProximitySensorImpl.get_distance(instance);
    }

    pub fn get_max(instance: *runtime.Instance) anyerror!?f64 {
        if (comptime !implemented.get_max) @compileError("ProximitySensorImpl declares no get_max: ProximitySensor.max is not implemented");
        return try ProximitySensorImpl.get_max(instance);
    }

    pub fn get_near(instance: *runtime.Instance) anyerror!?bool {
        if (comptime !implemented.get_near) @compileError("ProximitySensorImpl declares no get_near: ProximitySensor.near is not implemented");
        return try ProximitySensorImpl.get_near(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_distance = @hasDecl(ProximitySensorImpl, "get_distance"),
        .get_max = @hasDecl(ProximitySensorImpl, "get_max"),
        .get_near = @hasDecl(ProximitySensorImpl, "get_near"),
        .call_constructor = @hasDecl(ProximitySensorImpl, "call_constructor"),
    };
};
