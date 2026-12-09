//! Generated from: serial.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const SerialPortImpl = @import("impls").SerialPort;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const EventTarget = @import("interfaces").EventTarget;
const SerialOutputSignals = @import("dictionaries").SerialOutputSignals;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const SerialInputSignals = @import("dictionaries").SerialInputSignals;
const Event = @import("interfaces").Event;
const Observable = @import("interfaces").Observable;
const ReadableStream = @import("interfaces").ReadableStream;
const SerialPortInfo = @import("dictionaries").SerialPortInfo;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const EventListener = @import("interfaces").EventListener;
const SerialOptions = @import("dictionaries").SerialOptions;
const WritableStream = @import("interfaces").WritableStream;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const EventHandler = @import("typedefs").EventHandler;
const DOMString = @import("typedefs").DOMString;

pub const SerialPort = struct {
    pub const Meta = struct {
        pub const name = "SerialPort";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = EventTarget.State;
        pub const ParentInterface = EventTarget;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier_list = &.{ "DedicatedWorker", "Window" } } },
            .{ .name = "SecureContext" },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{
            .DedicatedWorker = true,
            .Window = true,
        };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("SerialPort", implemented, .{
            .{ "onconnect", "get_onconnect", "set_onconnect" },
            .{ "ondisconnect", "get_ondisconnect", "set_ondisconnect" },
            .{ "connected", "get_connected", null },
            .{ "readable", "get_readable", null },
            .{ "writable", "get_writable", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "getInfo", "call_getInfo", 0 },
            .{ "open", "call_open", 1 },
            .{ "setSignals", "call_setSignals", 0 },
            .{ "getSignals", "call_getSignals", 0 },
            .{ "close", "call_close", 0 },
            .{ "forget", "call_forget", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "getInfo",
            "open",
            "setSignals",
            "getSignals",
            "close",
            "forget",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "addEventListener",
            "removeEventListener",
            "dispatchEvent",
            "when",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("SerialPort", implemented, .{
            .{ "onconnect", "get_onconnect", "set_onconnect" },
            .{ "ondisconnect", "get_ondisconnect", "set_ondisconnect" },
            .{ "connected", "get_connected", null },
            .{ "readable", "get_readable", null },
            .{ "writable", "get_writable", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("SerialPort", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*SerialPortImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_connected = if (implemented.get_connected) &get_connected else null,
        .get_onconnect = if (implemented.get_onconnect) &get_onconnect else null,
        .get_ondisconnect = if (implemented.get_ondisconnect) &get_ondisconnect else null,
        .get_readable = if (implemented.get_readable) &get_readable else null,
        .get_writable = if (implemented.get_writable) &get_writable else null,

        .set_onconnect = if (implemented.set_onconnect) &set_onconnect else null,
        .set_ondisconnect = if (implemented.set_ondisconnect) &set_ondisconnect else null,

        .call_close = if (implemented.call_close) &call_close else null,
        .call_forget = if (implemented.call_forget) &call_forget else null,
        .call_getInfo = if (implemented.call_getInfo) &call_getInfo else null,
        .call_getSignals = if (implemented.call_getSignals) &call_getSignals else null,
        .call_open = if (implemented.call_open) &call_open else null,
        .call_setSignals = if (implemented.call_setSignals) &call_setSignals else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("SerialPort has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(SerialPortImpl, "init") and @hasDecl(SerialPortImpl, "initOwn")) @compileError("SerialPortImpl defines both init and initOwn");
        if (comptime @hasDecl(SerialPortImpl, "init")) return SerialPortImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(SerialPortImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try SerialPortImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(SerialPortImpl, "init")) return false;
        if (comptime @hasDecl(SerialPortImpl, "construction_args")) {
            inline for (SerialPortImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(SerialPortImpl, "deinit") and @hasDecl(SerialPortImpl, "deinitOwn")) @compileError("SerialPortImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(SerialPortImpl, "deinit")) return SerialPortImpl.deinit(instance);
        if (comptime @hasDecl(SerialPortImpl, "deinitOwn")) SerialPortImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "SerialPort")) {
            if (comptime @hasDecl(impls.SerialPort, "installHooks")) impls.SerialPort.installHooks();
        }
    }

    const event_handlers = @import("dom").event_handlers;

    pub fn get_onconnect(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(SerialPortImpl, "get_onconnect")) @compileError("SerialPortImpl.get_onconnect was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onconnect");
    }

    pub fn set_onconnect(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(SerialPortImpl, "set_onconnect")) @compileError("SerialPortImpl.set_onconnect was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onconnect", value);
    }

    pub fn get_ondisconnect(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(SerialPortImpl, "get_ondisconnect")) @compileError("SerialPortImpl.get_ondisconnect was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "ondisconnect");
    }

    pub fn set_ondisconnect(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(SerialPortImpl, "set_ondisconnect")) @compileError("SerialPortImpl.set_ondisconnect was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "ondisconnect", value);
    }

    pub fn get_connected(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_connected) @compileError("SerialPortImpl declares no get_connected: SerialPort.connected is not implemented");
        return try SerialPortImpl.get_connected(instance);
    }

    pub fn get_readable(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_readable) @compileError("SerialPortImpl declares no get_readable: SerialPort.readable is not implemented");
        return try SerialPortImpl.get_readable(instance);
    }

    pub fn get_writable(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_writable) @compileError("SerialPortImpl declares no get_writable: SerialPort.writable is not implemented");
        return try SerialPortImpl.get_writable(instance);
    }

    pub fn call_setSignals(instance: *runtime.Instance, signals: webidl.Opt(SerialOutputSignals)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_setSignals) @compileError("SerialPortImpl declares no call_setSignals: SerialPort.setSignals is not implemented");

        return try SerialPortImpl.call_setSignals(instance, signals);
    }

    pub fn call_getSignals(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getSignals) @compileError("SerialPortImpl declares no call_getSignals: SerialPort.getSignals is not implemented");
        return try SerialPortImpl.call_getSignals(instance);
    }

    pub fn call_close(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_close) @compileError("SerialPortImpl declares no call_close: SerialPort.close is not implemented");
        return try SerialPortImpl.call_close(instance);
    }

    pub fn call_forget(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_forget) @compileError("SerialPortImpl declares no call_forget: SerialPort.forget is not implemented");
        return try SerialPortImpl.call_forget(instance);
    }

    pub fn call_getInfo(instance: *runtime.Instance) anyerror!SerialPortInfo {
        if (comptime !implemented.call_getInfo) @compileError("SerialPortImpl declares no call_getInfo: SerialPort.getInfo is not implemented");
        return try SerialPortImpl.call_getInfo(instance);
    }

    pub fn call_open(instance: *runtime.Instance, options: SerialOptions) anyerror!runtime.JSValue {
        if (comptime !implemented.call_open) @compileError("SerialPortImpl declares no call_open: SerialPort.open is not implemented");

        return try SerialPortImpl.call_open(instance, options);
    }

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{ "set_onconnect", "set_ondisconnect" };

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_setSignals",
        "call_getSignals",
        "call_close",
        "call_forget",
        "call_open",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_onconnect = true,
        .set_onconnect = true,
        .get_ondisconnect = true,
        .set_ondisconnect = true,
        .get_connected = false, // SerialPortImpl.get_connected is a NotImplemented stub
        .get_readable = false, // SerialPortImpl.get_readable is a NotImplemented stub
        .get_writable = false, // SerialPortImpl.get_writable is a NotImplemented stub
        .call_setSignals = false, // SerialPortImpl.call_setSignals is a NotImplemented stub
        .call_getSignals = false, // SerialPortImpl.call_getSignals is a NotImplemented stub
        .call_close = false, // SerialPortImpl.call_close is a NotImplemented stub
        .call_forget = false, // SerialPortImpl.call_forget is a NotImplemented stub
        .call_getInfo = false, // SerialPortImpl.call_getInfo is a NotImplemented stub
        .call_open = false, // SerialPortImpl.call_open is a NotImplemented stub
    };
};
