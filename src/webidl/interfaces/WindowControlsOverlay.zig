//! Generated from: window-controls-overlay.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const WindowControlsOverlayImpl = @import("impls").WindowControlsOverlay;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const EventTarget = @import("interfaces").EventTarget;
const DOMString = @import("typedefs").DOMString;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const DOMRect = @import("interfaces").DOMRect;
const Event = @import("interfaces").Event;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const EventListener = @import("interfaces").EventListener;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const EventHandler = @import("typedefs").EventHandler;
const Observable = @import("interfaces").Observable;

pub const WindowControlsOverlay = struct {
    pub const Meta = struct {
        pub const name = "WindowControlsOverlay";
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
        pub const properties = webidl.exposure.attributes("WindowControlsOverlay", implemented, .{
            .{ "visible", "get_visible", null },
            .{ "ongeometrychange", "get_ongeometrychange", "set_ongeometrychange" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "getTitlebarAreaRect", "call_getTitlebarAreaRect", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "getTitlebarAreaRect",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "addEventListener",
            "removeEventListener",
            "dispatchEvent",
            "when",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("WindowControlsOverlay", implemented, .{
            .{ "visible", "get_visible", null },
            .{ "ongeometrychange", "get_ongeometrychange", "set_ongeometrychange" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("WindowControlsOverlay", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*WindowControlsOverlayImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_ongeometrychange = if (implemented.get_ongeometrychange) &get_ongeometrychange else null,
        .get_visible = if (implemented.get_visible) &get_visible else null,

        .set_ongeometrychange = if (implemented.set_ongeometrychange) &set_ongeometrychange else null,

        .call_getTitlebarAreaRect = if (implemented.call_getTitlebarAreaRect) &call_getTitlebarAreaRect else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("WindowControlsOverlay has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(WindowControlsOverlayImpl, "init") and @hasDecl(WindowControlsOverlayImpl, "initOwn")) @compileError("WindowControlsOverlayImpl defines both init and initOwn");
        if (comptime @hasDecl(WindowControlsOverlayImpl, "init")) return WindowControlsOverlayImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(WindowControlsOverlayImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try WindowControlsOverlayImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(WindowControlsOverlayImpl, "init")) return false;
        if (comptime @hasDecl(WindowControlsOverlayImpl, "construction_args")) {
            inline for (WindowControlsOverlayImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(WindowControlsOverlayImpl, "deinit") and @hasDecl(WindowControlsOverlayImpl, "deinitOwn")) @compileError("WindowControlsOverlayImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(WindowControlsOverlayImpl, "deinit")) return WindowControlsOverlayImpl.deinit(instance);
        if (comptime @hasDecl(WindowControlsOverlayImpl, "deinitOwn")) WindowControlsOverlayImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "WindowControlsOverlay")) {
            if (comptime @hasDecl(impls.WindowControlsOverlay, "installHooks")) impls.WindowControlsOverlay.installHooks();
        }
    }

    pub fn get_visible(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_visible) @compileError("WindowControlsOverlayImpl declares no get_visible: WindowControlsOverlay.visible is not implemented");
        return try WindowControlsOverlayImpl.get_visible(instance);
    }

    const event_handlers = @import("dom").event_handlers;

    pub fn get_ongeometrychange(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(WindowControlsOverlayImpl, "get_ongeometrychange")) @compileError("WindowControlsOverlayImpl.get_ongeometrychange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "ongeometrychange");
    }

    pub fn set_ongeometrychange(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(WindowControlsOverlayImpl, "set_ongeometrychange")) @compileError("WindowControlsOverlayImpl.set_ongeometrychange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "ongeometrychange", value);
    }

    pub fn call_getTitlebarAreaRect(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.call_getTitlebarAreaRect) @compileError("WindowControlsOverlayImpl declares no call_getTitlebarAreaRect: WindowControlsOverlay.getTitlebarAreaRect is not implemented");
        return try WindowControlsOverlayImpl.call_getTitlebarAreaRect(instance);
    }

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{"set_ongeometrychange"};

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_visible = false, // WindowControlsOverlayImpl.get_visible is a NotImplemented stub
        .get_ongeometrychange = true,
        .set_ongeometrychange = true,
        .call_getTitlebarAreaRect = false, // WindowControlsOverlayImpl.call_getTitlebarAreaRect is a NotImplemented stub
    };
};
