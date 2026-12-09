//! Generated from: web-locks.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const LockManagerImpl = @import("impls").LockManager;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const LockOptions = @import("dictionaries").LockOptions;
const LockGrantedCallback = @import("callbacks").LockGrantedCallback;
const DOMString = @import("typedefs").DOMString;
const LockManagerSnapshot = @import("dictionaries").LockManagerSnapshot;

pub const LockManager = struct {
    pub const Meta = struct {
        pub const name = "LockManager";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "SecureContext" },
            .{ .name = "Exposed", .value = .{ .identifier_list = &.{ "Window", "Worker" } } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{
            .Window = true,
            .Worker = true,
        };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("LockManager", implemented, .{});

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "request", "call_request", 2 },
            .{ "query", "call_query", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "request",
            "query",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("LockManager", implemented, .{});

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("LockManager", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*LockManagerImpl.InternalState = null,
        },
    );

    const delegates = .{
        .call_query = if (implemented.call_query) &call_query else null,
        .call_request = if (implemented.call_request) &call_request else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("LockManager has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(LockManagerImpl, "init") and @hasDecl(LockManagerImpl, "initOwn")) @compileError("LockManagerImpl defines both init and initOwn");
        if (comptime @hasDecl(LockManagerImpl, "init")) return LockManagerImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(LockManagerImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try LockManagerImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(LockManagerImpl, "init")) return false;
        if (comptime @hasDecl(LockManagerImpl, "construction_args")) {
            inline for (LockManagerImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(LockManagerImpl, "deinit") and @hasDecl(LockManagerImpl, "deinitOwn")) @compileError("LockManagerImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(LockManagerImpl, "deinit")) return LockManagerImpl.deinit(instance);
        if (comptime @hasDecl(LockManagerImpl, "deinitOwn")) LockManagerImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "LockManager")) {
            if (comptime @hasDecl(impls.LockManager, "installHooks")) impls.LockManager.installHooks();
        }
    }

    pub fn call_query(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_query) @compileError("LockManagerImpl declares no call_query: LockManager.query is not implemented");
        return try LockManagerImpl.call_query(instance);
    }

    pub fn call_request(instance: *runtime.Instance, name: runtime.DOMString, callback: LockGrantedCallback) anyerror!runtime.JSValue {
        if (comptime !implemented.call_request) @compileError("LockManagerImpl declares no call_request: LockManager.request is not implemented");

        return try LockManagerImpl.call_request(instance, name, callback);
    }

    pub fn call_request__1(instance: *runtime.Instance, name: runtime.DOMString, options: LockOptions, callback: LockGrantedCallback) anyerror!runtime.JSValue {
        if (comptime @hasDecl(LockManagerImpl, "call_request__1")) {
            return try LockManagerImpl.call_request__1(instance, name, options, callback);
        } else {
            return error.NotImplemented;
        }
    }

    /// WebIDL overload sets: every overload of each overloaded operation,
    /// in IDL order, for the overload resolution algorithm
    /// (webidl.overload_resolution). The binding is installed for the first
    /// overload and forwards to the one the arguments select.
    pub const overloads = .{
        .{ "request", &[_]webidl.overload_resolution.Overload{
            .{ .function = "call_request", .args = &.{ .{ .kinds = &.{.string} }, .{ .kinds = &.{.callback_function} } } },
            .{ .function = "call_request__1", .implemented = @hasDecl(LockManagerImpl, "call_request__1"), .args = &.{ .{ .kinds = &.{.string} }, .{ .kinds = &.{.dictionary} }, .{ .kinds = &.{.callback_function} } } },
        } },
    };

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_query",
        "call_request",
        "call_request__1",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .call_query = @hasDecl(LockManagerImpl, "call_query"),
        .call_request = webidl.exposure.overloadSet("LockManager", "request", .{ @hasDecl(LockManagerImpl, "call_request"), @hasDecl(LockManagerImpl, "call_request__1") }),
    };
};
