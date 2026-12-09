//! Generated from: geolocation.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const GeolocationPositionImpl = @import("impls").GeolocationPosition;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const EpochTimeStamp = @import("typedefs").EpochTimeStamp;
const GeolocationCoordinates = @import("interfaces").GeolocationCoordinates;

pub const GeolocationPosition = struct {
    pub const Meta = struct {
        pub const name = "GeolocationPosition";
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
        pub const properties = webidl.exposure.attributes("GeolocationPosition", implemented, .{
            .{ "coords", "get_coords", null },
            .{ "timestamp", "get_timestamp", null },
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
        pub const eager_properties = webidl.exposure.attributes("GeolocationPosition", implemented, .{
            .{ "coords", "get_coords", null },
            .{ "timestamp", "get_timestamp", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("GeolocationPosition", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*GeolocationPositionImpl.InternalState = null,
        },
    );

    /// WebIDL 3.7.7.1.1, the default toJSON steps: the attributes they read, in order -
    /// identifier, the interface whose getter runs, its getter. The binding runs them.
    pub const default_to_json = webidl.exposure.rows(.{
        .{ @import("interfaces").GeolocationPosition.implemented.get_coords, .{ "coords", @import("interfaces").GeolocationPosition, "get_coords" } },
        .{ @import("interfaces").GeolocationPosition.implemented.get_timestamp, .{ "timestamp", @import("interfaces").GeolocationPosition, "get_timestamp" } },
    });

    const delegates = .{
        .get_coords = if (implemented.get_coords) &get_coords else null,
        .get_timestamp = if (implemented.get_timestamp) &get_timestamp else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("GeolocationPosition has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(GeolocationPositionImpl, "init") and @hasDecl(GeolocationPositionImpl, "initOwn")) @compileError("GeolocationPositionImpl defines both init and initOwn");
        if (comptime @hasDecl(GeolocationPositionImpl, "init")) return GeolocationPositionImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(GeolocationPositionImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try GeolocationPositionImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(GeolocationPositionImpl, "init")) return false;
        if (comptime @hasDecl(GeolocationPositionImpl, "construction_args")) {
            inline for (GeolocationPositionImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(GeolocationPositionImpl, "deinit") and @hasDecl(GeolocationPositionImpl, "deinitOwn")) @compileError("GeolocationPositionImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(GeolocationPositionImpl, "deinit")) return GeolocationPositionImpl.deinit(instance);
        if (comptime @hasDecl(GeolocationPositionImpl, "deinitOwn")) GeolocationPositionImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "GeolocationPosition")) {
            if (comptime @hasDecl(impls.GeolocationPosition, "installHooks")) impls.GeolocationPosition.installHooks();
        }
    }

    pub fn get_coords(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_coords) @compileError("GeolocationPositionImpl declares no get_coords: GeolocationPosition.coords is not implemented");
        return try GeolocationPositionImpl.get_coords(instance);
    }

    pub fn get_timestamp(instance: *runtime.Instance) anyerror!EpochTimeStamp {
        if (comptime !implemented.get_timestamp) @compileError("GeolocationPositionImpl declares no get_timestamp: GeolocationPosition.timestamp is not implemented");
        return try GeolocationPositionImpl.get_timestamp(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_coords = @hasDecl(GeolocationPositionImpl, "get_coords"),
        .get_timestamp = @hasDecl(GeolocationPositionImpl, "get_timestamp"),
        .call_toJSON = true,
    };
};
