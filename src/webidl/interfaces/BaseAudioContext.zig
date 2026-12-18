//! Generated from: webaudio.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const BaseAudioContextImpl = @import("impls").BaseAudioContext;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const EventTarget = @import("interfaces").EventTarget;
const DOMString = @import("typedefs").DOMString;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const OscillatorNode = @import("interfaces").OscillatorNode;
const ScriptProcessorNode = @import("interfaces").ScriptProcessorNode;
const DelayNode = @import("interfaces").DelayNode;
const DecodeErrorCallback = @import("callbacks").DecodeErrorCallback;
const AudioDestinationNode = @import("interfaces").AudioDestinationNode;
const ConvolverNode = @import("interfaces").ConvolverNode;
const AudioContextState = @import("enums").AudioContextState;
const PannerNode = @import("interfaces").PannerNode;
const AudioBufferSourceNode = @import("interfaces").AudioBufferSourceNode;
const WaveShaperNode = @import("interfaces").WaveShaperNode;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const EventListener = @import("interfaces").EventListener;
const IIRFilterNode = @import("interfaces").IIRFilterNode;
const AudioBuffer = @import("interfaces").AudioBuffer;
const EventHandler = @import("typedefs").EventHandler;
const AudioListener = @import("interfaces").AudioListener;
const DecodeSuccessCallback = @import("callbacks").DecodeSuccessCallback;
const AnalyserNode = @import("interfaces").AnalyserNode;
const StereoPannerNode = @import("interfaces").StereoPannerNode;
const GainNode = @import("interfaces").GainNode;
const ChannelSplitterNode = @import("interfaces").ChannelSplitterNode;
const Observable = @import("interfaces").Observable;
const Event = @import("interfaces").Event;
const ConstantSourceNode = @import("interfaces").ConstantSourceNode;
const ChannelMergerNode = @import("interfaces").ChannelMergerNode;
const PeriodicWave = @import("interfaces").PeriodicWave;
const PeriodicWaveConstraints = @import("dictionaries").PeriodicWaveConstraints;
const AudioWorklet = @import("interfaces").AudioWorklet;
const BiquadFilterNode = @import("interfaces").BiquadFilterNode;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const DynamicsCompressorNode = @import("interfaces").DynamicsCompressorNode;

pub const BaseAudioContext = struct {
    pub const Meta = struct {
        pub const name = "BaseAudioContext";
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
        pub const properties = webidl.exposure.attributes("BaseAudioContext", implemented, .{
            .{ "destination", "get_destination", null },
            .{ "sampleRate", "get_sampleRate", null },
            .{ "currentTime", "get_currentTime", null },
            .{ "listener", "get_listener", null },
            .{ "state", "get_state", null },
            .{ "renderQuantumSize", "get_renderQuantumSize", null },
            .{ "audioWorklet", "get_audioWorklet", null },
            .{ "onstatechange", "get_onstatechange", "set_onstatechange" },
        });

        /// [SameObject] attributes whose child the owner keeps (in its State, its rare
        /// data or its impl): the binding ties the child's wrapper to the owner's.
        pub const same_object_attributes = .{
            "audioWorklet",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "createAnalyser", "call_createAnalyser", 0 },
            .{ "createBiquadFilter", "call_createBiquadFilter", 0 },
            .{ "createBuffer", "call_createBuffer", 3 },
            .{ "createBufferSource", "call_createBufferSource", 0 },
            .{ "createChannelMerger", "call_createChannelMerger", 0 },
            .{ "createChannelSplitter", "call_createChannelSplitter", 0 },
            .{ "createConstantSource", "call_createConstantSource", 0 },
            .{ "createConvolver", "call_createConvolver", 0 },
            .{ "createDelay", "call_createDelay", 0 },
            .{ "createDynamicsCompressor", "call_createDynamicsCompressor", 0 },
            .{ "createGain", "call_createGain", 0 },
            .{ "createIIRFilter", "call_createIIRFilter", 2 },
            .{ "createOscillator", "call_createOscillator", 0 },
            .{ "createPanner", "call_createPanner", 0 },
            .{ "createPeriodicWave", "call_createPeriodicWave", 2 },
            .{ "createScriptProcessor", "call_createScriptProcessor", 0 },
            .{ "createStereoPanner", "call_createStereoPanner", 0 },
            .{ "createWaveShaper", "call_createWaveShaper", 0 },
            .{ "decodeAudioData", "call_decodeAudioData", 1 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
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

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "addEventListener",
            "removeEventListener",
            "dispatchEvent",
            "when",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("BaseAudioContext", implemented, .{
            .{ "destination", "get_destination", null },
            .{ "sampleRate", "get_sampleRate", null },
            .{ "currentTime", "get_currentTime", null },
            .{ "listener", "get_listener", null },
            .{ "state", "get_state", null },
            .{ "renderQuantumSize", "get_renderQuantumSize", null },
            .{ "audioWorklet", "get_audioWorklet", null },
            .{ "onstatechange", "get_onstatechange", "set_onstatechange" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("BaseAudioContext", implemented, .{});

        pub const has_constructor = false;

        /// [SecureContext] members - their own, their partial interface's or
        /// their mixin's: hidden in a realm that is not a secure context
        /// (WebIDL 3.3.13).
        pub const secure_context_members = .{
            "audioWorklet",
        };
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            cached_audioWorklet: ?*runtime.Instance = null,
            _internal: ?*BaseAudioContextImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_audioWorklet = if (implemented.get_audioWorklet) &get_audioWorklet else null,
        .get_currentTime = if (implemented.get_currentTime) &get_currentTime else null,
        .get_destination = if (implemented.get_destination) &get_destination else null,
        .get_listener = if (implemented.get_listener) &get_listener else null,
        .get_onstatechange = if (implemented.get_onstatechange) &get_onstatechange else null,
        .get_renderQuantumSize = if (implemented.get_renderQuantumSize) &get_renderQuantumSize else null,
        .get_sampleRate = if (implemented.get_sampleRate) &get_sampleRate else null,
        .get_state = if (implemented.get_state) &get_state else null,

        .set_onstatechange = if (implemented.set_onstatechange) &set_onstatechange else null,

        .call_createAnalyser = if (implemented.call_createAnalyser) &call_createAnalyser else null,
        .call_createBiquadFilter = if (implemented.call_createBiquadFilter) &call_createBiquadFilter else null,
        .call_createBuffer = if (implemented.call_createBuffer) &call_createBuffer else null,
        .call_createBufferSource = if (implemented.call_createBufferSource) &call_createBufferSource else null,
        .call_createChannelMerger = if (implemented.call_createChannelMerger) &call_createChannelMerger else null,
        .call_createChannelSplitter = if (implemented.call_createChannelSplitter) &call_createChannelSplitter else null,
        .call_createConstantSource = if (implemented.call_createConstantSource) &call_createConstantSource else null,
        .call_createConvolver = if (implemented.call_createConvolver) &call_createConvolver else null,
        .call_createDelay = if (implemented.call_createDelay) &call_createDelay else null,
        .call_createDynamicsCompressor = if (implemented.call_createDynamicsCompressor) &call_createDynamicsCompressor else null,
        .call_createGain = if (implemented.call_createGain) &call_createGain else null,
        .call_createIIRFilter = if (implemented.call_createIIRFilter) &call_createIIRFilter else null,
        .call_createOscillator = if (implemented.call_createOscillator) &call_createOscillator else null,
        .call_createPanner = if (implemented.call_createPanner) &call_createPanner else null,
        .call_createPeriodicWave = if (implemented.call_createPeriodicWave) &call_createPeriodicWave else null,
        .call_createScriptProcessor = if (implemented.call_createScriptProcessor) &call_createScriptProcessor else null,
        .call_createStereoPanner = if (implemented.call_createStereoPanner) &call_createStereoPanner else null,
        .call_createWaveShaper = if (implemented.call_createWaveShaper) &call_createWaveShaper else null,
        .call_decodeAudioData = if (implemented.call_decodeAudioData) &call_decodeAudioData else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("BaseAudioContext has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(BaseAudioContextImpl, "init") and @hasDecl(BaseAudioContextImpl, "initOwn")) @compileError("BaseAudioContextImpl defines both init and initOwn");
        if (comptime @hasDecl(BaseAudioContextImpl, "init")) return BaseAudioContextImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(BaseAudioContextImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try BaseAudioContextImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(BaseAudioContextImpl, "init")) return false;
        if (comptime @hasDecl(BaseAudioContextImpl, "construction_args")) {
            inline for (BaseAudioContextImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(BaseAudioContextImpl, "deinit") and @hasDecl(BaseAudioContextImpl, "deinitOwn")) @compileError("BaseAudioContextImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(BaseAudioContextImpl, "deinit")) return BaseAudioContextImpl.deinit(instance);
        if (comptime @hasDecl(BaseAudioContextImpl, "deinitOwn")) BaseAudioContextImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "BaseAudioContext")) {
            if (comptime @hasDecl(impls.BaseAudioContext, "installHooks")) impls.BaseAudioContext.installHooks();
        }
    }

    pub fn get_destination(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_destination) @compileError("BaseAudioContextImpl declares no get_destination: BaseAudioContext.destination is not implemented");
        return try BaseAudioContextImpl.get_destination(instance);
    }

    pub fn get_sampleRate(instance: *runtime.Instance) anyerror!f32 {
        if (comptime !implemented.get_sampleRate) @compileError("BaseAudioContextImpl declares no get_sampleRate: BaseAudioContext.sampleRate is not implemented");
        return try BaseAudioContextImpl.get_sampleRate(instance);
    }

    pub fn get_currentTime(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_currentTime) @compileError("BaseAudioContextImpl declares no get_currentTime: BaseAudioContext.currentTime is not implemented");
        return try BaseAudioContextImpl.get_currentTime(instance);
    }

    pub fn get_listener(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_listener) @compileError("BaseAudioContextImpl declares no get_listener: BaseAudioContext.listener is not implemented");
        return try BaseAudioContextImpl.get_listener(instance);
    }

    pub fn get_state(instance: *runtime.Instance) anyerror!AudioContextState {
        if (comptime !implemented.get_state) @compileError("BaseAudioContextImpl declares no get_state: BaseAudioContext.state is not implemented");
        return try BaseAudioContextImpl.get_state(instance);
    }

    pub fn get_renderQuantumSize(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_renderQuantumSize) @compileError("BaseAudioContextImpl declares no get_renderQuantumSize: BaseAudioContext.renderQuantumSize is not implemented");
        return try BaseAudioContextImpl.get_renderQuantumSize(instance);
    }

    /// Extended attributes: [SameObject], [SecureContext]
    pub fn get_audioWorklet(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_audioWorklet) @compileError("BaseAudioContextImpl declares no get_audioWorklet: BaseAudioContext.audioWorklet is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_audioWorklet) |cached| {
            return cached;
        }
        const value = try BaseAudioContextImpl.get_audioWorklet(instance);
        try @import("dom").same_object_cache.made(instance, value, "audioWorklet", .per_miss);
        state.own.cached_audioWorklet = value;
        return value;
    }

    const event_handlers = @import("dom").event_handlers;

    pub fn get_onstatechange(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(BaseAudioContextImpl, "get_onstatechange")) @compileError("BaseAudioContextImpl.get_onstatechange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onstatechange");
    }

    pub fn set_onstatechange(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(BaseAudioContextImpl, "set_onstatechange")) @compileError("BaseAudioContextImpl.set_onstatechange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onstatechange", value);
    }

    pub fn call_createScriptProcessor(instance: *runtime.Instance, bufferSize: webidl.Opt(u32), numberOfInputChannels: webidl.Opt(u32), numberOfOutputChannels: webidl.Opt(u32)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createScriptProcessor) @compileError("BaseAudioContextImpl declares no call_createScriptProcessor: BaseAudioContext.createScriptProcessor is not implemented");

        return try BaseAudioContextImpl.call_createScriptProcessor(instance, bufferSize, numberOfInputChannels, numberOfOutputChannels);
    }

    pub fn call_createAnalyser(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createAnalyser) @compileError("BaseAudioContextImpl declares no call_createAnalyser: BaseAudioContext.createAnalyser is not implemented");
        return try BaseAudioContextImpl.call_createAnalyser(instance);
    }

    pub fn call_createDelay(instance: *runtime.Instance, maxDelayTime: webidl.Opt(f64)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createDelay) @compileError("BaseAudioContextImpl declares no call_createDelay: BaseAudioContext.createDelay is not implemented");

        return try BaseAudioContextImpl.call_createDelay(instance, maxDelayTime);
    }

    pub fn call_createChannelMerger(instance: *runtime.Instance, numberOfInputs: webidl.Opt(u32)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createChannelMerger) @compileError("BaseAudioContextImpl declares no call_createChannelMerger: BaseAudioContext.createChannelMerger is not implemented");

        return try BaseAudioContextImpl.call_createChannelMerger(instance, numberOfInputs);
    }

    pub fn call_createOscillator(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createOscillator) @compileError("BaseAudioContextImpl declares no call_createOscillator: BaseAudioContext.createOscillator is not implemented");
        return try BaseAudioContextImpl.call_createOscillator(instance);
    }

    pub fn call_createBiquadFilter(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createBiquadFilter) @compileError("BaseAudioContextImpl declares no call_createBiquadFilter: BaseAudioContext.createBiquadFilter is not implemented");
        return try BaseAudioContextImpl.call_createBiquadFilter(instance);
    }

    pub fn call_createIIRFilter(instance: *runtime.Instance, feedforward: []const f64, feedback: []const f64) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createIIRFilter) @compileError("BaseAudioContextImpl declares no call_createIIRFilter: BaseAudioContext.createIIRFilter is not implemented");

        return try BaseAudioContextImpl.call_createIIRFilter(instance, feedforward, feedback);
    }

    pub fn call_createBufferSource(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createBufferSource) @compileError("BaseAudioContextImpl declares no call_createBufferSource: BaseAudioContext.createBufferSource is not implemented");
        return try BaseAudioContextImpl.call_createBufferSource(instance);
    }

    pub fn call_createChannelSplitter(instance: *runtime.Instance, numberOfOutputs: webidl.Opt(u32)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createChannelSplitter) @compileError("BaseAudioContextImpl declares no call_createChannelSplitter: BaseAudioContext.createChannelSplitter is not implemented");

        return try BaseAudioContextImpl.call_createChannelSplitter(instance, numberOfOutputs);
    }

    pub fn call_createStereoPanner(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createStereoPanner) @compileError("BaseAudioContextImpl declares no call_createStereoPanner: BaseAudioContext.createStereoPanner is not implemented");
        return try BaseAudioContextImpl.call_createStereoPanner(instance);
    }

    pub fn call_createConstantSource(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createConstantSource) @compileError("BaseAudioContextImpl declares no call_createConstantSource: BaseAudioContext.createConstantSource is not implemented");
        return try BaseAudioContextImpl.call_createConstantSource(instance);
    }

    pub fn call_createWaveShaper(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createWaveShaper) @compileError("BaseAudioContextImpl declares no call_createWaveShaper: BaseAudioContext.createWaveShaper is not implemented");
        return try BaseAudioContextImpl.call_createWaveShaper(instance);
    }

    pub fn call_decodeAudioData(instance: *runtime.Instance, audioData: runtime.JSValue, successCallback: webidl.Opt(?DecodeSuccessCallback), errorCallback: webidl.Opt(?DecodeErrorCallback)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_decodeAudioData) @compileError("BaseAudioContextImpl declares no call_decodeAudioData: BaseAudioContext.decodeAudioData is not implemented");

        return try BaseAudioContextImpl.call_decodeAudioData(instance, audioData, successCallback, errorCallback);
    }

    pub fn call_createConvolver(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createConvolver) @compileError("BaseAudioContextImpl declares no call_createConvolver: BaseAudioContext.createConvolver is not implemented");
        return try BaseAudioContextImpl.call_createConvolver(instance);
    }

    pub fn call_createGain(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createGain) @compileError("BaseAudioContextImpl declares no call_createGain: BaseAudioContext.createGain is not implemented");
        return try BaseAudioContextImpl.call_createGain(instance);
    }

    pub fn call_createDynamicsCompressor(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createDynamicsCompressor) @compileError("BaseAudioContextImpl declares no call_createDynamicsCompressor: BaseAudioContext.createDynamicsCompressor is not implemented");
        return try BaseAudioContextImpl.call_createDynamicsCompressor(instance);
    }

    pub fn call_createPanner(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createPanner) @compileError("BaseAudioContextImpl declares no call_createPanner: BaseAudioContext.createPanner is not implemented");
        return try BaseAudioContextImpl.call_createPanner(instance);
    }

    pub fn call_createBuffer(instance: *runtime.Instance, numberOfChannels: u32, length: u32, sampleRate: f32) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createBuffer) @compileError("BaseAudioContextImpl declares no call_createBuffer: BaseAudioContext.createBuffer is not implemented");

        return try BaseAudioContextImpl.call_createBuffer(instance, numberOfChannels, length, sampleRate);
    }

    pub fn call_createPeriodicWave(instance: *runtime.Instance, real: []const f32, imag: []const f32, constraints: webidl.Opt(PeriodicWaveConstraints)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createPeriodicWave) @compileError("BaseAudioContextImpl declares no call_createPeriodicWave: BaseAudioContext.createPeriodicWave is not implemented");

        return try BaseAudioContextImpl.call_createPeriodicWave(instance, real, imag, constraints);
    }

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{"set_onstatechange"};

    /// WebIDL `double` and `float` (not `unrestricted`): the values NaN and
    /// the infinities throw a TypeError for (bit i = argument i; an attribute
    /// setter's value is bit 0).
    pub const restricted_floats = .{
        .{ "call_createDelay", 0b1 },
        .{ "call_createIIRFilter", 0b11 },
        .{ "call_createBuffer", 0b100 },
        .{ "call_createPeriodicWave", 0b11 },
    };

    /// WebIDL sequence arguments: the slice parameters that are one sequence
    /// argument, converted in their place, never a variadic (bit i = argument i).
    pub const sequence_arguments = .{
        .{ "call_createIIRFilter", 0b11 },
        .{ "call_createPeriodicWave", 0b11 },
    };

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_decodeAudioData",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_destination = false, // BaseAudioContextImpl.get_destination is a NotImplemented stub
        .get_sampleRate = false, // BaseAudioContextImpl.get_sampleRate is a NotImplemented stub
        .get_currentTime = false, // BaseAudioContextImpl.get_currentTime is a NotImplemented stub
        .get_listener = false, // BaseAudioContextImpl.get_listener is a NotImplemented stub
        .get_state = false, // BaseAudioContextImpl.get_state is a NotImplemented stub
        .get_renderQuantumSize = false, // BaseAudioContextImpl.get_renderQuantumSize is a NotImplemented stub
        .get_audioWorklet = @hasDecl(BaseAudioContextImpl, "get_audioWorklet"),
        .get_onstatechange = true,
        .set_onstatechange = true,
        .call_createScriptProcessor = false, // BaseAudioContextImpl.call_createScriptProcessor is a NotImplemented stub
        .call_createAnalyser = false, // BaseAudioContextImpl.call_createAnalyser is a NotImplemented stub
        .call_createDelay = false, // BaseAudioContextImpl.call_createDelay is a NotImplemented stub
        .call_createChannelMerger = false, // BaseAudioContextImpl.call_createChannelMerger is a NotImplemented stub
        .call_createOscillator = false, // BaseAudioContextImpl.call_createOscillator is a NotImplemented stub
        .call_createBiquadFilter = false, // BaseAudioContextImpl.call_createBiquadFilter is a NotImplemented stub
        .call_createIIRFilter = false, // BaseAudioContextImpl.call_createIIRFilter is a NotImplemented stub
        .call_createBufferSource = false, // BaseAudioContextImpl.call_createBufferSource is a NotImplemented stub
        .call_createChannelSplitter = false, // BaseAudioContextImpl.call_createChannelSplitter is a NotImplemented stub
        .call_createStereoPanner = false, // BaseAudioContextImpl.call_createStereoPanner is a NotImplemented stub
        .call_createConstantSource = false, // BaseAudioContextImpl.call_createConstantSource is a NotImplemented stub
        .call_createWaveShaper = false, // BaseAudioContextImpl.call_createWaveShaper is a NotImplemented stub
        .call_decodeAudioData = false, // BaseAudioContextImpl.call_decodeAudioData is a NotImplemented stub
        .call_createConvolver = false, // BaseAudioContextImpl.call_createConvolver is a NotImplemented stub
        .call_createGain = false, // BaseAudioContextImpl.call_createGain is a NotImplemented stub
        .call_createDynamicsCompressor = false, // BaseAudioContextImpl.call_createDynamicsCompressor is a NotImplemented stub
        .call_createPanner = false, // BaseAudioContextImpl.call_createPanner is a NotImplemented stub
        .call_createBuffer = false, // BaseAudioContextImpl.call_createBuffer is a NotImplemented stub
        .call_createPeriodicWave = false, // BaseAudioContextImpl.call_createPeriodicWave is a NotImplemented stub
    };
};
