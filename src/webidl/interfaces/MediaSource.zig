//! Generated from: media-source.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const MediaSourceImpl = @import("impls").MediaSource;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const EventTarget = @import("interfaces").EventTarget;
const EndOfStreamError = @import("enums").EndOfStreamError;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const MediaSourceHandle = @import("interfaces").MediaSourceHandle;
const Observable = @import("interfaces").Observable;
const Event = @import("interfaces").Event;
const SourceBufferList = @import("interfaces").SourceBufferList;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const SourceBuffer = @import("interfaces").SourceBuffer;
const EventListener = @import("interfaces").EventListener;
const ReadyState = @import("enums").ReadyState;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const EventHandler = @import("typedefs").EventHandler;
const DOMString = @import("typedefs").DOMString;

pub const MediaSource = struct {
    pub const Meta = struct {
        pub const name = "MediaSource";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = EventTarget.State;
        pub const ParentInterface = EventTarget;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier_list = &.{ "Window", "DedicatedWorker" } } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{
            .Window = true,
            .DedicatedWorker = true,
        };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("MediaSource", implemented, .{
            .{ "handle", "get_handle", null },
            .{ "sourceBuffers", "get_sourceBuffers", null },
            .{ "activeSourceBuffers", "get_activeSourceBuffers", null },
            .{ "readyState", "get_readyState", null },
            .{ "duration", "get_duration", "set_duration" },
            .{ "onsourceopen", "get_onsourceopen", "set_onsourceopen" },
            .{ "onsourceended", "get_onsourceended", "set_onsourceended" },
            .{ "onsourceclose", "get_onsourceclose", "set_onsourceclose" },
        });

        /// [SameObject] attributes whose child the owner keeps (in its State, its rare
        /// data or its impl): the binding ties the child's wrapper to the owner's.
        pub const same_object_attributes = .{
            "handle",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "addSourceBuffer", "call_addSourceBuffer", 1 },
            .{ "removeSourceBuffer", "call_removeSourceBuffer", 1 },
            .{ "endOfStream", "call_endOfStream", 0 },
            .{ "setLiveSeekableRange", "call_setLiveSeekableRange", 2 },
            .{ "clearLiveSeekableRange", "call_clearLiveSeekableRange", 0 },
        });

        /// Static method binding hints for V8Interface (JS name, Zig function name, arity)
        pub const static_methods = webidl.exposure.operations(implemented, .{
            .{ "isTypeSupported", "call_static_isTypeSupported", 1 },
        });

        /// Static attribute binding hints for V8Interface (JS name, getter fn name, setter fn name or null)
        pub const static_properties = webidl.exposure.attributes("MediaSource", implemented, .{
            .{ "canConstructInDedicatedWorker", "get_static_canConstructInDedicatedWorker", null },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "addSourceBuffer",
            "removeSourceBuffer",
            "endOfStream",
            "setLiveSeekableRange",
            "clearLiveSeekableRange",
            "isTypeSupported",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "addEventListener",
            "removeEventListener",
            "dispatchEvent",
            "when",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("MediaSource", implemented, .{
            .{ "handle", "get_handle", null },
            .{ "sourceBuffers", "get_sourceBuffers", null },
            .{ "activeSourceBuffers", "get_activeSourceBuffers", null },
            .{ "readyState", "get_readyState", null },
            .{ "duration", "get_duration", "set_duration" },
            .{ "onsourceopen", "get_onsourceopen", "set_onsourceopen" },
            .{ "onsourceended", "get_onsourceended", "set_onsourceended" },
            .{ "onsourceclose", "get_onsourceclose", "set_onsourceclose" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("MediaSource", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
        /// Member-level [Exposed] overrides; unlisted members inherit the interface.
        pub const exposed_members = .{
            .{ "handle", .{"DedicatedWorker"} },
        };
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            cached_handle: ?*runtime.Instance = null,
            _internal: ?*MediaSourceImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_activeSourceBuffers = if (implemented.get_activeSourceBuffers) &get_activeSourceBuffers else null,
        .get_duration = if (implemented.get_duration) &get_duration else null,
        .get_handle = if (implemented.get_handle) &get_handle else null,
        .get_onsourceclose = if (implemented.get_onsourceclose) &get_onsourceclose else null,
        .get_onsourceended = if (implemented.get_onsourceended) &get_onsourceended else null,
        .get_onsourceopen = if (implemented.get_onsourceopen) &get_onsourceopen else null,
        .get_readyState = if (implemented.get_readyState) &get_readyState else null,
        .get_sourceBuffers = if (implemented.get_sourceBuffers) &get_sourceBuffers else null,

        .set_duration = if (implemented.set_duration) &set_duration else null,
        .set_onsourceclose = if (implemented.set_onsourceclose) &set_onsourceclose else null,
        .set_onsourceended = if (implemented.set_onsourceended) &set_onsourceended else null,
        .set_onsourceopen = if (implemented.set_onsourceopen) &set_onsourceopen else null,

        .call_addSourceBuffer = if (implemented.call_addSourceBuffer) &call_addSourceBuffer else null,
        .call_clearLiveSeekableRange = if (implemented.call_clearLiveSeekableRange) &call_clearLiveSeekableRange else null,
        .call_endOfStream = if (implemented.call_endOfStream) &call_endOfStream else null,
        .call_removeSourceBuffer = if (implemented.call_removeSourceBuffer) &call_removeSourceBuffer else null,
        .call_setLiveSeekableRange = if (implemented.call_setLiveSeekableRange) &call_setLiveSeekableRange else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("MediaSource has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(MediaSourceImpl, "init") and @hasDecl(MediaSourceImpl, "initOwn")) @compileError("MediaSourceImpl defines both init and initOwn");
        if (comptime @hasDecl(MediaSourceImpl, "init")) return MediaSourceImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(MediaSourceImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try MediaSourceImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(MediaSourceImpl, "init")) return false;
        if (comptime @hasDecl(MediaSourceImpl, "construction_args")) {
            inline for (MediaSourceImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(MediaSourceImpl, "deinit") and @hasDecl(MediaSourceImpl, "deinitOwn")) @compileError("MediaSourceImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(MediaSourceImpl, "deinit")) return MediaSourceImpl.deinit(instance);
        if (comptime @hasDecl(MediaSourceImpl, "deinitOwn")) MediaSourceImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "MediaSource")) {
            if (comptime @hasDecl(impls.MediaSource, "installHooks")) impls.MediaSource.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 0;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("MediaSourceImpl declares no call_constructor: MediaSource's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(MediaSourceImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try MediaSourceImpl.call_constructor(instance);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try MediaSourceImpl.call_constructor(ctx);
        }
    }

    /// Extended attributes: [SameObject], [Exposed=DedicatedWorker]
    pub fn get_handle(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_handle) @compileError("MediaSourceImpl declares no get_handle: MediaSource.handle is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_handle) |cached| {
            return cached;
        }
        const value = try MediaSourceImpl.get_handle(instance);
        try @import("dom").same_object_cache.made(instance, value, "handle", .impl_keeps);
        state.own.cached_handle = value;
        return value;
    }

    pub fn get_sourceBuffers(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_sourceBuffers) @compileError("MediaSourceImpl declares no get_sourceBuffers: MediaSource.sourceBuffers is not implemented");
        return try MediaSourceImpl.get_sourceBuffers(instance);
    }

    pub fn get_activeSourceBuffers(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_activeSourceBuffers) @compileError("MediaSourceImpl declares no get_activeSourceBuffers: MediaSource.activeSourceBuffers is not implemented");
        return try MediaSourceImpl.get_activeSourceBuffers(instance);
    }

    pub fn get_readyState(instance: *runtime.Instance) anyerror!ReadyState {
        if (comptime !implemented.get_readyState) @compileError("MediaSourceImpl declares no get_readyState: MediaSource.readyState is not implemented");
        return try MediaSourceImpl.get_readyState(instance);
    }

    pub fn get_duration(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_duration) @compileError("MediaSourceImpl declares no get_duration: MediaSource.duration is not implemented");
        return try MediaSourceImpl.get_duration(instance);
    }

    pub fn set_duration(instance: *runtime.Instance, value: f64) anyerror!void {
        if (comptime !implemented.set_duration) @compileError("MediaSourceImpl declares no set_duration: MediaSource.duration is not implemented");
        try MediaSourceImpl.set_duration(instance, value);
    }

    const event_handlers = @import("dom").event_handlers;

    pub fn get_onsourceopen(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(MediaSourceImpl, "get_onsourceopen")) @compileError("MediaSourceImpl.get_onsourceopen was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onsourceopen");
    }

    pub fn set_onsourceopen(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(MediaSourceImpl, "set_onsourceopen")) @compileError("MediaSourceImpl.set_onsourceopen was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onsourceopen", value);
    }

    pub fn get_onsourceended(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(MediaSourceImpl, "get_onsourceended")) @compileError("MediaSourceImpl.get_onsourceended was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onsourceended");
    }

    pub fn set_onsourceended(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(MediaSourceImpl, "set_onsourceended")) @compileError("MediaSourceImpl.set_onsourceended was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onsourceended", value);
    }

    pub fn get_onsourceclose(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(MediaSourceImpl, "get_onsourceclose")) @compileError("MediaSourceImpl.get_onsourceclose was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onsourceclose");
    }

    pub fn set_onsourceclose(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(MediaSourceImpl, "set_onsourceclose")) @compileError("MediaSourceImpl.set_onsourceclose was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onsourceclose", value);
    }

    pub fn get_static_canConstructInDedicatedWorker(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_static_canConstructInDedicatedWorker) @compileError("MediaSourceImpl declares no get_static_canConstructInDedicatedWorker: MediaSource.canConstructInDedicatedWorker is not implemented");
        return try MediaSourceImpl.get_static_canConstructInDedicatedWorker(instance);
    }

    pub fn call_setLiveSeekableRange(instance: *runtime.Instance, start: f64, end: f64) anyerror!void {
        if (comptime !implemented.call_setLiveSeekableRange) @compileError("MediaSourceImpl declares no call_setLiveSeekableRange: MediaSource.setLiveSeekableRange is not implemented");

        return try MediaSourceImpl.call_setLiveSeekableRange(instance, start, end);
    }

    pub fn call_clearLiveSeekableRange(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_clearLiveSeekableRange) @compileError("MediaSourceImpl declares no call_clearLiveSeekableRange: MediaSource.clearLiveSeekableRange is not implemented");
        return try MediaSourceImpl.call_clearLiveSeekableRange(instance);
    }

    pub fn call_static_isTypeSupported(instance: *runtime.Instance, @"type": runtime.DOMString) anyerror!bool {
        if (comptime !implemented.call_static_isTypeSupported) @compileError("MediaSourceImpl declares no call_static_isTypeSupported: MediaSource.isTypeSupported is not implemented");

        return try MediaSourceImpl.call_static_isTypeSupported(instance, @"type");
    }

    pub fn call_removeSourceBuffer(instance: *runtime.Instance, sourceBuffer: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_removeSourceBuffer) @compileError("MediaSourceImpl declares no call_removeSourceBuffer: MediaSource.removeSourceBuffer is not implemented");

        return try MediaSourceImpl.call_removeSourceBuffer(instance, sourceBuffer);
    }

    pub fn call_endOfStream(instance: *runtime.Instance, @"error": webidl.Opt(EndOfStreamError)) anyerror!void {
        if (comptime !implemented.call_endOfStream) @compileError("MediaSourceImpl declares no call_endOfStream: MediaSource.endOfStream is not implemented");

        return try MediaSourceImpl.call_endOfStream(instance, @"error");
    }

    pub fn call_addSourceBuffer(instance: *runtime.Instance, @"type": runtime.DOMString) anyerror!*runtime.Instance {
        if (comptime !implemented.call_addSourceBuffer) @compileError("MediaSourceImpl declares no call_addSourceBuffer: MediaSource.addSourceBuffer is not implemented");

        return try MediaSourceImpl.call_addSourceBuffer(instance, @"type");
    }

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{ "set_onsourceopen", "set_onsourceended", "set_onsourceclose" };

    /// WebIDL `double` and `float` (not `unrestricted`): the values NaN and
    /// the infinities throw a TypeError for (bit i = argument i; an attribute
    /// setter's value is bit 0).
    pub const restricted_floats = .{
        .{ "call_setLiveSeekableRange", 0b11 },
    };

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "call_removeSourceBuffer", 0, "SourceBuffer" },
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_handle = false, // MediaSourceImpl.get_handle is a NotImplemented stub
        .get_sourceBuffers = false, // MediaSourceImpl.get_sourceBuffers is a NotImplemented stub
        .get_activeSourceBuffers = false, // MediaSourceImpl.get_activeSourceBuffers is a NotImplemented stub
        .get_readyState = false, // MediaSourceImpl.get_readyState is a NotImplemented stub
        .get_duration = false, // MediaSourceImpl.get_duration is a NotImplemented stub
        .set_duration = false, // MediaSourceImpl.set_duration is a NotImplemented stub
        .get_onsourceopen = true,
        .set_onsourceopen = true,
        .get_onsourceended = true,
        .set_onsourceended = true,
        .get_onsourceclose = true,
        .set_onsourceclose = true,
        .get_static_canConstructInDedicatedWorker = @hasDecl(MediaSourceImpl, "get_static_canConstructInDedicatedWorker"),
        .call_setLiveSeekableRange = false, // MediaSourceImpl.call_setLiveSeekableRange is a NotImplemented stub
        .call_clearLiveSeekableRange = false, // MediaSourceImpl.call_clearLiveSeekableRange is a NotImplemented stub
        .call_static_isTypeSupported = @hasDecl(MediaSourceImpl, "call_static_isTypeSupported"),
        .call_removeSourceBuffer = false, // MediaSourceImpl.call_removeSourceBuffer is a NotImplemented stub
        .call_endOfStream = false, // MediaSourceImpl.call_endOfStream is a NotImplemented stub
        .call_addSourceBuffer = false, // MediaSourceImpl.call_addSourceBuffer is a NotImplemented stub
        .call_constructor = @hasDecl(MediaSourceImpl, "call_constructor"),
    };
};
