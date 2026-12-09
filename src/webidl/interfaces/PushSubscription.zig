//! Generated from: push-api.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const PushSubscriptionImpl = @import("impls").PushSubscription;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const EpochTimeStamp = @import("typedefs").EpochTimeStamp;
const PushSubscriptionOptions = @import("interfaces").PushSubscriptionOptions;
const PushSubscriptionJSON = @import("dictionaries").PushSubscriptionJSON;
const USVString = @import("typedefs").USVString;
const PushEncryptionKeyName = @import("enums").PushEncryptionKeyName;

pub const PushSubscription = struct {
    pub const Meta = struct {
        pub const name = "PushSubscription";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier_list = &.{ "Window", "Worker" } } },
            .{ .name = "SecureContext" },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{
            .Window = true,
            .Worker = true,
        };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("PushSubscription", implemented, .{
            .{ "endpoint", "get_endpoint", null },
            .{ "expirationTime", "get_expirationTime", null },
            .{ "options", "get_options", null },
        });

        /// [SameObject] attributes whose child the owner keeps (in its State, its rare
        /// data or its impl): the binding ties the child's wrapper to the owner's.
        pub const same_object_attributes = .{
            "options",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "getKey", "call_getKey", 1 },
            .{ "unsubscribe", "call_unsubscribe", 0 },
            .{ "toJSON", "call_toJSON", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "getKey",
            "unsubscribe",
            "toJSON",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("PushSubscription", implemented, .{
            .{ "endpoint", "get_endpoint", null },
            .{ "expirationTime", "get_expirationTime", null },
            .{ "options", "get_options", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("PushSubscription", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            cached_options: ?*runtime.Instance = null,
            _internal: ?*PushSubscriptionImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_endpoint = if (implemented.get_endpoint) &get_endpoint else null,
        .get_expirationTime = if (implemented.get_expirationTime) &get_expirationTime else null,
        .get_options = if (implemented.get_options) &get_options else null,

        .call_getKey = if (implemented.call_getKey) &call_getKey else null,
        .call_toJSON = if (implemented.call_toJSON) &call_toJSON else null,
        .call_unsubscribe = if (implemented.call_unsubscribe) &call_unsubscribe else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("PushSubscription has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(PushSubscriptionImpl, "init") and @hasDecl(PushSubscriptionImpl, "initOwn")) @compileError("PushSubscriptionImpl defines both init and initOwn");
        if (comptime @hasDecl(PushSubscriptionImpl, "init")) return PushSubscriptionImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(PushSubscriptionImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try PushSubscriptionImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(PushSubscriptionImpl, "init")) return false;
        if (comptime @hasDecl(PushSubscriptionImpl, "construction_args")) {
            inline for (PushSubscriptionImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(PushSubscriptionImpl, "deinit") and @hasDecl(PushSubscriptionImpl, "deinitOwn")) @compileError("PushSubscriptionImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(PushSubscriptionImpl, "deinit")) return PushSubscriptionImpl.deinit(instance);
        if (comptime @hasDecl(PushSubscriptionImpl, "deinitOwn")) PushSubscriptionImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "PushSubscription")) {
            if (comptime @hasDecl(impls.PushSubscription, "installHooks")) impls.PushSubscription.installHooks();
        }
    }

    pub fn get_endpoint(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_endpoint) @compileError("PushSubscriptionImpl declares no get_endpoint: PushSubscription.endpoint is not implemented");
        return try PushSubscriptionImpl.get_endpoint(instance);
    }

    pub fn get_expirationTime(instance: *runtime.Instance) anyerror!?EpochTimeStamp {
        if (comptime !implemented.get_expirationTime) @compileError("PushSubscriptionImpl declares no get_expirationTime: PushSubscription.expirationTime is not implemented");
        return try PushSubscriptionImpl.get_expirationTime(instance);
    }

    /// Extended attributes: [SameObject]
    pub fn get_options(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_options) @compileError("PushSubscriptionImpl declares no get_options: PushSubscription.options is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_options) |cached| {
            return cached;
        }
        const value = try PushSubscriptionImpl.get_options(instance);
        try @import("dom").same_object_cache.made(instance, value, "options", .impl_keeps);
        state.own.cached_options = value;
        return value;
    }

    pub fn call_toJSON(instance: *runtime.Instance) anyerror!PushSubscriptionJSON {
        if (comptime !implemented.call_toJSON) @compileError("PushSubscriptionImpl declares no call_toJSON: PushSubscription.toJSON is not implemented");
        return try PushSubscriptionImpl.call_toJSON(instance);
    }

    pub fn call_unsubscribe(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_unsubscribe) @compileError("PushSubscriptionImpl declares no call_unsubscribe: PushSubscription.unsubscribe is not implemented");
        return try PushSubscriptionImpl.call_unsubscribe(instance);
    }

    pub fn call_getKey(instance: *runtime.Instance, name: PushEncryptionKeyName) anyerror!?runtime.JSValue {
        if (comptime !implemented.call_getKey) @compileError("PushSubscriptionImpl declares no call_getKey: PushSubscription.getKey is not implemented");

        return try PushSubscriptionImpl.call_getKey(instance, name);
    }

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_unsubscribe",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_endpoint = false, // PushSubscriptionImpl.get_endpoint is a NotImplemented stub
        .get_expirationTime = @hasDecl(PushSubscriptionImpl, "get_expirationTime"),
        .get_options = false, // PushSubscriptionImpl.get_options is a NotImplemented stub
        .call_toJSON = false, // PushSubscriptionImpl.call_toJSON is a NotImplemented stub
        .call_unsubscribe = false, // PushSubscriptionImpl.call_unsubscribe is a NotImplemented stub
        .call_getKey = @hasDecl(PushSubscriptionImpl, "call_getKey"),
    };
};
