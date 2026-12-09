//! Generated from: orientation-event.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const DeviceMotionEventRotationRateImpl = @import("impls").DeviceMotionEventRotationRate;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");

pub const DeviceMotionEventRotationRate = struct {
    pub const Meta = struct {
        pub const name = "DeviceMotionEventRotationRate";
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
        pub const properties = webidl.exposure.attributes("DeviceMotionEventRotationRate", implemented, .{
            .{ "alpha", "get_alpha", null },
            .{ "beta", "get_beta", null },
            .{ "gamma", "get_gamma", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("DeviceMotionEventRotationRate", implemented, .{
            .{ "alpha", "get_alpha", null },
            .{ "beta", "get_beta", null },
            .{ "gamma", "get_gamma", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("DeviceMotionEventRotationRate", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*DeviceMotionEventRotationRateImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_alpha = if (implemented.get_alpha) &get_alpha else null,
        .get_beta = if (implemented.get_beta) &get_beta else null,
        .get_gamma = if (implemented.get_gamma) &get_gamma else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("DeviceMotionEventRotationRate has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(DeviceMotionEventRotationRateImpl, "init") and @hasDecl(DeviceMotionEventRotationRateImpl, "initOwn")) @compileError("DeviceMotionEventRotationRateImpl defines both init and initOwn");
        if (comptime @hasDecl(DeviceMotionEventRotationRateImpl, "init")) return DeviceMotionEventRotationRateImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(DeviceMotionEventRotationRateImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try DeviceMotionEventRotationRateImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(DeviceMotionEventRotationRateImpl, "init")) return false;
        if (comptime @hasDecl(DeviceMotionEventRotationRateImpl, "construction_args")) {
            inline for (DeviceMotionEventRotationRateImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(DeviceMotionEventRotationRateImpl, "deinit") and @hasDecl(DeviceMotionEventRotationRateImpl, "deinitOwn")) @compileError("DeviceMotionEventRotationRateImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(DeviceMotionEventRotationRateImpl, "deinit")) return DeviceMotionEventRotationRateImpl.deinit(instance);
        if (comptime @hasDecl(DeviceMotionEventRotationRateImpl, "deinitOwn")) DeviceMotionEventRotationRateImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "DeviceMotionEventRotationRate")) {
            if (comptime @hasDecl(impls.DeviceMotionEventRotationRate, "installHooks")) impls.DeviceMotionEventRotationRate.installHooks();
        }
    }

    pub fn get_alpha(instance: *runtime.Instance) anyerror!?f64 {
        if (comptime !implemented.get_alpha) @compileError("DeviceMotionEventRotationRateImpl declares no get_alpha: DeviceMotionEventRotationRate.alpha is not implemented");
        return try DeviceMotionEventRotationRateImpl.get_alpha(instance);
    }

    pub fn get_beta(instance: *runtime.Instance) anyerror!?f64 {
        if (comptime !implemented.get_beta) @compileError("DeviceMotionEventRotationRateImpl declares no get_beta: DeviceMotionEventRotationRate.beta is not implemented");
        return try DeviceMotionEventRotationRateImpl.get_beta(instance);
    }

    pub fn get_gamma(instance: *runtime.Instance) anyerror!?f64 {
        if (comptime !implemented.get_gamma) @compileError("DeviceMotionEventRotationRateImpl declares no get_gamma: DeviceMotionEventRotationRate.gamma is not implemented");
        return try DeviceMotionEventRotationRateImpl.get_gamma(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_alpha = @hasDecl(DeviceMotionEventRotationRateImpl, "get_alpha"),
        .get_beta = @hasDecl(DeviceMotionEventRotationRateImpl, "get_beta"),
        .get_gamma = @hasDecl(DeviceMotionEventRotationRateImpl, "get_gamma"),
    };
};
