//! Generated from: webxr-lighting-estimation.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const XRLightEstimateImpl = @import("impls").XRLightEstimate;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const DOMPointReadOnly = @import("interfaces").DOMPointReadOnly;

pub const XRLightEstimate = struct {
    pub const Meta = struct {
        pub const name = "XRLightEstimate";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "SecureContext" },
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("XRLightEstimate", implemented, .{
            .{ "sphericalHarmonicsCoefficients", "get_sphericalHarmonicsCoefficients", null },
            .{ "primaryLightDirection", "get_primaryLightDirection", null },
            .{ "primaryLightIntensity", "get_primaryLightIntensity", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("XRLightEstimate", implemented, .{
            .{ "sphericalHarmonicsCoefficients", "get_sphericalHarmonicsCoefficients", null },
            .{ "primaryLightDirection", "get_primaryLightDirection", null },
            .{ "primaryLightIntensity", "get_primaryLightIntensity", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("XRLightEstimate", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*XRLightEstimateImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_primaryLightDirection = if (implemented.get_primaryLightDirection) &get_primaryLightDirection else null,
        .get_primaryLightIntensity = if (implemented.get_primaryLightIntensity) &get_primaryLightIntensity else null,
        .get_sphericalHarmonicsCoefficients = if (implemented.get_sphericalHarmonicsCoefficients) &get_sphericalHarmonicsCoefficients else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("XRLightEstimate has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(XRLightEstimateImpl, "init") and @hasDecl(XRLightEstimateImpl, "initOwn")) @compileError("XRLightEstimateImpl defines both init and initOwn");
        if (comptime @hasDecl(XRLightEstimateImpl, "init")) return XRLightEstimateImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(XRLightEstimateImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try XRLightEstimateImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(XRLightEstimateImpl, "init")) return false;
        if (comptime @hasDecl(XRLightEstimateImpl, "construction_args")) {
            inline for (XRLightEstimateImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(XRLightEstimateImpl, "deinit") and @hasDecl(XRLightEstimateImpl, "deinitOwn")) @compileError("XRLightEstimateImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(XRLightEstimateImpl, "deinit")) return XRLightEstimateImpl.deinit(instance);
        if (comptime @hasDecl(XRLightEstimateImpl, "deinitOwn")) XRLightEstimateImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "XRLightEstimate")) {
            if (comptime @hasDecl(impls.XRLightEstimate, "installHooks")) impls.XRLightEstimate.installHooks();
        }
    }

    pub fn get_sphericalHarmonicsCoefficients(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_sphericalHarmonicsCoefficients) @compileError("XRLightEstimateImpl declares no get_sphericalHarmonicsCoefficients: XRLightEstimate.sphericalHarmonicsCoefficients is not implemented");
        return try XRLightEstimateImpl.get_sphericalHarmonicsCoefficients(instance);
    }

    pub fn get_primaryLightDirection(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_primaryLightDirection) @compileError("XRLightEstimateImpl declares no get_primaryLightDirection: XRLightEstimate.primaryLightDirection is not implemented");
        return try XRLightEstimateImpl.get_primaryLightDirection(instance);
    }

    pub fn get_primaryLightIntensity(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_primaryLightIntensity) @compileError("XRLightEstimateImpl declares no get_primaryLightIntensity: XRLightEstimate.primaryLightIntensity is not implemented");
        return try XRLightEstimateImpl.get_primaryLightIntensity(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_sphericalHarmonicsCoefficients = false, // XRLightEstimateImpl.get_sphericalHarmonicsCoefficients is a NotImplemented stub
        .get_primaryLightDirection = false, // XRLightEstimateImpl.get_primaryLightDirection is a NotImplemented stub
        .get_primaryLightIntensity = false, // XRLightEstimateImpl.get_primaryLightIntensity is a NotImplemented stub
    };
};
