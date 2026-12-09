//! Generated from: html.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const NavigationImpl = @import("impls").Navigation;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const EventTarget = @import("interfaces").EventTarget;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const NavigationActivation = @import("interfaces").NavigationActivation;
const NavigationTransition = @import("interfaces").NavigationTransition;
const NavigationHistoryEntry = @import("interfaces").NavigationHistoryEntry;
const USVString = @import("typedefs").USVString;
const NavigationUpdateCurrentEntryOptions = @import("dictionaries").NavigationUpdateCurrentEntryOptions;
const Observable = @import("interfaces").Observable;
const Event = @import("interfaces").Event;
const NavigationResult = @import("dictionaries").NavigationResult;
const NavigationOptions = @import("dictionaries").NavigationOptions;
const NavigationNavigateOptions = @import("dictionaries").NavigationNavigateOptions;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const EventListener = @import("interfaces").EventListener;
const NavigationReloadOptions = @import("dictionaries").NavigationReloadOptions;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const DOMString = @import("typedefs").DOMString;
const EventHandler = @import("typedefs").EventHandler;

pub const Navigation = struct {
    pub const Meta = struct {
        pub const name = "Navigation";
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
        pub const properties = webidl.exposure.attributes("Navigation", implemented, .{
            .{ "currentEntry", "get_currentEntry", null },
            .{ "transition", "get_transition", null },
            .{ "activation", "get_activation", null },
            .{ "canGoBack", "get_canGoBack", null },
            .{ "canGoForward", "get_canGoForward", null },
            .{ "onnavigate", "get_onnavigate", "set_onnavigate" },
            .{ "onnavigatesuccess", "get_onnavigatesuccess", "set_onnavigatesuccess" },
            .{ "onnavigateerror", "get_onnavigateerror", "set_onnavigateerror" },
            .{ "oncurrententrychange", "get_oncurrententrychange", "set_oncurrententrychange" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "entries", "call_entries", 0 },
            .{ "updateCurrentEntry", "call_updateCurrentEntry", 1 },
            .{ "navigate", "call_navigate", 1 },
            .{ "reload", "call_reload", 0 },
            .{ "traverseTo", "call_traverseTo", 1 },
            .{ "back", "call_back", 0 },
            .{ "forward", "call_forward", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "entries",
            "updateCurrentEntry",
            "navigate",
            "reload",
            "traverseTo",
            "back",
            "forward",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "addEventListener",
            "removeEventListener",
            "dispatchEvent",
            "when",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("Navigation", implemented, .{
            .{ "currentEntry", "get_currentEntry", null },
            .{ "transition", "get_transition", null },
            .{ "activation", "get_activation", null },
            .{ "canGoBack", "get_canGoBack", null },
            .{ "canGoForward", "get_canGoForward", null },
            .{ "onnavigate", "get_onnavigate", "set_onnavigate" },
            .{ "onnavigatesuccess", "get_onnavigatesuccess", "set_onnavigatesuccess" },
            .{ "onnavigateerror", "get_onnavigateerror", "set_onnavigateerror" },
            .{ "oncurrententrychange", "get_oncurrententrychange", "set_oncurrententrychange" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("Navigation", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*NavigationImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_activation = if (implemented.get_activation) &get_activation else null,
        .get_canGoBack = if (implemented.get_canGoBack) &get_canGoBack else null,
        .get_canGoForward = if (implemented.get_canGoForward) &get_canGoForward else null,
        .get_currentEntry = if (implemented.get_currentEntry) &get_currentEntry else null,
        .get_oncurrententrychange = if (implemented.get_oncurrententrychange) &get_oncurrententrychange else null,
        .get_onnavigate = if (implemented.get_onnavigate) &get_onnavigate else null,
        .get_onnavigateerror = if (implemented.get_onnavigateerror) &get_onnavigateerror else null,
        .get_onnavigatesuccess = if (implemented.get_onnavigatesuccess) &get_onnavigatesuccess else null,
        .get_transition = if (implemented.get_transition) &get_transition else null,

        .set_oncurrententrychange = if (implemented.set_oncurrententrychange) &set_oncurrententrychange else null,
        .set_onnavigate = if (implemented.set_onnavigate) &set_onnavigate else null,
        .set_onnavigateerror = if (implemented.set_onnavigateerror) &set_onnavigateerror else null,
        .set_onnavigatesuccess = if (implemented.set_onnavigatesuccess) &set_onnavigatesuccess else null,

        .call_back = if (implemented.call_back) &call_back else null,
        .call_entries = if (implemented.call_entries) &call_entries else null,
        .call_forward = if (implemented.call_forward) &call_forward else null,
        .call_navigate = if (implemented.call_navigate) &call_navigate else null,
        .call_reload = if (implemented.call_reload) &call_reload else null,
        .call_traverseTo = if (implemented.call_traverseTo) &call_traverseTo else null,
        .call_updateCurrentEntry = if (implemented.call_updateCurrentEntry) &call_updateCurrentEntry else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("Navigation has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(NavigationImpl, "init") and @hasDecl(NavigationImpl, "initOwn")) @compileError("NavigationImpl defines both init and initOwn");
        if (comptime @hasDecl(NavigationImpl, "init")) return NavigationImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(NavigationImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try NavigationImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(NavigationImpl, "init")) return false;
        if (comptime @hasDecl(NavigationImpl, "construction_args")) {
            inline for (NavigationImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(NavigationImpl, "deinit") and @hasDecl(NavigationImpl, "deinitOwn")) @compileError("NavigationImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(NavigationImpl, "deinit")) return NavigationImpl.deinit(instance);
        if (comptime @hasDecl(NavigationImpl, "deinitOwn")) NavigationImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "Navigation")) {
            if (comptime @hasDecl(impls.Navigation, "installHooks")) impls.Navigation.installHooks();
        }
    }

    pub fn get_currentEntry(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_currentEntry) @compileError("NavigationImpl declares no get_currentEntry: Navigation.currentEntry is not implemented");
        return try NavigationImpl.get_currentEntry(instance);
    }

    pub fn get_transition(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_transition) @compileError("NavigationImpl declares no get_transition: Navigation.transition is not implemented");
        return try NavigationImpl.get_transition(instance);
    }

    pub fn get_activation(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_activation) @compileError("NavigationImpl declares no get_activation: Navigation.activation is not implemented");
        return try NavigationImpl.get_activation(instance);
    }

    pub fn get_canGoBack(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_canGoBack) @compileError("NavigationImpl declares no get_canGoBack: Navigation.canGoBack is not implemented");
        return try NavigationImpl.get_canGoBack(instance);
    }

    pub fn get_canGoForward(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_canGoForward) @compileError("NavigationImpl declares no get_canGoForward: Navigation.canGoForward is not implemented");
        return try NavigationImpl.get_canGoForward(instance);
    }

    const event_handlers = @import("dom").event_handlers;

    pub fn get_onnavigate(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(NavigationImpl, "get_onnavigate")) return try NavigationImpl.get_onnavigate(instance);
        return event_handlers.value(EventHandler, instance, "onnavigate");
    }

    pub fn set_onnavigate(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(NavigationImpl, "set_onnavigate")) return try NavigationImpl.set_onnavigate(instance, value);
        try event_handlers.setValue(EventHandler, instance, "onnavigate", value);
    }

    pub fn get_onnavigatesuccess(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(NavigationImpl, "get_onnavigatesuccess")) return try NavigationImpl.get_onnavigatesuccess(instance);
        return event_handlers.value(EventHandler, instance, "onnavigatesuccess");
    }

    pub fn set_onnavigatesuccess(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(NavigationImpl, "set_onnavigatesuccess")) return try NavigationImpl.set_onnavigatesuccess(instance, value);
        try event_handlers.setValue(EventHandler, instance, "onnavigatesuccess", value);
    }

    pub fn get_onnavigateerror(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(NavigationImpl, "get_onnavigateerror")) return try NavigationImpl.get_onnavigateerror(instance);
        return event_handlers.value(EventHandler, instance, "onnavigateerror");
    }

    pub fn set_onnavigateerror(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(NavigationImpl, "set_onnavigateerror")) return try NavigationImpl.set_onnavigateerror(instance, value);
        try event_handlers.setValue(EventHandler, instance, "onnavigateerror", value);
    }

    pub fn get_oncurrententrychange(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(NavigationImpl, "get_oncurrententrychange")) return try NavigationImpl.get_oncurrententrychange(instance);
        return event_handlers.value(EventHandler, instance, "oncurrententrychange");
    }

    pub fn set_oncurrententrychange(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(NavigationImpl, "set_oncurrententrychange")) return try NavigationImpl.set_oncurrententrychange(instance, value);
        try event_handlers.setValue(EventHandler, instance, "oncurrententrychange", value);
    }

    pub fn call_reload(instance: *runtime.Instance, options: webidl.Opt(NavigationReloadOptions)) anyerror!NavigationResult {
        if (comptime !implemented.call_reload) @compileError("NavigationImpl declares no call_reload: Navigation.reload is not implemented");

        return try NavigationImpl.call_reload(instance, options);
    }

    pub fn call_entries(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_entries) @compileError("NavigationImpl declares no call_entries: Navigation.entries is not implemented");
        return try NavigationImpl.call_entries(instance);
    }

    pub fn call_back(instance: *runtime.Instance, options: webidl.Opt(NavigationOptions)) anyerror!NavigationResult {
        if (comptime !implemented.call_back) @compileError("NavigationImpl declares no call_back: Navigation.back is not implemented");

        return try NavigationImpl.call_back(instance, options);
    }

    pub fn call_updateCurrentEntry(instance: *runtime.Instance, options: NavigationUpdateCurrentEntryOptions) anyerror!void {
        if (comptime !implemented.call_updateCurrentEntry) @compileError("NavigationImpl declares no call_updateCurrentEntry: Navigation.updateCurrentEntry is not implemented");

        return try NavigationImpl.call_updateCurrentEntry(instance, options);
    }

    pub fn call_navigate(instance: *runtime.Instance, url: runtime.USVString, options: webidl.Opt(NavigationNavigateOptions)) anyerror!NavigationResult {
        if (comptime !implemented.call_navigate) @compileError("NavigationImpl declares no call_navigate: Navigation.navigate is not implemented");

        return try NavigationImpl.call_navigate(instance, url, options);
    }

    pub fn call_traverseTo(instance: *runtime.Instance, key: runtime.DOMString, options: webidl.Opt(NavigationOptions)) anyerror!NavigationResult {
        if (comptime !implemented.call_traverseTo) @compileError("NavigationImpl declares no call_traverseTo: Navigation.traverseTo is not implemented");

        return try NavigationImpl.call_traverseTo(instance, key, options);
    }

    pub fn call_forward(instance: *runtime.Instance, options: webidl.Opt(NavigationOptions)) anyerror!NavigationResult {
        if (comptime !implemented.call_forward) @compileError("NavigationImpl declares no call_forward: Navigation.forward is not implemented");

        return try NavigationImpl.call_forward(instance, options);
    }

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{ "set_onnavigate", "set_onnavigatesuccess", "set_onnavigateerror", "set_oncurrententrychange" };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_currentEntry = @hasDecl(NavigationImpl, "get_currentEntry"),
        .get_transition = @hasDecl(NavigationImpl, "get_transition"),
        .get_activation = @hasDecl(NavigationImpl, "get_activation"),
        .get_canGoBack = @hasDecl(NavigationImpl, "get_canGoBack"),
        .get_canGoForward = @hasDecl(NavigationImpl, "get_canGoForward"),
        .get_onnavigate = true,
        .set_onnavigate = true,
        .get_onnavigatesuccess = true,
        .set_onnavigatesuccess = true,
        .get_onnavigateerror = true,
        .set_onnavigateerror = true,
        .get_oncurrententrychange = true,
        .set_oncurrententrychange = true,
        .call_reload = @hasDecl(NavigationImpl, "call_reload"),
        .call_entries = @hasDecl(NavigationImpl, "call_entries"),
        .call_back = @hasDecl(NavigationImpl, "call_back"),
        .call_updateCurrentEntry = @hasDecl(NavigationImpl, "call_updateCurrentEntry"),
        .call_navigate = @hasDecl(NavigationImpl, "call_navigate"),
        .call_traverseTo = @hasDecl(NavigationImpl, "call_traverseTo"),
        .call_forward = @hasDecl(NavigationImpl, "call_forward"),
    };
};
