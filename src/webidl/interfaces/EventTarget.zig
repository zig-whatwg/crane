//! Generated from: dom.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const EventTargetImpl = @import("impls").EventTarget;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const Event = @import("interfaces").Event;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const EventListener = @import("interfaces").EventListener;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const DOMString = @import("typedefs").DOMString;
const Observable = @import("interfaces").Observable;

pub const EventTarget = struct {
    pub const Meta = struct {
        pub const name = "EventTarget";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "*" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in_all_contexts = true;

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("EventTarget", implemented, .{});

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "addEventListener", "call_addEventListener", 2 },
            .{ "removeEventListener", "call_removeEventListener", 2 },
            .{ "dispatchEvent", "call_dispatchEvent", 1 },
            .{ "when", "call_when", 1 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "addEventListener",
            "removeEventListener",
            "dispatchEvent",
            "when",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("EventTarget", implemented, .{});

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("EventTarget", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*EventTargetImpl.InternalState = null,
        },
    );

    const delegates = .{
        .call_addEventListener = if (implemented.call_addEventListener) &call_addEventListener else null,
        .call_dispatchEvent = if (implemented.call_dispatchEvent) &call_dispatchEvent else null,
        .call_removeEventListener = if (implemented.call_removeEventListener) &call_removeEventListener else null,
        .call_when = if (implemented.call_when) &call_when else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("EventTarget has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(EventTargetImpl, "init") and @hasDecl(EventTargetImpl, "initOwn")) @compileError("EventTargetImpl defines both init and initOwn");
        if (comptime @hasDecl(EventTargetImpl, "init")) return EventTargetImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(EventTargetImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try EventTargetImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(EventTargetImpl, "init")) return false;
        if (comptime @hasDecl(EventTargetImpl, "construction_args")) {
            inline for (EventTargetImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(EventTargetImpl, "deinit") and @hasDecl(EventTargetImpl, "deinitOwn")) @compileError("EventTargetImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(EventTargetImpl, "deinit")) return EventTargetImpl.deinit(instance);
        if (comptime @hasDecl(EventTargetImpl, "deinitOwn")) EventTargetImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "EventTarget")) {
            if (comptime @hasDecl(impls.EventTarget, "installHooks")) impls.EventTarget.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 0;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("EventTargetImpl declares no call_constructor: EventTarget's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(EventTargetImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try EventTargetImpl.call_constructor(instance);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try EventTargetImpl.call_constructor(ctx);
        }
    }

    pub fn call_dispatchEvent(instance: *runtime.Instance, event: *runtime.Instance) anyerror!bool {
        if (comptime !implemented.call_dispatchEvent) @compileError("EventTargetImpl declares no call_dispatchEvent: EventTarget.dispatchEvent is not implemented");

        return try EventTargetImpl.call_dispatchEvent(instance, event);
    }

    pub fn call_removeEventListener(instance: *runtime.Instance, @"type": runtime.DOMString, callback: ?runtime.BorrowedCallbackInterface, options: webidl.Opt(EventListenerOptionsOrBoolean)) anyerror!void {
        if (comptime !implemented.call_removeEventListener) @compileError("EventTargetImpl declares no call_removeEventListener: EventTarget.removeEventListener is not implemented");

        return try EventTargetImpl.call_removeEventListener(instance, @"type", callback, options);
    }

    pub fn call_when(instance: *runtime.Instance, @"type": runtime.DOMString, options: webidl.Opt(ObservableEventListenerOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_when) @compileError("EventTargetImpl declares no call_when: EventTarget.when is not implemented");

        return try EventTargetImpl.call_when(instance, @"type", options);
    }

    pub fn call_addEventListener(instance: *runtime.Instance, @"type": runtime.DOMString, callback: ?runtime.BorrowedCallbackInterface, options: webidl.Opt(AddEventListenerOptionsOrBoolean)) anyerror!void {
        if (comptime !implemented.call_addEventListener) @compileError("EventTargetImpl declares no call_addEventListener: EventTarget.addEventListener is not implemented");

        return try EventTargetImpl.call_addEventListener(instance, @"type", callback, options);
    }

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "call_dispatchEvent", 0, "Event" },
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .call_dispatchEvent = @hasDecl(EventTargetImpl, "call_dispatchEvent"),
        .call_removeEventListener = @hasDecl(EventTargetImpl, "call_removeEventListener"),
        .call_when = false, // EventTargetImpl.call_when is a NotImplemented stub
        .call_addEventListener = @hasDecl(EventTargetImpl, "call_addEventListener"),
        .call_constructor = @hasDecl(EventTargetImpl, "call_constructor"),
    };
};
