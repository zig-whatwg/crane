//! Generated from: mediacapture-streams.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const MediaDevicesImpl = @import("impls").MediaDevices;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const EventTarget = @import("interfaces").EventTarget;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const MediaDeviceInfo = @import("interfaces").MediaDeviceInfo;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const AudioOutputOptions = @import("dictionaries").AudioOutputOptions;
const CaptureHandleConfig = @import("dictionaries").CaptureHandleConfig;
const MediaTrackSupportedConstraints = @import("dictionaries").MediaTrackSupportedConstraints;
const GetUserMediaSemantics = @import("enums").GetUserMediaSemantics;
const Observable = @import("interfaces").Observable;
const Event = @import("interfaces").Event;
const MediaStream = @import("interfaces").MediaStream;
const DisplayMediaStreamOptions = @import("dictionaries").DisplayMediaStreamOptions;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const EventListener = @import("interfaces").EventListener;
const MediaStreamConstraints = @import("dictionaries").MediaStreamConstraints;
const EventHandler = @import("typedefs").EventHandler;
const DOMString = @import("typedefs").DOMString;

pub const MediaDevices = struct {
    pub const Meta = struct {
        pub const name = "MediaDevices";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = EventTarget.State;
        pub const ParentInterface = EventTarget;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
            .{ .name = "SecureContext" },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("MediaDevices", implemented, .{
            .{ "ondevicechange", "get_ondevicechange", "set_ondevicechange" },
            .{ "defaultSemantics", "get_defaultSemantics", null },
            .{ "oncaptureaction", "get_oncaptureaction", "set_oncaptureaction" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "enumerateDevices", "call_enumerateDevices", 0 },
            .{ "selectAudioOutput", "call_selectAudioOutput", 0 },
            .{ "setCaptureHandleConfig", "call_setCaptureHandleConfig", 0 },
            .{ "setSupportedCaptureActions", "call_setSupportedCaptureActions", 1 },
            .{ "getSupportedConstraints", "call_getSupportedConstraints", 0 },
            .{ "getUserMedia", "call_getUserMedia", 0 },
            .{ "getViewportMedia", "call_getViewportMedia", 0 },
            .{ "getDisplayMedia", "call_getDisplayMedia", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "enumerateDevices",
            "selectAudioOutput",
            "setCaptureHandleConfig",
            "setSupportedCaptureActions",
            "getSupportedConstraints",
            "getUserMedia",
            "getViewportMedia",
            "getDisplayMedia",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "addEventListener",
            "removeEventListener",
            "dispatchEvent",
            "when",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("MediaDevices", implemented, .{
            .{ "ondevicechange", "get_ondevicechange", "set_ondevicechange" },
            .{ "defaultSemantics", "get_defaultSemantics", null },
            .{ "oncaptureaction", "get_oncaptureaction", "set_oncaptureaction" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("MediaDevices", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*MediaDevicesImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_defaultSemantics = if (implemented.get_defaultSemantics) &get_defaultSemantics else null,
        .get_oncaptureaction = if (implemented.get_oncaptureaction) &get_oncaptureaction else null,
        .get_ondevicechange = if (implemented.get_ondevicechange) &get_ondevicechange else null,

        .set_oncaptureaction = if (implemented.set_oncaptureaction) &set_oncaptureaction else null,
        .set_ondevicechange = if (implemented.set_ondevicechange) &set_ondevicechange else null,

        .call_enumerateDevices = if (implemented.call_enumerateDevices) &call_enumerateDevices else null,
        .call_getDisplayMedia = if (implemented.call_getDisplayMedia) &call_getDisplayMedia else null,
        .call_getSupportedConstraints = if (implemented.call_getSupportedConstraints) &call_getSupportedConstraints else null,
        .call_getUserMedia = if (implemented.call_getUserMedia) &call_getUserMedia else null,
        .call_getViewportMedia = if (implemented.call_getViewportMedia) &call_getViewportMedia else null,
        .call_selectAudioOutput = if (implemented.call_selectAudioOutput) &call_selectAudioOutput else null,
        .call_setCaptureHandleConfig = if (implemented.call_setCaptureHandleConfig) &call_setCaptureHandleConfig else null,
        .call_setSupportedCaptureActions = if (implemented.call_setSupportedCaptureActions) &call_setSupportedCaptureActions else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("MediaDevices has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(MediaDevicesImpl, "init") and @hasDecl(MediaDevicesImpl, "initOwn")) @compileError("MediaDevicesImpl defines both init and initOwn");
        if (comptime @hasDecl(MediaDevicesImpl, "init")) return MediaDevicesImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(MediaDevicesImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try MediaDevicesImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(MediaDevicesImpl, "init")) return false;
        if (comptime @hasDecl(MediaDevicesImpl, "construction_args")) {
            inline for (MediaDevicesImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(MediaDevicesImpl, "deinit") and @hasDecl(MediaDevicesImpl, "deinitOwn")) @compileError("MediaDevicesImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(MediaDevicesImpl, "deinit")) return MediaDevicesImpl.deinit(instance);
        if (comptime @hasDecl(MediaDevicesImpl, "deinitOwn")) MediaDevicesImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "MediaDevices")) {
            if (comptime @hasDecl(impls.MediaDevices, "installHooks")) impls.MediaDevices.installHooks();
        }
    }

    const event_handlers = @import("dom").event_handlers;

    pub fn get_ondevicechange(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(MediaDevicesImpl, "get_ondevicechange")) @compileError("MediaDevicesImpl.get_ondevicechange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "ondevicechange");
    }

    pub fn set_ondevicechange(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(MediaDevicesImpl, "set_ondevicechange")) @compileError("MediaDevicesImpl.set_ondevicechange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "ondevicechange", value);
    }

    pub fn get_defaultSemantics(instance: *runtime.Instance) anyerror!GetUserMediaSemantics {
        if (comptime !implemented.get_defaultSemantics) @compileError("MediaDevicesImpl declares no get_defaultSemantics: MediaDevices.defaultSemantics is not implemented");
        return try MediaDevicesImpl.get_defaultSemantics(instance);
    }

    pub fn get_oncaptureaction(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(MediaDevicesImpl, "get_oncaptureaction")) @compileError("MediaDevicesImpl.get_oncaptureaction was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "oncaptureaction");
    }

    pub fn set_oncaptureaction(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(MediaDevicesImpl, "set_oncaptureaction")) @compileError("MediaDevicesImpl.set_oncaptureaction was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "oncaptureaction", value);
    }

    pub fn call_setCaptureHandleConfig(instance: *runtime.Instance, config: webidl.Opt(CaptureHandleConfig)) anyerror!void {
        if (comptime !implemented.call_setCaptureHandleConfig) @compileError("MediaDevicesImpl declares no call_setCaptureHandleConfig: MediaDevices.setCaptureHandleConfig is not implemented");

        return try MediaDevicesImpl.call_setCaptureHandleConfig(instance, config);
    }

    pub fn call_enumerateDevices(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_enumerateDevices) @compileError("MediaDevicesImpl declares no call_enumerateDevices: MediaDevices.enumerateDevices is not implemented");
        return try MediaDevicesImpl.call_enumerateDevices(instance);
    }

    pub fn call_setSupportedCaptureActions(instance: *runtime.Instance, actions: []const runtime.DOMString) anyerror!void {
        if (comptime !implemented.call_setSupportedCaptureActions) @compileError("MediaDevicesImpl declares no call_setSupportedCaptureActions: MediaDevices.setSupportedCaptureActions is not implemented");

        return try MediaDevicesImpl.call_setSupportedCaptureActions(instance, actions);
    }

    pub fn call_selectAudioOutput(instance: *runtime.Instance, options: webidl.Opt(AudioOutputOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_selectAudioOutput) @compileError("MediaDevicesImpl declares no call_selectAudioOutput: MediaDevices.selectAudioOutput is not implemented");

        return try MediaDevicesImpl.call_selectAudioOutput(instance, options);
    }

    pub fn call_getViewportMedia(instance: *runtime.Instance, options: webidl.Opt(DisplayMediaStreamOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getViewportMedia) @compileError("MediaDevicesImpl declares no call_getViewportMedia: MediaDevices.getViewportMedia is not implemented");

        return try MediaDevicesImpl.call_getViewportMedia(instance, options);
    }

    pub fn call_getDisplayMedia(instance: *runtime.Instance, options: webidl.Opt(DisplayMediaStreamOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getDisplayMedia) @compileError("MediaDevicesImpl declares no call_getDisplayMedia: MediaDevices.getDisplayMedia is not implemented");

        return try MediaDevicesImpl.call_getDisplayMedia(instance, options);
    }

    pub fn call_getUserMedia(instance: *runtime.Instance, constraints: webidl.Opt(MediaStreamConstraints)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getUserMedia) @compileError("MediaDevicesImpl declares no call_getUserMedia: MediaDevices.getUserMedia is not implemented");

        return try MediaDevicesImpl.call_getUserMedia(instance, constraints);
    }

    pub fn call_getSupportedConstraints(instance: *runtime.Instance) anyerror!MediaTrackSupportedConstraints {
        if (comptime !implemented.call_getSupportedConstraints) @compileError("MediaDevicesImpl declares no call_getSupportedConstraints: MediaDevices.getSupportedConstraints is not implemented");
        return try MediaDevicesImpl.call_getSupportedConstraints(instance);
    }

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{ "set_ondevicechange", "set_oncaptureaction" };

    /// WebIDL sequence arguments: the slice parameters that are one sequence
    /// argument, converted in their place, never a variadic (bit i = argument i).
    pub const sequence_arguments = .{
        .{ "call_setSupportedCaptureActions", 0b1 },
    };

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_enumerateDevices",
        "call_selectAudioOutput",
        "call_getViewportMedia",
        "call_getDisplayMedia",
        "call_getUserMedia",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_ondevicechange = true,
        .set_ondevicechange = true,
        .get_defaultSemantics = false, // MediaDevicesImpl.get_defaultSemantics is a NotImplemented stub
        .get_oncaptureaction = true,
        .set_oncaptureaction = true,
        .call_setCaptureHandleConfig = false, // MediaDevicesImpl.call_setCaptureHandleConfig is a NotImplemented stub
        .call_enumerateDevices = false, // MediaDevicesImpl.call_enumerateDevices is a NotImplemented stub
        .call_setSupportedCaptureActions = false, // MediaDevicesImpl.call_setSupportedCaptureActions is a NotImplemented stub
        .call_selectAudioOutput = false, // MediaDevicesImpl.call_selectAudioOutput is a NotImplemented stub
        .call_getViewportMedia = false, // MediaDevicesImpl.call_getViewportMedia is a NotImplemented stub
        .call_getDisplayMedia = false, // MediaDevicesImpl.call_getDisplayMedia is a NotImplemented stub
        .call_getUserMedia = false, // MediaDevicesImpl.call_getUserMedia is a NotImplemented stub
        .call_getSupportedConstraints = false, // MediaDevicesImpl.call_getSupportedConstraints is a NotImplemented stub
    };
};
