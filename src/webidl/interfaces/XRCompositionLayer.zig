//! Generated from: webxrlayers.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const XRCompositionLayerImpl = @import("impls").XRCompositionLayer;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const XRLayer = @import("interfaces").XRLayer;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const DOMString = @import("typedefs").DOMString;
const Event = @import("interfaces").Event;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const EventListener = @import("interfaces").EventListener;
const XRLayerLayout = @import("enums").XRLayerLayout;
const XRLayerQuality = @import("enums").XRLayerQuality;
const Observable = @import("interfaces").Observable;

pub const XRCompositionLayer = struct {
    pub const Meta = struct {
        pub const name = "XRCompositionLayer";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = XRLayer.State;
        pub const ParentInterface = XRLayer;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("XRCompositionLayer", implemented, .{
            .{ "layout", "get_layout", null },
            .{ "blendTextureSourceAlpha", "get_blendTextureSourceAlpha", "set_blendTextureSourceAlpha" },
            .{ "forceMonoPresentation", "get_forceMonoPresentation", "set_forceMonoPresentation" },
            .{ "opacity", "get_opacity", "set_opacity" },
            .{ "mipLevels", "get_mipLevels", null },
            .{ "quality", "get_quality", "set_quality" },
            .{ "needsRedraw", "get_needsRedraw", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "destroy", "call_destroy", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "destroy",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "addEventListener",
            "removeEventListener",
            "dispatchEvent",
            "when",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("XRCompositionLayer", implemented, .{
            .{ "layout", "get_layout", null },
            .{ "blendTextureSourceAlpha", "get_blendTextureSourceAlpha", "set_blendTextureSourceAlpha" },
            .{ "forceMonoPresentation", "get_forceMonoPresentation", "set_forceMonoPresentation" },
            .{ "opacity", "get_opacity", "set_opacity" },
            .{ "mipLevels", "get_mipLevels", null },
            .{ "quality", "get_quality", "set_quality" },
            .{ "needsRedraw", "get_needsRedraw", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("XRCompositionLayer", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*XRCompositionLayerImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_blendTextureSourceAlpha = if (implemented.get_blendTextureSourceAlpha) &get_blendTextureSourceAlpha else null,
        .get_forceMonoPresentation = if (implemented.get_forceMonoPresentation) &get_forceMonoPresentation else null,
        .get_layout = if (implemented.get_layout) &get_layout else null,
        .get_mipLevels = if (implemented.get_mipLevels) &get_mipLevels else null,
        .get_needsRedraw = if (implemented.get_needsRedraw) &get_needsRedraw else null,
        .get_opacity = if (implemented.get_opacity) &get_opacity else null,
        .get_quality = if (implemented.get_quality) &get_quality else null,

        .set_blendTextureSourceAlpha = if (implemented.set_blendTextureSourceAlpha) &set_blendTextureSourceAlpha else null,
        .set_forceMonoPresentation = if (implemented.set_forceMonoPresentation) &set_forceMonoPresentation else null,
        .set_opacity = if (implemented.set_opacity) &set_opacity else null,
        .set_quality = if (implemented.set_quality) &set_quality else null,

        .call_destroy = if (implemented.call_destroy) &call_destroy else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("XRCompositionLayer has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(XRCompositionLayerImpl, "init") and @hasDecl(XRCompositionLayerImpl, "initOwn")) @compileError("XRCompositionLayerImpl defines both init and initOwn");
        if (comptime @hasDecl(XRCompositionLayerImpl, "init")) return XRCompositionLayerImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(XRCompositionLayerImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try XRCompositionLayerImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(XRCompositionLayerImpl, "init")) return false;
        if (comptime @hasDecl(XRCompositionLayerImpl, "construction_args")) {
            inline for (XRCompositionLayerImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(XRCompositionLayerImpl, "deinit") and @hasDecl(XRCompositionLayerImpl, "deinitOwn")) @compileError("XRCompositionLayerImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(XRCompositionLayerImpl, "deinit")) return XRCompositionLayerImpl.deinit(instance);
        if (comptime @hasDecl(XRCompositionLayerImpl, "deinitOwn")) XRCompositionLayerImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "XRCompositionLayer")) {
            if (comptime @hasDecl(impls.XRCompositionLayer, "installHooks")) impls.XRCompositionLayer.installHooks();
        }
    }

    pub fn get_layout(instance: *runtime.Instance) anyerror!XRLayerLayout {
        if (comptime !implemented.get_layout) @compileError("XRCompositionLayerImpl declares no get_layout: XRCompositionLayer.layout is not implemented");
        return try XRCompositionLayerImpl.get_layout(instance);
    }

    pub fn get_blendTextureSourceAlpha(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_blendTextureSourceAlpha) @compileError("XRCompositionLayerImpl declares no get_blendTextureSourceAlpha: XRCompositionLayer.blendTextureSourceAlpha is not implemented");
        return try XRCompositionLayerImpl.get_blendTextureSourceAlpha(instance);
    }

    pub fn set_blendTextureSourceAlpha(instance: *runtime.Instance, value: bool) anyerror!void {
        if (comptime !implemented.set_blendTextureSourceAlpha) @compileError("XRCompositionLayerImpl declares no set_blendTextureSourceAlpha: XRCompositionLayer.blendTextureSourceAlpha is not implemented");
        try XRCompositionLayerImpl.set_blendTextureSourceAlpha(instance, value);
    }

    pub fn get_forceMonoPresentation(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_forceMonoPresentation) @compileError("XRCompositionLayerImpl declares no get_forceMonoPresentation: XRCompositionLayer.forceMonoPresentation is not implemented");
        return try XRCompositionLayerImpl.get_forceMonoPresentation(instance);
    }

    pub fn set_forceMonoPresentation(instance: *runtime.Instance, value: bool) anyerror!void {
        if (comptime !implemented.set_forceMonoPresentation) @compileError("XRCompositionLayerImpl declares no set_forceMonoPresentation: XRCompositionLayer.forceMonoPresentation is not implemented");
        try XRCompositionLayerImpl.set_forceMonoPresentation(instance, value);
    }

    pub fn get_opacity(instance: *runtime.Instance) anyerror!f32 {
        if (comptime !implemented.get_opacity) @compileError("XRCompositionLayerImpl declares no get_opacity: XRCompositionLayer.opacity is not implemented");
        return try XRCompositionLayerImpl.get_opacity(instance);
    }

    pub fn set_opacity(instance: *runtime.Instance, value: f32) anyerror!void {
        if (comptime !implemented.set_opacity) @compileError("XRCompositionLayerImpl declares no set_opacity: XRCompositionLayer.opacity is not implemented");
        try XRCompositionLayerImpl.set_opacity(instance, value);
    }

    pub fn get_mipLevels(instance: *runtime.Instance) anyerror!u32 {
        if (comptime !implemented.get_mipLevels) @compileError("XRCompositionLayerImpl declares no get_mipLevels: XRCompositionLayer.mipLevels is not implemented");
        return try XRCompositionLayerImpl.get_mipLevels(instance);
    }

    pub fn get_quality(instance: *runtime.Instance) anyerror!XRLayerQuality {
        if (comptime !implemented.get_quality) @compileError("XRCompositionLayerImpl declares no get_quality: XRCompositionLayer.quality is not implemented");
        return try XRCompositionLayerImpl.get_quality(instance);
    }

    pub fn set_quality(instance: *runtime.Instance, value: XRLayerQuality) anyerror!void {
        if (comptime !implemented.set_quality) @compileError("XRCompositionLayerImpl declares no set_quality: XRCompositionLayer.quality is not implemented");
        try XRCompositionLayerImpl.set_quality(instance, value);
    }

    pub fn get_needsRedraw(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_needsRedraw) @compileError("XRCompositionLayerImpl declares no get_needsRedraw: XRCompositionLayer.needsRedraw is not implemented");
        return try XRCompositionLayerImpl.get_needsRedraw(instance);
    }

    pub fn call_destroy(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_destroy) @compileError("XRCompositionLayerImpl declares no call_destroy: XRCompositionLayer.destroy is not implemented");
        return try XRCompositionLayerImpl.call_destroy(instance);
    }

    /// WebIDL `double` and `float` (not `unrestricted`): the values NaN and
    /// the infinities throw a TypeError for (bit i = argument i; an attribute
    /// setter's value is bit 0).
    pub const restricted_floats = .{
        .{ "set_opacity", 0b1 },
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_layout = false, // XRCompositionLayerImpl.get_layout is a NotImplemented stub
        .get_blendTextureSourceAlpha = false, // XRCompositionLayerImpl.get_blendTextureSourceAlpha is a NotImplemented stub
        .set_blendTextureSourceAlpha = false, // XRCompositionLayerImpl.set_blendTextureSourceAlpha is a NotImplemented stub
        .get_forceMonoPresentation = false, // XRCompositionLayerImpl.get_forceMonoPresentation is a NotImplemented stub
        .set_forceMonoPresentation = false, // XRCompositionLayerImpl.set_forceMonoPresentation is a NotImplemented stub
        .get_opacity = false, // XRCompositionLayerImpl.get_opacity is a NotImplemented stub
        .set_opacity = false, // XRCompositionLayerImpl.set_opacity is a NotImplemented stub
        .get_mipLevels = false, // XRCompositionLayerImpl.get_mipLevels is a NotImplemented stub
        .get_quality = false, // XRCompositionLayerImpl.get_quality is a NotImplemented stub
        .set_quality = false, // XRCompositionLayerImpl.set_quality is a NotImplemented stub
        .get_needsRedraw = false, // XRCompositionLayerImpl.get_needsRedraw is a NotImplemented stub
        .call_destroy = false, // XRCompositionLayerImpl.call_destroy is a NotImplemented stub
    };
};
