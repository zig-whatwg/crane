//! Generated from: webauthn.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const AuthenticatorAssertionResponseImpl = @import("impls").AuthenticatorAssertionResponse;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const AuthenticatorResponse = @import("interfaces").AuthenticatorResponse;

pub const AuthenticatorAssertionResponse = struct {
    pub const Meta = struct {
        pub const name = "AuthenticatorAssertionResponse";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = AuthenticatorResponse.State;
        pub const ParentInterface = AuthenticatorResponse;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "SecureContext" },
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("AuthenticatorAssertionResponse", implemented, .{
            .{ "authenticatorData", "get_authenticatorData", null },
            .{ "signature", "get_signature", null },
            .{ "userHandle", "get_userHandle", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("AuthenticatorAssertionResponse", implemented, .{
            .{ "authenticatorData", "get_authenticatorData", null },
            .{ "signature", "get_signature", null },
            .{ "userHandle", "get_userHandle", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("AuthenticatorAssertionResponse", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            cached_authenticatorData: ?runtime.JSValue = null,
            cached_signature: ?runtime.JSValue = null,
            cached_userHandle: ?runtime.JSValue = null,
            _internal: ?*AuthenticatorAssertionResponseImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_authenticatorData = if (implemented.get_authenticatorData) &get_authenticatorData else null,
        .get_signature = if (implemented.get_signature) &get_signature else null,
        .get_userHandle = if (implemented.get_userHandle) &get_userHandle else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("AuthenticatorAssertionResponse has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(AuthenticatorAssertionResponseImpl, "init") and @hasDecl(AuthenticatorAssertionResponseImpl, "initOwn")) @compileError("AuthenticatorAssertionResponseImpl defines both init and initOwn");
        if (comptime @hasDecl(AuthenticatorAssertionResponseImpl, "init")) return AuthenticatorAssertionResponseImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(AuthenticatorAssertionResponseImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try AuthenticatorAssertionResponseImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(AuthenticatorAssertionResponseImpl, "init")) return false;
        if (comptime @hasDecl(AuthenticatorAssertionResponseImpl, "construction_args")) {
            inline for (AuthenticatorAssertionResponseImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(AuthenticatorAssertionResponseImpl, "deinit") and @hasDecl(AuthenticatorAssertionResponseImpl, "deinitOwn")) @compileError("AuthenticatorAssertionResponseImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(AuthenticatorAssertionResponseImpl, "deinit")) return AuthenticatorAssertionResponseImpl.deinit(instance);
        if (comptime @hasDecl(AuthenticatorAssertionResponseImpl, "deinitOwn")) AuthenticatorAssertionResponseImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "AuthenticatorAssertionResponse")) {
            if (comptime @hasDecl(impls.AuthenticatorAssertionResponse, "installHooks")) impls.AuthenticatorAssertionResponse.installHooks();
        }
    }

    /// Extended attributes: [SameObject]
    pub fn get_authenticatorData(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_authenticatorData) @compileError("AuthenticatorAssertionResponseImpl declares no get_authenticatorData: AuthenticatorAssertionResponse.authenticatorData is not implemented");
        return try AuthenticatorAssertionResponseImpl.get_authenticatorData(instance);
    }

    /// Extended attributes: [SameObject]
    pub fn get_signature(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_signature) @compileError("AuthenticatorAssertionResponseImpl declares no get_signature: AuthenticatorAssertionResponse.signature is not implemented");
        return try AuthenticatorAssertionResponseImpl.get_signature(instance);
    }

    /// Extended attributes: [SameObject]
    pub fn get_userHandle(instance: *runtime.Instance) anyerror!?runtime.JSValue {
        if (comptime !implemented.get_userHandle) @compileError("AuthenticatorAssertionResponseImpl declares no get_userHandle: AuthenticatorAssertionResponse.userHandle is not implemented");
        return try AuthenticatorAssertionResponseImpl.get_userHandle(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_authenticatorData = @hasDecl(AuthenticatorAssertionResponseImpl, "get_authenticatorData"),
        .get_signature = @hasDecl(AuthenticatorAssertionResponseImpl, "get_signature"),
        .get_userHandle = @hasDecl(AuthenticatorAssertionResponseImpl, "get_userHandle"),
    };
};
