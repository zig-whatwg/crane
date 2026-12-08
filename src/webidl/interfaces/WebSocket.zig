//! Generated from: websockets.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const WebSocketImpl = @import("impls").WebSocket;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const EventTarget = @import("interfaces").EventTarget;
const BufferSourceOrBlobOrUSVString = @import("typedefs").BufferSourceOrBlobOrUSVString;
const DOMStringOrSequenceOfDOMString = @import("typedefs").DOMStringOrSequenceOfDOMString;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const USVString = @import("typedefs").USVString;
const BinaryType = @import("enums").BinaryType;
const Observable = @import("interfaces").Observable;
const Event = @import("interfaces").Event;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const EventListener = @import("interfaces").EventListener;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const DOMString = @import("typedefs").DOMString;
const EventHandler = @import("typedefs").EventHandler;

pub const WebSocket = struct {
    pub const Meta = struct {
        pub const name = "WebSocket";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = EventTarget.State;
        pub const ParentInterface = EventTarget;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier_list = &.{ "Window", "Worker" } } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{
            .Window = true,
            .Worker = true,
        };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("WebSocket", implemented, .{
            .{ "url", "get_url", null },
            .{ "readyState", "get_readyState", null },
            .{ "bufferedAmount", "get_bufferedAmount", null },
            .{ "onopen", "get_onopen", "set_onopen" },
            .{ "onerror", "get_onerror", "set_onerror" },
            .{ "onclose", "get_onclose", "set_onclose" },
            .{ "extensions", "get_extensions", null },
            .{ "protocol", "get_protocol", null },
            .{ "onmessage", "get_onmessage", "set_onmessage" },
            .{ "binaryType", "get_binaryType", "set_binaryType" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "close", "call_close", 0 },
            .{ "send", "call_send", 1 },
        });

        /// Constants binding hints for V8Interface (JS name, getter fn name)
        pub const constants = .{
            .{ "CONNECTING", "get_CONNECTING" },
            .{ "OPEN", "get_OPEN" },
            .{ "CLOSING", "get_CLOSING" },
            .{ "CLOSED", "get_CLOSED" },
        };

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "close",
            "send",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "addEventListener",
            "removeEventListener",
            "dispatchEvent",
            "when",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("WebSocket", implemented, .{
            .{ "url", "get_url", null },
            .{ "readyState", "get_readyState", null },
            .{ "bufferedAmount", "get_bufferedAmount", null },
            .{ "onopen", "get_onopen", "set_onopen" },
            .{ "onerror", "get_onerror", "set_onerror" },
            .{ "onclose", "get_onclose", "set_onclose" },
            .{ "extensions", "get_extensions", null },
            .{ "protocol", "get_protocol", null },
            .{ "onmessage", "get_onmessage", "set_onmessage" },
            .{ "binaryType", "get_binaryType", "set_binaryType" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("WebSocket", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            url: runtime.USVString = undefined,
            readyState: u16 = undefined,
            bufferedAmount: u64 = undefined,
            extensions: runtime.DOMString = undefined,
            protocol: runtime.DOMString = undefined,
            binaryType: enums.BinaryType = undefined,
            _internal: ?*WebSocketImpl.InternalState = null,
        },
    );

    // ========================================
    // Constants (static getters)
    // ========================================

    /// WebIDL constant: const unsigned short CONNECTING = 0;
    pub fn get_CONNECTING() u16 {
        return 0;
    }

    /// WebIDL constant: const unsigned short OPEN = 1;
    pub fn get_OPEN() u16 {
        return 1;
    }

    /// WebIDL constant: const unsigned short CLOSING = 2;
    pub fn get_CLOSING() u16 {
        return 2;
    }

    /// WebIDL constant: const unsigned short CLOSED = 3;
    pub fn get_CLOSED() u16 {
        return 3;
    }

    const delegates = .{
        .get_CLOSED = &get_CLOSED,
        .get_CLOSING = &get_CLOSING,
        .get_CONNECTING = &get_CONNECTING,
        .get_OPEN = &get_OPEN,
        .get_binaryType = if (implemented.get_binaryType) &get_binaryType else null,
        .get_bufferedAmount = if (implemented.get_bufferedAmount) &get_bufferedAmount else null,
        .get_extensions = if (implemented.get_extensions) &get_extensions else null,
        .get_onclose = if (implemented.get_onclose) &get_onclose else null,
        .get_onerror = if (implemented.get_onerror) &get_onerror else null,
        .get_onmessage = if (implemented.get_onmessage) &get_onmessage else null,
        .get_onopen = if (implemented.get_onopen) &get_onopen else null,
        .get_protocol = if (implemented.get_protocol) &get_protocol else null,
        .get_readyState = if (implemented.get_readyState) &get_readyState else null,
        .get_url = if (implemented.get_url) &get_url else null,

        .set_binaryType = if (implemented.set_binaryType) &set_binaryType else null,
        .set_onclose = if (implemented.set_onclose) &set_onclose else null,
        .set_onerror = if (implemented.set_onerror) &set_onerror else null,
        .set_onmessage = if (implemented.set_onmessage) &set_onmessage else null,
        .set_onopen = if (implemented.set_onopen) &set_onopen else null,

        .call_close = if (implemented.call_close) &call_close else null,
        .call_send = if (implemented.call_send) &call_send else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("WebSocket has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(WebSocketImpl, "init") and @hasDecl(WebSocketImpl, "initOwn")) @compileError("WebSocketImpl defines both init and initOwn");
        if (comptime @hasDecl(WebSocketImpl, "init")) return WebSocketImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(WebSocketImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try WebSocketImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(WebSocketImpl, "init")) return false;
        if (comptime @hasDecl(WebSocketImpl, "construction_args")) {
            inline for (WebSocketImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(WebSocketImpl, "deinit") and @hasDecl(WebSocketImpl, "deinitOwn")) @compileError("WebSocketImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(WebSocketImpl, "deinit")) return WebSocketImpl.deinit(instance);
        if (comptime @hasDecl(WebSocketImpl, "deinitOwn")) WebSocketImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "WebSocket")) {
            if (comptime @hasDecl(impls.WebSocket, "installHooks")) impls.WebSocket.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 1;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, url: runtime.USVString, protocols: webidl.Opt(DOMStringOrSequenceOfDOMString)) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("WebSocketImpl declares no call_constructor: WebSocket's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(WebSocketImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try WebSocketImpl.call_constructor(instance, url, protocols);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try WebSocketImpl.call_constructor(ctx, url, protocols);
        }
    }

    pub fn get_url(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_url) @compileError("WebSocketImpl declares no get_url: WebSocket.url is not implemented");
        return try WebSocketImpl.get_url(instance);
    }

    pub fn get_readyState(instance: *runtime.Instance) anyerror!u16 {
        if (comptime !implemented.get_readyState) @compileError("WebSocketImpl declares no get_readyState: WebSocket.readyState is not implemented");
        return try WebSocketImpl.get_readyState(instance);
    }

    pub fn get_bufferedAmount(instance: *runtime.Instance) anyerror!u64 {
        if (comptime !implemented.get_bufferedAmount) @compileError("WebSocketImpl declares no get_bufferedAmount: WebSocket.bufferedAmount is not implemented");
        return try WebSocketImpl.get_bufferedAmount(instance);
    }

    const event_handlers = @import("dom").event_handlers;

    pub fn get_onopen(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(WebSocketImpl, "get_onopen")) return try WebSocketImpl.get_onopen(instance);
        return event_handlers.value(EventHandler, instance, "onopen");
    }

    pub fn set_onopen(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(WebSocketImpl, "set_onopen")) return try WebSocketImpl.set_onopen(instance, value);
        try event_handlers.setValue(EventHandler, instance, "onopen", value);
    }

    pub fn get_onerror(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(WebSocketImpl, "get_onerror")) return try WebSocketImpl.get_onerror(instance);
        return event_handlers.value(EventHandler, instance, "onerror");
    }

    pub fn set_onerror(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(WebSocketImpl, "set_onerror")) return try WebSocketImpl.set_onerror(instance, value);
        try event_handlers.setValue(EventHandler, instance, "onerror", value);
    }

    pub fn get_onclose(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(WebSocketImpl, "get_onclose")) return try WebSocketImpl.get_onclose(instance);
        return event_handlers.value(EventHandler, instance, "onclose");
    }

    pub fn set_onclose(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(WebSocketImpl, "set_onclose")) return try WebSocketImpl.set_onclose(instance, value);
        try event_handlers.setValue(EventHandler, instance, "onclose", value);
    }

    pub fn get_extensions(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_extensions) @compileError("WebSocketImpl declares no get_extensions: WebSocket.extensions is not implemented");
        return try WebSocketImpl.get_extensions(instance);
    }

    pub fn get_protocol(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_protocol) @compileError("WebSocketImpl declares no get_protocol: WebSocket.protocol is not implemented");
        return try WebSocketImpl.get_protocol(instance);
    }

    pub fn get_onmessage(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(WebSocketImpl, "get_onmessage")) return try WebSocketImpl.get_onmessage(instance);
        return event_handlers.value(EventHandler, instance, "onmessage");
    }

    pub fn set_onmessage(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(WebSocketImpl, "set_onmessage")) return try WebSocketImpl.set_onmessage(instance, value);
        try event_handlers.setValue(EventHandler, instance, "onmessage", value);
    }

    pub fn get_binaryType(instance: *runtime.Instance) anyerror!BinaryType {
        if (comptime !implemented.get_binaryType) @compileError("WebSocketImpl declares no get_binaryType: WebSocket.binaryType is not implemented");
        return try WebSocketImpl.get_binaryType(instance);
    }

    pub fn set_binaryType(instance: *runtime.Instance, value: BinaryType) anyerror!void {
        if (comptime !implemented.set_binaryType) @compileError("WebSocketImpl declares no set_binaryType: WebSocket.binaryType is not implemented");
        try WebSocketImpl.set_binaryType(instance, value);
    }

    pub fn call_send(instance: *runtime.Instance, data: BufferSourceOrBlobOrUSVString) anyerror!void {
        if (comptime !implemented.call_send) @compileError("WebSocketImpl declares no call_send: WebSocket.send is not implemented");

        return try WebSocketImpl.call_send(instance, data);
    }

    pub fn call_close(instance: *runtime.Instance, code: webidl.Opt(u16), reason: webidl.Opt(runtime.USVString)) anyerror!void {
        if (comptime !implemented.call_close) @compileError("WebSocketImpl declares no call_close: WebSocket.close is not implemented");

        return try WebSocketImpl.call_close(instance, code, reason);
    }

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{ "set_onopen", "set_onerror", "set_onclose", "set_onmessage" };

    /// WebIDL [Clamp]: the integer arguments and attribute values
    /// whose conversion takes that branch of ConvertToInt (bit i = argument i;
    /// an attribute setter's value is bit 0).
    pub const clamp = .{
        .{ "call_close", 0b1 },
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_url = @hasDecl(WebSocketImpl, "get_url"),
        .get_readyState = @hasDecl(WebSocketImpl, "get_readyState"),
        .get_bufferedAmount = @hasDecl(WebSocketImpl, "get_bufferedAmount"),
        .get_onopen = true,
        .set_onopen = true,
        .get_onerror = true,
        .set_onerror = true,
        .get_onclose = true,
        .set_onclose = true,
        .get_extensions = @hasDecl(WebSocketImpl, "get_extensions"),
        .get_protocol = @hasDecl(WebSocketImpl, "get_protocol"),
        .get_onmessage = true,
        .set_onmessage = true,
        .get_binaryType = @hasDecl(WebSocketImpl, "get_binaryType"),
        .set_binaryType = @hasDecl(WebSocketImpl, "set_binaryType"),
        .call_send = @hasDecl(WebSocketImpl, "call_send"),
        .call_close = @hasDecl(WebSocketImpl, "call_close"),
        .call_constructor = @hasDecl(WebSocketImpl, "call_constructor"),
    };
};
