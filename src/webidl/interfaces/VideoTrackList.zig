//! Generated from: html.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const VideoTrackListImpl = @import("impls").VideoTrackList;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const EventTarget = @import("interfaces").EventTarget;
const EventHandler = @import("typedefs").EventHandler;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const Event = @import("interfaces").Event;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const VideoTrack = @import("interfaces").VideoTrack;
const EventListener = @import("interfaces").EventListener;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const DOMString = @import("typedefs").DOMString;
const Observable = @import("interfaces").Observable;

pub const VideoTrackList = struct {
    pub const Meta = struct {
        pub const name = "VideoTrackList";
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
        pub const properties = webidl.exposure.attributes("VideoTrackList", implemented, .{
            .{ "length", "get_length", null },
            .{ "selectedIndex", "get_selectedIndex", null },
            .{ "onchange", "get_onchange", "set_onchange" },
            .{ "onaddtrack", "get_onaddtrack", "set_onaddtrack" },
            .{ "onremovetrack", "get_onremovetrack", "set_onremovetrack" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "getTrackById", "call_getTrackById", 1 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "getTrackById",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "addEventListener",
            "removeEventListener",
            "dispatchEvent",
            "when",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("VideoTrackList", implemented, .{
            .{ "length", "get_length", null },
            .{ "selectedIndex", "get_selectedIndex", null },
            .{ "onchange", "get_onchange", "set_onchange" },
            .{ "onaddtrack", "get_onaddtrack", "set_onaddtrack" },
            .{ "onremovetrack", "get_onremovetrack", "set_onremovetrack" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("VideoTrackList", implemented, .{});

        pub const has_constructor = false;

        /// WebIDL 2.5.6 special operations, own or inherited (the derived-most):
        /// the function that runs each. The binding installs indexed and named
        /// property handlers from this table (webidl.SpecialOperations).
        pub const special_operations: webidl.SpecialOperations = .{
            .indexed_getter = .{ .function = "call_getter", .implemented = @hasDecl(VideoTrackListImpl, "call_getter") },
        };
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*VideoTrackListImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_length = if (implemented.get_length) &get_length else null,
        .get_onaddtrack = if (implemented.get_onaddtrack) &get_onaddtrack else null,
        .get_onchange = if (implemented.get_onchange) &get_onchange else null,
        .get_onremovetrack = if (implemented.get_onremovetrack) &get_onremovetrack else null,
        .get_selectedIndex = if (implemented.get_selectedIndex) &get_selectedIndex else null,

        .set_onaddtrack = if (implemented.set_onaddtrack) &set_onaddtrack else null,
        .set_onchange = if (implemented.set_onchange) &set_onchange else null,
        .set_onremovetrack = if (implemented.set_onremovetrack) &set_onremovetrack else null,

        .call_getTrackById = if (implemented.call_getTrackById) &call_getTrackById else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("VideoTrackList has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(VideoTrackListImpl, "init") and @hasDecl(VideoTrackListImpl, "initOwn")) @compileError("VideoTrackListImpl defines both init and initOwn");
        if (comptime @hasDecl(VideoTrackListImpl, "init")) return VideoTrackListImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(VideoTrackListImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try VideoTrackListImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(VideoTrackListImpl, "init")) return false;
        if (comptime @hasDecl(VideoTrackListImpl, "construction_args")) {
            inline for (VideoTrackListImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(VideoTrackListImpl, "deinit") and @hasDecl(VideoTrackListImpl, "deinitOwn")) @compileError("VideoTrackListImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(VideoTrackListImpl, "deinit")) return VideoTrackListImpl.deinit(instance);
        if (comptime @hasDecl(VideoTrackListImpl, "deinitOwn")) VideoTrackListImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "VideoTrackList")) {
            if (comptime @hasDecl(impls.VideoTrackList, "installHooks")) impls.VideoTrackList.installHooks();
        }
    }

    pub fn get_length(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_length) @compileError("VideoTrackListImpl declares no get_length: VideoTrackList.length is not implemented");
        return try VideoTrackListImpl.get_length(instance);
    }

    pub fn get_selectedIndex(instance: *runtime.Instance) anyerror!i32 {
        if (comptime !implemented.get_selectedIndex) @compileError("VideoTrackListImpl declares no get_selectedIndex: VideoTrackList.selectedIndex is not implemented");
        return try VideoTrackListImpl.get_selectedIndex(instance);
    }

    const event_handlers = @import("dom").event_handlers;

    pub fn get_onchange(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(VideoTrackListImpl, "get_onchange")) @compileError("VideoTrackListImpl.get_onchange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onchange");
    }

    pub fn set_onchange(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(VideoTrackListImpl, "set_onchange")) @compileError("VideoTrackListImpl.set_onchange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onchange", value);
    }

    pub fn get_onaddtrack(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(VideoTrackListImpl, "get_onaddtrack")) @compileError("VideoTrackListImpl.get_onaddtrack was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onaddtrack");
    }

    pub fn set_onaddtrack(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(VideoTrackListImpl, "set_onaddtrack")) @compileError("VideoTrackListImpl.set_onaddtrack was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onaddtrack", value);
    }

    pub fn get_onremovetrack(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(VideoTrackListImpl, "get_onremovetrack")) @compileError("VideoTrackListImpl.get_onremovetrack was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onremovetrack");
    }

    pub fn set_onremovetrack(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(VideoTrackListImpl, "set_onremovetrack")) @compileError("VideoTrackListImpl.set_onremovetrack was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onremovetrack", value);
    }

    pub fn call_getter(instance: *runtime.Instance, index: u32) anyerror!*runtime.Instance {
        if (comptime @hasDecl(VideoTrackListImpl, "call_getter")) {
            return try VideoTrackListImpl.call_getter(instance, index);
        } else {
            return error.NotImplemented;
        }
    }

    pub fn call_getTrackById(instance: *runtime.Instance, id: runtime.DOMString) anyerror!?*runtime.Instance {
        if (comptime !implemented.call_getTrackById) @compileError("VideoTrackListImpl declares no call_getTrackById: VideoTrackList.getTrackById is not implemented");

        return try VideoTrackListImpl.call_getTrackById(instance, id);
    }

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{ "set_onchange", "set_onaddtrack", "set_onremovetrack" };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_length = false, // VideoTrackListImpl.get_length is a NotImplemented stub
        .get_selectedIndex = false, // VideoTrackListImpl.get_selectedIndex is a NotImplemented stub
        .get_onchange = true,
        .set_onchange = true,
        .get_onaddtrack = true,
        .set_onaddtrack = true,
        .get_onremovetrack = true,
        .set_onremovetrack = true,
        .call_getTrackById = @hasDecl(VideoTrackListImpl, "call_getTrackById"),
    };
};
