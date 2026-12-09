//! Generated from: webrtc.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const RTCSctpTransportImpl = @import("impls").RTCSctpTransport;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const EventTarget = @import("interfaces").EventTarget;
const DOMString = @import("typedefs").DOMString;
const RTCSctpTransportState = @import("enums").RTCSctpTransportState;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const Event = @import("interfaces").Event;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const RTCDtlsTransport = @import("interfaces").RTCDtlsTransport;
const EventListener = @import("interfaces").EventListener;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const EventHandler = @import("typedefs").EventHandler;
const Observable = @import("interfaces").Observable;

pub const RTCSctpTransport = struct {
    pub const Meta = struct {
        pub const name = "RTCSctpTransport";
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
        pub const properties = webidl.exposure.attributes("RTCSctpTransport", implemented, .{
            .{ "transport", "get_transport", null },
            .{ "state", "get_state", null },
            .{ "maxMessageSize", "get_maxMessageSize", null },
            .{ "maxChannels", "get_maxChannels", null },
            .{ "onstatechange", "get_onstatechange", "set_onstatechange" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "addEventListener",
            "removeEventListener",
            "dispatchEvent",
            "when",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("RTCSctpTransport", implemented, .{
            .{ "transport", "get_transport", null },
            .{ "state", "get_state", null },
            .{ "maxMessageSize", "get_maxMessageSize", null },
            .{ "maxChannels", "get_maxChannels", null },
            .{ "onstatechange", "get_onstatechange", "set_onstatechange" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("RTCSctpTransport", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*RTCSctpTransportImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_maxChannels = if (implemented.get_maxChannels) &get_maxChannels else null,
        .get_maxMessageSize = if (implemented.get_maxMessageSize) &get_maxMessageSize else null,
        .get_onstatechange = if (implemented.get_onstatechange) &get_onstatechange else null,
        .get_state = if (implemented.get_state) &get_state else null,
        .get_transport = if (implemented.get_transport) &get_transport else null,

        .set_onstatechange = if (implemented.set_onstatechange) &set_onstatechange else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("RTCSctpTransport has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(RTCSctpTransportImpl, "init") and @hasDecl(RTCSctpTransportImpl, "initOwn")) @compileError("RTCSctpTransportImpl defines both init and initOwn");
        if (comptime @hasDecl(RTCSctpTransportImpl, "init")) return RTCSctpTransportImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(RTCSctpTransportImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try RTCSctpTransportImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(RTCSctpTransportImpl, "init")) return false;
        if (comptime @hasDecl(RTCSctpTransportImpl, "construction_args")) {
            inline for (RTCSctpTransportImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(RTCSctpTransportImpl, "deinit") and @hasDecl(RTCSctpTransportImpl, "deinitOwn")) @compileError("RTCSctpTransportImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(RTCSctpTransportImpl, "deinit")) return RTCSctpTransportImpl.deinit(instance);
        if (comptime @hasDecl(RTCSctpTransportImpl, "deinitOwn")) RTCSctpTransportImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "RTCSctpTransport")) {
            if (comptime @hasDecl(impls.RTCSctpTransport, "installHooks")) impls.RTCSctpTransport.installHooks();
        }
    }

    pub fn get_transport(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_transport) @compileError("RTCSctpTransportImpl declares no get_transport: RTCSctpTransport.transport is not implemented");
        return try RTCSctpTransportImpl.get_transport(instance);
    }

    pub fn get_state(instance: *runtime.Instance) anyerror!RTCSctpTransportState {
        if (comptime !implemented.get_state) @compileError("RTCSctpTransportImpl declares no get_state: RTCSctpTransport.state is not implemented");
        return try RTCSctpTransportImpl.get_state(instance);
    }

    pub fn get_maxMessageSize(instance: *runtime.Instance) anyerror!?f64 {
        if (comptime !implemented.get_maxMessageSize) @compileError("RTCSctpTransportImpl declares no get_maxMessageSize: RTCSctpTransport.maxMessageSize is not implemented");
        return try RTCSctpTransportImpl.get_maxMessageSize(instance);
    }

    pub fn get_maxChannels(instance: *runtime.Instance) anyerror!?u16 {
        if (comptime !implemented.get_maxChannels) @compileError("RTCSctpTransportImpl declares no get_maxChannels: RTCSctpTransport.maxChannels is not implemented");
        return try RTCSctpTransportImpl.get_maxChannels(instance);
    }

    const event_handlers = @import("dom").event_handlers;

    pub fn get_onstatechange(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(RTCSctpTransportImpl, "get_onstatechange")) @compileError("RTCSctpTransportImpl.get_onstatechange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onstatechange");
    }

    pub fn set_onstatechange(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(RTCSctpTransportImpl, "set_onstatechange")) @compileError("RTCSctpTransportImpl.set_onstatechange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onstatechange", value);
    }

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{"set_onstatechange"};

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_transport = false, // RTCSctpTransportImpl.get_transport is a NotImplemented stub
        .get_state = false, // RTCSctpTransportImpl.get_state is a NotImplemented stub
        .get_maxMessageSize = false, // RTCSctpTransportImpl.get_maxMessageSize is a NotImplemented stub
        .get_maxChannels = @hasDecl(RTCSctpTransportImpl, "get_maxChannels"),
        .get_onstatechange = true,
        .set_onstatechange = true,
    };
};
