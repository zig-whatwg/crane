//! Generated from: attribution.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const AttributionImpl = @import("impls").Attribution;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const AttributionImpressionOptions = @import("dictionaries").AttributionImpressionOptions;
const AttributionConversionResult = @import("dictionaries").AttributionConversionResult;
const AttributionAggregationServices = @import("interfaces").AttributionAggregationServices;
const AttributionImpressionResult = @import("dictionaries").AttributionImpressionResult;
const AttributionConversionOptions = @import("dictionaries").AttributionConversionOptions;

pub const Attribution = struct {
    pub const Meta = struct {
        pub const name = "Attribution";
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

        /// Globals with no interface object for this interface (golden rule 2:
        /// src/webidl/codegen/interface_object_removals.zig); "*" is every global.
        pub const no_interface_object_in = .{"*"};

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("Attribution", implemented, .{
            .{ "aggregationServices", "get_aggregationServices", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "saveImpression", "call_saveImpression", 1 },
            .{ "measureConversion", "call_measureConversion", 1 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "saveImpression",
            "measureConversion",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("Attribution", implemented, .{
            .{ "aggregationServices", "get_aggregationServices", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("Attribution", implemented, .{});

        pub const has_constructor = false;

        /// [SecureContext] members - their own, their partial interface's or
        /// their mixin's: hidden in a realm that is not a secure context
        /// (WebIDL 3.3.13).
        pub const secure_context_members = .{
            "saveImpression",
            "measureConversion",
        };
        /// Member-level [Exposed] overrides; unlisted members inherit the interface.
        pub const exposed_members = .{
            .{ "saveImpression", .{"Window"} },
            .{ "measureConversion", .{"Window"} },
        };
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*AttributionImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_aggregationServices = if (implemented.get_aggregationServices) &get_aggregationServices else null,

        .call_measureConversion = if (implemented.call_measureConversion) &call_measureConversion else null,
        .call_saveImpression = if (implemented.call_saveImpression) &call_saveImpression else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("Attribution has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(AttributionImpl, "init") and @hasDecl(AttributionImpl, "initOwn")) @compileError("AttributionImpl defines both init and initOwn");
        if (comptime @hasDecl(AttributionImpl, "init")) return AttributionImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(AttributionImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try AttributionImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(AttributionImpl, "init")) return false;
        if (comptime @hasDecl(AttributionImpl, "construction_args")) {
            inline for (AttributionImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(AttributionImpl, "deinit") and @hasDecl(AttributionImpl, "deinitOwn")) @compileError("AttributionImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(AttributionImpl, "deinit")) return AttributionImpl.deinit(instance);
        if (comptime @hasDecl(AttributionImpl, "deinitOwn")) AttributionImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "Attribution")) {
            if (comptime @hasDecl(impls.Attribution, "installHooks")) impls.Attribution.installHooks();
        }
    }

    pub fn get_aggregationServices(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_aggregationServices) @compileError("AttributionImpl declares no get_aggregationServices: Attribution.aggregationServices is not implemented");
        return try AttributionImpl.get_aggregationServices(instance);
    }

    /// Extended attributes: [SecureContext], [Exposed=Window]
    pub fn call_measureConversion(instance: *runtime.Instance, options: AttributionConversionOptions) anyerror!runtime.JSValue {
        if (comptime !implemented.call_measureConversion) @compileError("AttributionImpl declares no call_measureConversion: Attribution.measureConversion is not implemented");

        return try AttributionImpl.call_measureConversion(instance, options);
    }

    /// Extended attributes: [SecureContext], [Exposed=Window]
    pub fn call_saveImpression(instance: *runtime.Instance, options: AttributionImpressionOptions) anyerror!runtime.JSValue {
        if (comptime !implemented.call_saveImpression) @compileError("AttributionImpl declares no call_saveImpression: Attribution.saveImpression is not implemented");

        return try AttributionImpl.call_saveImpression(instance, options);
    }

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_measureConversion",
        "call_saveImpression",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_aggregationServices = false, // AttributionImpl.get_aggregationServices is a NotImplemented stub
        .call_measureConversion = false, // AttributionImpl.call_measureConversion is a NotImplemented stub
        .call_saveImpression = false, // AttributionImpl.call_saveImpression is a NotImplemented stub
    };
};
