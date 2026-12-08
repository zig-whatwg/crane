//! Generated from: screen-orientation.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const ScreenOrientationImpl = @import("impls").ScreenOrientation;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const EventTarget = @import("interfaces").EventTarget;
const OrientationType = @import("enums").OrientationType;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const DOMString = @import("typedefs").DOMString;
const Event = @import("interfaces").Event;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const EventListener = @import("interfaces").EventListener;
const OrientationLockType = @import("enums").OrientationLockType;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const EventHandler = @import("typedefs").EventHandler;
const Observable = @import("interfaces").Observable;

pub const ScreenOrientation = struct {
    pub const Meta = struct {
        pub const name = "ScreenOrientation";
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
        pub const properties = webidl.exposure.attributes("ScreenOrientation", implemented, .{
            .{ "type", "get_type", null },
            .{ "angle", "get_angle", null },
            .{ "onchange", "get_onchange", "set_onchange" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "lock", "call_lock", 1 },
            .{ "unlock", "call_unlock", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "lock",
            "unlock",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "addEventListener",
            "removeEventListener",
            "dispatchEvent",
            "when",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("ScreenOrientation", implemented, .{
            .{ "type", "get_type", null },
            .{ "angle", "get_angle", null },
            .{ "onchange", "get_onchange", "set_onchange" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("ScreenOrientation", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*ScreenOrientationImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_angle = if (implemented.get_angle) &get_angle else null,
        .get_onchange = if (implemented.get_onchange) &get_onchange else null,
        .get_type = if (implemented.get_type) &get_type else null,

        .set_onchange = if (implemented.set_onchange) &set_onchange else null,

        .call_lock = if (implemented.call_lock) &call_lock else null,
        .call_unlock = if (implemented.call_unlock) &call_unlock else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("ScreenOrientation has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(ScreenOrientationImpl, "init") and @hasDecl(ScreenOrientationImpl, "initOwn")) @compileError("ScreenOrientationImpl defines both init and initOwn");
        if (comptime @hasDecl(ScreenOrientationImpl, "init")) return ScreenOrientationImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(ScreenOrientationImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try ScreenOrientationImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(ScreenOrientationImpl, "init")) return false;
        if (comptime @hasDecl(ScreenOrientationImpl, "construction_args")) {
            inline for (ScreenOrientationImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(ScreenOrientationImpl, "deinit") and @hasDecl(ScreenOrientationImpl, "deinitOwn")) @compileError("ScreenOrientationImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(ScreenOrientationImpl, "deinit")) return ScreenOrientationImpl.deinit(instance);
        if (comptime @hasDecl(ScreenOrientationImpl, "deinitOwn")) ScreenOrientationImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "ScreenOrientation")) {
            if (comptime @hasDecl(impls.ScreenOrientation, "installHooks")) impls.ScreenOrientation.installHooks();
        }
    }

    pub fn get_type(instance: *runtime.Instance) anyerror!OrientationType {
        if (comptime !implemented.get_type) @compileError("ScreenOrientationImpl declares no get_type: ScreenOrientation.type is not implemented");
        return try ScreenOrientationImpl.get_type(instance);
    }

    pub fn get_angle(instance: *runtime.Instance) anyerror!u16 {
        if (comptime !implemented.get_angle) @compileError("ScreenOrientationImpl declares no get_angle: ScreenOrientation.angle is not implemented");
        return try ScreenOrientationImpl.get_angle(instance);
    }

    const event_handlers = @import("dom").event_handlers;

    pub fn get_onchange(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(ScreenOrientationImpl, "get_onchange")) return try ScreenOrientationImpl.get_onchange(instance);
        return event_handlers.value(EventHandler, instance, "onchange");
    }

    pub fn set_onchange(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(ScreenOrientationImpl, "set_onchange")) return try ScreenOrientationImpl.set_onchange(instance, value);
        try event_handlers.setValue(EventHandler, instance, "onchange", value);
    }

    pub fn call_unlock(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_unlock) @compileError("ScreenOrientationImpl declares no call_unlock: ScreenOrientation.unlock is not implemented");
        return try ScreenOrientationImpl.call_unlock(instance);
    }

    pub fn call_lock(instance: *runtime.Instance, orientation: OrientationLockType) anyerror!runtime.JSValue {
        if (comptime !implemented.call_lock) @compileError("ScreenOrientationImpl declares no call_lock: ScreenOrientation.lock is not implemented");

        return try ScreenOrientationImpl.call_lock(instance, orientation);
    }

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{"set_onchange"};

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_lock",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_type = @hasDecl(ScreenOrientationImpl, "get_type"),
        .get_angle = @hasDecl(ScreenOrientationImpl, "get_angle"),
        .get_onchange = true,
        .set_onchange = true,
        .call_unlock = @hasDecl(ScreenOrientationImpl, "call_unlock"),
        .call_lock = @hasDecl(ScreenOrientationImpl, "call_lock"),
    };
};
