//! Generated from: push-api.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const PushSubscriptionOptionsImpl = @import("impls").PushSubscriptionOptions;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");

pub const PushSubscriptionOptions = struct {
    pub const Meta = struct {
        pub const name = "PushSubscriptionOptions";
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
        pub const properties = webidl.exposure.attributes("PushSubscriptionOptions", implemented, .{
            .{ "userVisibleOnly", "get_userVisibleOnly", null },
            .{ "applicationServerKey", "get_applicationServerKey", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("PushSubscriptionOptions", implemented, .{
            .{ "userVisibleOnly", "get_userVisibleOnly", null },
            .{ "applicationServerKey", "get_applicationServerKey", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("PushSubscriptionOptions", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            cached_applicationServerKey: ?runtime.JSValue = null,
            _internal: ?*PushSubscriptionOptionsImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_applicationServerKey = if (implemented.get_applicationServerKey) &get_applicationServerKey else null,
        .get_userVisibleOnly = if (implemented.get_userVisibleOnly) &get_userVisibleOnly else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("PushSubscriptionOptions has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(PushSubscriptionOptionsImpl, "init") and @hasDecl(PushSubscriptionOptionsImpl, "initOwn")) @compileError("PushSubscriptionOptionsImpl defines both init and initOwn");
        if (comptime @hasDecl(PushSubscriptionOptionsImpl, "init")) return PushSubscriptionOptionsImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(PushSubscriptionOptionsImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try PushSubscriptionOptionsImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(PushSubscriptionOptionsImpl, "init")) return false;
        if (comptime @hasDecl(PushSubscriptionOptionsImpl, "construction_args")) {
            inline for (PushSubscriptionOptionsImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(PushSubscriptionOptionsImpl, "deinit") and @hasDecl(PushSubscriptionOptionsImpl, "deinitOwn")) @compileError("PushSubscriptionOptionsImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(PushSubscriptionOptionsImpl, "deinit")) return PushSubscriptionOptionsImpl.deinit(instance);
        if (comptime @hasDecl(PushSubscriptionOptionsImpl, "deinitOwn")) PushSubscriptionOptionsImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "PushSubscriptionOptions")) {
            if (comptime @hasDecl(impls.PushSubscriptionOptions, "installHooks")) impls.PushSubscriptionOptions.installHooks();
        }
    }

    pub fn get_userVisibleOnly(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_userVisibleOnly) @compileError("PushSubscriptionOptionsImpl declares no get_userVisibleOnly: PushSubscriptionOptions.userVisibleOnly is not implemented");
        return try PushSubscriptionOptionsImpl.get_userVisibleOnly(instance);
    }

    /// Extended attributes: [SameObject]
    pub fn get_applicationServerKey(instance: *runtime.Instance) anyerror!?runtime.JSValue {
        if (comptime !implemented.get_applicationServerKey) @compileError("PushSubscriptionOptionsImpl declares no get_applicationServerKey: PushSubscriptionOptions.applicationServerKey is not implemented");
        return try PushSubscriptionOptionsImpl.get_applicationServerKey(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_userVisibleOnly = false, // PushSubscriptionOptionsImpl.get_userVisibleOnly is a NotImplemented stub
        .get_applicationServerKey = @hasDecl(PushSubscriptionOptionsImpl, "get_applicationServerKey"),
    };
};
