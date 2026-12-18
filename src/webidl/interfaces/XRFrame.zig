//! Generated from: webxr.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const XRFrameImpl = @import("impls").XRFrame;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const XRTransientInputHitTestSource = @import("interfaces").XRTransientInputHitTestSource;
const XRView = @import("interfaces").XRView;
const XRReferenceSpace = @import("interfaces").XRReferenceSpace;
const XRHitTestSource = @import("interfaces").XRHitTestSource;
const XRJointPose = @import("interfaces").XRJointPose;
const XRSession = @import("interfaces").XRSession;
const DOMHighResTimeStamp = @import("typedefs").DOMHighResTimeStamp;
const XRPose = @import("interfaces").XRPose;
const XRRigidTransform = @import("interfaces").XRRigidTransform;
const XRCPUDepthInformation = @import("interfaces").XRCPUDepthInformation;
const XRTransientInputHitTestResult = @import("interfaces").XRTransientInputHitTestResult;
const XRBody = @import("interfaces").XRBody;
const XRAnchorSet = @import("interfaces").XRAnchorSet;
const XRMeshSet = @import("interfaces").XRMeshSet;
const XRSpace = @import("interfaces").XRSpace;
const XRViewerPose = @import("interfaces").XRViewerPose;
const XRHitTestResult = @import("interfaces").XRHitTestResult;
const XRAnchor = @import("interfaces").XRAnchor;
const XRJointSpace = @import("interfaces").XRJointSpace;
const XRLightProbe = @import("interfaces").XRLightProbe;
const XRLightEstimate = @import("interfaces").XRLightEstimate;
const XRPlaneSet = @import("interfaces").XRPlaneSet;

pub const XRFrame = struct {
    pub const Meta = struct {
        pub const name = "XRFrame";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "SecureContext" },
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("XRFrame", implemented, .{
            .{ "session", "get_session", null },
            .{ "predictedDisplayTime", "get_predictedDisplayTime", null },
            .{ "trackedAnchors", "get_trackedAnchors", null },
            .{ "body", "get_body", null },
            .{ "detectedMeshes", "get_detectedMeshes", null },
            .{ "detectedPlanes", "get_detectedPlanes", null },
        });

        /// [SameObject] attributes whose child the owner keeps (in its State, its rare
        /// data or its impl): the binding ties the child's wrapper to the owner's.
        pub const same_object_attributes = .{
            "session",
            "trackedAnchors",
            "body",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "getViewerPose", "call_getViewerPose", 1 },
            .{ "getPose", "call_getPose", 2 },
            .{ "createAnchor", "call_createAnchor", 2 },
            .{ "getDepthInformation", "call_getDepthInformation", 1 },
            .{ "getJointPose", "call_getJointPose", 2 },
            .{ "fillJointRadii", "call_fillJointRadii", 2 },
            .{ "fillPoses", "call_fillPoses", 3 },
            .{ "getHitTestResults", "call_getHitTestResults", 1 },
            .{ "getHitTestResultsForTransientInput", "call_getHitTestResultsForTransientInput", 1 },
            .{ "getLightEstimate", "call_getLightEstimate", 1 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "getViewerPose",
            "getPose",
            "createAnchor",
            "getDepthInformation",
            "getJointPose",
            "fillJointRadii",
            "fillPoses",
            "getHitTestResults",
            "getHitTestResultsForTransientInput",
            "getLightEstimate",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("XRFrame", implemented, .{
            .{ "session", "get_session", null },
            .{ "predictedDisplayTime", "get_predictedDisplayTime", null },
            .{ "trackedAnchors", "get_trackedAnchors", null },
            .{ "body", "get_body", null },
            .{ "detectedMeshes", "get_detectedMeshes", null },
            .{ "detectedPlanes", "get_detectedPlanes", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("XRFrame", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            cached_session: ?*runtime.Instance = null,
            cached_trackedAnchors: ?*runtime.Instance = null,
            cached_body: ?*runtime.Instance = null,
            _internal: ?*XRFrameImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_body = if (implemented.get_body) &get_body else null,
        .get_detectedMeshes = if (implemented.get_detectedMeshes) &get_detectedMeshes else null,
        .get_detectedPlanes = if (implemented.get_detectedPlanes) &get_detectedPlanes else null,
        .get_predictedDisplayTime = if (implemented.get_predictedDisplayTime) &get_predictedDisplayTime else null,
        .get_session = if (implemented.get_session) &get_session else null,
        .get_trackedAnchors = if (implemented.get_trackedAnchors) &get_trackedAnchors else null,

        .call_createAnchor = if (implemented.call_createAnchor) &call_createAnchor else null,
        .call_fillJointRadii = if (implemented.call_fillJointRadii) &call_fillJointRadii else null,
        .call_fillPoses = if (implemented.call_fillPoses) &call_fillPoses else null,
        .call_getDepthInformation = if (implemented.call_getDepthInformation) &call_getDepthInformation else null,
        .call_getHitTestResults = if (implemented.call_getHitTestResults) &call_getHitTestResults else null,
        .call_getHitTestResultsForTransientInput = if (implemented.call_getHitTestResultsForTransientInput) &call_getHitTestResultsForTransientInput else null,
        .call_getJointPose = if (implemented.call_getJointPose) &call_getJointPose else null,
        .call_getLightEstimate = if (implemented.call_getLightEstimate) &call_getLightEstimate else null,
        .call_getPose = if (implemented.call_getPose) &call_getPose else null,
        .call_getViewerPose = if (implemented.call_getViewerPose) &call_getViewerPose else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("XRFrame has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(XRFrameImpl, "init") and @hasDecl(XRFrameImpl, "initOwn")) @compileError("XRFrameImpl defines both init and initOwn");
        if (comptime @hasDecl(XRFrameImpl, "init")) return XRFrameImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(XRFrameImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try XRFrameImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(XRFrameImpl, "init")) return false;
        if (comptime @hasDecl(XRFrameImpl, "construction_args")) {
            inline for (XRFrameImpl.construction_args) |arg| {
                if (comptime std.mem.eql(u8, arg, name)) return true;
            }
        }
        return false;
    }

    /// The vtable's destructor: the destruction chain.
    pub fn deinit(instance: *runtime.Instance) void {
        deinitChain(instance);
    }

    /// The destruction chain: the impl's own part (`deinitOwn`), then the
    /// parent interface's - construction in reverse. An impl that still
    /// defines `deinit` chains by hand.
    pub inline fn deinitChain(instance: *runtime.Instance) void {
        if (comptime @hasDecl(XRFrameImpl, "deinit") and @hasDecl(XRFrameImpl, "deinitOwn")) @compileError("XRFrameImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(XRFrameImpl, "deinit")) return XRFrameImpl.deinit(instance);
        if (comptime @hasDecl(XRFrameImpl, "deinitOwn")) XRFrameImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "XRFrame")) {
            if (comptime @hasDecl(impls.XRFrame, "installHooks")) impls.XRFrame.installHooks();
        }
    }

    /// Extended attributes: [SameObject]
    pub fn get_session(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_session) @compileError("XRFrameImpl declares no get_session: XRFrame.session is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_session) |cached| {
            return cached;
        }
        const value = try XRFrameImpl.get_session(instance);
        try @import("dom").same_object_cache.made(instance, value, "session", .impl_keeps);
        state.own.cached_session = value;
        return value;
    }

    pub fn get_predictedDisplayTime(instance: *runtime.Instance) anyerror!DOMHighResTimeStamp {
        if (comptime !implemented.get_predictedDisplayTime) @compileError("XRFrameImpl declares no get_predictedDisplayTime: XRFrame.predictedDisplayTime is not implemented");
        return try XRFrameImpl.get_predictedDisplayTime(instance);
    }

    /// Extended attributes: [SameObject]
    pub fn get_trackedAnchors(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_trackedAnchors) @compileError("XRFrameImpl declares no get_trackedAnchors: XRFrame.trackedAnchors is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_trackedAnchors) |cached| {
            return cached;
        }
        const value = try XRFrameImpl.get_trackedAnchors(instance);
        try @import("dom").same_object_cache.made(instance, value, "trackedAnchors", .impl_keeps);
        state.own.cached_trackedAnchors = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_body(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_body) @compileError("XRFrameImpl declares no get_body: XRFrame.body is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_body) |cached| {
            return cached;
        }
        const value = try XRFrameImpl.get_body(instance);
        if (value) |child| try @import("dom").same_object_cache.made(instance, child, "body", .impl_keeps);
        state.own.cached_body = value;
        return value;
    }

    pub fn get_detectedMeshes(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_detectedMeshes) @compileError("XRFrameImpl declares no get_detectedMeshes: XRFrame.detectedMeshes is not implemented");
        return try XRFrameImpl.get_detectedMeshes(instance);
    }

    pub fn get_detectedPlanes(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_detectedPlanes) @compileError("XRFrameImpl declares no get_detectedPlanes: XRFrame.detectedPlanes is not implemented");
        return try XRFrameImpl.get_detectedPlanes(instance);
    }

    pub fn call_fillJointRadii(instance: *runtime.Instance, jointSpaces: []const *runtime.Instance, radii: runtime.JSValue) anyerror!bool {
        if (comptime !implemented.call_fillJointRadii) @compileError("XRFrameImpl declares no call_fillJointRadii: XRFrame.fillJointRadii is not implemented");

        return try XRFrameImpl.call_fillJointRadii(instance, jointSpaces, radii);
    }

    pub fn call_getHitTestResultsForTransientInput(instance: *runtime.Instance, hitTestSource: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getHitTestResultsForTransientInput) @compileError("XRFrameImpl declares no call_getHitTestResultsForTransientInput: XRFrame.getHitTestResultsForTransientInput is not implemented");

        return try XRFrameImpl.call_getHitTestResultsForTransientInput(instance, hitTestSource);
    }

    pub fn call_getLightEstimate(instance: *runtime.Instance, lightProbe: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.call_getLightEstimate) @compileError("XRFrameImpl declares no call_getLightEstimate: XRFrame.getLightEstimate is not implemented");

        return try XRFrameImpl.call_getLightEstimate(instance, lightProbe);
    }

    pub fn call_createAnchor(instance: *runtime.Instance, pose: *runtime.Instance, space: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_createAnchor) @compileError("XRFrameImpl declares no call_createAnchor: XRFrame.createAnchor is not implemented");

        return try XRFrameImpl.call_createAnchor(instance, pose, space);
    }

    pub fn call_getDepthInformation(instance: *runtime.Instance, view: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.call_getDepthInformation) @compileError("XRFrameImpl declares no call_getDepthInformation: XRFrame.getDepthInformation is not implemented");

        return try XRFrameImpl.call_getDepthInformation(instance, view);
    }

    pub fn call_getHitTestResults(instance: *runtime.Instance, hitTestSource: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getHitTestResults) @compileError("XRFrameImpl declares no call_getHitTestResults: XRFrame.getHitTestResults is not implemented");

        return try XRFrameImpl.call_getHitTestResults(instance, hitTestSource);
    }

    pub fn call_getPose(instance: *runtime.Instance, space: *runtime.Instance, baseSpace: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.call_getPose) @compileError("XRFrameImpl declares no call_getPose: XRFrame.getPose is not implemented");

        return try XRFrameImpl.call_getPose(instance, space, baseSpace);
    }

    pub fn call_fillPoses(instance: *runtime.Instance, spaces: []const *runtime.Instance, baseSpace: *runtime.Instance, transforms: runtime.JSValue) anyerror!bool {
        if (comptime !implemented.call_fillPoses) @compileError("XRFrameImpl declares no call_fillPoses: XRFrame.fillPoses is not implemented");

        return try XRFrameImpl.call_fillPoses(instance, spaces, baseSpace, transforms);
    }

    pub fn call_getViewerPose(instance: *runtime.Instance, referenceSpace: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.call_getViewerPose) @compileError("XRFrameImpl declares no call_getViewerPose: XRFrame.getViewerPose is not implemented");

        return try XRFrameImpl.call_getViewerPose(instance, referenceSpace);
    }

    pub fn call_getJointPose(instance: *runtime.Instance, joint: *runtime.Instance, baseSpace: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.call_getJointPose) @compileError("XRFrameImpl declares no call_getJointPose: XRFrame.getJointPose is not implemented");

        return try XRFrameImpl.call_getJointPose(instance, joint, baseSpace);
    }

    /// WebIDL sequence arguments: the slice parameters that are one sequence
    /// argument, converted in their place, never a variadic (bit i = argument i).
    pub const sequence_arguments = .{
        .{ "call_fillJointRadii", 0b1 },
        .{ "call_fillPoses", 0b1 },
    };

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "call_fillJointRadii", 0, "XRJointSpace" },
        .{ "call_getHitTestResultsForTransientInput", 0, "XRTransientInputHitTestSource" },
        .{ "call_getLightEstimate", 0, "XRLightProbe" },
        .{ "call_createAnchor", 0, "XRRigidTransform" },
        .{ "call_createAnchor", 1, "XRSpace" },
        .{ "call_getDepthInformation", 0, "XRView" },
        .{ "call_getHitTestResults", 0, "XRHitTestSource" },
        .{ "call_getPose", 0, "XRSpace" },
        .{ "call_getPose", 1, "XRSpace" },
        .{ "call_fillPoses", 0, "XRSpace" },
        .{ "call_fillPoses", 1, "XRSpace" },
        .{ "call_getViewerPose", 0, "XRReferenceSpace" },
        .{ "call_getJointPose", 0, "XRJointSpace" },
        .{ "call_getJointPose", 1, "XRSpace" },
    };

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_createAnchor",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_session = false, // XRFrameImpl.get_session is a NotImplemented stub
        .get_predictedDisplayTime = false, // XRFrameImpl.get_predictedDisplayTime is a NotImplemented stub
        .get_trackedAnchors = false, // XRFrameImpl.get_trackedAnchors is a NotImplemented stub
        .get_body = @hasDecl(XRFrameImpl, "get_body"),
        .get_detectedMeshes = false, // XRFrameImpl.get_detectedMeshes is a NotImplemented stub
        .get_detectedPlanes = false, // XRFrameImpl.get_detectedPlanes is a NotImplemented stub
        .call_fillJointRadii = false, // XRFrameImpl.call_fillJointRadii is a NotImplemented stub
        .call_getHitTestResultsForTransientInput = false, // XRFrameImpl.call_getHitTestResultsForTransientInput is a NotImplemented stub
        .call_getLightEstimate = @hasDecl(XRFrameImpl, "call_getLightEstimate"),
        .call_createAnchor = false, // XRFrameImpl.call_createAnchor is a NotImplemented stub
        .call_getDepthInformation = @hasDecl(XRFrameImpl, "call_getDepthInformation"),
        .call_getHitTestResults = false, // XRFrameImpl.call_getHitTestResults is a NotImplemented stub
        .call_getPose = @hasDecl(XRFrameImpl, "call_getPose"),
        .call_fillPoses = false, // XRFrameImpl.call_fillPoses is a NotImplemented stub
        .call_getViewerPose = @hasDecl(XRFrameImpl, "call_getViewerPose"),
        .call_getJointPose = @hasDecl(XRFrameImpl, "call_getJointPose"),
    };
};
