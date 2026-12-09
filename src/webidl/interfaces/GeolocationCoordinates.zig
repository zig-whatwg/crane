//! Generated from: geolocation.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const GeolocationCoordinatesImpl = @import("impls").GeolocationCoordinates;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");

pub const GeolocationCoordinates = struct {
    pub const Meta = struct {
        pub const name = "GeolocationCoordinates";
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
        pub const properties = webidl.exposure.attributes("GeolocationCoordinates", implemented, .{
            .{ "accuracy", "get_accuracy", null },
            .{ "latitude", "get_latitude", null },
            .{ "longitude", "get_longitude", null },
            .{ "altitude", "get_altitude", null },
            .{ "altitudeAccuracy", "get_altitudeAccuracy", null },
            .{ "heading", "get_heading", null },
            .{ "speed", "get_speed", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "toJSON", "call_toJSON", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "toJSON",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("GeolocationCoordinates", implemented, .{
            .{ "accuracy", "get_accuracy", null },
            .{ "latitude", "get_latitude", null },
            .{ "longitude", "get_longitude", null },
            .{ "altitude", "get_altitude", null },
            .{ "altitudeAccuracy", "get_altitudeAccuracy", null },
            .{ "heading", "get_heading", null },
            .{ "speed", "get_speed", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("GeolocationCoordinates", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*GeolocationCoordinatesImpl.InternalState = null,
        },
    );

    /// WebIDL 3.7.7.1.1, the default toJSON steps: the attributes they read, in order -
    /// identifier, the interface whose getter runs, its getter. The binding runs them.
    pub const default_to_json = webidl.exposure.rows(.{
        .{ @import("interfaces").GeolocationCoordinates.implemented.get_accuracy, .{ "accuracy", @import("interfaces").GeolocationCoordinates, "get_accuracy" } },
        .{ @import("interfaces").GeolocationCoordinates.implemented.get_latitude, .{ "latitude", @import("interfaces").GeolocationCoordinates, "get_latitude" } },
        .{ @import("interfaces").GeolocationCoordinates.implemented.get_longitude, .{ "longitude", @import("interfaces").GeolocationCoordinates, "get_longitude" } },
        .{ @import("interfaces").GeolocationCoordinates.implemented.get_altitude, .{ "altitude", @import("interfaces").GeolocationCoordinates, "get_altitude" } },
        .{ @import("interfaces").GeolocationCoordinates.implemented.get_altitudeAccuracy, .{ "altitudeAccuracy", @import("interfaces").GeolocationCoordinates, "get_altitudeAccuracy" } },
        .{ @import("interfaces").GeolocationCoordinates.implemented.get_heading, .{ "heading", @import("interfaces").GeolocationCoordinates, "get_heading" } },
        .{ @import("interfaces").GeolocationCoordinates.implemented.get_speed, .{ "speed", @import("interfaces").GeolocationCoordinates, "get_speed" } },
    });

    const delegates = .{
        .get_accuracy = if (implemented.get_accuracy) &get_accuracy else null,
        .get_altitude = if (implemented.get_altitude) &get_altitude else null,
        .get_altitudeAccuracy = if (implemented.get_altitudeAccuracy) &get_altitudeAccuracy else null,
        .get_heading = if (implemented.get_heading) &get_heading else null,
        .get_latitude = if (implemented.get_latitude) &get_latitude else null,
        .get_longitude = if (implemented.get_longitude) &get_longitude else null,
        .get_speed = if (implemented.get_speed) &get_speed else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("GeolocationCoordinates has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(GeolocationCoordinatesImpl, "init") and @hasDecl(GeolocationCoordinatesImpl, "initOwn")) @compileError("GeolocationCoordinatesImpl defines both init and initOwn");
        if (comptime @hasDecl(GeolocationCoordinatesImpl, "init")) return GeolocationCoordinatesImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(GeolocationCoordinatesImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try GeolocationCoordinatesImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(GeolocationCoordinatesImpl, "init")) return false;
        if (comptime @hasDecl(GeolocationCoordinatesImpl, "construction_args")) {
            inline for (GeolocationCoordinatesImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(GeolocationCoordinatesImpl, "deinit") and @hasDecl(GeolocationCoordinatesImpl, "deinitOwn")) @compileError("GeolocationCoordinatesImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(GeolocationCoordinatesImpl, "deinit")) return GeolocationCoordinatesImpl.deinit(instance);
        if (comptime @hasDecl(GeolocationCoordinatesImpl, "deinitOwn")) GeolocationCoordinatesImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "GeolocationCoordinates")) {
            if (comptime @hasDecl(impls.GeolocationCoordinates, "installHooks")) impls.GeolocationCoordinates.installHooks();
        }
    }

    pub fn get_accuracy(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_accuracy) @compileError("GeolocationCoordinatesImpl declares no get_accuracy: GeolocationCoordinates.accuracy is not implemented");
        return try GeolocationCoordinatesImpl.get_accuracy(instance);
    }

    pub fn get_latitude(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_latitude) @compileError("GeolocationCoordinatesImpl declares no get_latitude: GeolocationCoordinates.latitude is not implemented");
        return try GeolocationCoordinatesImpl.get_latitude(instance);
    }

    pub fn get_longitude(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_longitude) @compileError("GeolocationCoordinatesImpl declares no get_longitude: GeolocationCoordinates.longitude is not implemented");
        return try GeolocationCoordinatesImpl.get_longitude(instance);
    }

    pub fn get_altitude(instance: *runtime.Instance) anyerror!?f64 {
        if (comptime !implemented.get_altitude) @compileError("GeolocationCoordinatesImpl declares no get_altitude: GeolocationCoordinates.altitude is not implemented");
        return try GeolocationCoordinatesImpl.get_altitude(instance);
    }

    pub fn get_altitudeAccuracy(instance: *runtime.Instance) anyerror!?f64 {
        if (comptime !implemented.get_altitudeAccuracy) @compileError("GeolocationCoordinatesImpl declares no get_altitudeAccuracy: GeolocationCoordinates.altitudeAccuracy is not implemented");
        return try GeolocationCoordinatesImpl.get_altitudeAccuracy(instance);
    }

    pub fn get_heading(instance: *runtime.Instance) anyerror!?f64 {
        if (comptime !implemented.get_heading) @compileError("GeolocationCoordinatesImpl declares no get_heading: GeolocationCoordinates.heading is not implemented");
        return try GeolocationCoordinatesImpl.get_heading(instance);
    }

    pub fn get_speed(instance: *runtime.Instance) anyerror!?f64 {
        if (comptime !implemented.get_speed) @compileError("GeolocationCoordinatesImpl declares no get_speed: GeolocationCoordinates.speed is not implemented");
        return try GeolocationCoordinatesImpl.get_speed(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_accuracy = @hasDecl(GeolocationCoordinatesImpl, "get_accuracy"),
        .get_latitude = @hasDecl(GeolocationCoordinatesImpl, "get_latitude"),
        .get_longitude = @hasDecl(GeolocationCoordinatesImpl, "get_longitude"),
        .get_altitude = @hasDecl(GeolocationCoordinatesImpl, "get_altitude"),
        .get_altitudeAccuracy = @hasDecl(GeolocationCoordinatesImpl, "get_altitudeAccuracy"),
        .get_heading = @hasDecl(GeolocationCoordinatesImpl, "get_heading"),
        .get_speed = @hasDecl(GeolocationCoordinatesImpl, "get_speed"),
        .call_toJSON = true,
    };
};
