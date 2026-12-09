//! Generated from: webcodecs.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const AudioDecoderImpl = @import("impls").AudioDecoder;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const EventTarget = @import("interfaces").EventTarget;
const DOMString = @import("typedefs").DOMString;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const CodecState = @import("enums").CodecState;
const AudioDecoderConfig = @import("dictionaries").AudioDecoderConfig;
const Observable = @import("interfaces").Observable;
const Event = @import("interfaces").Event;
const AudioDecoderInit = @import("dictionaries").AudioDecoderInit;
const EncodedAudioChunk = @import("interfaces").EncodedAudioChunk;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const EventListener = @import("interfaces").EventListener;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const EventHandler = @import("typedefs").EventHandler;
const AudioDecoderSupport = @import("dictionaries").AudioDecoderSupport;

pub const AudioDecoder = struct {
    pub const Meta = struct {
        pub const name = "AudioDecoder";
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
        pub const properties = webidl.exposure.attributes("AudioDecoder", implemented, .{
            .{ "state", "get_state", null },
            .{ "decodeQueueSize", "get_decodeQueueSize", null },
            .{ "ondequeue", "get_ondequeue", "set_ondequeue" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "configure", "call_configure", 1 },
            .{ "decode", "call_decode", 1 },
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
            "decode",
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
        pub const eager_properties = webidl.exposure.attributes("AudioDecoder", implemented, .{
            .{ "state", "get_state", null },
            .{ "decodeQueueSize", "get_decodeQueueSize", null },
            .{ "ondequeue", "get_ondequeue", "set_ondequeue" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("AudioDecoder", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*AudioDecoderImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_decodeQueueSize = if (implemented.get_decodeQueueSize) &get_decodeQueueSize else null,
        .get_ondequeue = if (implemented.get_ondequeue) &get_ondequeue else null,
        .get_state = if (implemented.get_state) &get_state else null,

        .set_ondequeue = if (implemented.set_ondequeue) &set_ondequeue else null,

        .call_close = if (implemented.call_close) &call_close else null,
        .call_configure = if (implemented.call_configure) &call_configure else null,
        .call_decode = if (implemented.call_decode) &call_decode else null,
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
            if (comptime !takesConstructionArg(field_name)) @compileError("AudioDecoder has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(AudioDecoderImpl, "init") and @hasDecl(AudioDecoderImpl, "initOwn")) @compileError("AudioDecoderImpl defines both init and initOwn");
        if (comptime @hasDecl(AudioDecoderImpl, "init")) return AudioDecoderImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(AudioDecoderImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try AudioDecoderImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(AudioDecoderImpl, "init")) return false;
        if (comptime @hasDecl(AudioDecoderImpl, "construction_args")) {
            inline for (AudioDecoderImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(AudioDecoderImpl, "deinit") and @hasDecl(AudioDecoderImpl, "deinitOwn")) @compileError("AudioDecoderImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(AudioDecoderImpl, "deinit")) return AudioDecoderImpl.deinit(instance);
        if (comptime @hasDecl(AudioDecoderImpl, "deinitOwn")) AudioDecoderImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "AudioDecoder")) {
            if (comptime @hasDecl(impls.AudioDecoder, "installHooks")) impls.AudioDecoder.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 1;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, init_data: AudioDecoderInit) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("AudioDecoderImpl declares no call_constructor: AudioDecoder's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(AudioDecoderImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try AudioDecoderImpl.call_constructor(instance, init_data);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try AudioDecoderImpl.call_constructor(ctx, init_data);
        }
    }

    pub fn get_state(instance: *runtime.Instance) anyerror!CodecState {
        if (comptime !implemented.get_state) @compileError("AudioDecoderImpl declares no get_state: AudioDecoder.state is not implemented");
        return try AudioDecoderImpl.get_state(instance);
    }

    pub fn get_decodeQueueSize(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_decodeQueueSize) @compileError("AudioDecoderImpl declares no get_decodeQueueSize: AudioDecoder.decodeQueueSize is not implemented");
        return try AudioDecoderImpl.get_decodeQueueSize(instance);
    }

    const event_handlers = @import("dom").event_handlers;

    pub fn get_ondequeue(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(AudioDecoderImpl, "get_ondequeue")) @compileError("AudioDecoderImpl.get_ondequeue was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "ondequeue");
    }

    pub fn set_ondequeue(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(AudioDecoderImpl, "set_ondequeue")) @compileError("AudioDecoderImpl.set_ondequeue was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "ondequeue", value);
    }

    pub fn call_reset(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_reset) @compileError("AudioDecoderImpl declares no call_reset: AudioDecoder.reset is not implemented");
        return try AudioDecoderImpl.call_reset(instance);
    }

    pub fn call_configure(instance: *runtime.Instance, config: AudioDecoderConfig) anyerror!void {
        if (comptime !implemented.call_configure) @compileError("AudioDecoderImpl declares no call_configure: AudioDecoder.configure is not implemented");

        return try AudioDecoderImpl.call_configure(instance, config);
    }

    pub fn call_decode(instance: *runtime.Instance, chunk: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_decode) @compileError("AudioDecoderImpl declares no call_decode: AudioDecoder.decode is not implemented");

        return try AudioDecoderImpl.call_decode(instance, chunk);
    }

    pub fn call_flush(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_flush) @compileError("AudioDecoderImpl declares no call_flush: AudioDecoder.flush is not implemented");
        return try AudioDecoderImpl.call_flush(instance);
    }

    pub fn call_close(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_close) @compileError("AudioDecoderImpl declares no call_close: AudioDecoder.close is not implemented");
        return try AudioDecoderImpl.call_close(instance);
    }

    pub fn call_static_isConfigSupported(instance: *runtime.Instance, config: AudioDecoderConfig) anyerror!runtime.JSValue {
        if (comptime !implemented.call_static_isConfigSupported) @compileError("AudioDecoderImpl declares no call_static_isConfigSupported: AudioDecoder.isConfigSupported is not implemented");

        return try AudioDecoderImpl.call_static_isConfigSupported(instance, config);
    }

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{"set_ondequeue"};

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "call_decode", 0, "EncodedAudioChunk" },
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
        .get_state = false, // AudioDecoderImpl.get_state is a NotImplemented stub
        .get_decodeQueueSize = false, // AudioDecoderImpl.get_decodeQueueSize is a NotImplemented stub
        .get_ondequeue = true,
        .set_ondequeue = true,
        .call_reset = false, // AudioDecoderImpl.call_reset is a NotImplemented stub
        .call_configure = false, // AudioDecoderImpl.call_configure is a NotImplemented stub
        .call_decode = false, // AudioDecoderImpl.call_decode is a NotImplemented stub
        .call_flush = false, // AudioDecoderImpl.call_flush is a NotImplemented stub
        .call_close = false, // AudioDecoderImpl.call_close is a NotImplemented stub
        .call_static_isConfigSupported = false, // AudioDecoderImpl.call_static_isConfigSupported is a NotImplemented stub
        .call_constructor = @hasDecl(AudioDecoderImpl, "call_constructor"),
    };
};
