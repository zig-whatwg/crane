//! Generated from: encrypted-media.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const MediaKeysImpl = @import("impls").MediaKeys;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const MediaKeySession = @import("interfaces").MediaKeySession;
const MediaKeySessionType = @import("enums").MediaKeySessionType;
const MediaKeyStatus = @import("enums").MediaKeyStatus;
const MediaKeysPolicy = @import("dictionaries").MediaKeysPolicy;
const BufferSource = @import("typedefs").BufferSource;

pub const MediaKeys = struct {
    pub const Meta = struct {
        pub const name = "MediaKeys";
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
        pub const properties = webidl.exposure.attributes("MediaKeys", implemented, .{});

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "createSession", "call_createSession", 0 },
            .{ "getStatusForPolicy", "call_getStatusForPolicy", 0 },
            .{ "setServerCertificate", "call_setServerCertificate", 1 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "createSession",
            "getStatusForPolicy",
            "setServerCertificate",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("MediaKeys", implemented, .{});

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("MediaKeys", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*MediaKeysImpl.InternalState = null,
        },
    );

    const delegates = .{
        .call_createSession = if (implemented.call_createSession) &call_createSession else null,
        .call_getStatusForPolicy = if (implemented.call_getStatusForPolicy) &call_getStatusForPolicy else null,
        .call_setServerCertificate = if (implemented.call_setServerCertificate) &call_setServerCertificate else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("MediaKeys has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(MediaKeysImpl, "init") and @hasDecl(MediaKeysImpl, "initOwn")) @compileError("MediaKeysImpl defines both init and initOwn");
        if (comptime @hasDecl(MediaKeysImpl, "init")) return MediaKeysImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(MediaKeysImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try MediaKeysImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(MediaKeysImpl, "init")) return false;
        if (comptime @hasDecl(MediaKeysImpl, "construction_args")) {
            inline for (MediaKeysImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(MediaKeysImpl, "deinit") and @hasDecl(MediaKeysImpl, "deinitOwn")) @compileError("MediaKeysImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(MediaKeysImpl, "deinit")) return MediaKeysImpl.deinit(instance);
        if (comptime @hasDecl(MediaKeysImpl, "deinitOwn")) MediaKeysImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "MediaKeys")) {
            if (comptime @hasDecl(impls.MediaKeys, "installHooks")) impls.MediaKeys.installHooks();
        }
    }

    pub fn call_setServerCertificate(instance: *runtime.Instance, serverCertificate: BufferSource) anyerror!runtime.JSValue {
        if (comptime !implemented.call_setServerCertificate) @compileError("MediaKeysImpl declares no call_setServerCertificate: MediaKeys.setServerCertificate is not implemented");

        return try MediaKeysImpl.call_setServerCertificate(instance, serverCertificate);
    }

    pub fn call_createSession(instance: *runtime.Instance, sessionType: webidl.Opt(MediaKeySessionType)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createSession) @compileError("MediaKeysImpl declares no call_createSession: MediaKeys.createSession is not implemented");

        return try MediaKeysImpl.call_createSession(instance, sessionType);
    }

    pub fn call_getStatusForPolicy(instance: *runtime.Instance, policy: webidl.Opt(MediaKeysPolicy)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getStatusForPolicy) @compileError("MediaKeysImpl declares no call_getStatusForPolicy: MediaKeys.getStatusForPolicy is not implemented");

        return try MediaKeysImpl.call_getStatusForPolicy(instance, policy);
    }

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_setServerCertificate",
        "call_getStatusForPolicy",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .call_setServerCertificate = false, // MediaKeysImpl.call_setServerCertificate is a NotImplemented stub
        .call_createSession = false, // MediaKeysImpl.call_createSession is a NotImplemented stub
        .call_getStatusForPolicy = false, // MediaKeysImpl.call_getStatusForPolicy is a NotImplemented stub
    };
};
