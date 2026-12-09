//! Generated from: webxrlayers.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const XRQuadLayerImpl = @import("impls").XRQuadLayer;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const XRCompositionLayer = @import("interfaces").XRCompositionLayer;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const XRRigidTransform = @import("interfaces").XRRigidTransform;
const XRLayerQuality = @import("enums").XRLayerQuality;
const Observable = @import("interfaces").Observable;
const Event = @import("interfaces").Event;
const XRSpace = @import("interfaces").XRSpace;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const EventListener = @import("interfaces").EventListener;
const XRLayerLayout = @import("enums").XRLayerLayout;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const DOMString = @import("typedefs").DOMString;
const EventHandler = @import("typedefs").EventHandler;

pub const XRQuadLayer = struct {
    pub const Meta = struct {
        pub const name = "XRQuadLayer";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = XRCompositionLayer.State;
        pub const ParentInterface = XRCompositionLayer;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("XRQuadLayer", implemented, .{
            .{ "space", "get_space", "set_space" },
            .{ "transform", "get_transform", "set_transform" },
            .{ "width", "get_width", "set_width" },
            .{ "height", "get_height", "set_height" },
            .{ "onredraw", "get_onredraw", "set_onredraw" },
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
            "destroy",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("XRQuadLayer", implemented, .{
            .{ "space", "get_space", "set_space" },
            .{ "transform", "get_transform", "set_transform" },
            .{ "width", "get_width", "set_width" },
            .{ "height", "get_height", "set_height" },
            .{ "onredraw", "get_onredraw", "set_onredraw" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("XRQuadLayer", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*XRQuadLayerImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_height = if (implemented.get_height) &get_height else null,
        .get_onredraw = if (implemented.get_onredraw) &get_onredraw else null,
        .get_space = if (implemented.get_space) &get_space else null,
        .get_transform = if (implemented.get_transform) &get_transform else null,
        .get_width = if (implemented.get_width) &get_width else null,

        .set_height = if (implemented.set_height) &set_height else null,
        .set_onredraw = if (implemented.set_onredraw) &set_onredraw else null,
        .set_space = if (implemented.set_space) &set_space else null,
        .set_transform = if (implemented.set_transform) &set_transform else null,
        .set_width = if (implemented.set_width) &set_width else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("XRQuadLayer has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(XRQuadLayerImpl, "init") and @hasDecl(XRQuadLayerImpl, "initOwn")) @compileError("XRQuadLayerImpl defines both init and initOwn");
        if (comptime @hasDecl(XRQuadLayerImpl, "init")) return XRQuadLayerImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(XRQuadLayerImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try XRQuadLayerImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(XRQuadLayerImpl, "init")) return false;
        if (comptime @hasDecl(XRQuadLayerImpl, "construction_args")) {
            inline for (XRQuadLayerImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(XRQuadLayerImpl, "deinit") and @hasDecl(XRQuadLayerImpl, "deinitOwn")) @compileError("XRQuadLayerImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(XRQuadLayerImpl, "deinit")) return XRQuadLayerImpl.deinit(instance);
        if (comptime @hasDecl(XRQuadLayerImpl, "deinitOwn")) XRQuadLayerImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "XRQuadLayer")) {
            if (comptime @hasDecl(impls.XRQuadLayer, "installHooks")) impls.XRQuadLayer.installHooks();
        }
    }

    pub fn get_space(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_space) @compileError("XRQuadLayerImpl declares no get_space: XRQuadLayer.space is not implemented");
        return try XRQuadLayerImpl.get_space(instance);
    }

    pub fn set_space(instance: *runtime.Instance, value: *runtime.Instance) anyerror!void {
        if (comptime !implemented.set_space) @compileError("XRQuadLayerImpl declares no set_space: XRQuadLayer.space is not implemented");
        try XRQuadLayerImpl.set_space(instance, value);
    }

    pub fn get_transform(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_transform) @compileError("XRQuadLayerImpl declares no get_transform: XRQuadLayer.transform is not implemented");
        return try XRQuadLayerImpl.get_transform(instance);
    }

    pub fn set_transform(instance: *runtime.Instance, value: *runtime.Instance) anyerror!void {
        if (comptime !implemented.set_transform) @compileError("XRQuadLayerImpl declares no set_transform: XRQuadLayer.transform is not implemented");
        try XRQuadLayerImpl.set_transform(instance, value);
    }

    pub fn get_width(instance: *runtime.Instance) anyerror!f32 {
        if (comptime !implemented.get_width) @compileError("XRQuadLayerImpl declares no get_width: XRQuadLayer.width is not implemented");
        return try XRQuadLayerImpl.get_width(instance);
    }

    pub fn set_width(instance: *runtime.Instance, value: f32) anyerror!void {
        if (comptime !implemented.set_width) @compileError("XRQuadLayerImpl declares no set_width: XRQuadLayer.width is not implemented");
        try XRQuadLayerImpl.set_width(instance, value);
    }

    pub fn get_height(instance: *runtime.Instance) anyerror!f32 {
        if (comptime !implemented.get_height) @compileError("XRQuadLayerImpl declares no get_height: XRQuadLayer.height is not implemented");
        return try XRQuadLayerImpl.get_height(instance);
    }

    pub fn set_height(instance: *runtime.Instance, value: f32) anyerror!void {
        if (comptime !implemented.set_height) @compileError("XRQuadLayerImpl declares no set_height: XRQuadLayer.height is not implemented");
        try XRQuadLayerImpl.set_height(instance, value);
    }

    const event_handlers = @import("dom").event_handlers;

    pub fn get_onredraw(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(XRQuadLayerImpl, "get_onredraw")) @compileError("XRQuadLayerImpl.get_onredraw was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onredraw");
    }

    pub fn set_onredraw(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(XRQuadLayerImpl, "set_onredraw")) @compileError("XRQuadLayerImpl.set_onredraw was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onredraw", value);
    }

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{"set_onredraw"};

    /// WebIDL `double` and `float` (not `unrestricted`): the values NaN and
    /// the infinities throw a TypeError for (bit i = argument i; an attribute
    /// setter's value is bit 0).
    pub const restricted_floats = .{
        .{ "set_width", 0b1 },
        .{ "set_height", 0b1 },
    };

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "set_space", 0, "XRSpace" },
        .{ "set_transform", 0, "XRRigidTransform" },
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_space = false, // XRQuadLayerImpl.get_space is a NotImplemented stub
        .set_space = false, // XRQuadLayerImpl.set_space is a NotImplemented stub
        .get_transform = false, // XRQuadLayerImpl.get_transform is a NotImplemented stub
        .set_transform = false, // XRQuadLayerImpl.set_transform is a NotImplemented stub
        .get_width = false, // XRQuadLayerImpl.get_width is a NotImplemented stub
        .set_width = false, // XRQuadLayerImpl.set_width is a NotImplemented stub
        .get_height = false, // XRQuadLayerImpl.get_height is a NotImplemented stub
        .set_height = false, // XRQuadLayerImpl.set_height is a NotImplemented stub
        .get_onredraw = true,
        .set_onredraw = true,
    };
};
