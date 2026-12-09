//! Generated from: webxrlayers.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const XRCylinderLayerImpl = @import("impls").XRCylinderLayer;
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

pub const XRCylinderLayer = struct {
    pub const Meta = struct {
        pub const name = "XRCylinderLayer";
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
        pub const properties = webidl.exposure.attributes("XRCylinderLayer", implemented, .{
            .{ "space", "get_space", "set_space" },
            .{ "transform", "get_transform", "set_transform" },
            .{ "radius", "get_radius", "set_radius" },
            .{ "centralAngle", "get_centralAngle", "set_centralAngle" },
            .{ "aspectRatio", "get_aspectRatio", "set_aspectRatio" },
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
        pub const eager_properties = webidl.exposure.attributes("XRCylinderLayer", implemented, .{
            .{ "space", "get_space", "set_space" },
            .{ "transform", "get_transform", "set_transform" },
            .{ "radius", "get_radius", "set_radius" },
            .{ "centralAngle", "get_centralAngle", "set_centralAngle" },
            .{ "aspectRatio", "get_aspectRatio", "set_aspectRatio" },
            .{ "onredraw", "get_onredraw", "set_onredraw" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("XRCylinderLayer", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*XRCylinderLayerImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_aspectRatio = if (implemented.get_aspectRatio) &get_aspectRatio else null,
        .get_centralAngle = if (implemented.get_centralAngle) &get_centralAngle else null,
        .get_onredraw = if (implemented.get_onredraw) &get_onredraw else null,
        .get_radius = if (implemented.get_radius) &get_radius else null,
        .get_space = if (implemented.get_space) &get_space else null,
        .get_transform = if (implemented.get_transform) &get_transform else null,

        .set_aspectRatio = if (implemented.set_aspectRatio) &set_aspectRatio else null,
        .set_centralAngle = if (implemented.set_centralAngle) &set_centralAngle else null,
        .set_onredraw = if (implemented.set_onredraw) &set_onredraw else null,
        .set_radius = if (implemented.set_radius) &set_radius else null,
        .set_space = if (implemented.set_space) &set_space else null,
        .set_transform = if (implemented.set_transform) &set_transform else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("XRCylinderLayer has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(XRCylinderLayerImpl, "init") and @hasDecl(XRCylinderLayerImpl, "initOwn")) @compileError("XRCylinderLayerImpl defines both init and initOwn");
        if (comptime @hasDecl(XRCylinderLayerImpl, "init")) return XRCylinderLayerImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(XRCylinderLayerImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try XRCylinderLayerImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(XRCylinderLayerImpl, "init")) return false;
        if (comptime @hasDecl(XRCylinderLayerImpl, "construction_args")) {
            inline for (XRCylinderLayerImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(XRCylinderLayerImpl, "deinit") and @hasDecl(XRCylinderLayerImpl, "deinitOwn")) @compileError("XRCylinderLayerImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(XRCylinderLayerImpl, "deinit")) return XRCylinderLayerImpl.deinit(instance);
        if (comptime @hasDecl(XRCylinderLayerImpl, "deinitOwn")) XRCylinderLayerImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "XRCylinderLayer")) {
            if (comptime @hasDecl(impls.XRCylinderLayer, "installHooks")) impls.XRCylinderLayer.installHooks();
        }
    }

    pub fn get_space(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_space) @compileError("XRCylinderLayerImpl declares no get_space: XRCylinderLayer.space is not implemented");
        return try XRCylinderLayerImpl.get_space(instance);
    }

    pub fn set_space(instance: *runtime.Instance, value: *runtime.Instance) anyerror!void {
        if (comptime !implemented.set_space) @compileError("XRCylinderLayerImpl declares no set_space: XRCylinderLayer.space is not implemented");
        try XRCylinderLayerImpl.set_space(instance, value);
    }

    pub fn get_transform(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_transform) @compileError("XRCylinderLayerImpl declares no get_transform: XRCylinderLayer.transform is not implemented");
        return try XRCylinderLayerImpl.get_transform(instance);
    }

    pub fn set_transform(instance: *runtime.Instance, value: *runtime.Instance) anyerror!void {
        if (comptime !implemented.set_transform) @compileError("XRCylinderLayerImpl declares no set_transform: XRCylinderLayer.transform is not implemented");
        try XRCylinderLayerImpl.set_transform(instance, value);
    }

    pub fn get_radius(instance: *runtime.Instance) anyerror!f32 {
        if (comptime !implemented.get_radius) @compileError("XRCylinderLayerImpl declares no get_radius: XRCylinderLayer.radius is not implemented");
        return try XRCylinderLayerImpl.get_radius(instance);
    }

    pub fn set_radius(instance: *runtime.Instance, value: f32) anyerror!void {
        if (comptime !implemented.set_radius) @compileError("XRCylinderLayerImpl declares no set_radius: XRCylinderLayer.radius is not implemented");
        try XRCylinderLayerImpl.set_radius(instance, value);
    }

    pub fn get_centralAngle(instance: *runtime.Instance) anyerror!f32 {
        if (comptime !implemented.get_centralAngle) @compileError("XRCylinderLayerImpl declares no get_centralAngle: XRCylinderLayer.centralAngle is not implemented");
        return try XRCylinderLayerImpl.get_centralAngle(instance);
    }

    pub fn set_centralAngle(instance: *runtime.Instance, value: f32) anyerror!void {
        if (comptime !implemented.set_centralAngle) @compileError("XRCylinderLayerImpl declares no set_centralAngle: XRCylinderLayer.centralAngle is not implemented");
        try XRCylinderLayerImpl.set_centralAngle(instance, value);
    }

    pub fn get_aspectRatio(instance: *runtime.Instance) anyerror!f32 {
        if (comptime !implemented.get_aspectRatio) @compileError("XRCylinderLayerImpl declares no get_aspectRatio: XRCylinderLayer.aspectRatio is not implemented");
        return try XRCylinderLayerImpl.get_aspectRatio(instance);
    }

    pub fn set_aspectRatio(instance: *runtime.Instance, value: f32) anyerror!void {
        if (comptime !implemented.set_aspectRatio) @compileError("XRCylinderLayerImpl declares no set_aspectRatio: XRCylinderLayer.aspectRatio is not implemented");
        try XRCylinderLayerImpl.set_aspectRatio(instance, value);
    }

    const event_handlers = @import("dom").event_handlers;

    pub fn get_onredraw(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(XRCylinderLayerImpl, "get_onredraw")) @compileError("XRCylinderLayerImpl.get_onredraw was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onredraw");
    }

    pub fn set_onredraw(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(XRCylinderLayerImpl, "set_onredraw")) @compileError("XRCylinderLayerImpl.set_onredraw was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onredraw", value);
    }

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{"set_onredraw"};

    /// WebIDL `double` and `float` (not `unrestricted`): the values NaN and
    /// the infinities throw a TypeError for (bit i = argument i; an attribute
    /// setter's value is bit 0).
    pub const restricted_floats = .{
        .{ "set_radius", 0b1 },
        .{ "set_centralAngle", 0b1 },
        .{ "set_aspectRatio", 0b1 },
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
        .get_space = false, // XRCylinderLayerImpl.get_space is a NotImplemented stub
        .set_space = false, // XRCylinderLayerImpl.set_space is a NotImplemented stub
        .get_transform = false, // XRCylinderLayerImpl.get_transform is a NotImplemented stub
        .set_transform = false, // XRCylinderLayerImpl.set_transform is a NotImplemented stub
        .get_radius = false, // XRCylinderLayerImpl.get_radius is a NotImplemented stub
        .set_radius = false, // XRCylinderLayerImpl.set_radius is a NotImplemented stub
        .get_centralAngle = false, // XRCylinderLayerImpl.get_centralAngle is a NotImplemented stub
        .set_centralAngle = false, // XRCylinderLayerImpl.set_centralAngle is a NotImplemented stub
        .get_aspectRatio = false, // XRCylinderLayerImpl.get_aspectRatio is a NotImplemented stub
        .set_aspectRatio = false, // XRCylinderLayerImpl.set_aspectRatio is a NotImplemented stub
        .get_onredraw = true,
        .set_onredraw = true,
    };
};
