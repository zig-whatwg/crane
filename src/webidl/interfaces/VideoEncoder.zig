//! Generated from: webcodecs.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const VideoEncoderImpl = @import("impls").VideoEncoder;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const EventTarget = @import("interfaces").EventTarget;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const VideoEncoderEncodeOptions = @import("dictionaries").VideoEncoderEncodeOptions;
const CodecState = @import("enums").CodecState;
const VideoEncoderConfig = @import("dictionaries").VideoEncoderConfig;
const VideoFrame = @import("interfaces").VideoFrame;
const Event = @import("interfaces").Event;
const Observable = @import("interfaces").Observable;
const VideoEncoderSupport = @import("dictionaries").VideoEncoderSupport;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const EventListener = @import("interfaces").EventListener;
const VideoEncoderInit = @import("dictionaries").VideoEncoderInit;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const EventHandler = @import("typedefs").EventHandler;
const DOMString = @import("typedefs").DOMString;

pub const VideoEncoder = struct {
    pub const Meta = struct {
        pub const name = "VideoEncoder";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = EventTarget.State;
        pub const ParentInterface = EventTarget;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier_list = &.{ "Window", "DedicatedWorker" } } },
            .{ .name = "SecureContext" },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{
            .Window = true,
            .DedicatedWorker = true,
        };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("VideoEncoder", implemented, .{
            .{ "state", "get_state", null },
            .{ "encodeQueueSize", "get_encodeQueueSize", null },
            .{ "ondequeue", "get_ondequeue", "set_ondequeue" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "configure", "call_configure", 1 },
            .{ "encode", "call_encode", 1 },
            .{ "flush", "call_flush", 0 },
            .{ "reset", "call_reset", 0 },
            .{ "close", "call_close", 0 },
        });

        /// Static method binding hints for V8Interface (JS name, Zig function name, arity)
        pub const static_methods = webidl.exposure.operations(implemented, .{
            .{ "isConfigSupported", "call_static_isConfigSupported", 1 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "configure",
            "encode",
            "flush",
            "reset",
            "close",
            "isConfigSupported",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "addEventListener",
            "removeEventListener",
            "dispatchEvent",
            "when",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("VideoEncoder", implemented, .{
            .{ "state", "get_state", null },
            .{ "encodeQueueSize", "get_encodeQueueSize", null },
            .{ "ondequeue", "get_ondequeue", "set_ondequeue" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("VideoEncoder", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*VideoEncoderImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_encodeQueueSize = if (implemented.get_encodeQueueSize) &get_encodeQueueSize else null,
        .get_ondequeue = if (implemented.get_ondequeue) &get_ondequeue else null,
        .get_state = if (implemented.get_state) &get_state else null,

        .set_ondequeue = if (implemented.set_ondequeue) &set_ondequeue else null,

        .call_close = if (implemented.call_close) &call_close else null,
        .call_configure = if (implemented.call_configure) &call_configure else null,
        .call_encode = if (implemented.call_encode) &call_encode else null,
        .call_flush = if (implemented.call_flush) &call_flush else null,
        .call_reset = if (implemented.call_reset) &call_reset else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("VideoEncoder has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(VideoEncoderImpl, "init") and @hasDecl(VideoEncoderImpl, "initOwn")) @compileError("VideoEncoderImpl defines both init and initOwn");
        if (comptime @hasDecl(VideoEncoderImpl, "init")) return VideoEncoderImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(VideoEncoderImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try VideoEncoderImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(VideoEncoderImpl, "init")) return false;
        if (comptime @hasDecl(VideoEncoderImpl, "construction_args")) {
            inline for (VideoEncoderImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(VideoEncoderImpl, "deinit") and @hasDecl(VideoEncoderImpl, "deinitOwn")) @compileError("VideoEncoderImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(VideoEncoderImpl, "deinit")) return VideoEncoderImpl.deinit(instance);
        if (comptime @hasDecl(VideoEncoderImpl, "deinitOwn")) VideoEncoderImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "VideoEncoder")) {
            if (comptime @hasDecl(impls.VideoEncoder, "installHooks")) impls.VideoEncoder.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 1;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, init_data: VideoEncoderInit) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("VideoEncoderImpl declares no call_constructor: VideoEncoder's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(VideoEncoderImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try VideoEncoderImpl.call_constructor(instance, init_data);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try VideoEncoderImpl.call_constructor(ctx, init_data);
        }
    }

    pub fn get_state(instance: *runtime.Instance) anyerror!CodecState {
        if (comptime !implemented.get_state) @compileError("VideoEncoderImpl declares no get_state: VideoEncoder.state is not implemented");
        return try VideoEncoderImpl.get_state(instance);
    }

    pub fn get_encodeQueueSize(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_encodeQueueSize) @compileError("VideoEncoderImpl declares no get_encodeQueueSize: VideoEncoder.encodeQueueSize is not implemented");
        return try VideoEncoderImpl.get_encodeQueueSize(instance);
    }

    const event_handlers = @import("dom").event_handlers;

    pub fn get_ondequeue(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(VideoEncoderImpl, "get_ondequeue")) @compileError("VideoEncoderImpl.get_ondequeue was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "ondequeue");
    }

    pub fn set_ondequeue(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(VideoEncoderImpl, "set_ondequeue")) @compileError("VideoEncoderImpl.set_ondequeue was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "ondequeue", value);
    }

    pub fn call_reset(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_reset) @compileError("VideoEncoderImpl declares no call_reset: VideoEncoder.reset is not implemented");
        return try VideoEncoderImpl.call_reset(instance);
    }

    pub fn call_configure(instance: *runtime.Instance, config: VideoEncoderConfig) anyerror!void {
        if (comptime !implemented.call_configure) @compileError("VideoEncoderImpl declares no call_configure: VideoEncoder.configure is not implemented");

        return try VideoEncoderImpl.call_configure(instance, config);
    }

    pub fn call_encode(instance: *runtime.Instance, frame: *runtime.Instance, options: webidl.Opt(VideoEncoderEncodeOptions)) anyerror!void {
        if (comptime !implemented.call_encode) @compileError("VideoEncoderImpl declares no call_encode: VideoEncoder.encode is not implemented");

        return try VideoEncoderImpl.call_encode(instance, frame, options);
    }

    pub fn call_flush(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_flush) @compileError("VideoEncoderImpl declares no call_flush: VideoEncoder.flush is not implemented");
        return try VideoEncoderImpl.call_flush(instance);
    }

    pub fn call_close(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_close) @compileError("VideoEncoderImpl declares no call_close: VideoEncoder.close is not implemented");
        return try VideoEncoderImpl.call_close(instance);
    }

    pub fn call_static_isConfigSupported(instance: *runtime.Instance, config: VideoEncoderConfig) anyerror!runtime.JSValue {
        if (comptime !implemented.call_static_isConfigSupported) @compileError("VideoEncoderImpl declares no call_static_isConfigSupported: VideoEncoder.isConfigSupported is not implemented");

        return try VideoEncoderImpl.call_static_isConfigSupported(instance, config);
    }

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{"set_ondequeue"};

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "call_encode", 0, "VideoFrame" },
    };

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_flush",
        "call_static_isConfigSupported",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_state = false, // VideoEncoderImpl.get_state is a NotImplemented stub
        .get_encodeQueueSize = false, // VideoEncoderImpl.get_encodeQueueSize is a NotImplemented stub
        .get_ondequeue = true,
        .set_ondequeue = true,
        .call_reset = false, // VideoEncoderImpl.call_reset is a NotImplemented stub
        .call_configure = false, // VideoEncoderImpl.call_configure is a NotImplemented stub
        .call_encode = false, // VideoEncoderImpl.call_encode is a NotImplemented stub
        .call_flush = false, // VideoEncoderImpl.call_flush is a NotImplemented stub
        .call_close = false, // VideoEncoderImpl.call_close is a NotImplemented stub
        .call_static_isConfigSupported = false, // VideoEncoderImpl.call_static_isConfigSupported is a NotImplemented stub
        .call_constructor = @hasDecl(VideoEncoderImpl, "call_constructor"),
    };
};
