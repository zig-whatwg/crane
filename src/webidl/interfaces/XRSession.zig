//! Generated from: webxr.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const XRSessionImpl = @import("impls").XRSession;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const EventTarget = @import("interfaces").EventTarget;
const XRTransientInputHitTestSource = @import("interfaces").XRTransientInputHitTestSource;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const XRHitTestSource = @import("interfaces").XRHitTestSource;
const XRDepthDataFormat = @import("enums").XRDepthDataFormat;
const XRDOMOverlayState = @import("dictionaries").XRDOMOverlayState;
const XRFrameRequestCallback = @import("callbacks").XRFrameRequestCallback;
const XRRenderStateInit = @import("dictionaries").XRRenderStateInit;
const XRDepthUsage = @import("enums").XRDepthUsage;
const XREnvironmentBlendMode = @import("enums").XREnvironmentBlendMode;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const XRVisibilityState = @import("enums").XRVisibilityState;
const XRInputSourceArray = @import("interfaces").XRInputSourceArray;
const XRAnchor = @import("interfaces").XRAnchor;
const EventListener = @import("interfaces").EventListener;
const EventHandler = @import("typedefs").EventHandler;
const XRHitTestOptionsInit = @import("dictionaries").XRHitTestOptionsInit;
const XRReferenceSpaceType = @import("enums").XRReferenceSpaceType;
const XRTransientInputHitTestOptionsInit = @import("dictionaries").XRTransientInputHitTestOptionsInit;
const XRReferenceSpace = @import("interfaces").XRReferenceSpace;
const XRLightProbeInit = @import("dictionaries").XRLightProbeInit;
const Observable = @import("interfaces").Observable;
const Event = @import("interfaces").Event;
const XRDepthType = @import("enums").XRDepthType;
const XRRenderState = @import("interfaces").XRRenderState;
const XRReflectionFormat = @import("enums").XRReflectionFormat;
const XRLightProbe = @import("interfaces").XRLightProbe;
const XRInteractionMode = @import("enums").XRInteractionMode;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const DOMString = @import("typedefs").DOMString;

pub const XRSession = struct {
    pub const Meta = struct {
        pub const name = "XRSession";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = EventTarget.State;
        pub const ParentInterface = EventTarget;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "SecureContext" },
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("XRSession", implemented, .{
            .{ "visibilityState", "get_visibilityState", null },
            .{ "frameRate", "get_frameRate", null },
            .{ "supportedFrameRates", "get_supportedFrameRates", null },
            .{ "renderState", "get_renderState", null },
            .{ "inputSources", "get_inputSources", null },
            .{ "trackedSources", "get_trackedSources", null },
            .{ "enabledFeatures", "get_enabledFeatures", null },
            .{ "isSystemKeyboardSupported", "get_isSystemKeyboardSupported", null },
            .{ "onend", "get_onend", "set_onend" },
            .{ "oninputsourceschange", "get_oninputsourceschange", "set_oninputsourceschange" },
            .{ "onselect", "get_onselect", "set_onselect" },
            .{ "onselectstart", "get_onselectstart", "set_onselectstart" },
            .{ "onselectend", "get_onselectend", "set_onselectend" },
            .{ "onsqueeze", "get_onsqueeze", "set_onsqueeze" },
            .{ "onsqueezestart", "get_onsqueezestart", "set_onsqueezestart" },
            .{ "onsqueezeend", "get_onsqueezeend", "set_onsqueezeend" },
            .{ "onvisibilitychange", "get_onvisibilitychange", "set_onvisibilitychange" },
            .{ "onframeratechange", "get_onframeratechange", "set_onframeratechange" },
            .{ "persistentAnchors", "get_persistentAnchors", null },
            .{ "environmentBlendMode", "get_environmentBlendMode", null },
            .{ "interactionMode", "get_interactionMode", null },
            .{ "depthUsage", "get_depthUsage", null },
            .{ "depthDataFormat", "get_depthDataFormat", null },
            .{ "depthType", "get_depthType", null },
            .{ "depthActive", "get_depthActive", null },
            .{ "domOverlayState", "get_domOverlayState", null },
            .{ "preferredReflectionFormat", "get_preferredReflectionFormat", null },
            .{ "maxRenderLayers", "get_maxRenderLayers", null },
        });

        /// [SameObject] attributes whose child the owner keeps (in its State, its rare
        /// data or its impl): the binding ties the child's wrapper to the owner's.
        pub const same_object_attributes = .{
            "renderState",
            "inputSources",
            "trackedSources",
        };

        /// FrozenArray<T> attributes: their getters return the array as a JSValue, and
        /// the binding gives each isolated world a frozen array of its own.
        pub const frozen_array_attributes = .{
            "enabledFeatures",
            "persistentAnchors",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "updateRenderState", "call_updateRenderState", 0 },
            .{ "updateTargetFrameRate", "call_updateTargetFrameRate", 1 },
            .{ "requestReferenceSpace", "call_requestReferenceSpace", 1 },
            .{ "requestAnimationFrame", "call_requestAnimationFrame", 1 },
            .{ "cancelAnimationFrame", "call_cancelAnimationFrame", 1 },
            .{ "end", "call_end", 0 },
            .{ "restorePersistentAnchor", "call_restorePersistentAnchor", 1 },
            .{ "deletePersistentAnchor", "call_deletePersistentAnchor", 1 },
            .{ "pauseDepthSensing", "call_pauseDepthSensing", 0 },
            .{ "resumeDepthSensing", "call_resumeDepthSensing", 0 },
            .{ "requestHitTestSource", "call_requestHitTestSource", 1 },
            .{ "requestHitTestSourceForTransientInput", "call_requestHitTestSourceForTransientInput", 1 },
            .{ "requestLightProbe", "call_requestLightProbe", 0 },
            .{ "initiateRoomCapture", "call_initiateRoomCapture", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "updateRenderState",
            "updateTargetFrameRate",
            "requestReferenceSpace",
            "requestAnimationFrame",
            "cancelAnimationFrame",
            "end",
            "restorePersistentAnchor",
            "deletePersistentAnchor",
            "pauseDepthSensing",
            "resumeDepthSensing",
            "requestHitTestSource",
            "requestHitTestSourceForTransientInput",
            "requestLightProbe",
            "initiateRoomCapture",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "addEventListener",
            "removeEventListener",
            "dispatchEvent",
            "when",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("XRSession", implemented, .{
            .{ "visibilityState", "get_visibilityState", null },
            .{ "frameRate", "get_frameRate", null },
            .{ "supportedFrameRates", "get_supportedFrameRates", null },
            .{ "renderState", "get_renderState", null },
            .{ "inputSources", "get_inputSources", null },
            .{ "trackedSources", "get_trackedSources", null },
            .{ "enabledFeatures", "get_enabledFeatures", null },
            .{ "isSystemKeyboardSupported", "get_isSystemKeyboardSupported", null },
            .{ "onend", "get_onend", "set_onend" },
            .{ "oninputsourceschange", "get_oninputsourceschange", "set_oninputsourceschange" },
            .{ "onselect", "get_onselect", "set_onselect" },
            .{ "onselectstart", "get_onselectstart", "set_onselectstart" },
            .{ "onselectend", "get_onselectend", "set_onselectend" },
            .{ "onsqueeze", "get_onsqueeze", "set_onsqueeze" },
            .{ "onsqueezestart", "get_onsqueezestart", "set_onsqueezestart" },
            .{ "onsqueezeend", "get_onsqueezeend", "set_onsqueezeend" },
            .{ "onvisibilitychange", "get_onvisibilitychange", "set_onvisibilitychange" },
            .{ "onframeratechange", "get_onframeratechange", "set_onframeratechange" },
            .{ "persistentAnchors", "get_persistentAnchors", null },
            .{ "environmentBlendMode", "get_environmentBlendMode", null },
            .{ "interactionMode", "get_interactionMode", null },
            .{ "depthUsage", "get_depthUsage", null },
            .{ "depthDataFormat", "get_depthDataFormat", null },
            .{ "depthType", "get_depthType", null },
            .{ "depthActive", "get_depthActive", null },
            .{ "domOverlayState", "get_domOverlayState", null },
            .{ "preferredReflectionFormat", "get_preferredReflectionFormat", null },
            .{ "maxRenderLayers", "get_maxRenderLayers", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("XRSession", implemented, .{});

        pub const has_constructor = false;

        /// [SecureContext] members - their own, their partial interface's or
        /// their mixin's: hidden in a realm that is not a secure context
        /// (WebIDL 3.3.13).
        pub const secure_context_members = .{
            "maxRenderLayers",
        };
        /// Member-level [Exposed] overrides; unlisted members inherit the interface.
        pub const exposed_members = .{
            .{ "maxRenderLayers", .{"Window"} },
        };
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            cached_renderState: ?*runtime.Instance = null,
            cached_inputSources: ?*runtime.Instance = null,
            cached_trackedSources: ?*runtime.Instance = null,
            _internal: ?*XRSessionImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_depthActive = if (implemented.get_depthActive) &get_depthActive else null,
        .get_depthDataFormat = if (implemented.get_depthDataFormat) &get_depthDataFormat else null,
        .get_depthType = if (implemented.get_depthType) &get_depthType else null,
        .get_depthUsage = if (implemented.get_depthUsage) &get_depthUsage else null,
        .get_domOverlayState = if (implemented.get_domOverlayState) &get_domOverlayState else null,
        .get_enabledFeatures = if (implemented.get_enabledFeatures) &get_enabledFeatures else null,
        .get_environmentBlendMode = if (implemented.get_environmentBlendMode) &get_environmentBlendMode else null,
        .get_frameRate = if (implemented.get_frameRate) &get_frameRate else null,
        .get_inputSources = if (implemented.get_inputSources) &get_inputSources else null,
        .get_interactionMode = if (implemented.get_interactionMode) &get_interactionMode else null,
        .get_isSystemKeyboardSupported = if (implemented.get_isSystemKeyboardSupported) &get_isSystemKeyboardSupported else null,
        .get_maxRenderLayers = if (implemented.get_maxRenderLayers) &get_maxRenderLayers else null,
        .get_onend = if (implemented.get_onend) &get_onend else null,
        .get_onframeratechange = if (implemented.get_onframeratechange) &get_onframeratechange else null,
        .get_oninputsourceschange = if (implemented.get_oninputsourceschange) &get_oninputsourceschange else null,
        .get_onselect = if (implemented.get_onselect) &get_onselect else null,
        .get_onselectend = if (implemented.get_onselectend) &get_onselectend else null,
        .get_onselectstart = if (implemented.get_onselectstart) &get_onselectstart else null,
        .get_onsqueeze = if (implemented.get_onsqueeze) &get_onsqueeze else null,
        .get_onsqueezeend = if (implemented.get_onsqueezeend) &get_onsqueezeend else null,
        .get_onsqueezestart = if (implemented.get_onsqueezestart) &get_onsqueezestart else null,
        .get_onvisibilitychange = if (implemented.get_onvisibilitychange) &get_onvisibilitychange else null,
        .get_persistentAnchors = if (implemented.get_persistentAnchors) &get_persistentAnchors else null,
        .get_preferredReflectionFormat = if (implemented.get_preferredReflectionFormat) &get_preferredReflectionFormat else null,
        .get_renderState = if (implemented.get_renderState) &get_renderState else null,
        .get_supportedFrameRates = if (implemented.get_supportedFrameRates) &get_supportedFrameRates else null,
        .get_trackedSources = if (implemented.get_trackedSources) &get_trackedSources else null,
        .get_visibilityState = if (implemented.get_visibilityState) &get_visibilityState else null,

        .set_onend = if (implemented.set_onend) &set_onend else null,
        .set_onframeratechange = if (implemented.set_onframeratechange) &set_onframeratechange else null,
        .set_oninputsourceschange = if (implemented.set_oninputsourceschange) &set_oninputsourceschange else null,
        .set_onselect = if (implemented.set_onselect) &set_onselect else null,
        .set_onselectend = if (implemented.set_onselectend) &set_onselectend else null,
        .set_onselectstart = if (implemented.set_onselectstart) &set_onselectstart else null,
        .set_onsqueeze = if (implemented.set_onsqueeze) &set_onsqueeze else null,
        .set_onsqueezeend = if (implemented.set_onsqueezeend) &set_onsqueezeend else null,
        .set_onsqueezestart = if (implemented.set_onsqueezestart) &set_onsqueezestart else null,
        .set_onvisibilitychange = if (implemented.set_onvisibilitychange) &set_onvisibilitychange else null,

        .call_cancelAnimationFrame = if (implemented.call_cancelAnimationFrame) &call_cancelAnimationFrame else null,
        .call_deletePersistentAnchor = if (implemented.call_deletePersistentAnchor) &call_deletePersistentAnchor else null,
        .call_end = if (implemented.call_end) &call_end else null,
        .call_initiateRoomCapture = if (implemented.call_initiateRoomCapture) &call_initiateRoomCapture else null,
        .call_pauseDepthSensing = if (implemented.call_pauseDepthSensing) &call_pauseDepthSensing else null,
        .call_requestAnimationFrame = if (implemented.call_requestAnimationFrame) &call_requestAnimationFrame else null,
        .call_requestHitTestSource = if (implemented.call_requestHitTestSource) &call_requestHitTestSource else null,
        .call_requestHitTestSourceForTransientInput = if (implemented.call_requestHitTestSourceForTransientInput) &call_requestHitTestSourceForTransientInput else null,
        .call_requestLightProbe = if (implemented.call_requestLightProbe) &call_requestLightProbe else null,
        .call_requestReferenceSpace = if (implemented.call_requestReferenceSpace) &call_requestReferenceSpace else null,
        .call_restorePersistentAnchor = if (implemented.call_restorePersistentAnchor) &call_restorePersistentAnchor else null,
        .call_resumeDepthSensing = if (implemented.call_resumeDepthSensing) &call_resumeDepthSensing else null,
        .call_updateRenderState = if (implemented.call_updateRenderState) &call_updateRenderState else null,
        .call_updateTargetFrameRate = if (implemented.call_updateTargetFrameRate) &call_updateTargetFrameRate else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("XRSession has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(XRSessionImpl, "init") and @hasDecl(XRSessionImpl, "initOwn")) @compileError("XRSessionImpl defines both init and initOwn");
        if (comptime @hasDecl(XRSessionImpl, "init")) return XRSessionImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(XRSessionImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try XRSessionImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(XRSessionImpl, "init")) return false;
        if (comptime @hasDecl(XRSessionImpl, "construction_args")) {
            inline for (XRSessionImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(XRSessionImpl, "deinit") and @hasDecl(XRSessionImpl, "deinitOwn")) @compileError("XRSessionImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(XRSessionImpl, "deinit")) return XRSessionImpl.deinit(instance);
        if (comptime @hasDecl(XRSessionImpl, "deinitOwn")) XRSessionImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "XRSession")) {
            if (comptime @hasDecl(impls.XRSession, "installHooks")) impls.XRSession.installHooks();
        }
    }

    pub fn get_visibilityState(instance: *runtime.Instance) anyerror!XRVisibilityState {
        if (comptime !implemented.get_visibilityState) @compileError("XRSessionImpl declares no get_visibilityState: XRSession.visibilityState is not implemented");
        return try XRSessionImpl.get_visibilityState(instance);
    }

    pub fn get_frameRate(instance: *runtime.Instance) anyerror!?f32 {
        if (comptime !implemented.get_frameRate) @compileError("XRSessionImpl declares no get_frameRate: XRSession.frameRate is not implemented");
        return try XRSessionImpl.get_frameRate(instance);
    }

    pub fn get_supportedFrameRates(instance: *runtime.Instance) anyerror!?runtime.JSValue {
        if (comptime !implemented.get_supportedFrameRates) @compileError("XRSessionImpl declares no get_supportedFrameRates: XRSession.supportedFrameRates is not implemented");
        return try XRSessionImpl.get_supportedFrameRates(instance);
    }

    /// Extended attributes: [SameObject]
    pub fn get_renderState(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_renderState) @compileError("XRSessionImpl declares no get_renderState: XRSession.renderState is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_renderState) |cached| {
            return cached;
        }
        const value = try XRSessionImpl.get_renderState(instance);
        try @import("dom").same_object_cache.made(instance, value, "renderState", .impl_keeps);
        state.own.cached_renderState = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_inputSources(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_inputSources) @compileError("XRSessionImpl declares no get_inputSources: XRSession.inputSources is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_inputSources) |cached| {
            return cached;
        }
        const value = try XRSessionImpl.get_inputSources(instance);
        try @import("dom").same_object_cache.made(instance, value, "inputSources", .impl_keeps);
        state.own.cached_inputSources = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_trackedSources(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_trackedSources) @compileError("XRSessionImpl declares no get_trackedSources: XRSession.trackedSources is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_trackedSources) |cached| {
            return cached;
        }
        const value = try XRSessionImpl.get_trackedSources(instance);
        try @import("dom").same_object_cache.made(instance, value, "trackedSources", .impl_keeps);
        state.own.cached_trackedSources = value;
        return value;
    }

    pub fn get_enabledFeatures(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_enabledFeatures) @compileError("XRSessionImpl declares no get_enabledFeatures: XRSession.enabledFeatures is not implemented");
        return try XRSessionImpl.get_enabledFeatures(instance);
    }

    pub fn get_isSystemKeyboardSupported(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_isSystemKeyboardSupported) @compileError("XRSessionImpl declares no get_isSystemKeyboardSupported: XRSession.isSystemKeyboardSupported is not implemented");
        return try XRSessionImpl.get_isSystemKeyboardSupported(instance);
    }

    const event_handlers = @import("dom").event_handlers;

    pub fn get_onend(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(XRSessionImpl, "get_onend")) @compileError("XRSessionImpl.get_onend was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onend");
    }

    pub fn set_onend(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(XRSessionImpl, "set_onend")) @compileError("XRSessionImpl.set_onend was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onend", value);
    }

    pub fn get_oninputsourceschange(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(XRSessionImpl, "get_oninputsourceschange")) @compileError("XRSessionImpl.get_oninputsourceschange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "oninputsourceschange");
    }

    pub fn set_oninputsourceschange(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(XRSessionImpl, "set_oninputsourceschange")) @compileError("XRSessionImpl.set_oninputsourceschange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "oninputsourceschange", value);
    }

    pub fn get_onselect(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(XRSessionImpl, "get_onselect")) @compileError("XRSessionImpl.get_onselect was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onselect");
    }

    pub fn set_onselect(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(XRSessionImpl, "set_onselect")) @compileError("XRSessionImpl.set_onselect was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onselect", value);
    }

    pub fn get_onselectstart(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(XRSessionImpl, "get_onselectstart")) @compileError("XRSessionImpl.get_onselectstart was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onselectstart");
    }

    pub fn set_onselectstart(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(XRSessionImpl, "set_onselectstart")) @compileError("XRSessionImpl.set_onselectstart was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onselectstart", value);
    }

    pub fn get_onselectend(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(XRSessionImpl, "get_onselectend")) @compileError("XRSessionImpl.get_onselectend was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onselectend");
    }

    pub fn set_onselectend(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(XRSessionImpl, "set_onselectend")) @compileError("XRSessionImpl.set_onselectend was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onselectend", value);
    }

    pub fn get_onsqueeze(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(XRSessionImpl, "get_onsqueeze")) @compileError("XRSessionImpl.get_onsqueeze was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onsqueeze");
    }

    pub fn set_onsqueeze(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(XRSessionImpl, "set_onsqueeze")) @compileError("XRSessionImpl.set_onsqueeze was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onsqueeze", value);
    }

    pub fn get_onsqueezestart(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(XRSessionImpl, "get_onsqueezestart")) @compileError("XRSessionImpl.get_onsqueezestart was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onsqueezestart");
    }

    pub fn set_onsqueezestart(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(XRSessionImpl, "set_onsqueezestart")) @compileError("XRSessionImpl.set_onsqueezestart was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onsqueezestart", value);
    }

    pub fn get_onsqueezeend(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(XRSessionImpl, "get_onsqueezeend")) @compileError("XRSessionImpl.get_onsqueezeend was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onsqueezeend");
    }

    pub fn set_onsqueezeend(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(XRSessionImpl, "set_onsqueezeend")) @compileError("XRSessionImpl.set_onsqueezeend was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onsqueezeend", value);
    }

    pub fn get_onvisibilitychange(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(XRSessionImpl, "get_onvisibilitychange")) @compileError("XRSessionImpl.get_onvisibilitychange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onvisibilitychange");
    }

    pub fn set_onvisibilitychange(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(XRSessionImpl, "set_onvisibilitychange")) @compileError("XRSessionImpl.set_onvisibilitychange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onvisibilitychange", value);
    }

    pub fn get_onframeratechange(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(XRSessionImpl, "get_onframeratechange")) @compileError("XRSessionImpl.get_onframeratechange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onframeratechange");
    }

    pub fn set_onframeratechange(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(XRSessionImpl, "set_onframeratechange")) @compileError("XRSessionImpl.set_onframeratechange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onframeratechange", value);
    }

    pub fn get_persistentAnchors(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_persistentAnchors) @compileError("XRSessionImpl declares no get_persistentAnchors: XRSession.persistentAnchors is not implemented");
        return try XRSessionImpl.get_persistentAnchors(instance);
    }

    pub fn get_environmentBlendMode(instance: *runtime.Instance) anyerror!XREnvironmentBlendMode {
        if (comptime !implemented.get_environmentBlendMode) @compileError("XRSessionImpl declares no get_environmentBlendMode: XRSession.environmentBlendMode is not implemented");
        return try XRSessionImpl.get_environmentBlendMode(instance);
    }

    pub fn get_interactionMode(instance: *runtime.Instance) anyerror!XRInteractionMode {
        if (comptime !implemented.get_interactionMode) @compileError("XRSessionImpl declares no get_interactionMode: XRSession.interactionMode is not implemented");
        return try XRSessionImpl.get_interactionMode(instance);
    }

    pub fn get_depthUsage(instance: *runtime.Instance) anyerror!XRDepthUsage {
        if (comptime !implemented.get_depthUsage) @compileError("XRSessionImpl declares no get_depthUsage: XRSession.depthUsage is not implemented");
        return try XRSessionImpl.get_depthUsage(instance);
    }

    pub fn get_depthDataFormat(instance: *runtime.Instance) anyerror!XRDepthDataFormat {
        if (comptime !implemented.get_depthDataFormat) @compileError("XRSessionImpl declares no get_depthDataFormat: XRSession.depthDataFormat is not implemented");
        return try XRSessionImpl.get_depthDataFormat(instance);
    }

    pub fn get_depthType(instance: *runtime.Instance) anyerror!?XRDepthType {
        if (comptime !implemented.get_depthType) @compileError("XRSessionImpl declares no get_depthType: XRSession.depthType is not implemented");
        return try XRSessionImpl.get_depthType(instance);
    }

    pub fn get_depthActive(instance: *runtime.Instance) anyerror!?bool {
        if (comptime !implemented.get_depthActive) @compileError("XRSessionImpl declares no get_depthActive: XRSession.depthActive is not implemented");
        return try XRSessionImpl.get_depthActive(instance);
    }

    pub fn get_domOverlayState(instance: *runtime.Instance) anyerror!?XRDOMOverlayState {
        if (comptime !implemented.get_domOverlayState) @compileError("XRSessionImpl declares no get_domOverlayState: XRSession.domOverlayState is not implemented");
        return try XRSessionImpl.get_domOverlayState(instance);
    }

    pub fn get_preferredReflectionFormat(instance: *runtime.Instance) anyerror!XRReflectionFormat {
        if (comptime !implemented.get_preferredReflectionFormat) @compileError("XRSessionImpl declares no get_preferredReflectionFormat: XRSession.preferredReflectionFormat is not implemented");
        return try XRSessionImpl.get_preferredReflectionFormat(instance);
    }

    /// Extended attributes: [SecureContext], [Exposed=Window]
    pub fn get_maxRenderLayers(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_maxRenderLayers) @compileError("XRSessionImpl declares no get_maxRenderLayers: XRSession.maxRenderLayers is not implemented");
        return try XRSessionImpl.get_maxRenderLayers(instance);
    }

    pub fn call_updateTargetFrameRate(instance: *runtime.Instance, rate: f32) anyerror!runtime.JSValue {
        if (comptime !implemented.call_updateTargetFrameRate) @compileError("XRSessionImpl declares no call_updateTargetFrameRate: XRSession.updateTargetFrameRate is not implemented");

        return try XRSessionImpl.call_updateTargetFrameRate(instance, rate);
    }

    pub fn call_updateRenderState(instance: *runtime.Instance, state: webidl.Opt(XRRenderStateInit)) anyerror!void {
        if (comptime !implemented.call_updateRenderState) @compileError("XRSessionImpl declares no call_updateRenderState: XRSession.updateRenderState is not implemented");

        return try XRSessionImpl.call_updateRenderState(instance, state);
    }

    pub fn call_resumeDepthSensing(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_resumeDepthSensing) @compileError("XRSessionImpl declares no call_resumeDepthSensing: XRSession.resumeDepthSensing is not implemented");
        return try XRSessionImpl.call_resumeDepthSensing(instance);
    }

    pub fn call_requestAnimationFrame(instance: *runtime.Instance, callback: XRFrameRequestCallback) anyerror!u32 {
        if (comptime !implemented.call_requestAnimationFrame) @compileError("XRSessionImpl declares no call_requestAnimationFrame: XRSession.requestAnimationFrame is not implemented");

        return try XRSessionImpl.call_requestAnimationFrame(instance, callback);
    }

    pub fn call_restorePersistentAnchor(instance: *runtime.Instance, uuid: runtime.DOMString) anyerror!runtime.JSValue {
        if (comptime !implemented.call_restorePersistentAnchor) @compileError("XRSessionImpl declares no call_restorePersistentAnchor: XRSession.restorePersistentAnchor is not implemented");

        return try XRSessionImpl.call_restorePersistentAnchor(instance, uuid);
    }

    pub fn call_deletePersistentAnchor(instance: *runtime.Instance, uuid: runtime.DOMString) anyerror!runtime.JSValue {
        if (comptime !implemented.call_deletePersistentAnchor) @compileError("XRSessionImpl declares no call_deletePersistentAnchor: XRSession.deletePersistentAnchor is not implemented");

        return try XRSessionImpl.call_deletePersistentAnchor(instance, uuid);
    }

    pub fn call_initiateRoomCapture(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_initiateRoomCapture) @compileError("XRSessionImpl declares no call_initiateRoomCapture: XRSession.initiateRoomCapture is not implemented");
        return try XRSessionImpl.call_initiateRoomCapture(instance);
    }

    pub fn call_pauseDepthSensing(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_pauseDepthSensing) @compileError("XRSessionImpl declares no call_pauseDepthSensing: XRSession.pauseDepthSensing is not implemented");
        return try XRSessionImpl.call_pauseDepthSensing(instance);
    }

    pub fn call_requestHitTestSourceForTransientInput(instance: *runtime.Instance, options: XRTransientInputHitTestOptionsInit) anyerror!runtime.JSValue {
        if (comptime !implemented.call_requestHitTestSourceForTransientInput) @compileError("XRSessionImpl declares no call_requestHitTestSourceForTransientInput: XRSession.requestHitTestSourceForTransientInput is not implemented");

        return try XRSessionImpl.call_requestHitTestSourceForTransientInput(instance, options);
    }

    pub fn call_requestLightProbe(instance: *runtime.Instance, options: webidl.Opt(XRLightProbeInit)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_requestLightProbe) @compileError("XRSessionImpl declares no call_requestLightProbe: XRSession.requestLightProbe is not implemented");

        return try XRSessionImpl.call_requestLightProbe(instance, options);
    }

    pub fn call_cancelAnimationFrame(instance: *runtime.Instance, handle: u32) anyerror!void {
        if (comptime !implemented.call_cancelAnimationFrame) @compileError("XRSessionImpl declares no call_cancelAnimationFrame: XRSession.cancelAnimationFrame is not implemented");

        return try XRSessionImpl.call_cancelAnimationFrame(instance, handle);
    }

    /// Extended attributes: [NewObject]
    pub fn call_requestReferenceSpace(instance: *runtime.Instance, @"type": XRReferenceSpaceType) anyerror!runtime.JSValue {
        if (comptime !implemented.call_requestReferenceSpace) @compileError("XRSessionImpl declares no call_requestReferenceSpace: XRSession.requestReferenceSpace is not implemented");
        // [NewObject] - Caller owns the returned object

        return try XRSessionImpl.call_requestReferenceSpace(instance, @"type");
    }

    pub fn call_requestHitTestSource(instance: *runtime.Instance, options: XRHitTestOptionsInit) anyerror!runtime.JSValue {
        if (comptime !implemented.call_requestHitTestSource) @compileError("XRSessionImpl declares no call_requestHitTestSource: XRSession.requestHitTestSource is not implemented");

        return try XRSessionImpl.call_requestHitTestSource(instance, options);
    }

    pub fn call_end(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_end) @compileError("XRSessionImpl declares no call_end: XRSession.end is not implemented");
        return try XRSessionImpl.call_end(instance);
    }

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{ "set_onend", "set_oninputsourceschange", "set_onselect", "set_onselectstart", "set_onselectend", "set_onsqueeze", "set_onsqueezestart", "set_onsqueezeend", "set_onvisibilitychange", "set_onframeratechange" };

    /// WebIDL `double` and `float` (not `unrestricted`): the values NaN and
    /// the infinities throw a TypeError for (bit i = argument i; an attribute
    /// setter's value is bit 0).
    pub const restricted_floats = .{
        .{ "call_updateTargetFrameRate", 0b1 },
    };

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_updateTargetFrameRate",
        "call_restorePersistentAnchor",
        "call_deletePersistentAnchor",
        "call_initiateRoomCapture",
        "call_requestHitTestSourceForTransientInput",
        "call_requestLightProbe",
        "call_requestReferenceSpace",
        "call_requestHitTestSource",
        "call_end",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_visibilityState = false, // XRSessionImpl.get_visibilityState is a NotImplemented stub
        .get_frameRate = @hasDecl(XRSessionImpl, "get_frameRate"),
        .get_supportedFrameRates = @hasDecl(XRSessionImpl, "get_supportedFrameRates"),
        .get_renderState = false, // XRSessionImpl.get_renderState is a NotImplemented stub
        .get_inputSources = false, // XRSessionImpl.get_inputSources is a NotImplemented stub
        .get_trackedSources = false, // XRSessionImpl.get_trackedSources is a NotImplemented stub
        .get_enabledFeatures = false, // XRSessionImpl.get_enabledFeatures is a NotImplemented stub
        .get_isSystemKeyboardSupported = false, // XRSessionImpl.get_isSystemKeyboardSupported is a NotImplemented stub
        .get_onend = true,
        .set_onend = true,
        .get_oninputsourceschange = true,
        .set_oninputsourceschange = true,
        .get_onselect = true,
        .set_onselect = true,
        .get_onselectstart = true,
        .set_onselectstart = true,
        .get_onselectend = true,
        .set_onselectend = true,
        .get_onsqueeze = true,
        .set_onsqueeze = true,
        .get_onsqueezestart = true,
        .set_onsqueezestart = true,
        .get_onsqueezeend = true,
        .set_onsqueezeend = true,
        .get_onvisibilitychange = true,
        .set_onvisibilitychange = true,
        .get_onframeratechange = true,
        .set_onframeratechange = true,
        .get_persistentAnchors = false, // XRSessionImpl.get_persistentAnchors is a NotImplemented stub
        .get_environmentBlendMode = false, // XRSessionImpl.get_environmentBlendMode is a NotImplemented stub
        .get_interactionMode = false, // XRSessionImpl.get_interactionMode is a NotImplemented stub
        .get_depthUsage = false, // XRSessionImpl.get_depthUsage is a NotImplemented stub
        .get_depthDataFormat = false, // XRSessionImpl.get_depthDataFormat is a NotImplemented stub
        .get_depthType = @hasDecl(XRSessionImpl, "get_depthType"),
        .get_depthActive = @hasDecl(XRSessionImpl, "get_depthActive"),
        .get_domOverlayState = @hasDecl(XRSessionImpl, "get_domOverlayState"),
        .get_preferredReflectionFormat = false, // XRSessionImpl.get_preferredReflectionFormat is a NotImplemented stub
        .get_maxRenderLayers = false, // XRSessionImpl.get_maxRenderLayers is a NotImplemented stub
        .call_updateTargetFrameRate = false, // XRSessionImpl.call_updateTargetFrameRate is a NotImplemented stub
        .call_updateRenderState = false, // XRSessionImpl.call_updateRenderState is a NotImplemented stub
        .call_resumeDepthSensing = false, // XRSessionImpl.call_resumeDepthSensing is a NotImplemented stub
        .call_requestAnimationFrame = false, // XRSessionImpl.call_requestAnimationFrame is a NotImplemented stub
        .call_restorePersistentAnchor = false, // XRSessionImpl.call_restorePersistentAnchor is a NotImplemented stub
        .call_deletePersistentAnchor = false, // XRSessionImpl.call_deletePersistentAnchor is a NotImplemented stub
        .call_initiateRoomCapture = false, // XRSessionImpl.call_initiateRoomCapture is a NotImplemented stub
        .call_pauseDepthSensing = false, // XRSessionImpl.call_pauseDepthSensing is a NotImplemented stub
        .call_requestHitTestSourceForTransientInput = false, // XRSessionImpl.call_requestHitTestSourceForTransientInput is a NotImplemented stub
        .call_requestLightProbe = false, // XRSessionImpl.call_requestLightProbe is a NotImplemented stub
        .call_cancelAnimationFrame = false, // XRSessionImpl.call_cancelAnimationFrame is a NotImplemented stub
        .call_requestReferenceSpace = false, // XRSessionImpl.call_requestReferenceSpace is a NotImplemented stub
        .call_requestHitTestSource = false, // XRSessionImpl.call_requestHitTestSource is a NotImplemented stub
        .call_end = false, // XRSessionImpl.call_end is a NotImplemented stub
    };
};
