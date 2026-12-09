//! Generated from: webrtc.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const RTCRtpReceiverImpl = @import("impls").RTCRtpReceiver;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const RTCRtpCapabilities = @import("dictionaries").RTCRtpCapabilities;
const RTCRtpReceiveParameters = @import("dictionaries").RTCRtpReceiveParameters;
const RTCRtpReceiverTransform = @import("typedefs").RTCRtpReceiverTransform;
const RTCRtpSynchronizationSource = @import("dictionaries").RTCRtpSynchronizationSource;
const RTCStatsReport = @import("interfaces").RTCStatsReport;
const RTCDtlsTransport = @import("interfaces").RTCDtlsTransport;
const MediaStreamTrack = @import("interfaces").MediaStreamTrack;
const DOMHighResTimeStamp = @import("typedefs").DOMHighResTimeStamp;
const RTCRtpContributingSource = @import("dictionaries").RTCRtpContributingSource;
const DOMString = @import("typedefs").DOMString;

pub const RTCRtpReceiver = struct {
    pub const Meta = struct {
        pub const name = "RTCRtpReceiver";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("RTCRtpReceiver", implemented, .{
            .{ "track", "get_track", null },
            .{ "transport", "get_transport", null },
            .{ "jitterBufferTarget", "get_jitterBufferTarget", "set_jitterBufferTarget" },
            .{ "transform", "get_transform", "set_transform" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "getParameters", "call_getParameters", 0 },
            .{ "getContributingSources", "call_getContributingSources", 0 },
            .{ "getSynchronizationSources", "call_getSynchronizationSources", 0 },
            .{ "getStats", "call_getStats", 0 },
        });

        /// Static method binding hints for V8Interface (JS name, Zig function name, arity)
        pub const static_methods = webidl.exposure.operations(implemented, .{
            .{ "getCapabilities", "call_static_getCapabilities", 1 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "getCapabilities",
            "getParameters",
            "getContributingSources",
            "getSynchronizationSources",
            "getStats",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("RTCRtpReceiver", implemented, .{
            .{ "track", "get_track", null },
            .{ "transport", "get_transport", null },
            .{ "jitterBufferTarget", "get_jitterBufferTarget", "set_jitterBufferTarget" },
            .{ "transform", "get_transform", "set_transform" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("RTCRtpReceiver", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*RTCRtpReceiverImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_jitterBufferTarget = if (implemented.get_jitterBufferTarget) &get_jitterBufferTarget else null,
        .get_track = if (implemented.get_track) &get_track else null,
        .get_transform = if (implemented.get_transform) &get_transform else null,
        .get_transport = if (implemented.get_transport) &get_transport else null,

        .set_jitterBufferTarget = if (implemented.set_jitterBufferTarget) &set_jitterBufferTarget else null,
        .set_transform = if (implemented.set_transform) &set_transform else null,

        .call_getContributingSources = if (implemented.call_getContributingSources) &call_getContributingSources else null,
        .call_getParameters = if (implemented.call_getParameters) &call_getParameters else null,
        .call_getStats = if (implemented.call_getStats) &call_getStats else null,
        .call_getSynchronizationSources = if (implemented.call_getSynchronizationSources) &call_getSynchronizationSources else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("RTCRtpReceiver has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(RTCRtpReceiverImpl, "init") and @hasDecl(RTCRtpReceiverImpl, "initOwn")) @compileError("RTCRtpReceiverImpl defines both init and initOwn");
        if (comptime @hasDecl(RTCRtpReceiverImpl, "init")) return RTCRtpReceiverImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(RTCRtpReceiverImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try RTCRtpReceiverImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(RTCRtpReceiverImpl, "init")) return false;
        if (comptime @hasDecl(RTCRtpReceiverImpl, "construction_args")) {
            inline for (RTCRtpReceiverImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(RTCRtpReceiverImpl, "deinit") and @hasDecl(RTCRtpReceiverImpl, "deinitOwn")) @compileError("RTCRtpReceiverImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(RTCRtpReceiverImpl, "deinit")) return RTCRtpReceiverImpl.deinit(instance);
        if (comptime @hasDecl(RTCRtpReceiverImpl, "deinitOwn")) RTCRtpReceiverImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "RTCRtpReceiver")) {
            if (comptime @hasDecl(impls.RTCRtpReceiver, "installHooks")) impls.RTCRtpReceiver.installHooks();
        }
    }

    pub fn get_track(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_track) @compileError("RTCRtpReceiverImpl declares no get_track: RTCRtpReceiver.track is not implemented");
        return try RTCRtpReceiverImpl.get_track(instance);
    }

    pub fn get_transport(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_transport) @compileError("RTCRtpReceiverImpl declares no get_transport: RTCRtpReceiver.transport is not implemented");
        return try RTCRtpReceiverImpl.get_transport(instance);
    }

    pub fn get_jitterBufferTarget(instance: *runtime.Instance) anyerror!?DOMHighResTimeStamp {
        if (comptime !implemented.get_jitterBufferTarget) @compileError("RTCRtpReceiverImpl declares no get_jitterBufferTarget: RTCRtpReceiver.jitterBufferTarget is not implemented");
        return try RTCRtpReceiverImpl.get_jitterBufferTarget(instance);
    }

    pub fn set_jitterBufferTarget(instance: *runtime.Instance, value: ?DOMHighResTimeStamp) anyerror!void {
        if (comptime !implemented.set_jitterBufferTarget) @compileError("RTCRtpReceiverImpl declares no set_jitterBufferTarget: RTCRtpReceiver.jitterBufferTarget is not implemented");
        try RTCRtpReceiverImpl.set_jitterBufferTarget(instance, value);
    }

    pub fn get_transform(instance: *runtime.Instance) anyerror!?RTCRtpReceiverTransform {
        if (comptime !implemented.get_transform) @compileError("RTCRtpReceiverImpl declares no get_transform: RTCRtpReceiver.transform is not implemented");
        return try RTCRtpReceiverImpl.get_transform(instance);
    }

    pub fn set_transform(instance: *runtime.Instance, value: ?RTCRtpReceiverTransform) anyerror!void {
        if (comptime !implemented.set_transform) @compileError("RTCRtpReceiverImpl declares no set_transform: RTCRtpReceiver.transform is not implemented");
        try RTCRtpReceiverImpl.set_transform(instance, value);
    }

    pub fn call_getParameters(instance: *runtime.Instance) anyerror!RTCRtpReceiveParameters {
        if (comptime !implemented.call_getParameters) @compileError("RTCRtpReceiverImpl declares no call_getParameters: RTCRtpReceiver.getParameters is not implemented");
        return try RTCRtpReceiverImpl.call_getParameters(instance);
    }

    pub fn call_getStats(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getStats) @compileError("RTCRtpReceiverImpl declares no call_getStats: RTCRtpReceiver.getStats is not implemented");
        return try RTCRtpReceiverImpl.call_getStats(instance);
    }

    pub fn call_static_getCapabilities(instance: *runtime.Instance, kind: runtime.DOMString) anyerror!?RTCRtpCapabilities {
        if (comptime !implemented.call_static_getCapabilities) @compileError("RTCRtpReceiverImpl declares no call_static_getCapabilities: RTCRtpReceiver.getCapabilities is not implemented");

        return try RTCRtpReceiverImpl.call_static_getCapabilities(instance, kind);
    }

    pub fn call_getSynchronizationSources(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getSynchronizationSources) @compileError("RTCRtpReceiverImpl declares no call_getSynchronizationSources: RTCRtpReceiver.getSynchronizationSources is not implemented");
        return try RTCRtpReceiverImpl.call_getSynchronizationSources(instance);
    }

    pub fn call_getContributingSources(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getContributingSources) @compileError("RTCRtpReceiverImpl declares no call_getContributingSources: RTCRtpReceiver.getContributingSources is not implemented");
        return try RTCRtpReceiverImpl.call_getContributingSources(instance);
    }

    /// WebIDL `double` and `float` (not `unrestricted`): the values NaN and
    /// the infinities throw a TypeError for (bit i = argument i; an attribute
    /// setter's value is bit 0).
    pub const restricted_floats = .{
        .{ "set_jitterBufferTarget", 0b1 },
    };

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_getStats",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_track = false, // RTCRtpReceiverImpl.get_track is a NotImplemented stub
        .get_transport = @hasDecl(RTCRtpReceiverImpl, "get_transport"),
        .get_jitterBufferTarget = false, // hidden: RTCRtpReceiverImpl.set_jitterBufferTarget is a NotImplemented stub
        .set_jitterBufferTarget = false, // RTCRtpReceiverImpl.set_jitterBufferTarget is a NotImplemented stub
        .get_transform = false, // hidden: RTCRtpReceiverImpl.set_transform is a NotImplemented stub
        .set_transform = false, // RTCRtpReceiverImpl.set_transform is a NotImplemented stub
        .call_getParameters = false, // RTCRtpReceiverImpl.call_getParameters is a NotImplemented stub
        .call_getStats = false, // RTCRtpReceiverImpl.call_getStats is a NotImplemented stub
        .call_static_getCapabilities = @hasDecl(RTCRtpReceiverImpl, "call_static_getCapabilities"),
        .call_getSynchronizationSources = false, // RTCRtpReceiverImpl.call_getSynchronizationSources is a NotImplemented stub
        .call_getContributingSources = false, // RTCRtpReceiverImpl.call_getContributingSources is a NotImplemented stub
    };
};
