//! Generated from: html.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const EventSourceImpl = @import("impls").EventSource;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const EventTarget = @import("interfaces").EventTarget;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const DOMString = @import("typedefs").DOMString;
const Event = @import("interfaces").Event;
const EventSourceInit = @import("dictionaries").EventSourceInit;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const EventListener = @import("interfaces").EventListener;
const USVString = @import("typedefs").USVString;
const EventHandler = @import("typedefs").EventHandler;
const Observable = @import("interfaces").Observable;

pub const EventSource = struct {
    pub const Meta = struct {
        pub const name = "EventSource";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = EventTarget.State;
        pub const ParentInterface = EventTarget;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier_list = &.{ "Window", "Worker" } } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{
            .Window = true,
            .Worker = true,
        };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("EventSource", implemented, .{
            .{ "url", "get_url", null },
            .{ "withCredentials", "get_withCredentials", null },
            .{ "readyState", "get_readyState", null },
            .{ "onopen", "get_onopen", "set_onopen" },
            .{ "onmessage", "get_onmessage", "set_onmessage" },
            .{ "onerror", "get_onerror", "set_onerror" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "close", "call_close", 0 },
        });

        /// Constants binding hints for V8Interface (JS name, getter fn name)
        pub const constants = .{
            .{ "CONNECTING", "get_CONNECTING" },
            .{ "OPEN", "get_OPEN" },
            .{ "CLOSED", "get_CLOSED" },
        };

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "close",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "addEventListener",
            "removeEventListener",
            "dispatchEvent",
            "when",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("EventSource", implemented, .{
            .{ "url", "get_url", null },
            .{ "withCredentials", "get_withCredentials", null },
            .{ "readyState", "get_readyState", null },
            .{ "onopen", "get_onopen", "set_onopen" },
            .{ "onmessage", "get_onmessage", "set_onmessage" },
            .{ "onerror", "get_onerror", "set_onerror" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("EventSource", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*EventSourceImpl.InternalState = null,
        },
    );

    // ========================================
    // Constants (static getters)
    // ========================================

    /// WebIDL constant: const unsigned short CONNECTING = 0;
    pub fn get_CONNECTING() u16 {
        return 0;
    }

    /// WebIDL constant: const unsigned short OPEN = 1;
    pub fn get_OPEN() u16 {
        return 1;
    }

    /// WebIDL constant: const unsigned short CLOSED = 2;
    pub fn get_CLOSED() u16 {
        return 2;
    }

    const delegates = .{
        .get_CLOSED = &get_CLOSED,
        .get_CONNECTING = &get_CONNECTING,
        .get_OPEN = &get_OPEN,
        .get_onerror = if (implemented.get_onerror) &get_onerror else null,
        .get_onmessage = if (implemented.get_onmessage) &get_onmessage else null,
        .get_onopen = if (implemented.get_onopen) &get_onopen else null,
        .get_readyState = if (implemented.get_readyState) &get_readyState else null,
        .get_url = if (implemented.get_url) &get_url else null,
        .get_withCredentials = if (implemented.get_withCredentials) &get_withCredentials else null,

        .set_onerror = if (implemented.set_onerror) &set_onerror else null,
        .set_onmessage = if (implemented.set_onmessage) &set_onmessage else null,
        .set_onopen = if (implemented.set_onopen) &set_onopen else null,

        .call_close = if (implemented.call_close) &call_close else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("EventSource has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(EventSourceImpl, "init") and @hasDecl(EventSourceImpl, "initOwn")) @compileError("EventSourceImpl defines both init and initOwn");
        if (comptime @hasDecl(EventSourceImpl, "init")) return EventSourceImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(EventSourceImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try EventSourceImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(EventSourceImpl, "init")) return false;
        if (comptime @hasDecl(EventSourceImpl, "construction_args")) {
            inline for (EventSourceImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(EventSourceImpl, "deinit") and @hasDecl(EventSourceImpl, "deinitOwn")) @compileError("EventSourceImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(EventSourceImpl, "deinit")) return EventSourceImpl.deinit(instance);
        if (comptime @hasDecl(EventSourceImpl, "deinitOwn")) EventSourceImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "EventSource")) {
            if (comptime @hasDecl(impls.EventSource, "installHooks")) impls.EventSource.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 1;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, url: runtime.USVString, eventSourceInitDict: webidl.Opt(EventSourceInit)) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("EventSourceImpl declares no call_constructor: EventSource's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(EventSourceImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try EventSourceImpl.call_constructor(instance, url, eventSourceInitDict);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try EventSourceImpl.call_constructor(ctx, url, eventSourceInitDict);
        }
    }

    pub fn get_url(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_url) @compileError("EventSourceImpl declares no get_url: EventSource.url is not implemented");
        return try EventSourceImpl.get_url(instance);
    }

    pub fn get_withCredentials(instance: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.get_withCredentials) @compileError("EventSourceImpl declares no get_withCredentials: EventSource.withCredentials is not implemented");
        return try EventSourceImpl.get_withCredentials(instance);
    }

    pub fn get_readyState(instance: *runtime.Instance) anyerror!u16 {
        if (comptime !implemented.get_readyState) @compileError("EventSourceImpl declares no get_readyState: EventSource.readyState is not implemented");
        return try EventSourceImpl.get_readyState(instance);
    }

    const event_handlers = @import("dom").event_handlers;

    pub fn get_onopen(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(EventSourceImpl, "get_onopen")) return try EventSourceImpl.get_onopen(instance);
        return event_handlers.value(EventHandler, instance, "onopen");
    }

    pub fn set_onopen(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(EventSourceImpl, "set_onopen")) return try EventSourceImpl.set_onopen(instance, value);
        try event_handlers.setValue(EventHandler, instance, "onopen", value);
    }

    pub fn get_onmessage(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(EventSourceImpl, "get_onmessage")) return try EventSourceImpl.get_onmessage(instance);
        return event_handlers.value(EventHandler, instance, "onmessage");
    }

    pub fn set_onmessage(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(EventSourceImpl, "set_onmessage")) return try EventSourceImpl.set_onmessage(instance, value);
        try event_handlers.setValue(EventHandler, instance, "onmessage", value);
    }

    pub fn get_onerror(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(EventSourceImpl, "get_onerror")) return try EventSourceImpl.get_onerror(instance);
        return event_handlers.value(EventHandler, instance, "onerror");
    }

    pub fn set_onerror(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(EventSourceImpl, "set_onerror")) return try EventSourceImpl.set_onerror(instance, value);
        try event_handlers.setValue(EventHandler, instance, "onerror", value);
    }

    pub fn call_close(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_close) @compileError("EventSourceImpl declares no call_close: EventSource.close is not implemented");
        return try EventSourceImpl.call_close(instance);
    }

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{ "set_onopen", "set_onmessage", "set_onerror" };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_url = @hasDecl(EventSourceImpl, "get_url"),
        .get_withCredentials = @hasDecl(EventSourceImpl, "get_withCredentials"),
        .get_readyState = @hasDecl(EventSourceImpl, "get_readyState"),
        .get_onopen = true,
        .set_onopen = true,
        .get_onmessage = true,
        .set_onmessage = true,
        .get_onerror = true,
        .set_onerror = true,
        .call_close = @hasDecl(EventSourceImpl, "call_close"),
        .call_constructor = @hasDecl(EventSourceImpl, "call_constructor"),
    };
};
