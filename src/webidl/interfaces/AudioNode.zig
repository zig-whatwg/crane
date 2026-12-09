//! Generated from: webaudio.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const AudioNodeImpl = @import("impls").AudioNode;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const EventTarget = @import("interfaces").EventTarget;
const BaseAudioContext = @import("interfaces").BaseAudioContext;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const ChannelCountMode = @import("enums").ChannelCountMode;
const Observable = @import("interfaces").Observable;
const Event = @import("interfaces").Event;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const AudioParam = @import("interfaces").AudioParam;
const ChannelInterpretation = @import("enums").ChannelInterpretation;
const EventListener = @import("interfaces").EventListener;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const DOMString = @import("typedefs").DOMString;

pub const AudioNode = struct {
    pub const Meta = struct {
        pub const name = "AudioNode";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = EventTarget.State;
        pub const ParentInterface = EventTarget;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("AudioNode", implemented, .{
            .{ "context", "get_context", null },
            .{ "numberOfInputs", "get_numberOfInputs", null },
            .{ "numberOfOutputs", "get_numberOfOutputs", null },
            .{ "channelCount", "get_channelCount", "set_channelCount" },
            .{ "channelCountMode", "get_channelCountMode", "set_channelCountMode" },
            .{ "channelInterpretation", "get_channelInterpretation", "set_channelInterpretation" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "connect", "call_connect", 1 },
            .{ "disconnect", "call_disconnect", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "connect",
            "disconnect",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "addEventListener",
            "removeEventListener",
            "dispatchEvent",
            "when",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("AudioNode", implemented, .{
            .{ "context", "get_context", null },
            .{ "numberOfInputs", "get_numberOfInputs", null },
            .{ "numberOfOutputs", "get_numberOfOutputs", null },
            .{ "channelCount", "get_channelCount", "set_channelCount" },
            .{ "channelCountMode", "get_channelCountMode", "set_channelCountMode" },
            .{ "channelInterpretation", "get_channelInterpretation", "set_channelInterpretation" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("AudioNode", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*AudioNodeImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_channelCount = if (implemented.get_channelCount) &get_channelCount else null,
        .get_channelCountMode = if (implemented.get_channelCountMode) &get_channelCountMode else null,
        .get_channelInterpretation = if (implemented.get_channelInterpretation) &get_channelInterpretation else null,
        .get_context = if (implemented.get_context) &get_context else null,
        .get_numberOfInputs = if (implemented.get_numberOfInputs) &get_numberOfInputs else null,
        .get_numberOfOutputs = if (implemented.get_numberOfOutputs) &get_numberOfOutputs else null,

        .set_channelCount = if (implemented.set_channelCount) &set_channelCount else null,
        .set_channelCountMode = if (implemented.set_channelCountMode) &set_channelCountMode else null,
        .set_channelInterpretation = if (implemented.set_channelInterpretation) &set_channelInterpretation else null,

        .call_connect = if (implemented.call_connect) &call_connect else null,
        .call_disconnect = if (implemented.call_disconnect) &call_disconnect else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("AudioNode has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(AudioNodeImpl, "init") and @hasDecl(AudioNodeImpl, "initOwn")) @compileError("AudioNodeImpl defines both init and initOwn");
        if (comptime @hasDecl(AudioNodeImpl, "init")) return AudioNodeImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(AudioNodeImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try AudioNodeImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(AudioNodeImpl, "init")) return false;
        if (comptime @hasDecl(AudioNodeImpl, "construction_args")) {
            inline for (AudioNodeImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(AudioNodeImpl, "deinit") and @hasDecl(AudioNodeImpl, "deinitOwn")) @compileError("AudioNodeImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(AudioNodeImpl, "deinit")) return AudioNodeImpl.deinit(instance);
        if (comptime @hasDecl(AudioNodeImpl, "deinitOwn")) AudioNodeImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "AudioNode")) {
            if (comptime @hasDecl(impls.AudioNode, "installHooks")) impls.AudioNode.installHooks();
        }
    }

    pub fn get_context(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_context) @compileError("AudioNodeImpl declares no get_context: AudioNode.context is not implemented");
        return try AudioNodeImpl.get_context(instance);
    }

    pub fn get_numberOfInputs(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_numberOfInputs) @compileError("AudioNodeImpl declares no get_numberOfInputs: AudioNode.numberOfInputs is not implemented");
        return try AudioNodeImpl.get_numberOfInputs(instance);
    }

    pub fn get_numberOfOutputs(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_numberOfOutputs) @compileError("AudioNodeImpl declares no get_numberOfOutputs: AudioNode.numberOfOutputs is not implemented");
        return try AudioNodeImpl.get_numberOfOutputs(instance);
    }

    pub fn get_channelCount(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_channelCount) @compileError("AudioNodeImpl declares no get_channelCount: AudioNode.channelCount is not implemented");
        return try AudioNodeImpl.get_channelCount(instance);
    }

    pub fn set_channelCount(instance: *runtime.Instance, value: u32) anyerror!void {
        if (comptime !implemented.set_channelCount) @compileError("AudioNodeImpl declares no set_channelCount: AudioNode.channelCount is not implemented");
        try AudioNodeImpl.set_channelCount(instance, value);
    }

    pub fn get_channelCountMode(instance: *runtime.Instance) anyerror!ChannelCountMode {
        if (comptime !implemented.get_channelCountMode) @compileError("AudioNodeImpl declares no get_channelCountMode: AudioNode.channelCountMode is not implemented");
        return try AudioNodeImpl.get_channelCountMode(instance);
    }

    pub fn set_channelCountMode(instance: *runtime.Instance, value: ChannelCountMode) anyerror!void {
        if (comptime !implemented.set_channelCountMode) @compileError("AudioNodeImpl declares no set_channelCountMode: AudioNode.channelCountMode is not implemented");
        try AudioNodeImpl.set_channelCountMode(instance, value);
    }

    pub fn get_channelInterpretation(instance: *runtime.Instance) anyerror!ChannelInterpretation {
        if (comptime !implemented.get_channelInterpretation) @compileError("AudioNodeImpl declares no get_channelInterpretation: AudioNode.channelInterpretation is not implemented");
        return try AudioNodeImpl.get_channelInterpretation(instance);
    }

    pub fn set_channelInterpretation(instance: *runtime.Instance, value: ChannelInterpretation) anyerror!void {
        if (comptime !implemented.set_channelInterpretation) @compileError("AudioNodeImpl declares no set_channelInterpretation: AudioNode.channelInterpretation is not implemented");
        try AudioNodeImpl.set_channelInterpretation(instance, value);
    }

    pub fn call_connect(instance: *runtime.Instance, destinationNode: *runtime.Instance, output: webidl.Opt(u32), input: webidl.Opt(u32)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_connect) @compileError("AudioNodeImpl declares no call_connect: AudioNode.connect is not implemented");

        return try AudioNodeImpl.call_connect(instance, destinationNode, output, input);
    }

    pub fn call_disconnect(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_disconnect) @compileError("AudioNodeImpl declares no call_disconnect: AudioNode.disconnect is not implemented");
        return try AudioNodeImpl.call_disconnect(instance);
    }

    pub fn call_connect__1(instance: *runtime.Instance, destinationParam: *runtime.Instance, output: webidl.Opt(u32)) anyerror!void {
        if (comptime @hasDecl(AudioNodeImpl, "call_connect__1")) {
            return try AudioNodeImpl.call_connect__1(instance, destinationParam, output);
        } else {
            return error.NotImplemented;
        }
    }

    pub fn call_disconnect__1(instance: *runtime.Instance, output: u32) anyerror!void {
        if (comptime @hasDecl(AudioNodeImpl, "call_disconnect__1")) {
            return try AudioNodeImpl.call_disconnect__1(instance, output);
        } else {
            return error.NotImplemented;
        }
    }

    pub fn call_disconnect__2(instance: *runtime.Instance, destinationNode: *runtime.Instance) anyerror!void {
        if (comptime @hasDecl(AudioNodeImpl, "call_disconnect__2")) {
            return try AudioNodeImpl.call_disconnect__2(instance, destinationNode);
        } else {
            return error.NotImplemented;
        }
    }

    pub fn call_disconnect__3(instance: *runtime.Instance, destinationNode: *runtime.Instance, output: u32) anyerror!void {
        if (comptime @hasDecl(AudioNodeImpl, "call_disconnect__3")) {
            return try AudioNodeImpl.call_disconnect__3(instance, destinationNode, output);
        } else {
            return error.NotImplemented;
        }
    }

    pub fn call_disconnect__4(instance: *runtime.Instance, destinationNode: *runtime.Instance, output: u32, input: u32) anyerror!void {
        if (comptime @hasDecl(AudioNodeImpl, "call_disconnect__4")) {
            return try AudioNodeImpl.call_disconnect__4(instance, destinationNode, output, input);
        } else {
            return error.NotImplemented;
        }
    }

    pub fn call_disconnect__5(instance: *runtime.Instance, destinationParam: *runtime.Instance) anyerror!void {
        if (comptime @hasDecl(AudioNodeImpl, "call_disconnect__5")) {
            return try AudioNodeImpl.call_disconnect__5(instance, destinationParam);
        } else {
            return error.NotImplemented;
        }
    }

    pub fn call_disconnect__6(instance: *runtime.Instance, destinationParam: *runtime.Instance, output: u32) anyerror!void {
        if (comptime @hasDecl(AudioNodeImpl, "call_disconnect__6")) {
            return try AudioNodeImpl.call_disconnect__6(instance, destinationParam, output);
        } else {
            return error.NotImplemented;
        }
    }

    /// WebIDL overload sets: every overload of each overloaded operation,
    /// in IDL order, for the overload resolution algorithm
    /// (webidl.overload_resolution). The binding is installed for the first
    /// overload and forwards to the one the arguments select.
    pub const overloads = .{
        .{ "connect", &[_]webidl.overload_resolution.Overload{
            .{ .function = "call_connect", .args = &.{ .{ .kinds = &.{(if (@hasDecl(@import("interfaces"), "AudioNode")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").AudioNode.State) } else .other)} }, .{ .kinds = &.{.numeric}, .optionality = .optional }, .{ .kinds = &.{.numeric}, .optionality = .optional } } },
            .{ .function = "call_connect__1", .implemented = @hasDecl(AudioNodeImpl, "call_connect__1"), .args = &.{ .{ .kinds = &.{(if (@hasDecl(@import("interfaces"), "AudioParam")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").AudioParam.State) } else .other)} }, .{ .kinds = &.{.numeric}, .optionality = .optional } } },
        } },
        .{ "disconnect", &[_]webidl.overload_resolution.Overload{
            .{ .function = "call_disconnect", .args = &.{} },
            .{ .function = "call_disconnect__1", .implemented = @hasDecl(AudioNodeImpl, "call_disconnect__1"), .args = &.{.{ .kinds = &.{.numeric} }} },
            .{ .function = "call_disconnect__2", .implemented = @hasDecl(AudioNodeImpl, "call_disconnect__2"), .args = &.{.{ .kinds = &.{(if (@hasDecl(@import("interfaces"), "AudioNode")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").AudioNode.State) } else .other)} }} },
            .{ .function = "call_disconnect__3", .implemented = @hasDecl(AudioNodeImpl, "call_disconnect__3"), .args = &.{ .{ .kinds = &.{(if (@hasDecl(@import("interfaces"), "AudioNode")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").AudioNode.State) } else .other)} }, .{ .kinds = &.{.numeric} } } },
            .{ .function = "call_disconnect__4", .implemented = @hasDecl(AudioNodeImpl, "call_disconnect__4"), .args = &.{ .{ .kinds = &.{(if (@hasDecl(@import("interfaces"), "AudioNode")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").AudioNode.State) } else .other)} }, .{ .kinds = &.{.numeric} }, .{ .kinds = &.{.numeric} } } },
            .{ .function = "call_disconnect__5", .implemented = @hasDecl(AudioNodeImpl, "call_disconnect__5"), .args = &.{.{ .kinds = &.{(if (@hasDecl(@import("interfaces"), "AudioParam")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").AudioParam.State) } else .other)} }} },
            .{ .function = "call_disconnect__6", .implemented = @hasDecl(AudioNodeImpl, "call_disconnect__6"), .args = &.{ .{ .kinds = &.{(if (@hasDecl(@import("interfaces"), "AudioParam")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").AudioParam.State) } else .other)} }, .{ .kinds = &.{.numeric} } } },
        } },
    };

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "call_connect", 0, "AudioNode" },
        .{ "call_connect__1", 0, "AudioParam" },
        .{ "call_disconnect__2", 0, "AudioNode" },
        .{ "call_disconnect__3", 0, "AudioNode" },
        .{ "call_disconnect__4", 0, "AudioNode" },
        .{ "call_disconnect__5", 0, "AudioParam" },
        .{ "call_disconnect__6", 0, "AudioParam" },
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_context = false, // AudioNodeImpl.get_context is a NotImplemented stub
        .get_numberOfInputs = false, // AudioNodeImpl.get_numberOfInputs is a NotImplemented stub
        .get_numberOfOutputs = false, // AudioNodeImpl.get_numberOfOutputs is a NotImplemented stub
        .get_channelCount = false, // AudioNodeImpl.get_channelCount is a NotImplemented stub
        .set_channelCount = false, // AudioNodeImpl.set_channelCount is a NotImplemented stub
        .get_channelCountMode = false, // AudioNodeImpl.get_channelCountMode is a NotImplemented stub
        .set_channelCountMode = false, // AudioNodeImpl.set_channelCountMode is a NotImplemented stub
        .get_channelInterpretation = false, // AudioNodeImpl.get_channelInterpretation is a NotImplemented stub
        .set_channelInterpretation = false, // AudioNodeImpl.set_channelInterpretation is a NotImplemented stub
        .call_connect = webidl.exposure.overloadSet("AudioNode", "connect", .{ false, @hasDecl(AudioNodeImpl, "call_connect__1") }),
        .call_disconnect = webidl.exposure.overloadSet("AudioNode", "disconnect", .{ false, @hasDecl(AudioNodeImpl, "call_disconnect__1"), @hasDecl(AudioNodeImpl, "call_disconnect__2"), @hasDecl(AudioNodeImpl, "call_disconnect__3"), @hasDecl(AudioNodeImpl, "call_disconnect__4"), @hasDecl(AudioNodeImpl, "call_disconnect__5"), @hasDecl(AudioNodeImpl, "call_disconnect__6") }),
    };
};
