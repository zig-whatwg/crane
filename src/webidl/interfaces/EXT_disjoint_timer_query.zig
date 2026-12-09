//! Generated from: EXT_disjoint_timer_query.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const EXT_disjoint_timer_queryImpl = @import("impls").EXT_disjoint_timer_query;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const GLenum = @import("typedefs").GLenum;
const WebGLTimerQueryEXT = @import("interfaces").WebGLTimerQueryEXT;

pub const EXT_disjoint_timer_query = struct {
    pub const Meta = struct {
        pub const name = "EXT_disjoint_timer_query";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier_list = &.{ "Window", "Worker" } } },
            .{ .name = "LegacyNoInterfaceObject" },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{
            .Window = true,
            .Worker = true,
        };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("EXT_disjoint_timer_query", implemented, .{});

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "createQueryEXT", "call_createQueryEXT", 0 },
            .{ "deleteQueryEXT", "call_deleteQueryEXT", 1 },
            .{ "isQueryEXT", "call_isQueryEXT", 1 },
            .{ "beginQueryEXT", "call_beginQueryEXT", 2 },
            .{ "endQueryEXT", "call_endQueryEXT", 1 },
            .{ "queryCounterEXT", "call_queryCounterEXT", 2 },
            .{ "getQueryEXT", "call_getQueryEXT", 2 },
            .{ "getQueryObjectEXT", "call_getQueryObjectEXT", 2 },
        });

        /// Constants binding hints for V8Interface (JS name, getter fn name)
        pub const constants = .{
            .{ "QUERY_COUNTER_BITS_EXT", "get_QUERY_COUNTER_BITS_EXT" },
            .{ "CURRENT_QUERY_EXT", "get_CURRENT_QUERY_EXT" },
            .{ "QUERY_RESULT_EXT", "get_QUERY_RESULT_EXT" },
            .{ "QUERY_RESULT_AVAILABLE_EXT", "get_QUERY_RESULT_AVAILABLE_EXT" },
            .{ "TIME_ELAPSED_EXT", "get_TIME_ELAPSED_EXT" },
            .{ "TIMESTAMP_EXT", "get_TIMESTAMP_EXT" },
            .{ "GPU_DISJOINT_EXT", "get_GPU_DISJOINT_EXT" },
        };

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "createQueryEXT",
            "deleteQueryEXT",
            "isQueryEXT",
            "beginQueryEXT",
            "endQueryEXT",
            "queryCounterEXT",
            "getQueryEXT",
            "getQueryObjectEXT",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("EXT_disjoint_timer_query", implemented, .{});

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("EXT_disjoint_timer_query", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*EXT_disjoint_timer_queryImpl.InternalState = null,
        },
    );

    // ========================================
    // Constants (static getters)
    // ========================================

    /// WebIDL constant: const GLenum QUERY_COUNTER_BITS_EXT = 34916;
    pub fn get_QUERY_COUNTER_BITS_EXT() GLenum {
        return 34916;
    }

    /// WebIDL constant: const GLenum CURRENT_QUERY_EXT = 34917;
    pub fn get_CURRENT_QUERY_EXT() GLenum {
        return 34917;
    }

    /// WebIDL constant: const GLenum QUERY_RESULT_EXT = 34918;
    pub fn get_QUERY_RESULT_EXT() GLenum {
        return 34918;
    }

    /// WebIDL constant: const GLenum QUERY_RESULT_AVAILABLE_EXT = 34919;
    pub fn get_QUERY_RESULT_AVAILABLE_EXT() GLenum {
        return 34919;
    }

    /// WebIDL constant: const GLenum TIME_ELAPSED_EXT = 35007;
    pub fn get_TIME_ELAPSED_EXT() GLenum {
        return 35007;
    }

    /// WebIDL constant: const GLenum TIMESTAMP_EXT = 36392;
    pub fn get_TIMESTAMP_EXT() GLenum {
        return 36392;
    }

    /// WebIDL constant: const GLenum GPU_DISJOINT_EXT = 36795;
    pub fn get_GPU_DISJOINT_EXT() GLenum {
        return 36795;
    }

    const delegates = .{
        .get_CURRENT_QUERY_EXT = &get_CURRENT_QUERY_EXT,
        .get_GPU_DISJOINT_EXT = &get_GPU_DISJOINT_EXT,
        .get_QUERY_COUNTER_BITS_EXT = &get_QUERY_COUNTER_BITS_EXT,
        .get_QUERY_RESULT_AVAILABLE_EXT = &get_QUERY_RESULT_AVAILABLE_EXT,
        .get_QUERY_RESULT_EXT = &get_QUERY_RESULT_EXT,
        .get_TIMESTAMP_EXT = &get_TIMESTAMP_EXT,
        .get_TIME_ELAPSED_EXT = &get_TIME_ELAPSED_EXT,

        .call_beginQueryEXT = if (implemented.call_beginQueryEXT) &call_beginQueryEXT else null,
        .call_createQueryEXT = if (implemented.call_createQueryEXT) &call_createQueryEXT else null,
        .call_deleteQueryEXT = if (implemented.call_deleteQueryEXT) &call_deleteQueryEXT else null,
        .call_endQueryEXT = if (implemented.call_endQueryEXT) &call_endQueryEXT else null,
        .call_getQueryEXT = if (implemented.call_getQueryEXT) &call_getQueryEXT else null,
        .call_getQueryObjectEXT = if (implemented.call_getQueryObjectEXT) &call_getQueryObjectEXT else null,
        .call_isQueryEXT = if (implemented.call_isQueryEXT) &call_isQueryEXT else null,
        .call_queryCounterEXT = if (implemented.call_queryCounterEXT) &call_queryCounterEXT else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("EXT_disjoint_timer_query has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(EXT_disjoint_timer_queryImpl, "init") and @hasDecl(EXT_disjoint_timer_queryImpl, "initOwn")) @compileError("EXT_disjoint_timer_queryImpl defines both init and initOwn");
        if (comptime @hasDecl(EXT_disjoint_timer_queryImpl, "init")) return EXT_disjoint_timer_queryImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(EXT_disjoint_timer_queryImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try EXT_disjoint_timer_queryImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(EXT_disjoint_timer_queryImpl, "init")) return false;
        if (comptime @hasDecl(EXT_disjoint_timer_queryImpl, "construction_args")) {
            inline for (EXT_disjoint_timer_queryImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(EXT_disjoint_timer_queryImpl, "deinit") and @hasDecl(EXT_disjoint_timer_queryImpl, "deinitOwn")) @compileError("EXT_disjoint_timer_queryImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(EXT_disjoint_timer_queryImpl, "deinit")) return EXT_disjoint_timer_queryImpl.deinit(instance);
        if (comptime @hasDecl(EXT_disjoint_timer_queryImpl, "deinitOwn")) EXT_disjoint_timer_queryImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "EXT_disjoint_timer_query")) {
            if (comptime @hasDecl(impls.EXT_disjoint_timer_query, "installHooks")) impls.EXT_disjoint_timer_query.installHooks();
        }
    }

    pub fn call_getQueryObjectEXT(instance: *runtime.Instance, query: *runtime.Instance, pname: GLenum) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getQueryObjectEXT) @compileError("EXT_disjoint_timer_queryImpl declares no call_getQueryObjectEXT: EXT_disjoint_timer_query.getQueryObjectEXT is not implemented");

        return try EXT_disjoint_timer_queryImpl.call_getQueryObjectEXT(instance, query, pname);
    }

    pub fn call_queryCounterEXT(instance: *runtime.Instance, query: *runtime.Instance, target: GLenum) anyerror!void {
        if (comptime !implemented.call_queryCounterEXT) @compileError("EXT_disjoint_timer_queryImpl declares no call_queryCounterEXT: EXT_disjoint_timer_query.queryCounterEXT is not implemented");

        return try EXT_disjoint_timer_queryImpl.call_queryCounterEXT(instance, query, target);
    }

    pub fn call_beginQueryEXT(instance: *runtime.Instance, target: GLenum, query: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_beginQueryEXT) @compileError("EXT_disjoint_timer_queryImpl declares no call_beginQueryEXT: EXT_disjoint_timer_query.beginQueryEXT is not implemented");

        return try EXT_disjoint_timer_queryImpl.call_beginQueryEXT(instance, target, query);
    }

    pub fn call_createQueryEXT(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createQueryEXT) @compileError("EXT_disjoint_timer_queryImpl declares no call_createQueryEXT: EXT_disjoint_timer_query.createQueryEXT is not implemented");
        return try EXT_disjoint_timer_queryImpl.call_createQueryEXT(instance);
    }

    pub fn call_endQueryEXT(instance: *runtime.Instance, target: GLenum) anyerror!void {
        if (comptime !implemented.call_endQueryEXT) @compileError("EXT_disjoint_timer_queryImpl declares no call_endQueryEXT: EXT_disjoint_timer_query.endQueryEXT is not implemented");

        return try EXT_disjoint_timer_queryImpl.call_endQueryEXT(instance, target);
    }

    pub fn call_getQueryEXT(instance: *runtime.Instance, target: GLenum, pname: GLenum) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getQueryEXT) @compileError("EXT_disjoint_timer_queryImpl declares no call_getQueryEXT: EXT_disjoint_timer_query.getQueryEXT is not implemented");

        return try EXT_disjoint_timer_queryImpl.call_getQueryEXT(instance, target, pname);
    }

    /// Extended attributes: [WebGLHandlesContextLoss]
    pub fn call_isQueryEXT(instance: *runtime.Instance, query: ?*runtime.Instance) anyerror!bool {
        if (comptime !implemented.call_isQueryEXT) @compileError("EXT_disjoint_timer_queryImpl declares no call_isQueryEXT: EXT_disjoint_timer_query.isQueryEXT is not implemented");

        return try EXT_disjoint_timer_queryImpl.call_isQueryEXT(instance, query);
    }

    pub fn call_deleteQueryEXT(instance: *runtime.Instance, query: ?*runtime.Instance) anyerror!void {
        if (comptime !implemented.call_deleteQueryEXT) @compileError("EXT_disjoint_timer_queryImpl declares no call_deleteQueryEXT: EXT_disjoint_timer_query.deleteQueryEXT is not implemented");

        return try EXT_disjoint_timer_queryImpl.call_deleteQueryEXT(instance, query);
    }

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "call_getQueryObjectEXT", 0, "WebGLTimerQueryEXT" },
        .{ "call_queryCounterEXT", 0, "WebGLTimerQueryEXT" },
        .{ "call_beginQueryEXT", 1, "WebGLTimerQueryEXT" },
        .{ "call_isQueryEXT", 0, "WebGLTimerQueryEXT" },
        .{ "call_deleteQueryEXT", 0, "WebGLTimerQueryEXT" },
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .call_getQueryObjectEXT = false, // EXT_disjoint_timer_queryImpl.call_getQueryObjectEXT is a NotImplemented stub
        .call_queryCounterEXT = false, // EXT_disjoint_timer_queryImpl.call_queryCounterEXT is a NotImplemented stub
        .call_beginQueryEXT = false, // EXT_disjoint_timer_queryImpl.call_beginQueryEXT is a NotImplemented stub
        .call_createQueryEXT = false, // EXT_disjoint_timer_queryImpl.call_createQueryEXT is a NotImplemented stub
        .call_endQueryEXT = false, // EXT_disjoint_timer_queryImpl.call_endQueryEXT is a NotImplemented stub
        .call_getQueryEXT = false, // EXT_disjoint_timer_queryImpl.call_getQueryEXT is a NotImplemented stub
        .call_isQueryEXT = false, // EXT_disjoint_timer_queryImpl.call_isQueryEXT is a NotImplemented stub
        .call_deleteQueryEXT = false, // EXT_disjoint_timer_queryImpl.call_deleteQueryEXT is a NotImplemented stub
    };
};
