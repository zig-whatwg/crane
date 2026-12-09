//! Generated from: dom.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const EventListenerImpl = @import("impls").EventListener;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const Event = @import("interfaces").Event;

pub const EventListener = struct {
    pub const Meta = struct {
        pub const name = "EventListener";
        pub const is_mixin = false;
        pub const is_callback_interface = true;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{};

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("EventListener", implemented, .{});

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "handleEvent", "call_handleEvent", 1 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "handleEvent",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("EventListener", implemented, .{});

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("EventListener", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*EventListenerImpl.InternalState = null,
        },
    );

    const delegates = .{
        .call_handleEvent = if (implemented.call_handleEvent) &call_handleEvent else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("EventListener has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(EventListenerImpl, "init") and @hasDecl(EventListenerImpl, "initOwn")) @compileError("EventListenerImpl defines both init and initOwn");
        if (comptime @hasDecl(EventListenerImpl, "init")) return EventListenerImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(EventListenerImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try EventListenerImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(EventListenerImpl, "init")) return false;
        if (comptime @hasDecl(EventListenerImpl, "construction_args")) {
            inline for (EventListenerImpl.construction_args) |arg| {
                if (comptime std.mem.eql(u8, arg, name)) return true;
            }
        }
        return false;
    }

    /// The vtable's destructor: the destruction chain.
    pub fn deinit(instance: *runtime.Instance) void {
        deinitChain(instance);
    }

    /// The destruction chain: the impl's own part (`deinitOwn`), then the
    /// parent interface's - construction in reverse. An impl that still
    /// defines `deinit` chains by hand.
    pub inline fn deinitChain(instance: *runtime.Instance) void {
        if (comptime @hasDecl(EventListenerImpl, "deinit") and @hasDecl(EventListenerImpl, "deinitOwn")) @compileError("EventListenerImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(EventListenerImpl, "deinit")) return EventListenerImpl.deinit(instance);
        if (comptime @hasDecl(EventListenerImpl, "deinitOwn")) EventListenerImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "EventListener")) {
            if (comptime @hasDecl(impls.EventListener, "installHooks")) impls.EventListener.installHooks();
        }
    }

    pub fn call_handleEvent(instance: *runtime.Instance, event: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_handleEvent) @compileError("EventListenerImpl declares no call_handleEvent: EventListener.handleEvent is not implemented");

        return try EventListenerImpl.call_handleEvent(instance, event);
    }

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "call_handleEvent", 0, "Event" },
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .call_handleEvent = false, // EventListenerImpl.call_handleEvent is a NotImplemented stub
    };

    const engine = @import("engine");

    /// WebIDL 3.11 "call a user object's operation" for `handleEvent`.
    pub fn invoke_handleEvent(
        realm: engine.Context,
        callback: *const engine.CallbackInterface,
        this_arg: engine.CallbackThis,
        event: *runtime.Instance,
        behavior: engine.ExceptionBehavior,
        allocator: std.mem.Allocator,
    ) engine.Error!engine.Returned(void) {
        return engine.callUserObjectOperationAs(void, .{ .identifier = "EventListener" }, realm, callback, "handleEvent", this_arg, .{event}, behavior, allocator);
    }
};
