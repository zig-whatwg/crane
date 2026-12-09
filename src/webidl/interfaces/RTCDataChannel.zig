//! Generated from: webrtc.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const RTCDataChannelImpl = @import("impls").RTCDataChannel;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const EventTarget = @import("interfaces").EventTarget;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const Blob = @import("interfaces").Blob;
const RTCDataChannelState = @import("enums").RTCDataChannelState;
const ArrayBufferView = @import("typedefs").ArrayBufferView;
const BinaryType = @import("enums").BinaryType;
const USVString = @import("typedefs").USVString;
const Observable = @import("interfaces").Observable;
const Event = @import("interfaces").Event;
const RTCPriorityType = @import("enums").RTCPriorityType;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const EventListener = @import("interfaces").EventListener;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const EventHandler = @import("typedefs").EventHandler;
const DOMString = @import("typedefs").DOMString;

pub const RTCDataChannel = struct {
    pub const Meta = struct {
        pub const name = "RTCDataChannel";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = EventTarget.State;
        pub const ParentInterface = EventTarget;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier_list = &.{ "Window", "DedicatedWorker" } } },
            .{ .name = "Transferable" },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{
            .Window = true,
            .DedicatedWorker = true,
        };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("RTCDataChannel", implemented, .{
            .{ "label", "get_label", null },
            .{ "ordered", "get_ordered", null },
            .{ "maxPacketLifeTime", "get_maxPacketLifeTime", null },
            .{ "maxRetransmits", "get_maxRetransmits", null },
            .{ "protocol", "get_protocol", null },
            .{ "negotiated", "get_negotiated", null },
            .{ "id", "get_id", null },
            .{ "readyState", "get_readyState", null },
            .{ "bufferedAmount", "get_bufferedAmount", null },
            .{ "bufferedAmountLowThreshold", "get_bufferedAmountLowThreshold", "set_bufferedAmountLowThreshold" },
            .{ "onopen", "get_onopen", "set_onopen" },
            .{ "onbufferedamountlow", "get_onbufferedamountlow", "set_onbufferedamountlow" },
            .{ "onerror", "get_onerror", "set_onerror" },
            .{ "onclosing", "get_onclosing", "set_onclosing" },
            .{ "onclose", "get_onclose", "set_onclose" },
            .{ "onmessage", "get_onmessage", "set_onmessage" },
            .{ "binaryType", "get_binaryType", "set_binaryType" },
            .{ "priority", "get_priority", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "close", "call_close", 0 },
            .{ "send", "call_send", 1 },
        });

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
        pub const eager_properties = webidl.exposure.attributes("RTCDataChannel", implemented, .{
            .{ "label", "get_label", null },
            .{ "ordered", "get_ordered", null },
            .{ "maxPacketLifeTime", "get_maxPacketLifeTime", null },
            .{ "maxRetransmits", "get_maxRetransmits", null },
            .{ "protocol", "get_protocol", null },
            .{ "negotiated", "get_negotiated", null },
            .{ "id", "get_id", null },
            .{ "readyState", "get_readyState", null },
            .{ "bufferedAmount", "get_bufferedAmount", null },
            .{ "bufferedAmountLowThreshold", "get_bufferedAmountLowThreshold", "set_bufferedAmountLowThreshold" },
            .{ "onopen", "get_onopen", "set_onopen" },
            .{ "onbufferedamountlow", "get_onbufferedamountlow", "set_onbufferedamountlow" },
            .{ "onerror", "get_onerror", "set_onerror" },
            .{ "onclosing", "get_onclosing", "set_onclosing" },
            .{ "onclose", "get_onclose", "set_onclose" },
            .{ "onmessage", "get_onmessage", "set_onmessage" },
            .{ "binaryType", "get_binaryType", "set_binaryType" },
            .{ "priority", "get_priority", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("RTCDataChannel", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*RTCDataChannelImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_binaryType = if (implemented.get_binaryType) &get_binaryType else null,
        .get_bufferedAmount = if (implemented.get_bufferedAmount) &get_bufferedAmount else null,
        .get_bufferedAmountLowThreshold = if (implemented.get_bufferedAmountLowThreshold) &get_bufferedAmountLowThreshold else null,
        .get_id = if (implemented.get_id) &get_id else null,
        .get_label = if (implemented.get_label) &get_label else null,
        .get_maxPacketLifeTime = if (implemented.get_maxPacketLifeTime) &get_maxPacketLifeTime else null,
        .get_maxRetransmits = if (implemented.get_maxRetransmits) &get_maxRetransmits else null,
        .get_negotiated = if (implemented.get_negotiated) &get_negotiated else null,
        .get_onbufferedamountlow = if (implemented.get_onbufferedamountlow) &get_onbufferedamountlow else null,
        .get_onclose = if (implemented.get_onclose) &get_onclose else null,
        .get_onclosing = if (implemented.get_onclosing) &get_onclosing else null,
        .get_onerror = if (implemented.get_onerror) &get_onerror else null,
        .get_onmessage = if (implemented.get_onmessage) &get_onmessage else null,
        .get_onopen = if (implemented.get_onopen) &get_onopen else null,
        .get_ordered = if (implemented.get_ordered) &get_ordered else null,
        .get_priority = if (implemented.get_priority) &get_priority else null,
        .get_protocol = if (implemented.get_protocol) &get_protocol else null,
        .get_readyState = if (implemented.get_readyState) &get_readyState else null,

        .set_binaryType = if (implemented.set_binaryType) &set_binaryType else null,
        .set_bufferedAmountLowThreshold = if (implemented.set_bufferedAmountLowThreshold) &set_bufferedAmountLowThreshold else null,
        .set_onbufferedamountlow = if (implemented.set_onbufferedamountlow) &set_onbufferedamountlow else null,
        .set_onclose = if (implemented.set_onclose) &set_onclose else null,
        .set_onclosing = if (implemented.set_onclosing) &set_onclosing else null,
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
            if (comptime !takesConstructionArg(field_name)) @compileError("RTCDataChannel has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(RTCDataChannelImpl, "init") and @hasDecl(RTCDataChannelImpl, "initOwn")) @compileError("RTCDataChannelImpl defines both init and initOwn");
        if (comptime @hasDecl(RTCDataChannelImpl, "init")) return RTCDataChannelImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(RTCDataChannelImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try RTCDataChannelImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(RTCDataChannelImpl, "init")) return false;
        if (comptime @hasDecl(RTCDataChannelImpl, "construction_args")) {
            inline for (RTCDataChannelImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(RTCDataChannelImpl, "deinit") and @hasDecl(RTCDataChannelImpl, "deinitOwn")) @compileError("RTCDataChannelImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(RTCDataChannelImpl, "deinit")) return RTCDataChannelImpl.deinit(instance);
        if (comptime @hasDecl(RTCDataChannelImpl, "deinitOwn")) RTCDataChannelImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "RTCDataChannel")) {
            if (comptime @hasDecl(impls.RTCDataChannel, "installHooks")) impls.RTCDataChannel.installHooks();
        }
    }

    pub fn get_label(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_label) @compileError("RTCDataChannelImpl declares no get_label: RTCDataChannel.label is not implemented");
        return try RTCDataChannelImpl.get_label(instance);
    }

    pub fn get_ordered(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_ordered) @compileError("RTCDataChannelImpl declares no get_ordered: RTCDataChannel.ordered is not implemented");
        return try RTCDataChannelImpl.get_ordered(instance);
    }

    pub fn get_maxPacketLifeTime(instance: *runtime.Instance) anyerror!?u16 {
        if (comptime !implemented.get_maxPacketLifeTime) @compileError("RTCDataChannelImpl declares no get_maxPacketLifeTime: RTCDataChannel.maxPacketLifeTime is not implemented");
        return try RTCDataChannelImpl.get_maxPacketLifeTime(instance);
    }

    pub fn get_maxRetransmits(instance: *runtime.Instance) anyerror!?u16 {
        if (comptime !implemented.get_maxRetransmits) @compileError("RTCDataChannelImpl declares no get_maxRetransmits: RTCDataChannel.maxRetransmits is not implemented");
        return try RTCDataChannelImpl.get_maxRetransmits(instance);
    }

    pub fn get_protocol(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_protocol) @compileError("RTCDataChannelImpl declares no get_protocol: RTCDataChannel.protocol is not implemented");
        return try RTCDataChannelImpl.get_protocol(instance);
    }

    pub fn get_negotiated(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_negotiated) @compileError("RTCDataChannelImpl declares no get_negotiated: RTCDataChannel.negotiated is not implemented");
        return try RTCDataChannelImpl.get_negotiated(instance);
    }

    pub fn get_id(instance: *runtime.Instance) anyerror!?u16 {
        if (comptime !implemented.get_id) @compileError("RTCDataChannelImpl declares no get_id: RTCDataChannel.id is not implemented");
        return try RTCDataChannelImpl.get_id(instance);
    }

    pub fn get_readyState(instance: *runtime.Instance) anyerror!RTCDataChannelState {
        if (comptime !implemented.get_readyState) @compileError("RTCDataChannelImpl declares no get_readyState: RTCDataChannel.readyState is not implemented");
        return try RTCDataChannelImpl.get_readyState(instance);
    }

    pub fn get_bufferedAmount(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_bufferedAmount) @compileError("RTCDataChannelImpl declares no get_bufferedAmount: RTCDataChannel.bufferedAmount is not implemented");
        return try RTCDataChannelImpl.get_bufferedAmount(instance);
    }

    /// Extended attributes: [EnforceRange]
    pub fn get_bufferedAmountLowThreshold(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_bufferedAmountLowThreshold) @compileError("RTCDataChannelImpl declares no get_bufferedAmountLowThreshold: RTCDataChannel.bufferedAmountLowThreshold is not implemented");
        return try RTCDataChannelImpl.get_bufferedAmountLowThreshold(instance);
    }

    /// Extended attributes: [EnforceRange]
    pub fn set_bufferedAmountLowThreshold(instance: *runtime.Instance, value: u32) anyerror!void {
        if (comptime !implemented.set_bufferedAmountLowThreshold) @compileError("RTCDataChannelImpl declares no set_bufferedAmountLowThreshold: RTCDataChannel.bufferedAmountLowThreshold is not implemented");
        try RTCDataChannelImpl.set_bufferedAmountLowThreshold(instance, value);
    }

    const event_handlers = @import("dom").event_handlers;

    pub fn get_onopen(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(RTCDataChannelImpl, "get_onopen")) @compileError("RTCDataChannelImpl.get_onopen was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onopen");
    }

    pub fn set_onopen(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(RTCDataChannelImpl, "set_onopen")) @compileError("RTCDataChannelImpl.set_onopen was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onopen", value);
    }

    pub fn get_onbufferedamountlow(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(RTCDataChannelImpl, "get_onbufferedamountlow")) @compileError("RTCDataChannelImpl.get_onbufferedamountlow was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onbufferedamountlow");
    }

    pub fn set_onbufferedamountlow(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(RTCDataChannelImpl, "set_onbufferedamountlow")) @compileError("RTCDataChannelImpl.set_onbufferedamountlow was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onbufferedamountlow", value);
    }

    pub fn get_onerror(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(RTCDataChannelImpl, "get_onerror")) @compileError("RTCDataChannelImpl.get_onerror was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onerror");
    }

    pub fn set_onerror(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(RTCDataChannelImpl, "set_onerror")) @compileError("RTCDataChannelImpl.set_onerror was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onerror", value);
    }

    pub fn get_onclosing(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(RTCDataChannelImpl, "get_onclosing")) @compileError("RTCDataChannelImpl.get_onclosing was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onclosing");
    }

    pub fn set_onclosing(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(RTCDataChannelImpl, "set_onclosing")) @compileError("RTCDataChannelImpl.set_onclosing was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onclosing", value);
    }

    pub fn get_onclose(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(RTCDataChannelImpl, "get_onclose")) @compileError("RTCDataChannelImpl.get_onclose was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onclose");
    }

    pub fn set_onclose(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(RTCDataChannelImpl, "set_onclose")) @compileError("RTCDataChannelImpl.set_onclose was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onclose", value);
    }

    pub fn get_onmessage(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(RTCDataChannelImpl, "get_onmessage")) @compileError("RTCDataChannelImpl.get_onmessage was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onmessage");
    }

    pub fn set_onmessage(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(RTCDataChannelImpl, "set_onmessage")) @compileError("RTCDataChannelImpl.set_onmessage was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onmessage", value);
    }

    pub fn get_binaryType(instance: *runtime.Instance) anyerror!BinaryType {
        if (comptime !implemented.get_binaryType) @compileError("RTCDataChannelImpl declares no get_binaryType: RTCDataChannel.binaryType is not implemented");
        return try RTCDataChannelImpl.get_binaryType(instance);
    }

    pub fn set_binaryType(instance: *runtime.Instance, value: BinaryType) anyerror!void {
        if (comptime !implemented.set_binaryType) @compileError("RTCDataChannelImpl declares no set_binaryType: RTCDataChannel.binaryType is not implemented");
        try RTCDataChannelImpl.set_binaryType(instance, value);
    }

    pub fn get_priority(instance: *runtime.Instance) anyerror!RTCPriorityType {
        if (comptime !implemented.get_priority) @compileError("RTCDataChannelImpl declares no get_priority: RTCDataChannel.priority is not implemented");
        return try RTCDataChannelImpl.get_priority(instance);
    }

    pub fn call_send(instance: *runtime.Instance, data: runtime.USVString) anyerror!void {
        if (comptime !implemented.call_send) @compileError("RTCDataChannelImpl declares no call_send: RTCDataChannel.send is not implemented");

        return try RTCDataChannelImpl.call_send(instance, data);
    }

    pub fn call_close(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_close) @compileError("RTCDataChannelImpl declares no call_close: RTCDataChannel.close is not implemented");
        return try RTCDataChannelImpl.call_close(instance);
    }

    pub fn call_send__1(instance: *runtime.Instance, data: *runtime.Instance) anyerror!void {
        if (comptime @hasDecl(RTCDataChannelImpl, "call_send__1")) {
            return try RTCDataChannelImpl.call_send__1(instance, data);
        } else {
            return error.NotImplemented;
        }
    }

    pub fn call_send__2(instance: *runtime.Instance, data: runtime.JSValue) anyerror!void {
        if (comptime @hasDecl(RTCDataChannelImpl, "call_send__2")) {
            return try RTCDataChannelImpl.call_send__2(instance, data);
        } else {
            return error.NotImplemented;
        }
    }

    pub fn call_send__3(instance: *runtime.Instance, data: ArrayBufferView) anyerror!void {
        if (comptime @hasDecl(RTCDataChannelImpl, "call_send__3")) {
            return try RTCDataChannelImpl.call_send__3(instance, data);
        } else {
            return error.NotImplemented;
        }
    }

    /// WebIDL overload sets: every overload of each overloaded operation,
    /// in IDL order, for the overload resolution algorithm
    /// (webidl.overload_resolution). The binding is installed for the first
    /// overload and forwards to the one the arguments select.
    pub const overloads = .{
        .{ "send", &[_]webidl.overload_resolution.Overload{
            .{ .function = "call_send", .args = &.{.{ .kinds = &.{.string} }} },
            .{ .function = "call_send__1", .implemented = @hasDecl(RTCDataChannelImpl, "call_send__1"), .args = &.{.{ .kinds = &.{(if (@hasDecl(@import("interfaces"), "Blob")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").Blob.State) } else .other)} }} },
            .{ .function = "call_send__2", .implemented = @hasDecl(RTCDataChannelImpl, "call_send__2"), .args = &.{.{ .kinds = &.{.array_buffer} }} },
            .{ .function = "call_send__3", .implemented = @hasDecl(RTCDataChannelImpl, "call_send__3"), .args = &.{.{ .kinds = &.{ .{ .typed_array = "Int8Array" }, .{ .typed_array = "Int16Array" }, .{ .typed_array = "Int32Array" }, .{ .typed_array = "Uint8Array" }, .{ .typed_array = "Uint16Array" }, .{ .typed_array = "Uint32Array" }, .{ .typed_array = "Uint8ClampedArray" }, .{ .typed_array = "BigInt64Array" }, .{ .typed_array = "BigUint64Array" }, .{ .typed_array = "Float16Array" }, .{ .typed_array = "Float32Array" }, .{ .typed_array = "Float64Array" }, .data_view } }} },
        } },
    };

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{ "set_onopen", "set_onbufferedamountlow", "set_onerror", "set_onclosing", "set_onclose", "set_onmessage" };

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "call_send__1", 0, "Blob" },
    };

    /// WebIDL [EnforceRange]: the integer arguments and attribute values
    /// whose conversion takes that branch of ConvertToInt (bit i = argument i;
    /// an attribute setter's value is bit 0).
    pub const enforce_range = .{
        .{ "set_bufferedAmountLowThreshold", 0b1 },
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_label = false, // RTCDataChannelImpl.get_label is a NotImplemented stub
        .get_ordered = false, // RTCDataChannelImpl.get_ordered is a NotImplemented stub
        .get_maxPacketLifeTime = @hasDecl(RTCDataChannelImpl, "get_maxPacketLifeTime"),
        .get_maxRetransmits = @hasDecl(RTCDataChannelImpl, "get_maxRetransmits"),
        .get_protocol = false, // RTCDataChannelImpl.get_protocol is a NotImplemented stub
        .get_negotiated = false, // RTCDataChannelImpl.get_negotiated is a NotImplemented stub
        .get_id = @hasDecl(RTCDataChannelImpl, "get_id"),
        .get_readyState = false, // RTCDataChannelImpl.get_readyState is a NotImplemented stub
        .get_bufferedAmount = false, // RTCDataChannelImpl.get_bufferedAmount is a NotImplemented stub
        .get_bufferedAmountLowThreshold = false, // RTCDataChannelImpl.get_bufferedAmountLowThreshold is a NotImplemented stub
        .set_bufferedAmountLowThreshold = false, // RTCDataChannelImpl.set_bufferedAmountLowThreshold is a NotImplemented stub
        .get_onopen = true,
        .set_onopen = true,
        .get_onbufferedamountlow = true,
        .set_onbufferedamountlow = true,
        .get_onerror = true,
        .set_onerror = true,
        .get_onclosing = true,
        .set_onclosing = true,
        .get_onclose = true,
        .set_onclose = true,
        .get_onmessage = true,
        .set_onmessage = true,
        .get_binaryType = false, // RTCDataChannelImpl.get_binaryType is a NotImplemented stub
        .set_binaryType = false, // RTCDataChannelImpl.set_binaryType is a NotImplemented stub
        .get_priority = false, // RTCDataChannelImpl.get_priority is a NotImplemented stub
        .call_send = webidl.exposure.overloadSet("RTCDataChannel", "send", .{ false, @hasDecl(RTCDataChannelImpl, "call_send__1"), @hasDecl(RTCDataChannelImpl, "call_send__2"), @hasDecl(RTCDataChannelImpl, "call_send__3") }),
        .call_close = false, // RTCDataChannelImpl.call_close is a NotImplemented stub
    };
};
