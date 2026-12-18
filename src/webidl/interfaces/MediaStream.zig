//! Generated from: mediacapture-streams.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const MediaStreamImpl = @import("impls").MediaStream;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const EventTarget = @import("interfaces").EventTarget;
const EventHandler = @import("typedefs").EventHandler;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const Event = @import("interfaces").Event;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const EventListener = @import("interfaces").EventListener;
const MediaStreamTrack = @import("interfaces").MediaStreamTrack;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const DOMString = @import("typedefs").DOMString;
const Observable = @import("interfaces").Observable;

pub const MediaStream = struct {
    pub const Meta = struct {
        pub const name = "MediaStream";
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
        pub const properties = webidl.exposure.attributes("MediaStream", implemented, .{
            .{ "id", "get_id", null },
            .{ "active", "get_active", null },
            .{ "onaddtrack", "get_onaddtrack", "set_onaddtrack" },
            .{ "onremovetrack", "get_onremovetrack", "set_onremovetrack" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "getAudioTracks", "call_getAudioTracks", 0 },
            .{ "getVideoTracks", "call_getVideoTracks", 0 },
            .{ "getTracks", "call_getTracks", 0 },
            .{ "getTrackById", "call_getTrackById", 1 },
            .{ "addTrack", "call_addTrack", 1 },
            .{ "removeTrack", "call_removeTrack", 1 },
            .{ "clone", "call_clone", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "getAudioTracks",
            "getVideoTracks",
            "getTracks",
            "getTrackById",
            "addTrack",
            "removeTrack",
            "clone",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "addEventListener",
            "removeEventListener",
            "dispatchEvent",
            "when",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("MediaStream", implemented, .{
            .{ "id", "get_id", null },
            .{ "active", "get_active", null },
            .{ "onaddtrack", "get_onaddtrack", "set_onaddtrack" },
            .{ "onremovetrack", "get_onremovetrack", "set_onremovetrack" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("MediaStream", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*MediaStreamImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_active = if (implemented.get_active) &get_active else null,
        .get_id = if (implemented.get_id) &get_id else null,
        .get_onaddtrack = if (implemented.get_onaddtrack) &get_onaddtrack else null,
        .get_onremovetrack = if (implemented.get_onremovetrack) &get_onremovetrack else null,

        .set_onaddtrack = if (implemented.set_onaddtrack) &set_onaddtrack else null,
        .set_onremovetrack = if (implemented.set_onremovetrack) &set_onremovetrack else null,

        .call_addTrack = if (implemented.call_addTrack) &call_addTrack else null,
        .call_clone = if (implemented.call_clone) &call_clone else null,
        .call_getAudioTracks = if (implemented.call_getAudioTracks) &call_getAudioTracks else null,
        .call_getTrackById = if (implemented.call_getTrackById) &call_getTrackById else null,
        .call_getTracks = if (implemented.call_getTracks) &call_getTracks else null,
        .call_getVideoTracks = if (implemented.call_getVideoTracks) &call_getVideoTracks else null,
        .call_removeTrack = if (implemented.call_removeTrack) &call_removeTrack else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("MediaStream has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(MediaStreamImpl, "init") and @hasDecl(MediaStreamImpl, "initOwn")) @compileError("MediaStreamImpl defines both init and initOwn");
        if (comptime @hasDecl(MediaStreamImpl, "init")) return MediaStreamImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(MediaStreamImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try MediaStreamImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(MediaStreamImpl, "init")) return false;
        if (comptime @hasDecl(MediaStreamImpl, "construction_args")) {
            inline for (MediaStreamImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(MediaStreamImpl, "deinit") and @hasDecl(MediaStreamImpl, "deinitOwn")) @compileError("MediaStreamImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(MediaStreamImpl, "deinit")) return MediaStreamImpl.deinit(instance);
        if (comptime @hasDecl(MediaStreamImpl, "deinitOwn")) MediaStreamImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "MediaStream")) {
            if (comptime @hasDecl(impls.MediaStream, "installHooks")) impls.MediaStream.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 0;

    /// Arguments for constructor (WebIDL overloading)
    pub const ConstructorArgs = union(enum) {
        /// constructor()
        no_params: void,
        /// constructor(stream)
        MediaStream: *runtime.Instance,
        /// constructor(tracks)
        sequence: []const *runtime.Instance,
    };

    /// WebIDL overload set of the constructor: one entry per variant of
    /// ConstructorArgs, in its order, for the overload resolution algorithm
    /// (webidl.overload_resolution) the binding runs to pick the variant.
    pub const constructor_overloads = &[_]webidl.overload_resolution.Overload{
        .{ .function = "no_params", .args = &.{} },
        .{ .function = "MediaStream", .args = &.{.{ .kinds = &.{(if (@hasDecl(@import("interfaces"), "MediaStream")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").MediaStream.State) } else .other)} }} },
        .{ .function = "sequence", .args = &.{.{ .kinds = &.{.sequence} }} },
    };

    /// WebIDL constructor (overloaded)
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, args: ConstructorArgs) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("MediaStreamImpl declares no call_constructor: MediaStream's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(MediaStreamImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try MediaStreamImpl.call_constructor(instance, args);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try MediaStreamImpl.call_constructor(ctx, args);
        }
    }

    /// WebIDL interface types: the interface each interface-typed constructor
    /// argument converts to (ConstructorArgs variant - "" for a sole
    /// constructor -, argument index, interface).
    pub const constructor_interface_arguments = .{
        .{ "MediaStream", 0, "MediaStream" },
        .{ "sequence", 0, "MediaStreamTrack" },
    };

    pub fn get_id(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_id) @compileError("MediaStreamImpl declares no get_id: MediaStream.id is not implemented");
        return try MediaStreamImpl.get_id(instance);
    }

    pub fn get_active(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_active) @compileError("MediaStreamImpl declares no get_active: MediaStream.active is not implemented");
        return try MediaStreamImpl.get_active(instance);
    }

    const event_handlers = @import("dom").event_handlers;

    pub fn get_onaddtrack(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(MediaStreamImpl, "get_onaddtrack")) @compileError("MediaStreamImpl.get_onaddtrack was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onaddtrack");
    }

    pub fn set_onaddtrack(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(MediaStreamImpl, "set_onaddtrack")) @compileError("MediaStreamImpl.set_onaddtrack was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onaddtrack", value);
    }

    pub fn get_onremovetrack(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(MediaStreamImpl, "get_onremovetrack")) @compileError("MediaStreamImpl.get_onremovetrack was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onremovetrack");
    }

    pub fn set_onremovetrack(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(MediaStreamImpl, "set_onremovetrack")) @compileError("MediaStreamImpl.set_onremovetrack was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onremovetrack", value);
    }

    pub fn call_getTracks(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getTracks) @compileError("MediaStreamImpl declares no call_getTracks: MediaStream.getTracks is not implemented");
        return try MediaStreamImpl.call_getTracks(instance);
    }

    pub fn call_getVideoTracks(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getVideoTracks) @compileError("MediaStreamImpl declares no call_getVideoTracks: MediaStream.getVideoTracks is not implemented");
        return try MediaStreamImpl.call_getVideoTracks(instance);
    }

    pub fn call_addTrack(instance: *runtime.Instance, track: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_addTrack) @compileError("MediaStreamImpl declares no call_addTrack: MediaStream.addTrack is not implemented");

        return try MediaStreamImpl.call_addTrack(instance, track);
    }

    pub fn call_removeTrack(instance: *runtime.Instance, track: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_removeTrack) @compileError("MediaStreamImpl declares no call_removeTrack: MediaStream.removeTrack is not implemented");

        return try MediaStreamImpl.call_removeTrack(instance, track);
    }

    pub fn call_getTrackById(instance: *runtime.Instance, trackId: runtime.DOMString) anyerror!?*runtime.Instance {
        if (comptime !implemented.call_getTrackById) @compileError("MediaStreamImpl declares no call_getTrackById: MediaStream.getTrackById is not implemented");

        return try MediaStreamImpl.call_getTrackById(instance, trackId);
    }

    pub fn call_getAudioTracks(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getAudioTracks) @compileError("MediaStreamImpl declares no call_getAudioTracks: MediaStream.getAudioTracks is not implemented");
        return try MediaStreamImpl.call_getAudioTracks(instance);
    }

    pub fn call_clone(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_clone) @compileError("MediaStreamImpl declares no call_clone: MediaStream.clone is not implemented");
        return try MediaStreamImpl.call_clone(instance);
    }

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{ "set_onaddtrack", "set_onremovetrack" };

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "call_addTrack", 0, "MediaStreamTrack" },
        .{ "call_removeTrack", 0, "MediaStreamTrack" },
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_id = false, // MediaStreamImpl.get_id is a NotImplemented stub
        .get_active = false, // MediaStreamImpl.get_active is a NotImplemented stub
        .get_onaddtrack = true,
        .set_onaddtrack = true,
        .get_onremovetrack = true,
        .set_onremovetrack = true,
        .call_getTracks = false, // MediaStreamImpl.call_getTracks is a NotImplemented stub
        .call_getVideoTracks = false, // MediaStreamImpl.call_getVideoTracks is a NotImplemented stub
        .call_addTrack = false, // MediaStreamImpl.call_addTrack is a NotImplemented stub
        .call_removeTrack = false, // MediaStreamImpl.call_removeTrack is a NotImplemented stub
        .call_getTrackById = @hasDecl(MediaStreamImpl, "call_getTrackById"),
        .call_getAudioTracks = false, // MediaStreamImpl.call_getAudioTracks is a NotImplemented stub
        .call_clone = false, // MediaStreamImpl.call_clone is a NotImplemented stub
        .call_constructor = @hasDecl(MediaStreamImpl, "call_constructor"),
    };
};
