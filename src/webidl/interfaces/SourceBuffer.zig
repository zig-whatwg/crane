//! Generated from: media-source.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const SourceBufferImpl = @import("impls").SourceBuffer;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const EventTarget = @import("interfaces").EventTarget;
const EventHandler = @import("typedefs").EventHandler;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const AudioTrackList = @import("interfaces").AudioTrackList;
const TextTrackList = @import("interfaces").TextTrackList;
const TimeRanges = @import("interfaces").TimeRanges;
const Observable = @import("interfaces").Observable;
const Event = @import("interfaces").Event;
const BufferSource = @import("typedefs").BufferSource;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const EventListener = @import("interfaces").EventListener;
const VideoTrackList = @import("interfaces").VideoTrackList;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const DOMString = @import("typedefs").DOMString;
const AppendMode = @import("enums").AppendMode;

pub const SourceBuffer = struct {
    pub const Meta = struct {
        pub const name = "SourceBuffer";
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
        pub const properties = webidl.exposure.attributes("SourceBuffer", implemented, .{
            .{ "mode", "get_mode", "set_mode" },
            .{ "updating", "get_updating", null },
            .{ "buffered", "get_buffered", null },
            .{ "timestampOffset", "get_timestampOffset", "set_timestampOffset" },
            .{ "audioTracks", "get_audioTracks", null },
            .{ "videoTracks", "get_videoTracks", null },
            .{ "textTracks", "get_textTracks", null },
            .{ "appendWindowStart", "get_appendWindowStart", "set_appendWindowStart" },
            .{ "appendWindowEnd", "get_appendWindowEnd", "set_appendWindowEnd" },
            .{ "onupdatestart", "get_onupdatestart", "set_onupdatestart" },
            .{ "onupdate", "get_onupdate", "set_onupdate" },
            .{ "onupdateend", "get_onupdateend", "set_onupdateend" },
            .{ "onerror", "get_onerror", "set_onerror" },
            .{ "onabort", "get_onabort", "set_onabort" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "appendBuffer", "call_appendBuffer", 1 },
            .{ "abort", "call_abort", 0 },
            .{ "changeType", "call_changeType", 1 },
            .{ "remove", "call_remove", 2 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "appendBuffer",
            "abort",
            "changeType",
            "remove",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "addEventListener",
            "removeEventListener",
            "dispatchEvent",
            "when",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("SourceBuffer", implemented, .{
            .{ "mode", "get_mode", "set_mode" },
            .{ "updating", "get_updating", null },
            .{ "buffered", "get_buffered", null },
            .{ "timestampOffset", "get_timestampOffset", "set_timestampOffset" },
            .{ "audioTracks", "get_audioTracks", null },
            .{ "videoTracks", "get_videoTracks", null },
            .{ "textTracks", "get_textTracks", null },
            .{ "appendWindowStart", "get_appendWindowStart", "set_appendWindowStart" },
            .{ "appendWindowEnd", "get_appendWindowEnd", "set_appendWindowEnd" },
            .{ "onupdatestart", "get_onupdatestart", "set_onupdatestart" },
            .{ "onupdate", "get_onupdate", "set_onupdate" },
            .{ "onupdateend", "get_onupdateend", "set_onupdateend" },
            .{ "onerror", "get_onerror", "set_onerror" },
            .{ "onabort", "get_onabort", "set_onabort" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("SourceBuffer", implemented, .{});

        pub const has_constructor = false;
        /// Member-level [Exposed] overrides; unlisted members inherit the interface.
        pub const exposed_members = .{
            .{ "audioTracks", .{"Window"} },
            .{ "videoTracks", .{"Window"} },
            .{ "textTracks", .{"Window"} },
        };
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*SourceBufferImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_appendWindowEnd = if (implemented.get_appendWindowEnd) &get_appendWindowEnd else null,
        .get_appendWindowStart = if (implemented.get_appendWindowStart) &get_appendWindowStart else null,
        .get_audioTracks = if (implemented.get_audioTracks) &get_audioTracks else null,
        .get_buffered = if (implemented.get_buffered) &get_buffered else null,
        .get_mode = if (implemented.get_mode) &get_mode else null,
        .get_onabort = if (implemented.get_onabort) &get_onabort else null,
        .get_onerror = if (implemented.get_onerror) &get_onerror else null,
        .get_onupdate = if (implemented.get_onupdate) &get_onupdate else null,
        .get_onupdateend = if (implemented.get_onupdateend) &get_onupdateend else null,
        .get_onupdatestart = if (implemented.get_onupdatestart) &get_onupdatestart else null,
        .get_textTracks = if (implemented.get_textTracks) &get_textTracks else null,
        .get_timestampOffset = if (implemented.get_timestampOffset) &get_timestampOffset else null,
        .get_updating = if (implemented.get_updating) &get_updating else null,
        .get_videoTracks = if (implemented.get_videoTracks) &get_videoTracks else null,

        .set_appendWindowEnd = if (implemented.set_appendWindowEnd) &set_appendWindowEnd else null,
        .set_appendWindowStart = if (implemented.set_appendWindowStart) &set_appendWindowStart else null,
        .set_mode = if (implemented.set_mode) &set_mode else null,
        .set_onabort = if (implemented.set_onabort) &set_onabort else null,
        .set_onerror = if (implemented.set_onerror) &set_onerror else null,
        .set_onupdate = if (implemented.set_onupdate) &set_onupdate else null,
        .set_onupdateend = if (implemented.set_onupdateend) &set_onupdateend else null,
        .set_onupdatestart = if (implemented.set_onupdatestart) &set_onupdatestart else null,
        .set_timestampOffset = if (implemented.set_timestampOffset) &set_timestampOffset else null,

        .call_abort = if (implemented.call_abort) &call_abort else null,
        .call_appendBuffer = if (implemented.call_appendBuffer) &call_appendBuffer else null,
        .call_changeType = if (implemented.call_changeType) &call_changeType else null,
        .call_remove = if (implemented.call_remove) &call_remove else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("SourceBuffer has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(SourceBufferImpl, "init") and @hasDecl(SourceBufferImpl, "initOwn")) @compileError("SourceBufferImpl defines both init and initOwn");
        if (comptime @hasDecl(SourceBufferImpl, "init")) return SourceBufferImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(SourceBufferImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try SourceBufferImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(SourceBufferImpl, "init")) return false;
        if (comptime @hasDecl(SourceBufferImpl, "construction_args")) {
            inline for (SourceBufferImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(SourceBufferImpl, "deinit") and @hasDecl(SourceBufferImpl, "deinitOwn")) @compileError("SourceBufferImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(SourceBufferImpl, "deinit")) return SourceBufferImpl.deinit(instance);
        if (comptime @hasDecl(SourceBufferImpl, "deinitOwn")) SourceBufferImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "SourceBuffer")) {
            if (comptime @hasDecl(impls.SourceBuffer, "installHooks")) impls.SourceBuffer.installHooks();
        }
    }

    pub fn get_mode(instance: *runtime.Instance) anyerror!AppendMode {
        if (comptime !implemented.get_mode) @compileError("SourceBufferImpl declares no get_mode: SourceBuffer.mode is not implemented");
        return try SourceBufferImpl.get_mode(instance);
    }

    pub fn set_mode(instance: *runtime.Instance, value: AppendMode) anyerror!void {
        if (comptime !implemented.set_mode) @compileError("SourceBufferImpl declares no set_mode: SourceBuffer.mode is not implemented");
        try SourceBufferImpl.set_mode(instance, value);
    }

    pub fn get_updating(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_updating) @compileError("SourceBufferImpl declares no get_updating: SourceBuffer.updating is not implemented");
        return try SourceBufferImpl.get_updating(instance);
    }

    pub fn get_buffered(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_buffered) @compileError("SourceBufferImpl declares no get_buffered: SourceBuffer.buffered is not implemented");
        return try SourceBufferImpl.get_buffered(instance);
    }

    pub fn get_timestampOffset(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_timestampOffset) @compileError("SourceBufferImpl declares no get_timestampOffset: SourceBuffer.timestampOffset is not implemented");
        return try SourceBufferImpl.get_timestampOffset(instance);
    }

    pub fn set_timestampOffset(instance: *runtime.Instance, value: f64) anyerror!void {
        if (comptime !implemented.set_timestampOffset) @compileError("SourceBufferImpl declares no set_timestampOffset: SourceBuffer.timestampOffset is not implemented");
        try SourceBufferImpl.set_timestampOffset(instance, value);
    }

    /// Extended attributes: [Exposed=Window]
    pub fn get_audioTracks(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_audioTracks) @compileError("SourceBufferImpl declares no get_audioTracks: SourceBuffer.audioTracks is not implemented");
        return try SourceBufferImpl.get_audioTracks(instance);
    }

    /// Extended attributes: [Exposed=Window]
    pub fn get_videoTracks(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_videoTracks) @compileError("SourceBufferImpl declares no get_videoTracks: SourceBuffer.videoTracks is not implemented");
        return try SourceBufferImpl.get_videoTracks(instance);
    }

    /// Extended attributes: [Exposed=Window]
    pub fn get_textTracks(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_textTracks) @compileError("SourceBufferImpl declares no get_textTracks: SourceBuffer.textTracks is not implemented");
        return try SourceBufferImpl.get_textTracks(instance);
    }

    pub fn get_appendWindowStart(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_appendWindowStart) @compileError("SourceBufferImpl declares no get_appendWindowStart: SourceBuffer.appendWindowStart is not implemented");
        return try SourceBufferImpl.get_appendWindowStart(instance);
    }

    pub fn set_appendWindowStart(instance: *runtime.Instance, value: f64) anyerror!void {
        if (comptime !implemented.set_appendWindowStart) @compileError("SourceBufferImpl declares no set_appendWindowStart: SourceBuffer.appendWindowStart is not implemented");
        try SourceBufferImpl.set_appendWindowStart(instance, value);
    }

    pub fn get_appendWindowEnd(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_appendWindowEnd) @compileError("SourceBufferImpl declares no get_appendWindowEnd: SourceBuffer.appendWindowEnd is not implemented");
        return try SourceBufferImpl.get_appendWindowEnd(instance);
    }

    pub fn set_appendWindowEnd(instance: *runtime.Instance, value: f64) anyerror!void {
        if (comptime !implemented.set_appendWindowEnd) @compileError("SourceBufferImpl declares no set_appendWindowEnd: SourceBuffer.appendWindowEnd is not implemented");
        try SourceBufferImpl.set_appendWindowEnd(instance, value);
    }

    const event_handlers = @import("dom").event_handlers;

    pub fn get_onupdatestart(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(SourceBufferImpl, "get_onupdatestart")) @compileError("SourceBufferImpl.get_onupdatestart was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onupdatestart");
    }

    pub fn set_onupdatestart(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(SourceBufferImpl, "set_onupdatestart")) @compileError("SourceBufferImpl.set_onupdatestart was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onupdatestart", value);
    }

    pub fn get_onupdate(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(SourceBufferImpl, "get_onupdate")) @compileError("SourceBufferImpl.get_onupdate was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onupdate");
    }

    pub fn set_onupdate(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(SourceBufferImpl, "set_onupdate")) @compileError("SourceBufferImpl.set_onupdate was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onupdate", value);
    }

    pub fn get_onupdateend(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(SourceBufferImpl, "get_onupdateend")) @compileError("SourceBufferImpl.get_onupdateend was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onupdateend");
    }

    pub fn set_onupdateend(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(SourceBufferImpl, "set_onupdateend")) @compileError("SourceBufferImpl.set_onupdateend was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onupdateend", value);
    }

    pub fn get_onerror(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(SourceBufferImpl, "get_onerror")) @compileError("SourceBufferImpl.get_onerror was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onerror");
    }

    pub fn set_onerror(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(SourceBufferImpl, "set_onerror")) @compileError("SourceBufferImpl.set_onerror was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onerror", value);
    }

    pub fn get_onabort(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(SourceBufferImpl, "get_onabort")) @compileError("SourceBufferImpl.get_onabort was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onabort");
    }

    pub fn set_onabort(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(SourceBufferImpl, "set_onabort")) @compileError("SourceBufferImpl.set_onabort was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onabort", value);
    }

    pub fn call_abort(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_abort) @compileError("SourceBufferImpl declares no call_abort: SourceBuffer.abort is not implemented");
        return try SourceBufferImpl.call_abort(instance);
    }

    pub fn call_appendBuffer(instance: *runtime.Instance, data: BufferSource) anyerror!void {
        if (comptime !implemented.call_appendBuffer) @compileError("SourceBufferImpl declares no call_appendBuffer: SourceBuffer.appendBuffer is not implemented");

        return try SourceBufferImpl.call_appendBuffer(instance, data);
    }

    pub fn call_changeType(instance: *runtime.Instance, @"type": runtime.DOMString) anyerror!void {
        if (comptime !implemented.call_changeType) @compileError("SourceBufferImpl declares no call_changeType: SourceBuffer.changeType is not implemented");

        return try SourceBufferImpl.call_changeType(instance, @"type");
    }

    pub fn call_remove(instance: *runtime.Instance, start: f64, end: f64) anyerror!void {
        if (comptime !implemented.call_remove) @compileError("SourceBufferImpl declares no call_remove: SourceBuffer.remove is not implemented");

        return try SourceBufferImpl.call_remove(instance, start, end);
    }

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{ "set_onupdatestart", "set_onupdate", "set_onupdateend", "set_onerror", "set_onabort" };

    /// WebIDL `double` and `float` (not `unrestricted`): the values NaN and
    /// the infinities throw a TypeError for (bit i = argument i; an attribute
    /// setter's value is bit 0).
    pub const restricted_floats = .{
        .{ "set_timestampOffset", 0b1 },
        .{ "set_appendWindowStart", 0b1 },
        .{ "call_remove", 0b1 },
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_mode = false, // SourceBufferImpl.get_mode is a NotImplemented stub
        .set_mode = false, // SourceBufferImpl.set_mode is a NotImplemented stub
        .get_updating = false, // SourceBufferImpl.get_updating is a NotImplemented stub
        .get_buffered = false, // SourceBufferImpl.get_buffered is a NotImplemented stub
        .get_timestampOffset = false, // SourceBufferImpl.get_timestampOffset is a NotImplemented stub
        .set_timestampOffset = false, // SourceBufferImpl.set_timestampOffset is a NotImplemented stub
        .get_audioTracks = false, // SourceBufferImpl.get_audioTracks is a NotImplemented stub
        .get_videoTracks = false, // SourceBufferImpl.get_videoTracks is a NotImplemented stub
        .get_textTracks = false, // SourceBufferImpl.get_textTracks is a NotImplemented stub
        .get_appendWindowStart = false, // SourceBufferImpl.get_appendWindowStart is a NotImplemented stub
        .set_appendWindowStart = false, // SourceBufferImpl.set_appendWindowStart is a NotImplemented stub
        .get_appendWindowEnd = false, // SourceBufferImpl.get_appendWindowEnd is a NotImplemented stub
        .set_appendWindowEnd = false, // SourceBufferImpl.set_appendWindowEnd is a NotImplemented stub
        .get_onupdatestart = true,
        .set_onupdatestart = true,
        .get_onupdate = true,
        .set_onupdate = true,
        .get_onupdateend = true,
        .set_onupdateend = true,
        .get_onerror = true,
        .set_onerror = true,
        .get_onabort = true,
        .set_onabort = true,
        .call_abort = false, // SourceBufferImpl.call_abort is a NotImplemented stub
        .call_appendBuffer = false, // SourceBufferImpl.call_appendBuffer is a NotImplemented stub
        .call_changeType = false, // SourceBufferImpl.call_changeType is a NotImplemented stub
        .call_remove = false, // SourceBufferImpl.call_remove is a NotImplemented stub
    };
};
