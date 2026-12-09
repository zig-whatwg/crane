//! Generated from: window-management.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const ScreenDetailsImpl = @import("impls").ScreenDetails;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const EventTarget = @import("interfaces").EventTarget;
const DOMString = @import("typedefs").DOMString;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const Event = @import("interfaces").Event;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const ScreenDetailed = @import("interfaces").ScreenDetailed;
const EventListener = @import("interfaces").EventListener;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const EventHandler = @import("typedefs").EventHandler;
const Observable = @import("interfaces").Observable;

pub const ScreenDetails = struct {
    pub const Meta = struct {
        pub const name = "ScreenDetails";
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
        pub const properties = webidl.exposure.attributes("ScreenDetails", implemented, .{
            .{ "screens", "get_screens", null },
            .{ "currentScreen", "get_currentScreen", null },
            .{ "onscreenschange", "get_onscreenschange", "set_onscreenschange" },
            .{ "oncurrentscreenchange", "get_oncurrentscreenchange", "set_oncurrentscreenchange" },
        });

        /// FrozenArray<T> attributes: their getters return the array as a JSValue, and
        /// the binding gives each isolated world a frozen array of its own.
        pub const frozen_array_attributes = .{
            "screens",
        };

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
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("ScreenDetails", implemented, .{
            .{ "screens", "get_screens", null },
            .{ "currentScreen", "get_currentScreen", null },
            .{ "onscreenschange", "get_onscreenschange", "set_onscreenschange" },
            .{ "oncurrentscreenchange", "get_oncurrentscreenchange", "set_oncurrentscreenchange" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("ScreenDetails", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*ScreenDetailsImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_currentScreen = if (implemented.get_currentScreen) &get_currentScreen else null,
        .get_oncurrentscreenchange = if (implemented.get_oncurrentscreenchange) &get_oncurrentscreenchange else null,
        .get_onscreenschange = if (implemented.get_onscreenschange) &get_onscreenschange else null,
        .get_screens = if (implemented.get_screens) &get_screens else null,

        .set_oncurrentscreenchange = if (implemented.set_oncurrentscreenchange) &set_oncurrentscreenchange else null,
        .set_onscreenschange = if (implemented.set_onscreenschange) &set_onscreenschange else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("ScreenDetails has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(ScreenDetailsImpl, "init") and @hasDecl(ScreenDetailsImpl, "initOwn")) @compileError("ScreenDetailsImpl defines both init and initOwn");
        if (comptime @hasDecl(ScreenDetailsImpl, "init")) return ScreenDetailsImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(ScreenDetailsImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try ScreenDetailsImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(ScreenDetailsImpl, "init")) return false;
        if (comptime @hasDecl(ScreenDetailsImpl, "construction_args")) {
            inline for (ScreenDetailsImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(ScreenDetailsImpl, "deinit") and @hasDecl(ScreenDetailsImpl, "deinitOwn")) @compileError("ScreenDetailsImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(ScreenDetailsImpl, "deinit")) return ScreenDetailsImpl.deinit(instance);
        if (comptime @hasDecl(ScreenDetailsImpl, "deinitOwn")) ScreenDetailsImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "ScreenDetails")) {
            if (comptime @hasDecl(impls.ScreenDetails, "installHooks")) impls.ScreenDetails.installHooks();
        }
    }

    pub fn get_screens(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_screens) @compileError("ScreenDetailsImpl declares no get_screens: ScreenDetails.screens is not implemented");
        return try ScreenDetailsImpl.get_screens(instance);
    }

    pub fn get_currentScreen(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_currentScreen) @compileError("ScreenDetailsImpl declares no get_currentScreen: ScreenDetails.currentScreen is not implemented");
        return try ScreenDetailsImpl.get_currentScreen(instance);
    }

    const event_handlers = @import("dom").event_handlers;

    pub fn get_onscreenschange(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(ScreenDetailsImpl, "get_onscreenschange")) @compileError("ScreenDetailsImpl.get_onscreenschange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "onscreenschange");
    }

    pub fn set_onscreenschange(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(ScreenDetailsImpl, "set_onscreenschange")) @compileError("ScreenDetailsImpl.set_onscreenschange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "onscreenschange", value);
    }

    pub fn get_oncurrentscreenchange(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime !@hasDecl(ScreenDetailsImpl, "get_oncurrentscreenchange")) @compileError("ScreenDetailsImpl.get_oncurrentscreenchange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        return event_handlers.value(EventHandler, instance, "oncurrentscreenchange");
    }

    pub fn set_oncurrentscreenchange(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime !@hasDecl(ScreenDetailsImpl, "set_oncurrentscreenchange")) @compileError("ScreenDetailsImpl.set_oncurrentscreenchange was a NotImplemented stub when this file was generated: regenerate (zig build codegen -- --dest-root src/webidl/)");
        try event_handlers.setValue(EventHandler, instance, "oncurrentscreenchange", value);
    }

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{ "set_onscreenschange", "set_oncurrentscreenchange" };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_screens = false, // ScreenDetailsImpl.get_screens is a NotImplemented stub
        .get_currentScreen = false, // ScreenDetailsImpl.get_currentScreen is a NotImplemented stub
        .get_onscreenschange = true,
        .set_onscreenschange = true,
        .get_oncurrentscreenchange = true,
        .set_oncurrentscreenchange = true,
    };
};
