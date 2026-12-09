//! Generated from: permissions-policy.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const PermissionsPolicyImpl = @import("impls").PermissionsPolicy;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const DOMString = @import("typedefs").DOMString;

pub const PermissionsPolicy = struct {
    pub const Meta = struct {
        pub const name = "PermissionsPolicy";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("PermissionsPolicy", implemented, .{});

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "allowsFeature", "call_allowsFeature", 1 },
            .{ "features", "call_features", 0 },
            .{ "allowedFeatures", "call_allowedFeatures", 0 },
            .{ "getAllowlistForFeature", "call_getAllowlistForFeature", 1 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "allowsFeature",
            "features",
            "allowedFeatures",
            "getAllowlistForFeature",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("PermissionsPolicy", implemented, .{});

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("PermissionsPolicy", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*PermissionsPolicyImpl.InternalState = null,
        },
    );

    const delegates = .{
        .call_allowedFeatures = if (implemented.call_allowedFeatures) &call_allowedFeatures else null,
        .call_allowsFeature = if (implemented.call_allowsFeature) &call_allowsFeature else null,
        .call_features = if (implemented.call_features) &call_features else null,
        .call_getAllowlistForFeature = if (implemented.call_getAllowlistForFeature) &call_getAllowlistForFeature else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("PermissionsPolicy has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(PermissionsPolicyImpl, "init") and @hasDecl(PermissionsPolicyImpl, "initOwn")) @compileError("PermissionsPolicyImpl defines both init and initOwn");
        if (comptime @hasDecl(PermissionsPolicyImpl, "init")) return PermissionsPolicyImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(PermissionsPolicyImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try PermissionsPolicyImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(PermissionsPolicyImpl, "init")) return false;
        if (comptime @hasDecl(PermissionsPolicyImpl, "construction_args")) {
            inline for (PermissionsPolicyImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(PermissionsPolicyImpl, "deinit") and @hasDecl(PermissionsPolicyImpl, "deinitOwn")) @compileError("PermissionsPolicyImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(PermissionsPolicyImpl, "deinit")) return PermissionsPolicyImpl.deinit(instance);
        if (comptime @hasDecl(PermissionsPolicyImpl, "deinitOwn")) PermissionsPolicyImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "PermissionsPolicy")) {
            if (comptime @hasDecl(impls.PermissionsPolicy, "installHooks")) impls.PermissionsPolicy.installHooks();
        }
    }

    pub fn call_features(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_features) @compileError("PermissionsPolicyImpl declares no call_features: PermissionsPolicy.features is not implemented");
        return try PermissionsPolicyImpl.call_features(instance);
    }

    pub fn call_getAllowlistForFeature(instance: *runtime.Instance, feature: runtime.DOMString) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getAllowlistForFeature) @compileError("PermissionsPolicyImpl declares no call_getAllowlistForFeature: PermissionsPolicy.getAllowlistForFeature is not implemented");

        return try PermissionsPolicyImpl.call_getAllowlistForFeature(instance, feature);
    }

    pub fn call_allowedFeatures(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_allowedFeatures) @compileError("PermissionsPolicyImpl declares no call_allowedFeatures: PermissionsPolicy.allowedFeatures is not implemented");
        return try PermissionsPolicyImpl.call_allowedFeatures(instance);
    }

    pub fn call_allowsFeature(instance: *runtime.Instance, feature: runtime.DOMString, origin: webidl.Opt(runtime.DOMString)) anyerror!bool {
        if (comptime !implemented.call_allowsFeature) @compileError("PermissionsPolicyImpl declares no call_allowsFeature: PermissionsPolicy.allowsFeature is not implemented");

        return try PermissionsPolicyImpl.call_allowsFeature(instance, feature, origin);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .call_features = false, // PermissionsPolicyImpl.call_features is a NotImplemented stub
        .call_getAllowlistForFeature = false, // PermissionsPolicyImpl.call_getAllowlistForFeature is a NotImplemented stub
        .call_allowedFeatures = false, // PermissionsPolicyImpl.call_allowedFeatures is a NotImplemented stub
        .call_allowsFeature = false, // PermissionsPolicyImpl.call_allowsFeature is a NotImplemented stub
    };
};
