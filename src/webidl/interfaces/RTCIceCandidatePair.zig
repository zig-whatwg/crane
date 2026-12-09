//! Generated from: webrtc.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const RTCIceCandidatePairImpl = @import("impls").RTCIceCandidatePair;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const RTCIceCandidate = @import("interfaces").RTCIceCandidate;

pub const RTCIceCandidatePair = struct {
    pub const Meta = struct {
        pub const name = "RTCIceCandidatePair";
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
        pub const properties = webidl.exposure.attributes("RTCIceCandidatePair", implemented, .{
            .{ "local", "get_local", null },
            .{ "remote", "get_remote", null },
        });

        /// [SameObject] attributes whose child the owner keeps (in its State, its rare
        /// data or its impl): the binding ties the child's wrapper to the owner's.
        pub const same_object_attributes = .{
            "local",
            "remote",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("RTCIceCandidatePair", implemented, .{
            .{ "local", "get_local", null },
            .{ "remote", "get_remote", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("RTCIceCandidatePair", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            cached_local: ?*runtime.Instance = null,
            cached_remote: ?*runtime.Instance = null,
            _internal: ?*RTCIceCandidatePairImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_local = if (implemented.get_local) &get_local else null,
        .get_remote = if (implemented.get_remote) &get_remote else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("RTCIceCandidatePair has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(RTCIceCandidatePairImpl, "init") and @hasDecl(RTCIceCandidatePairImpl, "initOwn")) @compileError("RTCIceCandidatePairImpl defines both init and initOwn");
        if (comptime @hasDecl(RTCIceCandidatePairImpl, "init")) return RTCIceCandidatePairImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(RTCIceCandidatePairImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try RTCIceCandidatePairImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(RTCIceCandidatePairImpl, "init")) return false;
        if (comptime @hasDecl(RTCIceCandidatePairImpl, "construction_args")) {
            inline for (RTCIceCandidatePairImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(RTCIceCandidatePairImpl, "deinit") and @hasDecl(RTCIceCandidatePairImpl, "deinitOwn")) @compileError("RTCIceCandidatePairImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(RTCIceCandidatePairImpl, "deinit")) return RTCIceCandidatePairImpl.deinit(instance);
        if (comptime @hasDecl(RTCIceCandidatePairImpl, "deinitOwn")) RTCIceCandidatePairImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "RTCIceCandidatePair")) {
            if (comptime @hasDecl(impls.RTCIceCandidatePair, "installHooks")) impls.RTCIceCandidatePair.installHooks();
        }
    }

    /// Extended attributes: [SameObject]
    pub fn get_local(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_local) @compileError("RTCIceCandidatePairImpl declares no get_local: RTCIceCandidatePair.local is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_local) |cached| {
            return cached;
        }
        const value = try RTCIceCandidatePairImpl.get_local(instance);
        try @import("dom").same_object_cache.made(instance, value, "local", .impl_keeps);
        state.own.cached_local = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_remote(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_remote) @compileError("RTCIceCandidatePairImpl declares no get_remote: RTCIceCandidatePair.remote is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_remote) |cached| {
            return cached;
        }
        const value = try RTCIceCandidatePairImpl.get_remote(instance);
        try @import("dom").same_object_cache.made(instance, value, "remote", .impl_keeps);
        state.own.cached_remote = value;
        return value;
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_local = false, // RTCIceCandidatePairImpl.get_local is a NotImplemented stub
        .get_remote = false, // RTCIceCandidatePairImpl.get_remote is a NotImplemented stub
    };
};
