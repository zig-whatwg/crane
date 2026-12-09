//! Generated from: webauthn.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const AuthenticatorAttestationResponseImpl = @import("impls").AuthenticatorAttestationResponse;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const AuthenticatorResponse = @import("interfaces").AuthenticatorResponse;
const COSEAlgorithmIdentifier = @import("typedefs").COSEAlgorithmIdentifier;
const DOMString = @import("typedefs").DOMString;

pub const AuthenticatorAttestationResponse = struct {
    pub const Meta = struct {
        pub const name = "AuthenticatorAttestationResponse";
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
        pub const properties = webidl.exposure.attributes("AuthenticatorAttestationResponse", implemented, .{
            .{ "attestationObject", "get_attestationObject", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "getTransports", "call_getTransports", 0 },
            .{ "getAuthenticatorData", "call_getAuthenticatorData", 0 },
            .{ "getPublicKey", "call_getPublicKey", 0 },
            .{ "getPublicKeyAlgorithm", "call_getPublicKeyAlgorithm", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "getTransports",
            "getAuthenticatorData",
            "getPublicKey",
            "getPublicKeyAlgorithm",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("AuthenticatorAttestationResponse", implemented, .{
            .{ "attestationObject", "get_attestationObject", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("AuthenticatorAttestationResponse", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            cached_attestationObject: ?runtime.JSValue = null,
            _internal: ?*AuthenticatorAttestationResponseImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_attestationObject = if (implemented.get_attestationObject) &get_attestationObject else null,

        .call_getAuthenticatorData = if (implemented.call_getAuthenticatorData) &call_getAuthenticatorData else null,
        .call_getPublicKey = if (implemented.call_getPublicKey) &call_getPublicKey else null,
        .call_getPublicKeyAlgorithm = if (implemented.call_getPublicKeyAlgorithm) &call_getPublicKeyAlgorithm else null,
        .call_getTransports = if (implemented.call_getTransports) &call_getTransports else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("AuthenticatorAttestationResponse has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(AuthenticatorAttestationResponseImpl, "init") and @hasDecl(AuthenticatorAttestationResponseImpl, "initOwn")) @compileError("AuthenticatorAttestationResponseImpl defines both init and initOwn");
        if (comptime @hasDecl(AuthenticatorAttestationResponseImpl, "init")) return AuthenticatorAttestationResponseImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(AuthenticatorAttestationResponseImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try AuthenticatorAttestationResponseImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(AuthenticatorAttestationResponseImpl, "init")) return false;
        if (comptime @hasDecl(AuthenticatorAttestationResponseImpl, "construction_args")) {
            inline for (AuthenticatorAttestationResponseImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(AuthenticatorAttestationResponseImpl, "deinit") and @hasDecl(AuthenticatorAttestationResponseImpl, "deinitOwn")) @compileError("AuthenticatorAttestationResponseImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(AuthenticatorAttestationResponseImpl, "deinit")) return AuthenticatorAttestationResponseImpl.deinit(instance);
        if (comptime @hasDecl(AuthenticatorAttestationResponseImpl, "deinitOwn")) AuthenticatorAttestationResponseImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "AuthenticatorAttestationResponse")) {
            if (comptime @hasDecl(impls.AuthenticatorAttestationResponse, "installHooks")) impls.AuthenticatorAttestationResponse.installHooks();
        }
    }

    /// Extended attributes: [SameObject]
    pub fn get_attestationObject(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_attestationObject) @compileError("AuthenticatorAttestationResponseImpl declares no get_attestationObject: AuthenticatorAttestationResponse.attestationObject is not implemented");
        return try AuthenticatorAttestationResponseImpl.get_attestationObject(instance);
    }

    pub fn call_getTransports(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getTransports) @compileError("AuthenticatorAttestationResponseImpl declares no call_getTransports: AuthenticatorAttestationResponse.getTransports is not implemented");
        return try AuthenticatorAttestationResponseImpl.call_getTransports(instance);
    }

    pub fn call_getPublicKeyAlgorithm(instance: *runtime.Instance) anyerror!COSEAlgorithmIdentifier {
        if (comptime !implemented.call_getPublicKeyAlgorithm) @compileError("AuthenticatorAttestationResponseImpl declares no call_getPublicKeyAlgorithm: AuthenticatorAttestationResponse.getPublicKeyAlgorithm is not implemented");
        return try AuthenticatorAttestationResponseImpl.call_getPublicKeyAlgorithm(instance);
    }

    pub fn call_getPublicKey(instance: *runtime.Instance) anyerror!?runtime.JSValue {
        if (comptime !implemented.call_getPublicKey) @compileError("AuthenticatorAttestationResponseImpl declares no call_getPublicKey: AuthenticatorAttestationResponse.getPublicKey is not implemented");
        return try AuthenticatorAttestationResponseImpl.call_getPublicKey(instance);
    }

    pub fn call_getAuthenticatorData(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getAuthenticatorData) @compileError("AuthenticatorAttestationResponseImpl declares no call_getAuthenticatorData: AuthenticatorAttestationResponse.getAuthenticatorData is not implemented");
        return try AuthenticatorAttestationResponseImpl.call_getAuthenticatorData(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_attestationObject = @hasDecl(AuthenticatorAttestationResponseImpl, "get_attestationObject"),
        .call_getTransports = @hasDecl(AuthenticatorAttestationResponseImpl, "call_getTransports"),
        .call_getPublicKeyAlgorithm = @hasDecl(AuthenticatorAttestationResponseImpl, "call_getPublicKeyAlgorithm"),
        .call_getPublicKey = @hasDecl(AuthenticatorAttestationResponseImpl, "call_getPublicKey"),
        .call_getAuthenticatorData = @hasDecl(AuthenticatorAttestationResponseImpl, "call_getAuthenticatorData"),
    };
};
