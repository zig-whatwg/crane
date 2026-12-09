//! Generated from: credential-management.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const CredentialsContainerImpl = @import("impls").CredentialsContainer;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const CredentialCreationOptions = @import("dictionaries").CredentialCreationOptions;
const Credential = @import("interfaces").Credential;
const CredentialRequestOptions = @import("dictionaries").CredentialRequestOptions;

pub const CredentialsContainer = struct {
    pub const Meta = struct {
        pub const name = "CredentialsContainer";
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
        pub const properties = webidl.exposure.attributes("CredentialsContainer", implemented, .{});

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "get", "call_get", 0 },
            .{ "store", "call_store", 1 },
            .{ "create", "call_create", 0 },
            .{ "preventSilentAccess", "call_preventSilentAccess", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "get",
            "store",
            "create",
            "preventSilentAccess",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("CredentialsContainer", implemented, .{});

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("CredentialsContainer", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*CredentialsContainerImpl.InternalState = null,
        },
    );

    const delegates = .{
        .call_create = if (implemented.call_create) &call_create else null,
        .call_get = if (implemented.call_get) &call_get else null,
        .call_preventSilentAccess = if (implemented.call_preventSilentAccess) &call_preventSilentAccess else null,
        .call_store = if (implemented.call_store) &call_store else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("CredentialsContainer has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(CredentialsContainerImpl, "init") and @hasDecl(CredentialsContainerImpl, "initOwn")) @compileError("CredentialsContainerImpl defines both init and initOwn");
        if (comptime @hasDecl(CredentialsContainerImpl, "init")) return CredentialsContainerImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(CredentialsContainerImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try CredentialsContainerImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(CredentialsContainerImpl, "init")) return false;
        if (comptime @hasDecl(CredentialsContainerImpl, "construction_args")) {
            inline for (CredentialsContainerImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(CredentialsContainerImpl, "deinit") and @hasDecl(CredentialsContainerImpl, "deinitOwn")) @compileError("CredentialsContainerImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(CredentialsContainerImpl, "deinit")) return CredentialsContainerImpl.deinit(instance);
        if (comptime @hasDecl(CredentialsContainerImpl, "deinitOwn")) CredentialsContainerImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "CredentialsContainer")) {
            if (comptime @hasDecl(impls.CredentialsContainer, "installHooks")) impls.CredentialsContainer.installHooks();
        }
    }

    pub fn call_get(instance: *runtime.Instance, options: webidl.Opt(CredentialRequestOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_get) @compileError("CredentialsContainerImpl declares no call_get: CredentialsContainer.get is not implemented");

        return try CredentialsContainerImpl.call_get(instance, options);
    }

    pub fn call_store(instance: *runtime.Instance, credential: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_store) @compileError("CredentialsContainerImpl declares no call_store: CredentialsContainer.store is not implemented");

        return try CredentialsContainerImpl.call_store(instance, credential);
    }

    pub fn call_preventSilentAccess(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_preventSilentAccess) @compileError("CredentialsContainerImpl declares no call_preventSilentAccess: CredentialsContainer.preventSilentAccess is not implemented");
        return try CredentialsContainerImpl.call_preventSilentAccess(instance);
    }

    pub fn call_create(instance: *runtime.Instance, options: webidl.Opt(CredentialCreationOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_create) @compileError("CredentialsContainerImpl declares no call_create: CredentialsContainer.create is not implemented");

        return try CredentialsContainerImpl.call_create(instance, options);
    }

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "call_store", 0, "Credential" },
    };

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_get",
        "call_store",
        "call_preventSilentAccess",
        "call_create",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .call_get = @hasDecl(CredentialsContainerImpl, "call_get"),
        .call_store = @hasDecl(CredentialsContainerImpl, "call_store"),
        .call_preventSilentAccess = @hasDecl(CredentialsContainerImpl, "call_preventSilentAccess"),
        .call_create = @hasDecl(CredentialsContainerImpl, "call_create"),
    };
};
