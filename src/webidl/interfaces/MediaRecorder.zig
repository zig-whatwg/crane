//! Generated from: mediastream-recording.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const MediaRecorderImpl = @import("impls").MediaRecorder;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const EventTarget = @import("interfaces").EventTarget;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const BitrateMode = @import("enums").BitrateMode;
const MediaRecorderOptions = @import("dictionaries").MediaRecorderOptions;
const Observable = @import("interfaces").Observable;
const Event = @import("interfaces").Event;
const RecordingState = @import("enums").RecordingState;
const MediaStream = @import("interfaces").MediaStream;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const EventListener = @import("interfaces").EventListener;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const DOMString = @import("typedefs").DOMString;
const EventHandler = @import("typedefs").EventHandler;

pub const MediaRecorder = struct {
    pub const Meta = struct {
        pub const name = "MediaRecorder";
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
        pub const properties = webidl.exposure.attributes("MediaRecorder", implemented, .{
            .{ "stream", "get_stream", null },
            .{ "mimeType", "get_mimeType", null },
            .{ "state", "get_state", null },
            .{ "onstart", "get_onstart", "set_onstart" },
            .{ "onstop", "get_onstop", "set_onstop" },
            .{ "ondataavailable", "get_ondataavailable", "set_ondataavailable" },
            .{ "onpause", "get_onpause", "set_onpause" },
            .{ "onresume", "get_onresume", "set_onresume" },
            .{ "onerror", "get_onerror", "set_onerror" },
            .{ "videoBitsPerSecond", "get_videoBitsPerSecond", null },
            .{ "audioBitsPerSecond", "get_audioBitsPerSecond", null },
            .{ "audioBitrateMode", "get_audioBitrateMode", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "start", "call_start", 0 },
            .{ "stop", "call_stop", 0 },
            .{ "pause", "call_pause", 0 },
            .{ "resume", "call_resume", 0 },
            .{ "requestData", "call_requestData", 0 },
        });

        /// Static method binding hints for V8Interface (JS name, Zig function name, arity)
        pub const static_methods = webidl.exposure.operations(implemented, .{
            .{ "isTypeSupported", "call_static_isTypeSupported", 1 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "start",
            "stop",
            "pause",
            "resume",
            "requestData",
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
        pub const eager_properties = webidl.exposure.attributes("MediaRecorder", implemented, .{
            .{ "stream", "get_stream", null },
            .{ "mimeType", "get_mimeType", null },
            .{ "state", "get_state", null },
            .{ "onstart", "get_onstart", "set_onstart" },
            .{ "onstop", "get_onstop", "set_onstop" },
            .{ "ondataavailable", "get_ondataavailable", "set_ondataavailable" },
            .{ "onpause", "get_onpause", "set_onpause" },
            .{ "onresume", "get_onresume", "set_onresume" },
            .{ "onerror", "get_onerror", "set_onerror" },
            .{ "videoBitsPerSecond", "get_videoBitsPerSecond", null },
            .{ "audioBitsPerSecond", "get_audioBitsPerSecond", null },
            .{ "audioBitrateMode", "get_audioBitrateMode", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("MediaRecorder", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*MediaRecorderImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_audioBitrateMode = if (implemented.get_audioBitrateMode) &get_audioBitrateMode else null,
        .get_audioBitsPerSecond = if (implemented.get_audioBitsPerSecond) &get_audioBitsPerSecond else null,
        .get_mimeType = if (implemented.get_mimeType) &get_mimeType else null,
        .get_ondataavailable = if (implemented.get_ondataavailable) &get_ondataavailable else null,
        .get_onerror = if (implemented.get_onerror) &get_onerror else null,
        .get_onpause = if (implemented.get_onpause) &get_onpause else null,
        .get_onresume = if (implemented.get_onresume) &get_onresume else null,
        .get_onstart = if (implemented.get_onstart) &get_onstart else null,
        .get_onstop = if (implemented.get_onstop) &get_onstop else null,
        .get_state = if (implemented.get_state) &get_state else null,
        .get_stream = if (implemented.get_stream) &get_stream else null,
        .get_videoBitsPerSecond = if (implemented.get_videoBitsPerSecond) &get_videoBitsPerSecond else null,

        .set_ondataavailable = if (implemented.set_ondataavailable) &set_ondataavailable else null,
        .set_onerror = if (implemented.set_onerror) &set_onerror else null,
        .set_onpause = if (implemented.set_onpause) &set_onpause else null,
        .set_onresume = if (implemented.set_onresume) &set_onresume else null,
        .set_onstart = if (implemented.set_onstart) &set_onstart else null,
        .set_onstop = if (implemented.set_onstop) &set_onstop else null,

        .call_pause = if (implemented.call_pause) &call_pause else null,
        .call_requestData = if (implemented.call_requestData) &call_requestData else null,
        .call_resume = if (implemented.call_resume) &call_resume else null,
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
            if (comptime !takesConstructionArg(field_name)) @compileError("MediaRecorder has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(MediaRecorderImpl, "init") and @hasDecl(MediaRecorderImpl, "initOwn")) @compileError("MediaRecorderImpl defines both init and initOwn");
        if (comptime @hasDecl(MediaRecorderImpl, "init")) return MediaRecorderImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(MediaRecorderImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try MediaRecorderImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(MediaRecorderImpl, "init")) return false;
        if (comptime @hasDecl(MediaRecorderImpl, "construction_args")) {
            inline for (MediaRecorderImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(MediaRecorderImpl, "deinit") and @hasDecl(MediaRecorderImpl, "deinitOwn")) @compileError("MediaRecorderImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(MediaRecorderImpl, "deinit")) return MediaRecorderImpl.deinit(instance);
        if (comptime @hasDecl(MediaRecorderImpl, "deinitOwn")) MediaRecorderImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "MediaRecorder")) {
            if (comptime @hasDecl(impls.MediaRecorder, "installHooks")) impls.MediaRecorder.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 1;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, stream: *runtime.Instance, options: webidl.Opt(MediaRecorderOptions)) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("MediaRecorderImpl declares no call_constructor: MediaRecorder's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(MediaRecorderImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try MediaRecorderImpl.call_constructor(instance, stream, options);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try MediaRecorderImpl.call_constructor(ctx, stream, options);
        }
    }

    /// WebIDL interface types: the interface each interface-typed constructor
    /// argument converts to (ConstructorArgs variant - "" for a sole
    /// constructor -, argument index, interface).
    pub const constructor_interface_arguments = .{
        .{ "", 0, "MediaStream" },
    };

    pub fn get_stream(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_stream) @compileError("MediaRecorderImpl declares no get_stream: MediaRecorder.stream is not implemented");
        return try MediaRecorderImpl.get_stream(instance);
    }

    pub fn get_mimeType(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_mimeType) @compileError("MediaRecorderImpl declares no get_mimeType: MediaRecorder.mimeType is not implemented");
        return try MediaRecorderImpl.get_mimeType(instance);
    }

    pub fn get_state(instance: *runtime.Instance) anyerror!RecordingState {
        if (comptime !implemented.get_state) @compileError("MediaRecorderImpl declares no get_state: MediaRecorder.state is not implemented");
        return try MediaRecorderImpl.get_state(instance);
    }

    const event_handlers = @import("dom").event_handlers;

    pub fn get_onstart(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(MediaRecorderImpl, "get_onstart")) @compileError("MediaRecorderImpl.get_onstart was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onstart");
    }

    pub fn set_onstart(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(MediaRecorderImpl, "set_onstart")) @compileError("MediaRecorderImpl.set_onstart was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onstart", value);
    }

    pub fn get_onstop(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(MediaRecorderImpl, "get_onstop")) @compileError("MediaRecorderImpl.get_onstop was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onstop");
    }

    pub fn set_onstop(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(MediaRecorderImpl, "set_onstop")) @compileError("MediaRecorderImpl.set_onstop was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onstop", value);
    }

    pub fn get_ondataavailable(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(MediaRecorderImpl, "get_ondataavailable")) @compileError("MediaRecorderImpl.get_ondataavailable was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "ondataavailable");
    }

    pub fn set_ondataavailable(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(MediaRecorderImpl, "set_ondataavailable")) @compileError("MediaRecorderImpl.set_ondataavailable was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "ondataavailable", value);
    }

    pub fn get_onpause(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(MediaRecorderImpl, "get_onpause")) @compileError("MediaRecorderImpl.get_onpause was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onpause");
    }

    pub fn set_onpause(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(MediaRecorderImpl, "set_onpause")) @compileError("MediaRecorderImpl.set_onpause was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onpause", value);
    }

    pub fn get_onresume(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(MediaRecorderImpl, "get_onresume")) @compileError("MediaRecorderImpl.get_onresume was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onresume");
    }

    pub fn set_onresume(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(MediaRecorderImpl, "set_onresume")) @compileError("MediaRecorderImpl.set_onresume was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onresume", value);
    }

    pub fn get_onerror(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(MediaRecorderImpl, "get_onerror")) @compileError("MediaRecorderImpl.get_onerror was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onerror");
    }

    pub fn set_onerror(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(MediaRecorderImpl, "set_onerror")) @compileError("MediaRecorderImpl.set_onerror was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onerror", value);
    }

    pub fn get_videoBitsPerSecond(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_videoBitsPerSecond) @compileError("MediaRecorderImpl declares no get_videoBitsPerSecond: MediaRecorder.videoBitsPerSecond is not implemented");
        return try MediaRecorderImpl.get_videoBitsPerSecond(instance);
    }

    pub fn get_audioBitsPerSecond(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_audioBitsPerSecond) @compileError("MediaRecorderImpl declares no get_audioBitsPerSecond: MediaRecorder.audioBitsPerSecond is not implemented");
        return try MediaRecorderImpl.get_audioBitsPerSecond(instance);
    }

    pub fn get_audioBitrateMode(instance: *runtime.Instance) anyerror!BitrateMode {
        if (comptime !implemented.get_audioBitrateMode) @compileError("MediaRecorderImpl declares no get_audioBitrateMode: MediaRecorder.audioBitrateMode is not implemented");
        return try MediaRecorderImpl.get_audioBitrateMode(instance);
    }

    pub fn call_start(instance: *runtime.Instance, timeslice: webidl.Opt(u32)) anyerror!void {
        if (comptime !implemented.call_start) @compileError("MediaRecorderImpl declares no call_start: MediaRecorder.start is not implemented");

        return try MediaRecorderImpl.call_start(instance, timeslice);
    }

    pub fn call_pause(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_pause) @compileError("MediaRecorderImpl declares no call_pause: MediaRecorder.pause is not implemented");
        return try MediaRecorderImpl.call_pause(instance);
    }

    pub fn call_resume(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_resume) @compileError("MediaRecorderImpl declares no call_resume: MediaRecorder.resume is not implemented");
        return try MediaRecorderImpl.call_resume(instance);
    }

    pub fn call_static_isTypeSupported(instance: *runtime.Instance, @"type": runtime.DOMString) anyerror!bool {
        if (comptime !implemented.call_static_isTypeSupported) @compileError("MediaRecorderImpl declares no call_static_isTypeSupported: MediaRecorder.isTypeSupported is not implemented");

        return try MediaRecorderImpl.call_static_isTypeSupported(instance, @"type");
    }

    pub fn call_stop(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_stop) @compileError("MediaRecorderImpl declares no call_stop: MediaRecorder.stop is not implemented");
        return try MediaRecorderImpl.call_stop(instance);
    }

    pub fn call_requestData(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_requestData) @compileError("MediaRecorderImpl declares no call_requestData: MediaRecorder.requestData is not implemented");
        return try MediaRecorderImpl.call_requestData(instance);
    }

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{ "set_onstart", "set_onstop", "set_ondataavailable", "set_onpause", "set_onresume", "set_onerror" };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_stream = false, // MediaRecorderImpl.get_stream is a NotImplemented stub
        .get_mimeType = false, // MediaRecorderImpl.get_mimeType is a NotImplemented stub
        .get_state = false, // MediaRecorderImpl.get_state is a NotImplemented stub
        .get_onstart = true,
        .set_onstart = true,
        .get_onstop = true,
        .set_onstop = true,
        .get_ondataavailable = true,
        .set_ondataavailable = true,
        .get_onpause = true,
        .set_onpause = true,
        .get_onresume = true,
        .set_onresume = true,
        .get_onerror = true,
        .set_onerror = true,
        .get_videoBitsPerSecond = false, // MediaRecorderImpl.get_videoBitsPerSecond is a NotImplemented stub
        .get_audioBitsPerSecond = false, // MediaRecorderImpl.get_audioBitsPerSecond is a NotImplemented stub
        .get_audioBitrateMode = false, // MediaRecorderImpl.get_audioBitrateMode is a NotImplemented stub
        .call_start = false, // MediaRecorderImpl.call_start is a NotImplemented stub
        .call_pause = false, // MediaRecorderImpl.call_pause is a NotImplemented stub
        .call_resume = false, // MediaRecorderImpl.call_resume is a NotImplemented stub
        .call_static_isTypeSupported = false, // MediaRecorderImpl.call_static_isTypeSupported is a NotImplemented stub
        .call_stop = false, // MediaRecorderImpl.call_stop is a NotImplemented stub
        .call_requestData = false, // MediaRecorderImpl.call_requestData is a NotImplemented stub
        .call_constructor = @hasDecl(MediaRecorderImpl, "call_constructor"),
    };
};
