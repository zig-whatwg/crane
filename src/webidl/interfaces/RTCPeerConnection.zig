//! Generated from: webrtc.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const RTCPeerConnectionImpl = @import("impls").RTCPeerConnection;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const EventTarget = @import("interfaces").EventTarget;
const RTCRtpTransceiver = @import("interfaces").RTCRtpTransceiver;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const RTCPeerConnectionErrorCallback = @import("callbacks").RTCPeerConnectionErrorCallback;
const RTCDataChannelInit = @import("dictionaries").RTCDataChannelInit;
const RTCRtpSender = @import("interfaces").RTCRtpSender;
const MediaStreamTrack = @import("interfaces").MediaStreamTrack;
const RTCIceGatheringState = @import("enums").RTCIceGatheringState;
const AlgorithmIdentifier = @import("typedefs").AlgorithmIdentifier;
const RTCIceCandidateInit = @import("dictionaries").RTCIceCandidateInit;
const RTCSignalingState = @import("enums").RTCSignalingState;
const RTCPeerConnectionState = @import("enums").RTCPeerConnectionState;
const MediaStreamTrackOrDOMString = @import("typedefs").MediaStreamTrackOrDOMString;
const RTCDataChannel = @import("interfaces").RTCDataChannel;
const RTCIdentityProviderOptions = @import("dictionaries").RTCIdentityProviderOptions;
const RTCCertificate = @import("interfaces").RTCCertificate;
const RTCRtpReceiver = @import("interfaces").RTCRtpReceiver;
const MediaStream = @import("interfaces").MediaStream;
const RTCSctpTransport = @import("interfaces").RTCSctpTransport;
const USVString = @import("typedefs").USVString;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const EventListener = @import("interfaces").EventListener;
const RTCIceConnectionState = @import("enums").RTCIceConnectionState;
const RTCSessionDescriptionCallback = @import("callbacks").RTCSessionDescriptionCallback;
const RTCLocalSessionDescriptionInit = @import("dictionaries").RTCLocalSessionDescriptionInit;
const EventHandler = @import("typedefs").EventHandler;
const VoidFunction = @import("callbacks").VoidFunction;
const RTCDiagnosticLoggingOptions = @import("dictionaries").RTCDiagnosticLoggingOptions;
const RTCSessionDescriptionInit = @import("dictionaries").RTCSessionDescriptionInit;
const RTCStatsReport = @import("interfaces").RTCStatsReport;
const RTCSessionDescription = @import("interfaces").RTCSessionDescription;
const RTCIdentityAssertion = @import("interfaces").RTCIdentityAssertion;
const Observable = @import("interfaces").Observable;
const Event = @import("interfaces").Event;
const RTCConfiguration = @import("dictionaries").RTCConfiguration;
const RTCOfferOptions = @import("dictionaries").RTCOfferOptions;
const RTCRtpTransceiverInit = @import("dictionaries").RTCRtpTransceiverInit;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const RTCAnswerOptions = @import("dictionaries").RTCAnswerOptions;
const DOMString = @import("typedefs").DOMString;

pub const RTCPeerConnection = struct {
    pub const Meta = struct {
        pub const name = "RTCPeerConnection";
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
        pub const properties = webidl.exposure.attributes("RTCPeerConnection", implemented, .{
            .{ "localDescription", "get_localDescription", null },
            .{ "currentLocalDescription", "get_currentLocalDescription", null },
            .{ "pendingLocalDescription", "get_pendingLocalDescription", null },
            .{ "remoteDescription", "get_remoteDescription", null },
            .{ "currentRemoteDescription", "get_currentRemoteDescription", null },
            .{ "pendingRemoteDescription", "get_pendingRemoteDescription", null },
            .{ "signalingState", "get_signalingState", null },
            .{ "iceGatheringState", "get_iceGatheringState", null },
            .{ "iceConnectionState", "get_iceConnectionState", null },
            .{ "connectionState", "get_connectionState", null },
            .{ "canTrickleIceCandidates", "get_canTrickleIceCandidates", null },
            .{ "onnegotiationneeded", "get_onnegotiationneeded", "set_onnegotiationneeded" },
            .{ "onicecandidate", "get_onicecandidate", "set_onicecandidate" },
            .{ "onicecandidateerror", "get_onicecandidateerror", "set_onicecandidateerror" },
            .{ "onsignalingstatechange", "get_onsignalingstatechange", "set_onsignalingstatechange" },
            .{ "oniceconnectionstatechange", "get_oniceconnectionstatechange", "set_oniceconnectionstatechange" },
            .{ "onicegatheringstatechange", "get_onicegatheringstatechange", "set_onicegatheringstatechange" },
            .{ "onconnectionstatechange", "get_onconnectionstatechange", "set_onconnectionstatechange" },
            .{ "peerIdentity", "get_peerIdentity", null },
            .{ "idpLoginUrl", "get_idpLoginUrl", null },
            .{ "idpErrorInfo", "get_idpErrorInfo", null },
            .{ "ontrack", "get_ontrack", "set_ontrack" },
            .{ "sctp", "get_sctp", null },
            .{ "ondatachannel", "get_ondatachannel", "set_ondatachannel" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "createOffer", "call_createOffer", 0 },
            .{ "createAnswer", "call_createAnswer", 0 },
            .{ "setLocalDescription", "call_setLocalDescription", 0 },
            .{ "setRemoteDescription", "call_setRemoteDescription", 1 },
            .{ "addIceCandidate", "call_addIceCandidate", 0 },
            .{ "restartIce", "call_restartIce", 0 },
            .{ "getConfiguration", "call_getConfiguration", 0 },
            .{ "setConfiguration", "call_setConfiguration", 0 },
            .{ "close", "call_close", 0 },
            .{ "setIdentityProvider", "call_setIdentityProvider", 1 },
            .{ "getIdentityAssertion", "call_getIdentityAssertion", 0 },
            .{ "getSenders", "call_getSenders", 0 },
            .{ "getReceivers", "call_getReceivers", 0 },
            .{ "getTransceivers", "call_getTransceivers", 0 },
            .{ "addTrack", "call_addTrack", 1 },
            .{ "removeTrack", "call_removeTrack", 1 },
            .{ "addTransceiver", "call_addTransceiver", 1 },
            .{ "createDataChannel", "call_createDataChannel", 1 },
            .{ "getStats", "call_getStats", 0 },
        });

        /// Static method binding hints for V8Interface (JS name, Zig function name, arity)
        pub const static_methods = webidl.exposure.operations(implemented, .{
            .{ "startDiagnosticLogging", "call_static_startDiagnosticLogging", 0 },
            .{ "stopDiagnosticLogging", "call_static_stopDiagnosticLogging", 0 },
            .{ "cancelDiagnosticLogging", "call_static_cancelDiagnosticLogging", 0 },
            .{ "generateCertificate", "call_static_generateCertificate", 1 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "createOffer",
            "createAnswer",
            "setLocalDescription",
            "setRemoteDescription",
            "addIceCandidate",
            "restartIce",
            "getConfiguration",
            "setConfiguration",
            "close",
            "startDiagnosticLogging",
            "stopDiagnosticLogging",
            "cancelDiagnosticLogging",
            "setIdentityProvider",
            "getIdentityAssertion",
            "generateCertificate",
            "getSenders",
            "getReceivers",
            "getTransceivers",
            "addTrack",
            "removeTrack",
            "addTransceiver",
            "createDataChannel",
            "getStats",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "addEventListener",
            "removeEventListener",
            "dispatchEvent",
            "when",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("RTCPeerConnection", implemented, .{
            .{ "localDescription", "get_localDescription", null },
            .{ "currentLocalDescription", "get_currentLocalDescription", null },
            .{ "pendingLocalDescription", "get_pendingLocalDescription", null },
            .{ "remoteDescription", "get_remoteDescription", null },
            .{ "currentRemoteDescription", "get_currentRemoteDescription", null },
            .{ "pendingRemoteDescription", "get_pendingRemoteDescription", null },
            .{ "signalingState", "get_signalingState", null },
            .{ "iceGatheringState", "get_iceGatheringState", null },
            .{ "iceConnectionState", "get_iceConnectionState", null },
            .{ "connectionState", "get_connectionState", null },
            .{ "canTrickleIceCandidates", "get_canTrickleIceCandidates", null },
            .{ "onnegotiationneeded", "get_onnegotiationneeded", "set_onnegotiationneeded" },
            .{ "onicecandidate", "get_onicecandidate", "set_onicecandidate" },
            .{ "onicecandidateerror", "get_onicecandidateerror", "set_onicecandidateerror" },
            .{ "onsignalingstatechange", "get_onsignalingstatechange", "set_onsignalingstatechange" },
            .{ "oniceconnectionstatechange", "get_oniceconnectionstatechange", "set_oniceconnectionstatechange" },
            .{ "onicegatheringstatechange", "get_onicegatheringstatechange", "set_onicegatheringstatechange" },
            .{ "onconnectionstatechange", "get_onconnectionstatechange", "set_onconnectionstatechange" },
            .{ "peerIdentity", "get_peerIdentity", null },
            .{ "idpLoginUrl", "get_idpLoginUrl", null },
            .{ "idpErrorInfo", "get_idpErrorInfo", null },
            .{ "ontrack", "get_ontrack", "set_ontrack" },
            .{ "sctp", "get_sctp", null },
            .{ "ondatachannel", "get_ondatachannel", "set_ondatachannel" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("RTCPeerConnection", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
        /// Member-level [Exposed] overrides; unlisted members inherit the interface.
        pub const exposed_static_members = .{
            .{ "startDiagnosticLogging", .{"Window"} },
            .{ "stopDiagnosticLogging", .{"Window"} },
            .{ "cancelDiagnosticLogging", .{"Window"} },
        };
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*RTCPeerConnectionImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_canTrickleIceCandidates = if (implemented.get_canTrickleIceCandidates) &get_canTrickleIceCandidates else null,
        .get_connectionState = if (implemented.get_connectionState) &get_connectionState else null,
        .get_currentLocalDescription = if (implemented.get_currentLocalDescription) &get_currentLocalDescription else null,
        .get_currentRemoteDescription = if (implemented.get_currentRemoteDescription) &get_currentRemoteDescription else null,
        .get_iceConnectionState = if (implemented.get_iceConnectionState) &get_iceConnectionState else null,
        .get_iceGatheringState = if (implemented.get_iceGatheringState) &get_iceGatheringState else null,
        .get_idpErrorInfo = if (implemented.get_idpErrorInfo) &get_idpErrorInfo else null,
        .get_idpLoginUrl = if (implemented.get_idpLoginUrl) &get_idpLoginUrl else null,
        .get_localDescription = if (implemented.get_localDescription) &get_localDescription else null,
        .get_onconnectionstatechange = if (implemented.get_onconnectionstatechange) &get_onconnectionstatechange else null,
        .get_ondatachannel = if (implemented.get_ondatachannel) &get_ondatachannel else null,
        .get_onicecandidate = if (implemented.get_onicecandidate) &get_onicecandidate else null,
        .get_onicecandidateerror = if (implemented.get_onicecandidateerror) &get_onicecandidateerror else null,
        .get_oniceconnectionstatechange = if (implemented.get_oniceconnectionstatechange) &get_oniceconnectionstatechange else null,
        .get_onicegatheringstatechange = if (implemented.get_onicegatheringstatechange) &get_onicegatheringstatechange else null,
        .get_onnegotiationneeded = if (implemented.get_onnegotiationneeded) &get_onnegotiationneeded else null,
        .get_onsignalingstatechange = if (implemented.get_onsignalingstatechange) &get_onsignalingstatechange else null,
        .get_ontrack = if (implemented.get_ontrack) &get_ontrack else null,
        .get_peerIdentity = if (implemented.get_peerIdentity) &get_peerIdentity else null,
        .get_pendingLocalDescription = if (implemented.get_pendingLocalDescription) &get_pendingLocalDescription else null,
        .get_pendingRemoteDescription = if (implemented.get_pendingRemoteDescription) &get_pendingRemoteDescription else null,
        .get_remoteDescription = if (implemented.get_remoteDescription) &get_remoteDescription else null,
        .get_sctp = if (implemented.get_sctp) &get_sctp else null,
        .get_signalingState = if (implemented.get_signalingState) &get_signalingState else null,

        .set_onconnectionstatechange = if (implemented.set_onconnectionstatechange) &set_onconnectionstatechange else null,
        .set_ondatachannel = if (implemented.set_ondatachannel) &set_ondatachannel else null,
        .set_onicecandidate = if (implemented.set_onicecandidate) &set_onicecandidate else null,
        .set_onicecandidateerror = if (implemented.set_onicecandidateerror) &set_onicecandidateerror else null,
        .set_oniceconnectionstatechange = if (implemented.set_oniceconnectionstatechange) &set_oniceconnectionstatechange else null,
        .set_onicegatheringstatechange = if (implemented.set_onicegatheringstatechange) &set_onicegatheringstatechange else null,
        .set_onnegotiationneeded = if (implemented.set_onnegotiationneeded) &set_onnegotiationneeded else null,
        .set_onsignalingstatechange = if (implemented.set_onsignalingstatechange) &set_onsignalingstatechange else null,
        .set_ontrack = if (implemented.set_ontrack) &set_ontrack else null,

        .call_addIceCandidate = if (implemented.call_addIceCandidate) &call_addIceCandidate else null,
        .call_addTrack = if (implemented.call_addTrack) &call_addTrack else null,
        .call_addTransceiver = if (implemented.call_addTransceiver) &call_addTransceiver else null,
        .call_close = if (implemented.call_close) &call_close else null,
        .call_createAnswer = if (implemented.call_createAnswer) &call_createAnswer else null,
        .call_createDataChannel = if (implemented.call_createDataChannel) &call_createDataChannel else null,
        .call_createOffer = if (implemented.call_createOffer) &call_createOffer else null,
        .call_getConfiguration = if (implemented.call_getConfiguration) &call_getConfiguration else null,
        .call_getIdentityAssertion = if (implemented.call_getIdentityAssertion) &call_getIdentityAssertion else null,
        .call_getReceivers = if (implemented.call_getReceivers) &call_getReceivers else null,
        .call_getSenders = if (implemented.call_getSenders) &call_getSenders else null,
        .call_getStats = if (implemented.call_getStats) &call_getStats else null,
        .call_getTransceivers = if (implemented.call_getTransceivers) &call_getTransceivers else null,
        .call_removeTrack = if (implemented.call_removeTrack) &call_removeTrack else null,
        .call_restartIce = if (implemented.call_restartIce) &call_restartIce else null,
        .call_setConfiguration = if (implemented.call_setConfiguration) &call_setConfiguration else null,
        .call_setIdentityProvider = if (implemented.call_setIdentityProvider) &call_setIdentityProvider else null,
        .call_setLocalDescription = if (implemented.call_setLocalDescription) &call_setLocalDescription else null,
        .call_setRemoteDescription = if (implemented.call_setRemoteDescription) &call_setRemoteDescription else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("RTCPeerConnection has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(RTCPeerConnectionImpl, "init") and @hasDecl(RTCPeerConnectionImpl, "initOwn")) @compileError("RTCPeerConnectionImpl defines both init and initOwn");
        if (comptime @hasDecl(RTCPeerConnectionImpl, "init")) return RTCPeerConnectionImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(RTCPeerConnectionImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try RTCPeerConnectionImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(RTCPeerConnectionImpl, "init")) return false;
        if (comptime @hasDecl(RTCPeerConnectionImpl, "construction_args")) {
            inline for (RTCPeerConnectionImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(RTCPeerConnectionImpl, "deinit") and @hasDecl(RTCPeerConnectionImpl, "deinitOwn")) @compileError("RTCPeerConnectionImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(RTCPeerConnectionImpl, "deinit")) return RTCPeerConnectionImpl.deinit(instance);
        if (comptime @hasDecl(RTCPeerConnectionImpl, "deinitOwn")) RTCPeerConnectionImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "RTCPeerConnection")) {
            if (comptime @hasDecl(impls.RTCPeerConnection, "installHooks")) impls.RTCPeerConnection.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 0;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, configuration: webidl.Opt(RTCConfiguration)) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("RTCPeerConnectionImpl declares no call_constructor: RTCPeerConnection's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(RTCPeerConnectionImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try RTCPeerConnectionImpl.call_constructor(instance, configuration);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try RTCPeerConnectionImpl.call_constructor(ctx, configuration);
        }
    }

    pub fn get_localDescription(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_localDescription) @compileError("RTCPeerConnectionImpl declares no get_localDescription: RTCPeerConnection.localDescription is not implemented");
        return try RTCPeerConnectionImpl.get_localDescription(instance);
    }

    pub fn get_currentLocalDescription(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_currentLocalDescription) @compileError("RTCPeerConnectionImpl declares no get_currentLocalDescription: RTCPeerConnection.currentLocalDescription is not implemented");
        return try RTCPeerConnectionImpl.get_currentLocalDescription(instance);
    }

    pub fn get_pendingLocalDescription(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_pendingLocalDescription) @compileError("RTCPeerConnectionImpl declares no get_pendingLocalDescription: RTCPeerConnection.pendingLocalDescription is not implemented");
        return try RTCPeerConnectionImpl.get_pendingLocalDescription(instance);
    }

    pub fn get_remoteDescription(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_remoteDescription) @compileError("RTCPeerConnectionImpl declares no get_remoteDescription: RTCPeerConnection.remoteDescription is not implemented");
        return try RTCPeerConnectionImpl.get_remoteDescription(instance);
    }

    pub fn get_currentRemoteDescription(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_currentRemoteDescription) @compileError("RTCPeerConnectionImpl declares no get_currentRemoteDescription: RTCPeerConnection.currentRemoteDescription is not implemented");
        return try RTCPeerConnectionImpl.get_currentRemoteDescription(instance);
    }

    pub fn get_pendingRemoteDescription(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_pendingRemoteDescription) @compileError("RTCPeerConnectionImpl declares no get_pendingRemoteDescription: RTCPeerConnection.pendingRemoteDescription is not implemented");
        return try RTCPeerConnectionImpl.get_pendingRemoteDescription(instance);
    }

    pub fn get_signalingState(instance: *runtime.Instance) anyerror!RTCSignalingState {
        if (comptime !implemented.get_signalingState) @compileError("RTCPeerConnectionImpl declares no get_signalingState: RTCPeerConnection.signalingState is not implemented");
        return try RTCPeerConnectionImpl.get_signalingState(instance);
    }

    pub fn get_iceGatheringState(instance: *runtime.Instance) anyerror!RTCIceGatheringState {
        if (comptime !implemented.get_iceGatheringState) @compileError("RTCPeerConnectionImpl declares no get_iceGatheringState: RTCPeerConnection.iceGatheringState is not implemented");
        return try RTCPeerConnectionImpl.get_iceGatheringState(instance);
    }

    pub fn get_iceConnectionState(instance: *runtime.Instance) anyerror!RTCIceConnectionState {
        if (comptime !implemented.get_iceConnectionState) @compileError("RTCPeerConnectionImpl declares no get_iceConnectionState: RTCPeerConnection.iceConnectionState is not implemented");
        return try RTCPeerConnectionImpl.get_iceConnectionState(instance);
    }

    pub fn get_connectionState(instance: *runtime.Instance) anyerror!RTCPeerConnectionState {
        if (comptime !implemented.get_connectionState) @compileError("RTCPeerConnectionImpl declares no get_connectionState: RTCPeerConnection.connectionState is not implemented");
        return try RTCPeerConnectionImpl.get_connectionState(instance);
    }

    pub fn get_canTrickleIceCandidates(instance: *runtime.Instance) anyerror!?bool {
        if (comptime !implemented.get_canTrickleIceCandidates) @compileError("RTCPeerConnectionImpl declares no get_canTrickleIceCandidates: RTCPeerConnection.canTrickleIceCandidates is not implemented");
        return try RTCPeerConnectionImpl.get_canTrickleIceCandidates(instance);
    }

    const event_handlers = @import("dom").event_handlers;

    pub fn get_onnegotiationneeded(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(RTCPeerConnectionImpl, "get_onnegotiationneeded")) @compileError("RTCPeerConnectionImpl.get_onnegotiationneeded was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onnegotiationneeded");
    }

    pub fn set_onnegotiationneeded(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(RTCPeerConnectionImpl, "set_onnegotiationneeded")) @compileError("RTCPeerConnectionImpl.set_onnegotiationneeded was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onnegotiationneeded", value);
    }

    pub fn get_onicecandidate(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(RTCPeerConnectionImpl, "get_onicecandidate")) @compileError("RTCPeerConnectionImpl.get_onicecandidate was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onicecandidate");
    }

    pub fn set_onicecandidate(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(RTCPeerConnectionImpl, "set_onicecandidate")) @compileError("RTCPeerConnectionImpl.set_onicecandidate was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onicecandidate", value);
    }

    pub fn get_onicecandidateerror(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(RTCPeerConnectionImpl, "get_onicecandidateerror")) @compileError("RTCPeerConnectionImpl.get_onicecandidateerror was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onicecandidateerror");
    }

    pub fn set_onicecandidateerror(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(RTCPeerConnectionImpl, "set_onicecandidateerror")) @compileError("RTCPeerConnectionImpl.set_onicecandidateerror was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onicecandidateerror", value);
    }

    pub fn get_onsignalingstatechange(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(RTCPeerConnectionImpl, "get_onsignalingstatechange")) @compileError("RTCPeerConnectionImpl.get_onsignalingstatechange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onsignalingstatechange");
    }

    pub fn set_onsignalingstatechange(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(RTCPeerConnectionImpl, "set_onsignalingstatechange")) @compileError("RTCPeerConnectionImpl.set_onsignalingstatechange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onsignalingstatechange", value);
    }

    pub fn get_oniceconnectionstatechange(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(RTCPeerConnectionImpl, "get_oniceconnectionstatechange")) @compileError("RTCPeerConnectionImpl.get_oniceconnectionstatechange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "oniceconnectionstatechange");
    }

    pub fn set_oniceconnectionstatechange(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(RTCPeerConnectionImpl, "set_oniceconnectionstatechange")) @compileError("RTCPeerConnectionImpl.set_oniceconnectionstatechange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "oniceconnectionstatechange", value);
    }

    pub fn get_onicegatheringstatechange(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(RTCPeerConnectionImpl, "get_onicegatheringstatechange")) @compileError("RTCPeerConnectionImpl.get_onicegatheringstatechange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onicegatheringstatechange");
    }

    pub fn set_onicegatheringstatechange(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(RTCPeerConnectionImpl, "set_onicegatheringstatechange")) @compileError("RTCPeerConnectionImpl.set_onicegatheringstatechange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onicegatheringstatechange", value);
    }

    pub fn get_onconnectionstatechange(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(RTCPeerConnectionImpl, "get_onconnectionstatechange")) @compileError("RTCPeerConnectionImpl.get_onconnectionstatechange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onconnectionstatechange");
    }

    pub fn set_onconnectionstatechange(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(RTCPeerConnectionImpl, "set_onconnectionstatechange")) @compileError("RTCPeerConnectionImpl.set_onconnectionstatechange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onconnectionstatechange", value);
    }

    pub fn get_peerIdentity(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_peerIdentity) @compileError("RTCPeerConnectionImpl declares no get_peerIdentity: RTCPeerConnection.peerIdentity is not implemented");
        return try RTCPeerConnectionImpl.get_peerIdentity(instance);
    }

    pub fn get_idpLoginUrl(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_idpLoginUrl) @compileError("RTCPeerConnectionImpl declares no get_idpLoginUrl: RTCPeerConnection.idpLoginUrl is not implemented");
        return try RTCPeerConnectionImpl.get_idpLoginUrl(instance);
    }

    pub fn get_idpErrorInfo(instance: *runtime.Instance) anyerror!?runtime.DOMString {
        if (comptime !implemented.get_idpErrorInfo) @compileError("RTCPeerConnectionImpl declares no get_idpErrorInfo: RTCPeerConnection.idpErrorInfo is not implemented");
        return try RTCPeerConnectionImpl.get_idpErrorInfo(instance);
    }

    pub fn get_ontrack(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(RTCPeerConnectionImpl, "get_ontrack")) @compileError("RTCPeerConnectionImpl.get_ontrack was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "ontrack");
    }

    pub fn set_ontrack(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(RTCPeerConnectionImpl, "set_ontrack")) @compileError("RTCPeerConnectionImpl.set_ontrack was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "ontrack", value);
    }

    pub fn get_sctp(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_sctp) @compileError("RTCPeerConnectionImpl declares no get_sctp: RTCPeerConnection.sctp is not implemented");
        return try RTCPeerConnectionImpl.get_sctp(instance);
    }

    pub fn get_ondatachannel(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(RTCPeerConnectionImpl, "get_ondatachannel")) @compileError("RTCPeerConnectionImpl.get_ondatachannel was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "ondatachannel");
    }

    pub fn set_ondatachannel(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(RTCPeerConnectionImpl, "set_ondatachannel")) @compileError("RTCPeerConnectionImpl.set_ondatachannel was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "ondatachannel", value);
    }

    pub fn call_getConfiguration(instance: *runtime.Instance) anyerror!RTCConfiguration {
        if (comptime !implemented.call_getConfiguration) @compileError("RTCPeerConnectionImpl declares no call_getConfiguration: RTCPeerConnection.getConfiguration is not implemented");
        return try RTCPeerConnectionImpl.call_getConfiguration(instance);
    }

    pub fn call_static_generateCertificate(instance: *runtime.Instance, keygenAlgorithm: AlgorithmIdentifier) anyerror!runtime.JSValue {
        if (comptime !implemented.call_static_generateCertificate) @compileError("RTCPeerConnectionImpl declares no call_static_generateCertificate: RTCPeerConnection.generateCertificate is not implemented");

        return try RTCPeerConnectionImpl.call_static_generateCertificate(instance, keygenAlgorithm);
    }

    /// Extended attributes: [Exposed=Window]
    pub fn call_static_stopDiagnosticLogging(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_static_stopDiagnosticLogging) @compileError("RTCPeerConnectionImpl declares no call_static_stopDiagnosticLogging: RTCPeerConnection.stopDiagnosticLogging is not implemented");
        return try RTCPeerConnectionImpl.call_static_stopDiagnosticLogging(instance);
    }

    pub fn call_getStats(instance: *runtime.Instance, selector: webidl.Opt(?*runtime.Instance)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getStats) @compileError("RTCPeerConnectionImpl declares no call_getStats: RTCPeerConnection.getStats is not implemented");

        return try RTCPeerConnectionImpl.call_getStats(instance, selector);
    }

    pub fn call_addTrack(instance: *runtime.Instance, track: *runtime.Instance, streams: []const *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_addTrack) @compileError("RTCPeerConnectionImpl declares no call_addTrack: RTCPeerConnection.addTrack is not implemented");

        return try RTCPeerConnectionImpl.call_addTrack(instance, track, streams);
    }

    pub fn call_setRemoteDescription(instance: *runtime.Instance, description: RTCSessionDescriptionInit) anyerror!runtime.JSValue {
        if (comptime !implemented.call_setRemoteDescription) @compileError("RTCPeerConnectionImpl declares no call_setRemoteDescription: RTCPeerConnection.setRemoteDescription is not implemented");

        return try RTCPeerConnectionImpl.call_setRemoteDescription(instance, description);
    }

    pub fn call_addIceCandidate(instance: *runtime.Instance, candidate: webidl.Opt(RTCIceCandidateInit)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_addIceCandidate) @compileError("RTCPeerConnectionImpl declares no call_addIceCandidate: RTCPeerConnection.addIceCandidate is not implemented");

        return try RTCPeerConnectionImpl.call_addIceCandidate(instance, candidate);
    }

    pub fn call_setConfiguration(instance: *runtime.Instance, configuration: webidl.Opt(RTCConfiguration)) anyerror!void {
        if (comptime !implemented.call_setConfiguration) @compileError("RTCPeerConnectionImpl declares no call_setConfiguration: RTCPeerConnection.setConfiguration is not implemented");

        return try RTCPeerConnectionImpl.call_setConfiguration(instance, configuration);
    }

    /// Extended attributes: [Exposed=Window]
    pub fn call_static_startDiagnosticLogging(instance: *runtime.Instance, options: webidl.Opt(RTCDiagnosticLoggingOptions)) anyerror!runtime.DOMString {
        if (comptime !implemented.call_static_startDiagnosticLogging) @compileError("RTCPeerConnectionImpl declares no call_static_startDiagnosticLogging: RTCPeerConnection.startDiagnosticLogging is not implemented");

        return try RTCPeerConnectionImpl.call_static_startDiagnosticLogging(instance, options);
    }

    pub fn call_setIdentityProvider(instance: *runtime.Instance, provider: runtime.DOMString, options: webidl.Opt(RTCIdentityProviderOptions)) anyerror!void {
        if (comptime !implemented.call_setIdentityProvider) @compileError("RTCPeerConnectionImpl declares no call_setIdentityProvider: RTCPeerConnection.setIdentityProvider is not implemented");

        return try RTCPeerConnectionImpl.call_setIdentityProvider(instance, provider, options);
    }

    pub fn call_createAnswer(instance: *runtime.Instance, options: webidl.Opt(RTCAnswerOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_createAnswer) @compileError("RTCPeerConnectionImpl declares no call_createAnswer: RTCPeerConnection.createAnswer is not implemented");

        return try RTCPeerConnectionImpl.call_createAnswer(instance, options);
    }

    pub fn call_getIdentityAssertion(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getIdentityAssertion) @compileError("RTCPeerConnectionImpl declares no call_getIdentityAssertion: RTCPeerConnection.getIdentityAssertion is not implemented");
        return try RTCPeerConnectionImpl.call_getIdentityAssertion(instance);
    }

    pub fn call_createDataChannel(instance: *runtime.Instance, label: runtime.USVString, dataChannelDict: webidl.Opt(RTCDataChannelInit)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_createDataChannel) @compileError("RTCPeerConnectionImpl declares no call_createDataChannel: RTCPeerConnection.createDataChannel is not implemented");

        return try RTCPeerConnectionImpl.call_createDataChannel(instance, label, dataChannelDict);
    }

    /// Extended attributes: [Exposed=Window]
    pub fn call_static_cancelDiagnosticLogging(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_static_cancelDiagnosticLogging) @compileError("RTCPeerConnectionImpl declares no call_static_cancelDiagnosticLogging: RTCPeerConnection.cancelDiagnosticLogging is not implemented");
        return try RTCPeerConnectionImpl.call_static_cancelDiagnosticLogging(instance);
    }

    pub fn call_createOffer(instance: *runtime.Instance, options: webidl.Opt(RTCOfferOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_createOffer) @compileError("RTCPeerConnectionImpl declares no call_createOffer: RTCPeerConnection.createOffer is not implemented");

        return try RTCPeerConnectionImpl.call_createOffer(instance, options);
    }

    pub fn call_getReceivers(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getReceivers) @compileError("RTCPeerConnectionImpl declares no call_getReceivers: RTCPeerConnection.getReceivers is not implemented");
        return try RTCPeerConnectionImpl.call_getReceivers(instance);
    }

    pub fn call_restartIce(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_restartIce) @compileError("RTCPeerConnectionImpl declares no call_restartIce: RTCPeerConnection.restartIce is not implemented");
        return try RTCPeerConnectionImpl.call_restartIce(instance);
    }

    pub fn call_getTransceivers(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getTransceivers) @compileError("RTCPeerConnectionImpl declares no call_getTransceivers: RTCPeerConnection.getTransceivers is not implemented");
        return try RTCPeerConnectionImpl.call_getTransceivers(instance);
    }

    pub fn call_removeTrack(instance: *runtime.Instance, sender: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_removeTrack) @compileError("RTCPeerConnectionImpl declares no call_removeTrack: RTCPeerConnection.removeTrack is not implemented");

        return try RTCPeerConnectionImpl.call_removeTrack(instance, sender);
    }

    pub fn call_close(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_close) @compileError("RTCPeerConnectionImpl declares no call_close: RTCPeerConnection.close is not implemented");
        return try RTCPeerConnectionImpl.call_close(instance);
    }

    pub fn call_setLocalDescription(instance: *runtime.Instance, description: webidl.Opt(RTCLocalSessionDescriptionInit)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_setLocalDescription) @compileError("RTCPeerConnectionImpl declares no call_setLocalDescription: RTCPeerConnection.setLocalDescription is not implemented");

        return try RTCPeerConnectionImpl.call_setLocalDescription(instance, description);
    }

    pub fn call_getSenders(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getSenders) @compileError("RTCPeerConnectionImpl declares no call_getSenders: RTCPeerConnection.getSenders is not implemented");
        return try RTCPeerConnectionImpl.call_getSenders(instance);
    }

    pub fn call_addTransceiver(instance: *runtime.Instance, trackOrKind: MediaStreamTrackOrDOMString, init_data: webidl.Opt(RTCRtpTransceiverInit)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_addTransceiver) @compileError("RTCPeerConnectionImpl declares no call_addTransceiver: RTCPeerConnection.addTransceiver is not implemented");

        return try RTCPeerConnectionImpl.call_addTransceiver(instance, trackOrKind, init_data);
    }

    pub fn call_setRemoteDescription__1(instance: *runtime.Instance, description: RTCSessionDescriptionInit, successCallback: VoidFunction, failureCallback: RTCPeerConnectionErrorCallback) anyerror!runtime.JSValue {
        if (comptime @hasDecl(RTCPeerConnectionImpl, "call_setRemoteDescription__1")) {
            return try RTCPeerConnectionImpl.call_setRemoteDescription__1(instance, description, successCallback, failureCallback);
        } else {
            return error.NotImplemented;
        }
    }

    pub fn call_addIceCandidate__1(instance: *runtime.Instance, candidate: RTCIceCandidateInit, successCallback: VoidFunction, failureCallback: RTCPeerConnectionErrorCallback) anyerror!runtime.JSValue {
        if (comptime @hasDecl(RTCPeerConnectionImpl, "call_addIceCandidate__1")) {
            return try RTCPeerConnectionImpl.call_addIceCandidate__1(instance, candidate, successCallback, failureCallback);
        } else {
            return error.NotImplemented;
        }
    }

    pub fn call_createAnswer__1(instance: *runtime.Instance, successCallback: RTCSessionDescriptionCallback, failureCallback: RTCPeerConnectionErrorCallback) anyerror!runtime.JSValue {
        if (comptime @hasDecl(RTCPeerConnectionImpl, "call_createAnswer__1")) {
            return try RTCPeerConnectionImpl.call_createAnswer__1(instance, successCallback, failureCallback);
        } else {
            return error.NotImplemented;
        }
    }

    pub fn call_createOffer__1(instance: *runtime.Instance, successCallback: RTCSessionDescriptionCallback, failureCallback: RTCPeerConnectionErrorCallback, options: webidl.Opt(RTCOfferOptions)) anyerror!runtime.JSValue {
        if (comptime @hasDecl(RTCPeerConnectionImpl, "call_createOffer__1")) {
            return try RTCPeerConnectionImpl.call_createOffer__1(instance, successCallback, failureCallback, options);
        } else {
            return error.NotImplemented;
        }
    }

    pub fn call_setLocalDescription__1(instance: *runtime.Instance, description: RTCLocalSessionDescriptionInit, successCallback: VoidFunction, failureCallback: RTCPeerConnectionErrorCallback) anyerror!runtime.JSValue {
        if (comptime @hasDecl(RTCPeerConnectionImpl, "call_setLocalDescription__1")) {
            return try RTCPeerConnectionImpl.call_setLocalDescription__1(instance, description, successCallback, failureCallback);
        } else {
            return error.NotImplemented;
        }
    }

    /// WebIDL overload sets: every overload of each overloaded operation,
    /// in IDL order, for the overload resolution algorithm
    /// (webidl.overload_resolution). The binding is installed for the first
    /// overload and forwards to the one the arguments select.
    pub const overloads = .{
        .{ "setRemoteDescription", &[_]webidl.overload_resolution.Overload{
            .{ .function = "call_setRemoteDescription", .args = &.{.{ .kinds = &.{.dictionary} }} },
            .{ .function = "call_setRemoteDescription__1", .implemented = @hasDecl(RTCPeerConnectionImpl, "call_setRemoteDescription__1"), .args = &.{ .{ .kinds = &.{.dictionary} }, .{ .kinds = &.{.callback_function} }, .{ .kinds = &.{.callback_function} } } },
        } },
        .{ "addIceCandidate", &[_]webidl.overload_resolution.Overload{
            .{ .function = "call_addIceCandidate", .args = &.{.{ .kinds = &.{.dictionary}, .optionality = .optional }} },
            .{ .function = "call_addIceCandidate__1", .implemented = @hasDecl(RTCPeerConnectionImpl, "call_addIceCandidate__1"), .args = &.{ .{ .kinds = &.{.dictionary} }, .{ .kinds = &.{.callback_function} }, .{ .kinds = &.{.callback_function} } } },
        } },
        .{ "createAnswer", &[_]webidl.overload_resolution.Overload{
            .{ .function = "call_createAnswer", .args = &.{.{ .kinds = &.{.dictionary}, .optionality = .optional }} },
            .{ .function = "call_createAnswer__1", .implemented = @hasDecl(RTCPeerConnectionImpl, "call_createAnswer__1"), .args = &.{ .{ .kinds = &.{.callback_function} }, .{ .kinds = &.{.callback_function} } } },
        } },
        .{ "createOffer", &[_]webidl.overload_resolution.Overload{
            .{ .function = "call_createOffer", .args = &.{.{ .kinds = &.{.dictionary}, .optionality = .optional }} },
            .{ .function = "call_createOffer__1", .implemented = @hasDecl(RTCPeerConnectionImpl, "call_createOffer__1"), .args = &.{ .{ .kinds = &.{.callback_function} }, .{ .kinds = &.{.callback_function} }, .{ .kinds = &.{.dictionary}, .optionality = .optional } } },
        } },
        .{ "setLocalDescription", &[_]webidl.overload_resolution.Overload{
            .{ .function = "call_setLocalDescription", .args = &.{.{ .kinds = &.{.dictionary}, .optionality = .optional }} },
            .{ .function = "call_setLocalDescription__1", .implemented = @hasDecl(RTCPeerConnectionImpl, "call_setLocalDescription__1"), .args = &.{ .{ .kinds = &.{.dictionary} }, .{ .kinds = &.{.callback_function} }, .{ .kinds = &.{.callback_function} } } },
        } },
    };

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{ "set_onnegotiationneeded", "set_onicecandidate", "set_onicecandidateerror", "set_onsignalingstatechange", "set_oniceconnectionstatechange", "set_onicegatheringstatechange", "set_onconnectionstatechange", "set_ontrack", "set_ondatachannel" };

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "call_getStats", 0, "MediaStreamTrack" },
        .{ "call_addTrack", 0, "MediaStreamTrack" },
        .{ "call_addTrack", 1, "MediaStream" },
        .{ "call_removeTrack", 0, "RTCRtpSender" },
    };

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    /// So does a promise-typed attribute's getter.
    pub const promise_returning = .{
        "get_peerIdentity",
        "call_static_generateCertificate",
        "call_getStats",
        "call_setRemoteDescription",
        "call_setRemoteDescription__1",
        "call_addIceCandidate",
        "call_addIceCandidate__1",
        "call_createAnswer",
        "call_createAnswer__1",
        "call_getIdentityAssertion",
        "call_createOffer",
        "call_createOffer__1",
        "call_setLocalDescription",
        "call_setLocalDescription__1",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_localDescription = @hasDecl(RTCPeerConnectionImpl, "get_localDescription"),
        .get_currentLocalDescription = @hasDecl(RTCPeerConnectionImpl, "get_currentLocalDescription"),
        .get_pendingLocalDescription = @hasDecl(RTCPeerConnectionImpl, "get_pendingLocalDescription"),
        .get_remoteDescription = @hasDecl(RTCPeerConnectionImpl, "get_remoteDescription"),
        .get_currentRemoteDescription = @hasDecl(RTCPeerConnectionImpl, "get_currentRemoteDescription"),
        .get_pendingRemoteDescription = @hasDecl(RTCPeerConnectionImpl, "get_pendingRemoteDescription"),
        .get_signalingState = @hasDecl(RTCPeerConnectionImpl, "get_signalingState"),
        .get_iceGatheringState = @hasDecl(RTCPeerConnectionImpl, "get_iceGatheringState"),
        .get_iceConnectionState = @hasDecl(RTCPeerConnectionImpl, "get_iceConnectionState"),
        .get_connectionState = @hasDecl(RTCPeerConnectionImpl, "get_connectionState"),
        .get_canTrickleIceCandidates = @hasDecl(RTCPeerConnectionImpl, "get_canTrickleIceCandidates"),
        .get_onnegotiationneeded = true,
        .set_onnegotiationneeded = true,
        .get_onicecandidate = true,
        .set_onicecandidate = true,
        .get_onicecandidateerror = true,
        .set_onicecandidateerror = true,
        .get_onsignalingstatechange = true,
        .set_onsignalingstatechange = true,
        .get_oniceconnectionstatechange = true,
        .set_oniceconnectionstatechange = true,
        .get_onicegatheringstatechange = true,
        .set_onicegatheringstatechange = true,
        .get_onconnectionstatechange = true,
        .set_onconnectionstatechange = true,
        .get_peerIdentity = false, // RTCPeerConnectionImpl.get_peerIdentity is a NotImplemented stub
        .get_idpLoginUrl = @hasDecl(RTCPeerConnectionImpl, "get_idpLoginUrl"),
        .get_idpErrorInfo = @hasDecl(RTCPeerConnectionImpl, "get_idpErrorInfo"),
        .get_ontrack = true,
        .set_ontrack = true,
        .get_sctp = @hasDecl(RTCPeerConnectionImpl, "get_sctp"),
        .get_ondatachannel = true,
        .set_ondatachannel = true,
        .call_getConfiguration = false, // RTCPeerConnectionImpl.call_getConfiguration is a NotImplemented stub
        .call_static_generateCertificate = false, // RTCPeerConnectionImpl.call_static_generateCertificate is a NotImplemented stub
        .call_static_stopDiagnosticLogging = false, // RTCPeerConnectionImpl.call_static_stopDiagnosticLogging is a NotImplemented stub
        .call_getStats = false, // RTCPeerConnectionImpl.call_getStats is a NotImplemented stub
        .call_addTrack = false, // RTCPeerConnectionImpl.call_addTrack is a NotImplemented stub
        .call_setRemoteDescription = webidl.exposure.overloadSet("RTCPeerConnection", "setRemoteDescription", .{ false, @hasDecl(RTCPeerConnectionImpl, "call_setRemoteDescription__1") }),
        .call_addIceCandidate = webidl.exposure.overloadSet("RTCPeerConnection", "addIceCandidate", .{ @hasDecl(RTCPeerConnectionImpl, "call_addIceCandidate"), @hasDecl(RTCPeerConnectionImpl, "call_addIceCandidate__1") }),
        .call_setConfiguration = false, // RTCPeerConnectionImpl.call_setConfiguration is a NotImplemented stub
        .call_static_startDiagnosticLogging = false, // RTCPeerConnectionImpl.call_static_startDiagnosticLogging is a NotImplemented stub
        .call_setIdentityProvider = false, // RTCPeerConnectionImpl.call_setIdentityProvider is a NotImplemented stub
        .call_createAnswer = webidl.exposure.overloadSet("RTCPeerConnection", "createAnswer", .{ false, @hasDecl(RTCPeerConnectionImpl, "call_createAnswer__1") }),
        .call_getIdentityAssertion = false, // RTCPeerConnectionImpl.call_getIdentityAssertion is a NotImplemented stub
        .call_createDataChannel = false, // RTCPeerConnectionImpl.call_createDataChannel is a NotImplemented stub
        .call_static_cancelDiagnosticLogging = false, // RTCPeerConnectionImpl.call_static_cancelDiagnosticLogging is a NotImplemented stub
        .call_createOffer = webidl.exposure.overloadSet("RTCPeerConnection", "createOffer", .{ false, @hasDecl(RTCPeerConnectionImpl, "call_createOffer__1") }),
        .call_getReceivers = false, // RTCPeerConnectionImpl.call_getReceivers is a NotImplemented stub
        .call_restartIce = false, // RTCPeerConnectionImpl.call_restartIce is a NotImplemented stub
        .call_getTransceivers = false, // RTCPeerConnectionImpl.call_getTransceivers is a NotImplemented stub
        .call_removeTrack = false, // RTCPeerConnectionImpl.call_removeTrack is a NotImplemented stub
        .call_close = @hasDecl(RTCPeerConnectionImpl, "call_close"),
        .call_setLocalDescription = webidl.exposure.overloadSet("RTCPeerConnection", "setLocalDescription", .{ false, @hasDecl(RTCPeerConnectionImpl, "call_setLocalDescription__1") }),
        .call_getSenders = false, // RTCPeerConnectionImpl.call_getSenders is a NotImplemented stub
        .call_addTransceiver = false, // RTCPeerConnectionImpl.call_addTransceiver is a NotImplemented stub
        .call_constructor = @hasDecl(RTCPeerConnectionImpl, "call_constructor"),
    };
};
