//! Generated from: webaudio.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const AudioBufferSourceNodeImpl = @import("impls").AudioBufferSourceNode;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const AudioScheduledSourceNode = @import("interfaces").AudioScheduledSourceNode;
const DOMString = @import("typedefs").DOMString;
const BaseAudioContext = @import("interfaces").BaseAudioContext;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const ChannelCountMode = @import("enums").ChannelCountMode;
const EventHandler = @import("typedefs").EventHandler;
const Event = @import("interfaces").Event;
const Observable = @import("interfaces").Observable;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const AudioBufferSourceOptions = @import("dictionaries").AudioBufferSourceOptions;
const AudioParam = @import("interfaces").AudioParam;
const AudioBuffer = @import("interfaces").AudioBuffer;
const EventListener = @import("interfaces").EventListener;
const ChannelInterpretation = @import("enums").ChannelInterpretation;
const AudioNode = @import("interfaces").AudioNode;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;

pub const AudioBufferSourceNode = struct {
    pub const Meta = struct {
        pub const name = "AudioBufferSourceNode";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = AudioScheduledSourceNode.State;
        pub const ParentInterface = AudioScheduledSourceNode;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("AudioBufferSourceNode", implemented, .{
            .{ "buffer", "get_buffer", "set_buffer" },
            .{ "playbackRate", "get_playbackRate", null },
            .{ "detune", "get_detune", null },
            .{ "loop", "get_loop", "set_loop" },
            .{ "loopStart", "get_loopStart", "set_loopStart" },
            .{ "loopEnd", "get_loopEnd", "set_loopEnd" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "start", "call_start", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "start",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "addEventListener",
            "removeEventListener",
            "dispatchEvent",
            "when",
            "connect",
            "connect",
            "disconnect",
            "disconnect",
            "disconnect",
            "disconnect",
            "disconnect",
            "disconnect",
            "disconnect",
            "stop",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("AudioBufferSourceNode", implemented, .{
            .{ "buffer", "get_buffer", "set_buffer" },
            .{ "playbackRate", "get_playbackRate", null },
            .{ "detune", "get_detune", null },
            .{ "loop", "get_loop", "set_loop" },
            .{ "loopStart", "get_loopStart", "set_loopStart" },
            .{ "loopEnd", "get_loopEnd", "set_loopEnd" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("AudioBufferSourceNode", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*AudioBufferSourceNodeImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_buffer = if (implemented.get_buffer) &get_buffer else null,
        .get_detune = if (implemented.get_detune) &get_detune else null,
        .get_loop = if (implemented.get_loop) &get_loop else null,
        .get_loopEnd = if (implemented.get_loopEnd) &get_loopEnd else null,
        .get_loopStart = if (implemented.get_loopStart) &get_loopStart else null,
        .get_playbackRate = if (implemented.get_playbackRate) &get_playbackRate else null,

        .set_buffer = if (implemented.set_buffer) &set_buffer else null,
        .set_loop = if (implemented.set_loop) &set_loop else null,
        .set_loopEnd = if (implemented.set_loopEnd) &set_loopEnd else null,
        .set_loopStart = if (implemented.set_loopStart) &set_loopStart else null,

        .call_start = if (implemented.call_start) &call_start else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("AudioBufferSourceNode has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(AudioBufferSourceNodeImpl, "init") and @hasDecl(AudioBufferSourceNodeImpl, "initOwn")) @compileError("AudioBufferSourceNodeImpl defines both init and initOwn");
        if (comptime @hasDecl(AudioBufferSourceNodeImpl, "init")) return AudioBufferSourceNodeImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(AudioBufferSourceNodeImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try AudioBufferSourceNodeImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(AudioBufferSourceNodeImpl, "init")) return false;
        if (comptime @hasDecl(AudioBufferSourceNodeImpl, "construction_args")) {
            inline for (AudioBufferSourceNodeImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(AudioBufferSourceNodeImpl, "deinit") and @hasDecl(AudioBufferSourceNodeImpl, "deinitOwn")) @compileError("AudioBufferSourceNodeImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(AudioBufferSourceNodeImpl, "deinit")) return AudioBufferSourceNodeImpl.deinit(instance);
        if (comptime @hasDecl(AudioBufferSourceNodeImpl, "deinitOwn")) AudioBufferSourceNodeImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "AudioBufferSourceNode")) {
            if (comptime @hasDecl(impls.AudioBufferSourceNode, "installHooks")) impls.AudioBufferSourceNode.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 1;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, context: *runtime.Instance, options: webidl.Opt(AudioBufferSourceOptions)) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("AudioBufferSourceNodeImpl declares no call_constructor: AudioBufferSourceNode's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(AudioBufferSourceNodeImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try AudioBufferSourceNodeImpl.call_constructor(instance, context, options);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try AudioBufferSourceNodeImpl.call_constructor(ctx, context, options);
        }
    }

    /// WebIDL interface types: the interface each interface-typed constructor
    /// argument converts to (ConstructorArgs variant - "" for a sole
    /// constructor -, argument index, interface).
    pub const constructor_interface_arguments = .{
        .{ "", 0, "BaseAudioContext" },
    };

    pub fn get_buffer(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_buffer) @compileError("AudioBufferSourceNodeImpl declares no get_buffer: AudioBufferSourceNode.buffer is not implemented");
        return try AudioBufferSourceNodeImpl.get_buffer(instance);
    }

    pub fn set_buffer(instance: *runtime.Instance, value: ?*runtime.Instance) anyerror!void {
        if (comptime !implemented.set_buffer) @compileError("AudioBufferSourceNodeImpl declares no set_buffer: AudioBufferSourceNode.buffer is not implemented");
        try AudioBufferSourceNodeImpl.set_buffer(instance, value);
    }

    pub fn get_playbackRate(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_playbackRate) @compileError("AudioBufferSourceNodeImpl declares no get_playbackRate: AudioBufferSourceNode.playbackRate is not implemented");
        return try AudioBufferSourceNodeImpl.get_playbackRate(instance);
    }

    pub fn get_detune(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_detune) @compileError("AudioBufferSourceNodeImpl declares no get_detune: AudioBufferSourceNode.detune is not implemented");
        return try AudioBufferSourceNodeImpl.get_detune(instance);
    }

    pub fn get_loop(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_loop) @compileError("AudioBufferSourceNodeImpl declares no get_loop: AudioBufferSourceNode.loop is not implemented");
        return try AudioBufferSourceNodeImpl.get_loop(instance);
    }

    pub fn set_loop(instance: *runtime.Instance, value: bool) anyerror!void {
        if (comptime !implemented.set_loop) @compileError("AudioBufferSourceNodeImpl declares no set_loop: AudioBufferSourceNode.loop is not implemented");
        try AudioBufferSourceNodeImpl.set_loop(instance, value);
    }

    pub fn get_loopStart(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_loopStart) @compileError("AudioBufferSourceNodeImpl declares no get_loopStart: AudioBufferSourceNode.loopStart is not implemented");
        return try AudioBufferSourceNodeImpl.get_loopStart(instance);
    }

    pub fn set_loopStart(instance: *runtime.Instance, value: f64) anyerror!void {
        if (comptime !implemented.set_loopStart) @compileError("AudioBufferSourceNodeImpl declares no set_loopStart: AudioBufferSourceNode.loopStart is not implemented");
        try AudioBufferSourceNodeImpl.set_loopStart(instance, value);
    }

    pub fn get_loopEnd(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_loopEnd) @compileError("AudioBufferSourceNodeImpl declares no get_loopEnd: AudioBufferSourceNode.loopEnd is not implemented");
        return try AudioBufferSourceNodeImpl.get_loopEnd(instance);
    }

    pub fn set_loopEnd(instance: *runtime.Instance, value: f64) anyerror!void {
        if (comptime !implemented.set_loopEnd) @compileError("AudioBufferSourceNodeImpl declares no set_loopEnd: AudioBufferSourceNode.loopEnd is not implemented");
        try AudioBufferSourceNodeImpl.set_loopEnd(instance, value);
    }

    pub fn call_start(instance: *runtime.Instance, when: webidl.Opt(f64), offset: webidl.Opt(f64), duration: webidl.Opt(f64)) anyerror!void {
        if (comptime !implemented.call_start) @compileError("AudioBufferSourceNodeImpl declares no call_start: AudioBufferSourceNode.start is not implemented");

        return try AudioBufferSourceNodeImpl.call_start(instance, when, offset, duration);
    }

    /// WebIDL `double` and `float` (not `unrestricted`): the values NaN and
    /// the infinities throw a TypeError for (bit i = argument i; an attribute
    /// setter's value is bit 0).
    pub const restricted_floats = .{
        .{ "set_loopStart", 0b1 },
        .{ "set_loopEnd", 0b1 },
        .{ "call_start", 0b111 },
    };

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "set_buffer", 0, "AudioBuffer" },
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_buffer = false, // hidden: AudioBufferSourceNodeImpl.set_buffer is a NotImplemented stub
        .set_buffer = false, // AudioBufferSourceNodeImpl.set_buffer is a NotImplemented stub
        .get_playbackRate = false, // AudioBufferSourceNodeImpl.get_playbackRate is a NotImplemented stub
        .get_detune = false, // AudioBufferSourceNodeImpl.get_detune is a NotImplemented stub
        .get_loop = false, // AudioBufferSourceNodeImpl.get_loop is a NotImplemented stub
        .set_loop = false, // AudioBufferSourceNodeImpl.set_loop is a NotImplemented stub
        .get_loopStart = false, // AudioBufferSourceNodeImpl.get_loopStart is a NotImplemented stub
        .set_loopStart = false, // AudioBufferSourceNodeImpl.set_loopStart is a NotImplemented stub
        .get_loopEnd = false, // AudioBufferSourceNodeImpl.get_loopEnd is a NotImplemented stub
        .set_loopEnd = false, // AudioBufferSourceNodeImpl.set_loopEnd is a NotImplemented stub
        .call_start = false, // AudioBufferSourceNodeImpl.call_start is a NotImplemented stub
        .call_constructor = @hasDecl(AudioBufferSourceNodeImpl, "call_constructor"),
    };
};
