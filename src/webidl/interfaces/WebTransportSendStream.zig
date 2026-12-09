//! Generated from: webtransport.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const WebTransportSendStreamImpl = @import("impls").WebTransportSendStream;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const WritableStream = @import("interfaces").WritableStream;
const WebTransportSendStreamStats = @import("dictionaries").WebTransportSendStreamStats;
const QueuingStrategy = @import("dictionaries").QueuingStrategy;
const WebTransportWriter = @import("interfaces").WebTransportWriter;
const WritableStreamDefaultWriter = @import("interfaces").WritableStreamDefaultWriter;
const WebTransportSendGroup = @import("interfaces").WebTransportSendGroup;

pub const WebTransportSendStream = struct {
    pub const Meta = struct {
        pub const name = "WebTransportSendStream";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = WritableStream.State;
        pub const ParentInterface = WritableStream;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier_list = &.{ "Window", "Worker" } } },
            .{ .name = "SecureContext" },
            .{ .name = "Transferable" },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{
            .Window = true,
            .Worker = true,
        };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("WebTransportSendStream", implemented, .{
            .{ "sendGroup", "get_sendGroup", "set_sendGroup" },
            .{ "sendOrder", "get_sendOrder", "set_sendOrder" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "getStats", "call_getStats", 0 },
            .{ "getWriter", "call_getWriter", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "getStats",
            "getWriter",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "abort",
            "close",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("WebTransportSendStream", implemented, .{
            .{ "sendGroup", "get_sendGroup", "set_sendGroup" },
            .{ "sendOrder", "get_sendOrder", "set_sendOrder" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("WebTransportSendStream", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*WebTransportSendStreamImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_sendGroup = if (implemented.get_sendGroup) &get_sendGroup else null,
        .get_sendOrder = if (implemented.get_sendOrder) &get_sendOrder else null,

        .set_sendGroup = if (implemented.set_sendGroup) &set_sendGroup else null,
        .set_sendOrder = if (implemented.set_sendOrder) &set_sendOrder else null,

        .call_getStats = if (implemented.call_getStats) &call_getStats else null,
        .call_getWriter = if (implemented.call_getWriter) &call_getWriter else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("WebTransportSendStream has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(WebTransportSendStreamImpl, "init") and @hasDecl(WebTransportSendStreamImpl, "initOwn")) @compileError("WebTransportSendStreamImpl defines both init and initOwn");
        if (comptime @hasDecl(WebTransportSendStreamImpl, "init")) return WebTransportSendStreamImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(WebTransportSendStreamImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try WebTransportSendStreamImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(WebTransportSendStreamImpl, "init")) return false;
        if (comptime @hasDecl(WebTransportSendStreamImpl, "construction_args")) {
            inline for (WebTransportSendStreamImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(WebTransportSendStreamImpl, "deinit") and @hasDecl(WebTransportSendStreamImpl, "deinitOwn")) @compileError("WebTransportSendStreamImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(WebTransportSendStreamImpl, "deinit")) return WebTransportSendStreamImpl.deinit(instance);
        if (comptime @hasDecl(WebTransportSendStreamImpl, "deinitOwn")) WebTransportSendStreamImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "WebTransportSendStream")) {
            if (comptime @hasDecl(impls.WebTransportSendStream, "installHooks")) impls.WebTransportSendStream.installHooks();
        }
    }

    pub fn get_sendGroup(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_sendGroup) @compileError("WebTransportSendStreamImpl declares no get_sendGroup: WebTransportSendStream.sendGroup is not implemented");
        return try WebTransportSendStreamImpl.get_sendGroup(instance);
    }

    pub fn set_sendGroup(instance: *runtime.Instance, value: ?*runtime.Instance) anyerror!void {
        if (comptime !implemented.set_sendGroup) @compileError("WebTransportSendStreamImpl declares no set_sendGroup: WebTransportSendStream.sendGroup is not implemented");
        try WebTransportSendStreamImpl.set_sendGroup(instance, value);
    }

    pub fn get_sendOrder(instance: *runtime.Instance) anyerror!i64 {
        if (comptime !implemented.get_sendOrder) @compileError("WebTransportSendStreamImpl declares no get_sendOrder: WebTransportSendStream.sendOrder is not implemented");
        return try WebTransportSendStreamImpl.get_sendOrder(instance);
    }

    pub fn set_sendOrder(instance: *runtime.Instance, value: i64) anyerror!void {
        if (comptime !implemented.set_sendOrder) @compileError("WebTransportSendStreamImpl declares no set_sendOrder: WebTransportSendStream.sendOrder is not implemented");
        try WebTransportSendStreamImpl.set_sendOrder(instance, value);
    }

    pub fn call_getStats(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getStats) @compileError("WebTransportSendStreamImpl declares no call_getStats: WebTransportSendStream.getStats is not implemented");
        return try WebTransportSendStreamImpl.call_getStats(instance);
    }

    pub fn call_getWriter(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_getWriter) @compileError("WebTransportSendStreamImpl declares no call_getWriter: WebTransportSendStream.getWriter is not implemented");
        return try WebTransportSendStreamImpl.call_getWriter(instance);
    }

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "set_sendGroup", 0, "WebTransportSendGroup" },
    };

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_getStats",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_sendGroup = false, // hidden: WebTransportSendStreamImpl.set_sendGroup is a NotImplemented stub
        .set_sendGroup = false, // WebTransportSendStreamImpl.set_sendGroup is a NotImplemented stub
        .get_sendOrder = false, // WebTransportSendStreamImpl.get_sendOrder is a NotImplemented stub
        .set_sendOrder = false, // WebTransportSendStreamImpl.set_sendOrder is a NotImplemented stub
        .call_getStats = false, // WebTransportSendStreamImpl.call_getStats is a NotImplemented stub
        .call_getWriter = false, // WebTransportSendStreamImpl.call_getWriter is a NotImplemented stub
    };
};
