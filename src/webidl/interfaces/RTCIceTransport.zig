//! Generated from: webrtc.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const RTCIceTransportImpl = @import("impls").RTCIceTransport;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const EventTarget = @import("interfaces").EventTarget;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const RTCIceGatherOptions = @import("dictionaries").RTCIceGatherOptions;
const RTCIceRole = @import("enums").RTCIceRole;
const RTCIceCandidatePair = @import("interfaces").RTCIceCandidatePair;
const RTCIceTransportState = @import("enums").RTCIceTransportState;
const RTCIceCandidateInit = @import("dictionaries").RTCIceCandidateInit;
const RTCIceGathererState = @import("enums").RTCIceGathererState;
const RTCIceComponent = @import("enums").RTCIceComponent;
const Observable = @import("interfaces").Observable;
const Event = @import("interfaces").Event;
const RTCIceParameters = @import("dictionaries").RTCIceParameters;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const EventListener = @import("interfaces").EventListener;
const RTCIceCandidate = @import("interfaces").RTCIceCandidate;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const EventHandler = @import("typedefs").EventHandler;
const DOMString = @import("typedefs").DOMString;

pub const RTCIceTransport = struct {
    pub const Meta = struct {
        pub const name = "RTCIceTransport";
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
        pub const properties = webidl.exposure.attributes("RTCIceTransport", implemented, .{
            .{ "role", "get_role", null },
            .{ "component", "get_component", null },
            .{ "state", "get_state", null },
            .{ "gatheringState", "get_gatheringState", null },
            .{ "onstatechange", "get_onstatechange", "set_onstatechange" },
            .{ "ongatheringstatechange", "get_ongatheringstatechange", "set_ongatheringstatechange" },
            .{ "onselectedcandidatepairchange", "get_onselectedcandidatepairchange", "set_onselectedcandidatepairchange" },
            .{ "onerror", "get_onerror", "set_onerror" },
            .{ "onicecandidate", "get_onicecandidate", "set_onicecandidate" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "getLocalCandidates", "call_getLocalCandidates", 0 },
            .{ "getRemoteCandidates", "call_getRemoteCandidates", 0 },
            .{ "getSelectedCandidatePair", "call_getSelectedCandidatePair", 0 },
            .{ "getLocalParameters", "call_getLocalParameters", 0 },
            .{ "getRemoteParameters", "call_getRemoteParameters", 0 },
            .{ "gather", "call_gather", 0 },
            .{ "start", "call_start", 0 },
            .{ "stop", "call_stop", 0 },
            .{ "addRemoteCandidate", "call_addRemoteCandidate", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "getLocalCandidates",
            "getRemoteCandidates",
            "getSelectedCandidatePair",
            "getLocalParameters",
            "getRemoteParameters",
            "gather",
            "start",
            "stop",
            "addRemoteCandidate",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "addEventListener",
            "removeEventListener",
            "dispatchEvent",
            "when",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("RTCIceTransport", implemented, .{
            .{ "role", "get_role", null },
            .{ "component", "get_component", null },
            .{ "state", "get_state", null },
            .{ "gatheringState", "get_gatheringState", null },
            .{ "onstatechange", "get_onstatechange", "set_onstatechange" },
            .{ "ongatheringstatechange", "get_ongatheringstatechange", "set_ongatheringstatechange" },
            .{ "onselectedcandidatepairchange", "get_onselectedcandidatepairchange", "set_onselectedcandidatepairchange" },
            .{ "onerror", "get_onerror", "set_onerror" },
            .{ "onicecandidate", "get_onicecandidate", "set_onicecandidate" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("RTCIceTransport", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
        /// Member-level [Exposed] overrides; unlisted members inherit the interface.
        pub const exposed_members = .{
            .{ "onerror", .{"Window"} },
            .{ "onicecandidate", .{"Window"} },
            .{ "gather", .{"Window"} },
            .{ "start", .{"Window"} },
            .{ "stop", .{"Window"} },
            .{ "addRemoteCandidate", .{"Window"} },
        };
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*RTCIceTransportImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_component = if (implemented.get_component) &get_component else null,
        .get_gatheringState = if (implemented.get_gatheringState) &get_gatheringState else null,
        .get_onerror = if (implemented.get_onerror) &get_onerror else null,
        .get_ongatheringstatechange = if (implemented.get_ongatheringstatechange) &get_ongatheringstatechange else null,
        .get_onicecandidate = if (implemented.get_onicecandidate) &get_onicecandidate else null,
        .get_onselectedcandidatepairchange = if (implemented.get_onselectedcandidatepairchange) &get_onselectedcandidatepairchange else null,
        .get_onstatechange = if (implemented.get_onstatechange) &get_onstatechange else null,
        .get_role = if (implemented.get_role) &get_role else null,
        .get_state = if (implemented.get_state) &get_state else null,

        .set_onerror = if (implemented.set_onerror) &set_onerror else null,
        .set_ongatheringstatechange = if (implemented.set_ongatheringstatechange) &set_ongatheringstatechange else null,
        .set_onicecandidate = if (implemented.set_onicecandidate) &set_onicecandidate else null,
        .set_onselectedcandidatepairchange = if (implemented.set_onselectedcandidatepairchange) &set_onselectedcandidatepairchange else null,
        .set_onstatechange = if (implemented.set_onstatechange) &set_onstatechange else null,

        .call_addRemoteCandidate = if (implemented.call_addRemoteCandidate) &call_addRemoteCandidate else null,
        .call_gather = if (implemented.call_gather) &call_gather else null,
        .call_getLocalCandidates = if (implemented.call_getLocalCandidates) &call_getLocalCandidates else null,
        .call_getLocalParameters = if (implemented.call_getLocalParameters) &call_getLocalParameters else null,
        .call_getRemoteCandidates = if (implemented.call_getRemoteCandidates) &call_getRemoteCandidates else null,
        .call_getRemoteParameters = if (implemented.call_getRemoteParameters) &call_getRemoteParameters else null,
        .call_getSelectedCandidatePair = if (implemented.call_getSelectedCandidatePair) &call_getSelectedCandidatePair else null,
        .call_start = if (implemented.call_start) &call_start else null,
        .call_stop = if (implemented.call_stop) &call_stop else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("RTCIceTransport has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(RTCIceTransportImpl, "init") and @hasDecl(RTCIceTransportImpl, "initOwn")) @compileError("RTCIceTransportImpl defines both init and initOwn");
        if (comptime @hasDecl(RTCIceTransportImpl, "init")) return RTCIceTransportImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(RTCIceTransportImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try RTCIceTransportImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(RTCIceTransportImpl, "init")) return false;
        if (comptime @hasDecl(RTCIceTransportImpl, "construction_args")) {
            inline for (RTCIceTransportImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(RTCIceTransportImpl, "deinit") and @hasDecl(RTCIceTransportImpl, "deinitOwn")) @compileError("RTCIceTransportImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(RTCIceTransportImpl, "deinit")) return RTCIceTransportImpl.deinit(instance);
        if (comptime @hasDecl(RTCIceTransportImpl, "deinitOwn")) RTCIceTransportImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "RTCIceTransport")) {
            if (comptime @hasDecl(impls.RTCIceTransport, "installHooks")) impls.RTCIceTransport.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 0;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("RTCIceTransportImpl declares no call_constructor: RTCIceTransport's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(RTCIceTransportImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try RTCIceTransportImpl.call_constructor(instance);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try RTCIceTransportImpl.call_constructor(ctx);
        }
    }

    pub fn get_role(instance: *runtime.Instance) anyerror!RTCIceRole {
        if (comptime !implemented.get_role) @compileError("RTCIceTransportImpl declares no get_role: RTCIceTransport.role is not implemented");
        return try RTCIceTransportImpl.get_role(instance);
    }

    pub fn get_component(instance: *runtime.Instance) anyerror!RTCIceComponent {
        if (comptime !implemented.get_component) @compileError("RTCIceTransportImpl declares no get_component: RTCIceTransport.component is not implemented");
        return try RTCIceTransportImpl.get_component(instance);
    }

    pub fn get_state(instance: *runtime.Instance) anyerror!RTCIceTransportState {
        if (comptime !implemented.get_state) @compileError("RTCIceTransportImpl declares no get_state: RTCIceTransport.state is not implemented");
        return try RTCIceTransportImpl.get_state(instance);
    }

    pub fn get_gatheringState(instance: *runtime.Instance) anyerror!RTCIceGathererState {
        if (comptime !implemented.get_gatheringState) @compileError("RTCIceTransportImpl declares no get_gatheringState: RTCIceTransport.gatheringState is not implemented");
        return try RTCIceTransportImpl.get_gatheringState(instance);
    }

    const event_handlers = @import("dom").event_handlers;

    pub fn get_onstatechange(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(RTCIceTransportImpl, "get_onstatechange")) @compileError("RTCIceTransportImpl.get_onstatechange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onstatechange");
    }

    pub fn set_onstatechange(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(RTCIceTransportImpl, "set_onstatechange")) @compileError("RTCIceTransportImpl.set_onstatechange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onstatechange", value);
    }

    pub fn get_ongatheringstatechange(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(RTCIceTransportImpl, "get_ongatheringstatechange")) @compileError("RTCIceTransportImpl.get_ongatheringstatechange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "ongatheringstatechange");
    }

    pub fn set_ongatheringstatechange(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(RTCIceTransportImpl, "set_ongatheringstatechange")) @compileError("RTCIceTransportImpl.set_ongatheringstatechange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "ongatheringstatechange", value);
    }

    pub fn get_onselectedcandidatepairchange(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(RTCIceTransportImpl, "get_onselectedcandidatepairchange")) @compileError("RTCIceTransportImpl.get_onselectedcandidatepairchange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onselectedcandidatepairchange");
    }

    pub fn set_onselectedcandidatepairchange(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(RTCIceTransportImpl, "set_onselectedcandidatepairchange")) @compileError("RTCIceTransportImpl.set_onselectedcandidatepairchange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onselectedcandidatepairchange", value);
    }

    /// Extended attributes: [Exposed=Window]
    pub fn get_onerror(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(RTCIceTransportImpl, "get_onerror")) @compileError("RTCIceTransportImpl.get_onerror was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onerror");
    }

    /// Extended attributes: [Exposed=Window]
    pub fn set_onerror(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(RTCIceTransportImpl, "set_onerror")) @compileError("RTCIceTransportImpl.set_onerror was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onerror", value);
    }

    /// Extended attributes: [Exposed=Window]
    pub fn get_onicecandidate(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(RTCIceTransportImpl, "get_onicecandidate")) @compileError("RTCIceTransportImpl.get_onicecandidate was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onicecandidate");
    }

    /// Extended attributes: [Exposed=Window]
    pub fn set_onicecandidate(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(RTCIceTransportImpl, "set_onicecandidate")) @compileError("RTCIceTransportImpl.set_onicecandidate was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onicecandidate", value);
    }

    /// Extended attributes: [Exposed=Window]
    pub fn call_addRemoteCandidate(instance: *runtime.Instance, remoteCandidate: webidl.Opt(RTCIceCandidateInit)) anyerror!void {
        if (comptime !implemented.call_addRemoteCandidate) @compileError("RTCIceTransportImpl declares no call_addRemoteCandidate: RTCIceTransport.addRemoteCandidate is not implemented");

        return try RTCIceTransportImpl.call_addRemoteCandidate(instance, remoteCandidate);
    }

    pub fn call_getLocalParameters(instance: *runtime.Instance) anyerror!?RTCIceParameters {
        if (comptime !implemented.call_getLocalParameters) @compileError("RTCIceTransportImpl declares no call_getLocalParameters: RTCIceTransport.getLocalParameters is not implemented");
        return try RTCIceTransportImpl.call_getLocalParameters(instance);
    }

    pub fn call_getRemoteCandidates(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getRemoteCandidates) @compileError("RTCIceTransportImpl declares no call_getRemoteCandidates: RTCIceTransport.getRemoteCandidates is not implemented");
        return try RTCIceTransportImpl.call_getRemoteCandidates(instance);
    }

    /// Extended attributes: [Exposed=Window]
    pub fn call_stop(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_stop) @compileError("RTCIceTransportImpl declares no call_stop: RTCIceTransport.stop is not implemented");
        return try RTCIceTransportImpl.call_stop(instance);
    }

    pub fn call_getRemoteParameters(instance: *runtime.Instance) anyerror!?RTCIceParameters {
        if (comptime !implemented.call_getRemoteParameters) @compileError("RTCIceTransportImpl declares no call_getRemoteParameters: RTCIceTransport.getRemoteParameters is not implemented");
        return try RTCIceTransportImpl.call_getRemoteParameters(instance);
    }

    /// Extended attributes: [Exposed=Window]
    pub fn call_start(instance: *runtime.Instance, remoteParameters: webidl.Opt(RTCIceParameters), role: webidl.Opt(RTCIceRole)) anyerror!void {
        if (comptime !implemented.call_start) @compileError("RTCIceTransportImpl declares no call_start: RTCIceTransport.start is not implemented");

        return try RTCIceTransportImpl.call_start(instance, remoteParameters, role);
    }

    /// Extended attributes: [Exposed=Window]
    pub fn call_gather(instance: *runtime.Instance, options: webidl.Opt(RTCIceGatherOptions)) anyerror!void {
        if (comptime !implemented.call_gather) @compileError("RTCIceTransportImpl declares no call_gather: RTCIceTransport.gather is not implemented");

        return try RTCIceTransportImpl.call_gather(instance, options);
    }

    pub fn call_getSelectedCandidatePair(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.call_getSelectedCandidatePair) @compileError("RTCIceTransportImpl declares no call_getSelectedCandidatePair: RTCIceTransport.getSelectedCandidatePair is not implemented");
        return try RTCIceTransportImpl.call_getSelectedCandidatePair(instance);
    }

    pub fn call_getLocalCandidates(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getLocalCandidates) @compileError("RTCIceTransportImpl declares no call_getLocalCandidates: RTCIceTransport.getLocalCandidates is not implemented");
        return try RTCIceTransportImpl.call_getLocalCandidates(instance);
    }

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{ "set_onstatechange", "set_ongatheringstatechange", "set_onselectedcandidatepairchange", "set_onerror", "set_onicecandidate" };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_role = false, // RTCIceTransportImpl.get_role is a NotImplemented stub
        .get_component = false, // RTCIceTransportImpl.get_component is a NotImplemented stub
        .get_state = false, // RTCIceTransportImpl.get_state is a NotImplemented stub
        .get_gatheringState = false, // RTCIceTransportImpl.get_gatheringState is a NotImplemented stub
        .get_onstatechange = true,
        .set_onstatechange = true,
        .get_ongatheringstatechange = true,
        .set_ongatheringstatechange = true,
        .get_onselectedcandidatepairchange = true,
        .set_onselectedcandidatepairchange = true,
        .get_onerror = true,
        .set_onerror = true,
        .get_onicecandidate = true,
        .set_onicecandidate = true,
        .call_addRemoteCandidate = false, // RTCIceTransportImpl.call_addRemoteCandidate is a NotImplemented stub
        .call_getLocalParameters = @hasDecl(RTCIceTransportImpl, "call_getLocalParameters"),
        .call_getRemoteCandidates = false, // RTCIceTransportImpl.call_getRemoteCandidates is a NotImplemented stub
        .call_stop = false, // RTCIceTransportImpl.call_stop is a NotImplemented stub
        .call_getRemoteParameters = @hasDecl(RTCIceTransportImpl, "call_getRemoteParameters"),
        .call_start = false, // RTCIceTransportImpl.call_start is a NotImplemented stub
        .call_gather = false, // RTCIceTransportImpl.call_gather is a NotImplemented stub
        .call_getSelectedCandidatePair = @hasDecl(RTCIceTransportImpl, "call_getSelectedCandidatePair"),
        .call_getLocalCandidates = false, // RTCIceTransportImpl.call_getLocalCandidates is a NotImplemented stub
        .call_constructor = @hasDecl(RTCIceTransportImpl, "call_constructor"),
    };
};
