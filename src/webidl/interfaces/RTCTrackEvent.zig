//! Generated from: webrtc.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const RTCTrackEventImpl = @import("impls").RTCTrackEvent;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const Event = @import("interfaces").Event;
const RTCRtpReceiver = @import("interfaces").RTCRtpReceiver;
const MediaStream = @import("interfaces").MediaStream;
const EventTarget = @import("interfaces").EventTarget;
const RTCTrackEventInit = @import("dictionaries").RTCTrackEventInit;
const MediaStreamTrack = @import("interfaces").MediaStreamTrack;
const DOMHighResTimeStamp = @import("typedefs").DOMHighResTimeStamp;
const EventInit = @import("dictionaries").EventInit;
const DOMString = @import("typedefs").DOMString;
const RTCRtpTransceiver = @import("interfaces").RTCRtpTransceiver;

pub const RTCTrackEvent = struct {
    pub const Meta = struct {
        pub const name = "RTCTrackEvent";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = Event.State;
        pub const ParentInterface = Event;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("RTCTrackEvent", implemented, .{
            .{ "receiver", "get_receiver", null },
            .{ "track", "get_track", null },
            .{ "streams", "get_streams", null },
            .{ "transceiver", "get_transceiver", null },
        });

        /// FrozenArray<T> attributes: their getters return the array as a JSValue, and
        /// the binding gives each isolated world a frozen array of its own.
        pub const frozen_array_attributes = .{
            "streams",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "composedPath",
            "stopPropagation",
            "stopImmediatePropagation",
            "preventDefault",
            "initEvent",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("RTCTrackEvent", implemented, .{
            .{ "receiver", "get_receiver", null },
            .{ "track", "get_track", null },
            .{ "streams", "get_streams", null },
            .{ "transceiver", "get_transceiver", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("RTCTrackEvent", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            cached_streams: ?runtime.JSValue = null,
            _internal: ?*RTCTrackEventImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_receiver = if (implemented.get_receiver) &get_receiver else null,
        .get_streams = if (implemented.get_streams) &get_streams else null,
        .get_track = if (implemented.get_track) &get_track else null,
        .get_transceiver = if (implemented.get_transceiver) &get_transceiver else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("RTCTrackEvent has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(RTCTrackEventImpl, "init") and @hasDecl(RTCTrackEventImpl, "initOwn")) @compileError("RTCTrackEventImpl defines both init and initOwn");
        if (comptime @hasDecl(RTCTrackEventImpl, "init")) return RTCTrackEventImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(RTCTrackEventImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try RTCTrackEventImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(RTCTrackEventImpl, "init")) return false;
        if (comptime @hasDecl(RTCTrackEventImpl, "construction_args")) {
            inline for (RTCTrackEventImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(RTCTrackEventImpl, "deinit") and @hasDecl(RTCTrackEventImpl, "deinitOwn")) @compileError("RTCTrackEventImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(RTCTrackEventImpl, "deinit")) return RTCTrackEventImpl.deinit(instance);
        if (comptime @hasDecl(RTCTrackEventImpl, "deinitOwn")) RTCTrackEventImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "RTCTrackEvent")) {
            if (comptime @hasDecl(impls.RTCTrackEvent, "installHooks")) impls.RTCTrackEvent.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 2;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, @"type": runtime.DOMString, eventInitDict: RTCTrackEventInit) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("RTCTrackEventImpl declares no call_constructor: RTCTrackEvent's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(RTCTrackEventImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try RTCTrackEventImpl.call_constructor(instance, @"type", eventInitDict);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try RTCTrackEventImpl.call_constructor(ctx, @"type", eventInitDict);
        }
    }

    pub fn get_receiver(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_receiver) @compileError("RTCTrackEventImpl declares no get_receiver: RTCTrackEvent.receiver is not implemented");
        return try RTCTrackEventImpl.get_receiver(instance);
    }

    pub fn get_track(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_track) @compileError("RTCTrackEventImpl declares no get_track: RTCTrackEvent.track is not implemented");
        return try RTCTrackEventImpl.get_track(instance);
    }

    /// Extended attributes: [SameObject]
    pub fn get_streams(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_streams) @compileError("RTCTrackEventImpl declares no get_streams: RTCTrackEvent.streams is not implemented");
        return try RTCTrackEventImpl.get_streams(instance);
    }

    pub fn get_transceiver(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_transceiver) @compileError("RTCTrackEventImpl declares no get_transceiver: RTCTrackEvent.transceiver is not implemented");
        return try RTCTrackEventImpl.get_transceiver(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_receiver = false, // RTCTrackEventImpl.get_receiver is a NotImplemented stub
        .get_track = false, // RTCTrackEventImpl.get_track is a NotImplemented stub
        .get_streams = false, // RTCTrackEventImpl.get_streams is a NotImplemented stub
        .get_transceiver = false, // RTCTrackEventImpl.get_transceiver is a NotImplemented stub
        .call_constructor = @hasDecl(RTCTrackEventImpl, "call_constructor"),
    };
};
