//! Generated from: webrtc.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const RTCRtpSenderImpl = @import("impls").RTCRtpSender;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const RTCRtpCapabilities = @import("dictionaries").RTCRtpCapabilities;
const RTCSetParameterOptions = @import("dictionaries").RTCSetParameterOptions;
const MediaStream = @import("interfaces").MediaStream;
const RTCRtpSendParameters = @import("dictionaries").RTCRtpSendParameters;
const RTCStatsReport = @import("interfaces").RTCStatsReport;
const RTCDtlsTransport = @import("interfaces").RTCDtlsTransport;
const RTCDTMFSender = @import("interfaces").RTCDTMFSender;
const MediaStreamTrack = @import("interfaces").MediaStreamTrack;
const DOMString = @import("typedefs").DOMString;
const RTCRtpSenderTransform = @import("typedefs").RTCRtpSenderTransform;

pub const RTCRtpSender = struct {
    pub const Meta = struct {
        pub const name = "RTCRtpSender";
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
        pub const properties = webidl.exposure.attributes("RTCRtpSender", implemented, .{
            .{ "track", "get_track", null },
            .{ "transport", "get_transport", null },
            .{ "transform", "get_transform", "set_transform" },
            .{ "dtmf", "get_dtmf", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "setParameters", "call_setParameters", 1 },
            .{ "getParameters", "call_getParameters", 0 },
            .{ "replaceTrack", "call_replaceTrack", 1 },
            .{ "setStreams", "call_setStreams", 0 },
            .{ "getStats", "call_getStats", 0 },
        });

        /// Static method binding hints for V8Interface (JS name, Zig function name, arity)
        pub const static_methods = webidl.exposure.operations(implemented, .{
            .{ "getCapabilities", "call_static_getCapabilities", 1 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "getCapabilities",
            "setParameters",
            "getParameters",
            "replaceTrack",
            "setStreams",
            "getStats",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("RTCRtpSender", implemented, .{
            .{ "track", "get_track", null },
            .{ "transport", "get_transport", null },
            .{ "transform", "get_transform", "set_transform" },
            .{ "dtmf", "get_dtmf", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("RTCRtpSender", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*RTCRtpSenderImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_dtmf = if (implemented.get_dtmf) &get_dtmf else null,
        .get_track = if (implemented.get_track) &get_track else null,
        .get_transform = if (implemented.get_transform) &get_transform else null,
        .get_transport = if (implemented.get_transport) &get_transport else null,

        .set_transform = if (implemented.set_transform) &set_transform else null,

        .call_getParameters = if (implemented.call_getParameters) &call_getParameters else null,
        .call_getStats = if (implemented.call_getStats) &call_getStats else null,
        .call_replaceTrack = if (implemented.call_replaceTrack) &call_replaceTrack else null,
        .call_setParameters = if (implemented.call_setParameters) &call_setParameters else null,
        .call_setStreams = if (implemented.call_setStreams) &call_setStreams else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("RTCRtpSender has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(RTCRtpSenderImpl, "init") and @hasDecl(RTCRtpSenderImpl, "initOwn")) @compileError("RTCRtpSenderImpl defines both init and initOwn");
        if (comptime @hasDecl(RTCRtpSenderImpl, "init")) return RTCRtpSenderImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(RTCRtpSenderImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try RTCRtpSenderImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(RTCRtpSenderImpl, "init")) return false;
        if (comptime @hasDecl(RTCRtpSenderImpl, "construction_args")) {
            inline for (RTCRtpSenderImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(RTCRtpSenderImpl, "deinit") and @hasDecl(RTCRtpSenderImpl, "deinitOwn")) @compileError("RTCRtpSenderImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(RTCRtpSenderImpl, "deinit")) return RTCRtpSenderImpl.deinit(instance);
        if (comptime @hasDecl(RTCRtpSenderImpl, "deinitOwn")) RTCRtpSenderImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "RTCRtpSender")) {
            if (comptime @hasDecl(impls.RTCRtpSender, "installHooks")) impls.RTCRtpSender.installHooks();
        }
    }

    pub fn get_track(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_track) @compileError("RTCRtpSenderImpl declares no get_track: RTCRtpSender.track is not implemented");
        return try RTCRtpSenderImpl.get_track(instance);
    }

    pub fn get_transport(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_transport) @compileError("RTCRtpSenderImpl declares no get_transport: RTCRtpSender.transport is not implemented");
        return try RTCRtpSenderImpl.get_transport(instance);
    }

    pub fn get_transform(instance: *runtime.Instance) anyerror!?RTCRtpSenderTransform {
        if (comptime !implemented.get_transform) @compileError("RTCRtpSenderImpl declares no get_transform: RTCRtpSender.transform is not implemented");
        return try RTCRtpSenderImpl.get_transform(instance);
    }

    pub fn set_transform(instance: *runtime.Instance, value: ?RTCRtpSenderTransform) anyerror!void {
        if (comptime !implemented.set_transform) @compileError("RTCRtpSenderImpl declares no set_transform: RTCRtpSender.transform is not implemented");
        try RTCRtpSenderImpl.set_transform(instance, value);
    }

    pub fn get_dtmf(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_dtmf) @compileError("RTCRtpSenderImpl declares no get_dtmf: RTCRtpSender.dtmf is not implemented");
        return try RTCRtpSenderImpl.get_dtmf(instance);
    }

    pub fn call_getParameters(instance: *runtime.Instance) anyerror!RTCRtpSendParameters {
        if (comptime !implemented.call_getParameters) @compileError("RTCRtpSenderImpl declares no call_getParameters: RTCRtpSender.getParameters is not implemented");
        return try RTCRtpSenderImpl.call_getParameters(instance);
    }

    pub fn call_setStreams(instance: *runtime.Instance, streams: []const *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_setStreams) @compileError("RTCRtpSenderImpl declares no call_setStreams: RTCRtpSender.setStreams is not implemented");

        return try RTCRtpSenderImpl.call_setStreams(instance, streams);
    }

    pub fn call_getStats(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getStats) @compileError("RTCRtpSenderImpl declares no call_getStats: RTCRtpSender.getStats is not implemented");
        return try RTCRtpSenderImpl.call_getStats(instance);
    }

    pub fn call_static_getCapabilities(instance: *runtime.Instance, kind: runtime.DOMString) anyerror!?RTCRtpCapabilities {
        if (comptime !implemented.call_static_getCapabilities) @compileError("RTCRtpSenderImpl declares no call_static_getCapabilities: RTCRtpSender.getCapabilities is not implemented");

        return try RTCRtpSenderImpl.call_static_getCapabilities(instance, kind);
    }

    pub fn call_replaceTrack(instance: *runtime.Instance, withTrack: ?*runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_replaceTrack) @compileError("RTCRtpSenderImpl declares no call_replaceTrack: RTCRtpSender.replaceTrack is not implemented");

        return try RTCRtpSenderImpl.call_replaceTrack(instance, withTrack);
    }

    pub fn call_setParameters(instance: *runtime.Instance, parameters: RTCRtpSendParameters, setParameterOptions: webidl.Opt(RTCSetParameterOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_setParameters) @compileError("RTCRtpSenderImpl declares no call_setParameters: RTCRtpSender.setParameters is not implemented");

        return try RTCRtpSenderImpl.call_setParameters(instance, parameters, setParameterOptions);
    }

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "call_setStreams", 0, "MediaStream" },
        .{ "call_replaceTrack", 0, "MediaStreamTrack" },
    };

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_getStats",
        "call_replaceTrack",
        "call_setParameters",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_track = @hasDecl(RTCRtpSenderImpl, "get_track"),
        .get_transport = @hasDecl(RTCRtpSenderImpl, "get_transport"),
        .get_transform = false, // hidden: RTCRtpSenderImpl.set_transform is a NotImplemented stub
        .set_transform = false, // RTCRtpSenderImpl.set_transform is a NotImplemented stub
        .get_dtmf = @hasDecl(RTCRtpSenderImpl, "get_dtmf"),
        .call_getParameters = false, // RTCRtpSenderImpl.call_getParameters is a NotImplemented stub
        .call_setStreams = false, // RTCRtpSenderImpl.call_setStreams is a NotImplemented stub
        .call_getStats = false, // RTCRtpSenderImpl.call_getStats is a NotImplemented stub
        .call_static_getCapabilities = @hasDecl(RTCRtpSenderImpl, "call_static_getCapabilities"),
        .call_replaceTrack = false, // RTCRtpSenderImpl.call_replaceTrack is a NotImplemented stub
        .call_setParameters = false, // RTCRtpSenderImpl.call_setParameters is a NotImplemented stub
    };
};
