//! Generated from: html.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const NavigationHistoryEntryImpl = @import("impls").NavigationHistoryEntry;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const EventTarget = @import("interfaces").EventTarget;
const EventHandler = @import("typedefs").EventHandler;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const Event = @import("interfaces").Event;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const EventListener = @import("interfaces").EventListener;
const USVString = @import("typedefs").USVString;
const DOMString = @import("typedefs").DOMString;
const Observable = @import("interfaces").Observable;

pub const NavigationHistoryEntry = struct {
    pub const Meta = struct {
        pub const name = "NavigationHistoryEntry";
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
        pub const properties = webidl.exposure.attributes("NavigationHistoryEntry", implemented, .{
            .{ "url", "get_url", null },
            .{ "key", "get_key", null },
            .{ "id", "get_id", null },
            .{ "index", "get_index", null },
            .{ "sameDocument", "get_sameDocument", null },
            .{ "ondispose", "get_ondispose", "set_ondispose" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "getState", "call_getState", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "getState",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "addEventListener",
            "removeEventListener",
            "dispatchEvent",
            "when",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("NavigationHistoryEntry", implemented, .{
            .{ "url", "get_url", null },
            .{ "key", "get_key", null },
            .{ "id", "get_id", null },
            .{ "index", "get_index", null },
            .{ "sameDocument", "get_sameDocument", null },
            .{ "ondispose", "get_ondispose", "set_ondispose" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("NavigationHistoryEntry", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*NavigationHistoryEntryImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_id = if (implemented.get_id) &get_id else null,
        .get_index = if (implemented.get_index) &get_index else null,
        .get_key = if (implemented.get_key) &get_key else null,
        .get_ondispose = if (implemented.get_ondispose) &get_ondispose else null,
        .get_sameDocument = if (implemented.get_sameDocument) &get_sameDocument else null,
        .get_url = if (implemented.get_url) &get_url else null,

        .set_ondispose = if (implemented.set_ondispose) &set_ondispose else null,

        .call_getState = if (implemented.call_getState) &call_getState else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("NavigationHistoryEntry has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(NavigationHistoryEntryImpl, "init") and @hasDecl(NavigationHistoryEntryImpl, "initOwn")) @compileError("NavigationHistoryEntryImpl defines both init and initOwn");
        if (comptime @hasDecl(NavigationHistoryEntryImpl, "init")) return NavigationHistoryEntryImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(NavigationHistoryEntryImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try NavigationHistoryEntryImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(NavigationHistoryEntryImpl, "init")) return false;
        if (comptime @hasDecl(NavigationHistoryEntryImpl, "construction_args")) {
            inline for (NavigationHistoryEntryImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(NavigationHistoryEntryImpl, "deinit") and @hasDecl(NavigationHistoryEntryImpl, "deinitOwn")) @compileError("NavigationHistoryEntryImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(NavigationHistoryEntryImpl, "deinit")) return NavigationHistoryEntryImpl.deinit(instance);
        if (comptime @hasDecl(NavigationHistoryEntryImpl, "deinitOwn")) NavigationHistoryEntryImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "NavigationHistoryEntry")) {
            if (comptime @hasDecl(impls.NavigationHistoryEntry, "installHooks")) impls.NavigationHistoryEntry.installHooks();
        }
    }

    pub fn get_url(instance: *runtime.Instance) anyerror!?runtime.USVString {
        if (comptime !implemented.get_url) @compileError("NavigationHistoryEntryImpl declares no get_url: NavigationHistoryEntry.url is not implemented");
        return try NavigationHistoryEntryImpl.get_url(instance);
    }

    pub fn get_key(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_key) @compileError("NavigationHistoryEntryImpl declares no get_key: NavigationHistoryEntry.key is not implemented");
        return try NavigationHistoryEntryImpl.get_key(instance);
    }

    pub fn get_id(instance: *runtime.Instance) anyerror!runtime.DOMString {
        if (comptime !implemented.get_id) @compileError("NavigationHistoryEntryImpl declares no get_id: NavigationHistoryEntry.id is not implemented");
        return try NavigationHistoryEntryImpl.get_id(instance);
    }

    pub fn get_index(instance: *runtime.Instance) anyerror!i64 {
        if (comptime !implemented.get_index) @compileError("NavigationHistoryEntryImpl declares no get_index: NavigationHistoryEntry.index is not implemented");
        return try NavigationHistoryEntryImpl.get_index(instance);
    }

    pub fn get_sameDocument(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_sameDocument) @compileError("NavigationHistoryEntryImpl declares no get_sameDocument: NavigationHistoryEntry.sameDocument is not implemented");
        return try NavigationHistoryEntryImpl.get_sameDocument(instance);
    }

    const event_handlers = @import("dom").event_handlers;

    pub fn get_ondispose(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(NavigationHistoryEntryImpl, "get_ondispose")) return try NavigationHistoryEntryImpl.get_ondispose(instance);
        return event_handlers.value(EventHandler, instance, "ondispose");
    }

    pub fn set_ondispose(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(NavigationHistoryEntryImpl, "set_ondispose")) return try NavigationHistoryEntryImpl.set_ondispose(instance, value);
        try event_handlers.setValue(EventHandler, instance, "ondispose", value);
    }

    pub fn call_getState(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getState) @compileError("NavigationHistoryEntryImpl declares no call_getState: NavigationHistoryEntry.getState is not implemented");
        return try NavigationHistoryEntryImpl.call_getState(instance);
    }

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{"set_ondispose"};

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_url = @hasDecl(NavigationHistoryEntryImpl, "get_url"),
        .get_key = @hasDecl(NavigationHistoryEntryImpl, "get_key"),
        .get_id = @hasDecl(NavigationHistoryEntryImpl, "get_id"),
        .get_index = @hasDecl(NavigationHistoryEntryImpl, "get_index"),
        .get_sameDocument = @hasDecl(NavigationHistoryEntryImpl, "get_sameDocument"),
        .get_ondispose = true,
        .set_ondispose = true,
        .call_getState = @hasDecl(NavigationHistoryEntryImpl, "call_getState"),
    };
};
