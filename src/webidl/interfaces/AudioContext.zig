//! Generated from: webaudio.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const AudioContextImpl = @import("impls").AudioContext;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const BaseAudioContext = @import("interfaces").BaseAudioContext;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const MediaStreamAudioDestinationNode = @import("interfaces").MediaStreamAudioDestinationNode;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const OscillatorNode = @import("interfaces").OscillatorNode;
const ScriptProcessorNode = @import("interfaces").ScriptProcessorNode;
const DOMString = @import("typedefs").DOMString;
const DelayNode = @import("interfaces").DelayNode;
const MediaStreamAudioSourceNode = @import("interfaces").MediaStreamAudioSourceNode;
const DecodeErrorCallback = @import("callbacks").DecodeErrorCallback;
const AudioDestinationNode = @import("interfaces").AudioDestinationNode;
const MediaStreamTrack = @import("interfaces").MediaStreamTrack;
const ConvolverNode = @import("interfaces").ConvolverNode;
const MediaElementAudioSourceNode = @import("interfaces").MediaElementAudioSourceNode;
const AudioContextState = @import("enums").AudioContextState;
const DynamicsCompressorNode = @import("interfaces").DynamicsCompressorNode;
const AudioPlaybackStats = @import("interfaces").AudioPlaybackStats;
const MediaStream = @import("interfaces").MediaStream;
const PannerNode = @import("interfaces").PannerNode;
const AudioBufferSourceNode = @import("interfaces").AudioBufferSourceNode;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const WaveShaperNode = @import("interfaces").WaveShaperNode;
const EventListener = @import("interfaces").EventListener;
const IIRFilterNode = @import("interfaces").IIRFilterNode;
const AudioBuffer = @import("interfaces").AudioBuffer;
const EventHandler = @import("typedefs").EventHandler;
const MediaStreamTrackAudioSourceNode = @import("interfaces").MediaStreamTrackAudioSourceNode;
const AudioListener = @import("interfaces").AudioListener;
const DecodeSuccessCallback = @import("callbacks").DecodeSuccessCallback;
const AnalyserNode = @import("interfaces").AnalyserNode;
const StereoPannerNode = @import("interfaces").StereoPannerNode;
const GainNode = @import("interfaces").GainNode;
const ChannelSplitterNode = @import("interfaces").ChannelSplitterNode;
const AudioContextOptions = @import("dictionaries").AudioContextOptions;
const Observable = @import("interfaces").Observable;
const Event = @import("interfaces").Event;
const ConstantSourceNode = @import("interfaces").ConstantSourceNode;
const ChannelMergerNode = @import("interfaces").ChannelMergerNode;
const HTMLMediaElement = @import("interfaces").HTMLMediaElement;
const PeriodicWave = @import("interfaces").PeriodicWave;
const DOMStringOrAudioSinkOptions = @import("typedefs").DOMStringOrAudioSinkOptions;
const PeriodicWaveConstraints = @import("dictionaries").PeriodicWaveConstraints;
const AudioWorklet = @import("interfaces").AudioWorklet;
const BiquadFilterNode = @import("interfaces").BiquadFilterNode;
const DOMStringOrAudioSinkInfo = @import("typedefs").DOMStringOrAudioSinkInfo;
const AudioTimestamp = @import("dictionaries").AudioTimestamp;

pub const AudioContext = struct {
    pub const Meta = struct {
        pub const name = "AudioContext";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = BaseAudioContext.State;
        pub const ParentInterface = BaseAudioContext;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("AudioContext", implemented, .{
            .{ "baseLatency", "get_baseLatency", null },
            .{ "outputLatency", "get_outputLatency", null },
            .{ "sinkId", "get_sinkId", null },
            .{ "onsinkchange", "get_onsinkchange", "set_onsinkchange" },
            .{ "onerror", "get_onerror", "set_onerror" },
            .{ "playbackStats", "get_playbackStats", null },
        });

        /// [SameObject] attributes whose child the owner keeps (in its State, its rare
        /// data or its impl): the binding ties the child's wrapper to the owner's.
        pub const same_object_attributes = .{
            "playbackStats",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "getOutputTimestamp", "call_getOutputTimestamp", 0 },
            .{ "resume", "call_resume", 0 },
            .{ "suspend", "call_suspend", 0 },
            .{ "close", "call_close", 0 },
            .{ "setSinkId", "call_setSinkId", 1 },
            .{ "createMediaElementSource", "call_createMediaElementSource", 1 },
            .{ "createMediaStreamSource", "call_createMediaStreamSource", 1 },
            .{ "createMediaStreamTrackSource", "call_createMediaStreamTrackSource", 1 },
            .{ "createMediaStreamDestination", "call_createMediaStreamDestination", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "getOutputTimestamp",
            "resume",
            "suspend",
            "close",
            "setSinkId",
            "createMediaElementSource",
            "createMediaStreamSource",
            "createMediaStreamTrackSource",
            "createMediaStreamDestination",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "addEventListener",
            "removeEventListener",
            "dispatchEvent",
            "when",
            "createAnalyser",
            "createBiquadFilter",
            "createBuffer",
            "createBufferSource",
            "createChannelMerger",
            "createChannelSplitter",
            "createConstantSource",
            "createConvolver",
            "createDelay",
            "createDynamicsCompressor",
            "createGain",
            "createIIRFilter",
            "createOscillator",
            "createPanner",
            "createPeriodicWave",
            "createScriptProcessor",
            "createStereoPanner",
            "createWaveShaper",
            "decodeAudioData",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("AudioContext", implemented, .{
            .{ "baseLatency", "get_baseLatency", null },
            .{ "outputLatency", "get_outputLatency", null },
            .{ "sinkId", "get_sinkId", null },
            .{ "onsinkchange", "get_onsinkchange", "set_onsinkchange" },
            .{ "onerror", "get_onerror", "set_onerror" },
            .{ "playbackStats", "get_playbackStats", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("AudioContext", implemented, .{});

        pub const has_constructor = implemented.call_constructor;

        /// [SecureContext] members - their own, their partial interface's or
        /// their mixin's: hidden in a realm that is not a secure context
        /// (WebIDL 3.3.13).
        pub const secure_context_members = .{
            "sinkId",
            "setSinkId",
        };
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            cached_playbackStats: ?*runtime.Instance = null,
            _internal: ?*AudioContextImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_baseLatency = if (implemented.get_baseLatency) &get_baseLatency else null,
        .get_onerror = if (implemented.get_onerror) &get_onerror else null,
        .get_onsinkchange = if (implemented.get_onsinkchange) &get_onsinkchange else null,
        .get_outputLatency = if (implemented.get_outputLatency) &get_outputLatency else null,
        .get_playbackStats = if (implemented.get_playbackStats) &get_playbackStats else null,
        .get_sinkId = if (implemented.get_sinkId) &get_sinkId else null,

        .set_onerror = if (implemented.set_onerror) &set_onerror else null,
        .set_onsinkchange = if (implemented.set_onsinkchange) &set_onsinkchange else null,

        .call_close = if (implemented.call_close) &call_close else null,
        .call_createMediaElementSource = if (implemented.call_createMediaElementSource) &call_createMediaElementSource else null,
        .call_createMediaStreamDestination = if (implemented.call_createMediaStreamDestination) &call_createMediaStreamDestination else null,
        .call_createMediaStreamSource = if (implemented.call_createMediaStreamSource) &call_createMediaStreamSource else null,
        .call_createMediaStreamTrackSource = if (implemented.call_createMediaStreamTrackSource) &call_createMediaStreamTrackSource else null,
        .call_getOutputTimestamp = if (implemented.call_getOutputTimestamp) &call_getOutputTimestamp else null,
        .call_resume = if (implemented.call_resume) &call_resume else null,
        .call_setSinkId = if (implemented.call_setSinkId) &call_setSinkId else null,
        .call_suspend = if (implemented.call_suspend) &call_suspend else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("AudioContext has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(AudioContextImpl, "init") and @hasDecl(AudioContextImpl, "initOwn")) @compileError("AudioContextImpl defines both init and initOwn");
        if (comptime @hasDecl(AudioContextImpl, "init")) return AudioContextImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(AudioContextImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try AudioContextImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(AudioContextImpl, "init")) return false;
        if (comptime @hasDecl(AudioContextImpl, "construction_args")) {
            inline for (AudioContextImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(AudioContextImpl, "deinit") and @hasDecl(AudioContextImpl, "deinitOwn")) @compileError("AudioContextImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(AudioContextImpl, "deinit")) return AudioContextImpl.deinit(instance);
        if (comptime @hasDecl(AudioContextImpl, "deinitOwn")) AudioContextImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "AudioContext")) {
            if (comptime @hasDecl(impls.AudioContext, "installHooks")) impls.AudioContext.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 0;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, contextOptions: webidl.Opt(AudioContextOptions)) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("AudioContextImpl declares no call_constructor: AudioContext's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(AudioContextImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try AudioContextImpl.call_constructor(instance, contextOptions);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try AudioContextImpl.call_constructor(ctx, contextOptions);
        }
    }

    pub fn get_baseLatency(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_baseLatency) @compileError("AudioContextImpl declares no get_baseLatency: AudioContext.baseLatency is not implemented");
        return try AudioContextImpl.get_baseLatency(instance);
    }

    pub fn get_outputLatency(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_outputLatency) @compileError("AudioContextImpl declares no get_outputLatency: AudioContext.outputLatency is not implemented");
        return try AudioContextImpl.get_outputLatency(instance);
    }

    /// Extended attributes: [SecureContext]
    pub fn get_sinkId(instance: *runtime.Instance) anyerror!DOMStringOrAudioSinkInfo {
        if (comptime !implemented.get_sinkId) @compileError("AudioContextImpl declares no get_sinkId: AudioContext.sinkId is not implemented");
        return try AudioContextImpl.get_sinkId(instance);
    }

    const event_handlers = @import("dom").event_handlers;

    pub fn get_onsinkchange(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(AudioContextImpl, "get_onsinkchange")) @compileError("AudioContextImpl.get_onsinkchange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onsinkchange");
    }

    pub fn set_onsinkchange(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(AudioContextImpl, "set_onsinkchange")) @compileError("AudioContextImpl.set_onsinkchange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onsinkchange", value);
    }

    pub fn get_onerror(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(AudioContextImpl, "get_onerror")) @compileError("AudioContextImpl.get_onerror was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onerror");
    }

    pub fn set_onerror(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(AudioContextImpl, "set_onerror")) @compileError("AudioContextImpl.set_onerror was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onerror", value);
    }

    /// Extended attributes: [SameObject]
    pub fn get_playbackStats(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_playbackStats) @compileError("AudioContextImpl declares no get_playbackStats: AudioContext.playbackStats is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_playbackStats) |cached| {
            return cached;
        }
        const value = try AudioContextImpl.get_playbackStats(instance);
        try @import("dom").same_object_cache.made(instance, value, "playbackStats", .impl_keeps);
        state.own.cached_playbackStats = value;
        return value;
    }

    pub fn call_createMediaStreamTrackSource(instance: *runtime.Instance, mediaStreamTrack: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createMediaStreamTrackSource) @compileError("AudioContextImpl declares no call_createMediaStreamTrackSource: AudioContext.createMediaStreamTrackSource is not implemented");

        return try AudioContextImpl.call_createMediaStreamTrackSource(instance, mediaStreamTrack);
    }

    pub fn call_createMediaElementSource(instance: *runtime.Instance, mediaElement: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createMediaElementSource) @compileError("AudioContextImpl declares no call_createMediaElementSource: AudioContext.createMediaElementSource is not implemented");

        return try AudioContextImpl.call_createMediaElementSource(instance, mediaElement);
    }

    pub fn call_createMediaStreamDestination(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createMediaStreamDestination) @compileError("AudioContextImpl declares no call_createMediaStreamDestination: AudioContext.createMediaStreamDestination is not implemented");
        return try AudioContextImpl.call_createMediaStreamDestination(instance);
    }

    pub fn call_resume(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_resume) @compileError("AudioContextImpl declares no call_resume: AudioContext.resume is not implemented");
        return try AudioContextImpl.call_resume(instance);
    }

    /// Extended attributes: [SecureContext]
    pub fn call_setSinkId(instance: *runtime.Instance, sinkId: DOMStringOrAudioSinkOptions) anyerror!runtime.JSValue {
        if (comptime !implemented.call_setSinkId) @compileError("AudioContextImpl declares no call_setSinkId: AudioContext.setSinkId is not implemented");

        return try AudioContextImpl.call_setSinkId(instance, sinkId);
    }

    pub fn call_suspend(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_suspend) @compileError("AudioContextImpl declares no call_suspend: AudioContext.suspend is not implemented");
        return try AudioContextImpl.call_suspend(instance);
    }

    pub fn call_close(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_close) @compileError("AudioContextImpl declares no call_close: AudioContext.close is not implemented");
        return try AudioContextImpl.call_close(instance);
    }

    pub fn call_getOutputTimestamp(instance: *runtime.Instance) anyerror!AudioTimestamp {
        if (comptime !implemented.call_getOutputTimestamp) @compileError("AudioContextImpl declares no call_getOutputTimestamp: AudioContext.getOutputTimestamp is not implemented");
        return try AudioContextImpl.call_getOutputTimestamp(instance);
    }

    pub fn call_createMediaStreamSource(instance: *runtime.Instance, mediaStream: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createMediaStreamSource) @compileError("AudioContextImpl declares no call_createMediaStreamSource: AudioContext.createMediaStreamSource is not implemented");

        return try AudioContextImpl.call_createMediaStreamSource(instance, mediaStream);
    }

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{ "set_onsinkchange", "set_onerror" };

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "call_createMediaStreamTrackSource", 0, "MediaStreamTrack" },
        .{ "call_createMediaElementSource", 0, "HTMLMediaElement" },
        .{ "call_createMediaStreamSource", 0, "MediaStream" },
    };

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_resume",
        "call_setSinkId",
        "call_suspend",
        "call_close",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_baseLatency = false, // AudioContextImpl.get_baseLatency is a NotImplemented stub
        .get_outputLatency = false, // AudioContextImpl.get_outputLatency is a NotImplemented stub
        .get_sinkId = false, // AudioContextImpl.get_sinkId is a NotImplemented stub
        .get_onsinkchange = true,
        .set_onsinkchange = true,
        .get_onerror = true,
        .set_onerror = true,
        .get_playbackStats = false, // AudioContextImpl.get_playbackStats is a NotImplemented stub
        .call_createMediaStreamTrackSource = false, // AudioContextImpl.call_createMediaStreamTrackSource is a NotImplemented stub
        .call_createMediaElementSource = false, // AudioContextImpl.call_createMediaElementSource is a NotImplemented stub
        .call_createMediaStreamDestination = false, // AudioContextImpl.call_createMediaStreamDestination is a NotImplemented stub
        .call_resume = false, // AudioContextImpl.call_resume is a NotImplemented stub
        .call_setSinkId = false, // AudioContextImpl.call_setSinkId is a NotImplemented stub
        .call_suspend = false, // AudioContextImpl.call_suspend is a NotImplemented stub
        .call_close = false, // AudioContextImpl.call_close is a NotImplemented stub
        .call_getOutputTimestamp = false, // AudioContextImpl.call_getOutputTimestamp is a NotImplemented stub
        .call_createMediaStreamSource = false, // AudioContextImpl.call_createMediaStreamSource is a NotImplemented stub
        .call_constructor = @hasDecl(AudioContextImpl, "call_constructor"),
    };
};
