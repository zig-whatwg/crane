//! Generated from: keyboard-lock.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const KeyboardImpl = @import("impls").Keyboard;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const EventTarget = @import("interfaces").EventTarget;
const EventHandler = @import("typedefs").EventHandler;
const KeyboardLayoutMap = @import("interfaces").KeyboardLayoutMap;
const ObservableEventListenerOptions = @import("dictionaries").ObservableEventListenerOptions;
const Event = @import("interfaces").Event;
const EventListenerOptionsOrBoolean = @import("typedefs").EventListenerOptionsOrBoolean;
const EventListener = @import("interfaces").EventListener;
const AddEventListenerOptionsOrBoolean = @import("typedefs").AddEventListenerOptionsOrBoolean;
const DOMString = @import("typedefs").DOMString;
const Observable = @import("interfaces").Observable;

pub const Keyboard = struct {
    pub const Meta = struct {
        pub const name = "Keyboard";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = EventTarget.State;
        pub const ParentInterface = EventTarget;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "SecureContext" },
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("Keyboard", implemented, .{
            .{ "onlayoutchange", "get_onlayoutchange", "set_onlayoutchange" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "lock", "call_lock", 0 },
            .{ "unlock", "call_unlock", 0 },
            .{ "getLayoutMap", "call_getLayoutMap", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "lock",
            "unlock",
            "getLayoutMap",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "addEventListener",
            "removeEventListener",
            "dispatchEvent",
            "when",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("Keyboard", implemented, .{
            .{ "onlayoutchange", "get_onlayoutchange", "set_onlayoutchange" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("Keyboard", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*KeyboardImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_onlayoutchange = if (implemented.get_onlayoutchange) &get_onlayoutchange else null,

        .set_onlayoutchange = if (implemented.set_onlayoutchange) &set_onlayoutchange else null,

        .call_getLayoutMap = if (implemented.call_getLayoutMap) &call_getLayoutMap else null,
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
            if (comptime !takesConstructionArg(field_name)) @compileError("Keyboard has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(KeyboardImpl, "init") and @hasDecl(KeyboardImpl, "initOwn")) @compileError("KeyboardImpl defines both init and initOwn");
        if (comptime @hasDecl(KeyboardImpl, "init")) return KeyboardImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(KeyboardImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try KeyboardImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(KeyboardImpl, "init")) return false;
        if (comptime @hasDecl(KeyboardImpl, "construction_args")) {
            inline for (KeyboardImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(KeyboardImpl, "deinit") and @hasDecl(KeyboardImpl, "deinitOwn")) @compileError("KeyboardImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(KeyboardImpl, "deinit")) return KeyboardImpl.deinit(instance);
        if (comptime @hasDecl(KeyboardImpl, "deinitOwn")) KeyboardImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "Keyboard")) {
            if (comptime @hasDecl(impls.Keyboard, "installHooks")) impls.Keyboard.installHooks();
        }
    }

    const event_handlers = @import("dom").event_handlers;

    pub fn get_onlayoutchange(instance: *runtime.Instance) anyerror!EventHandler {
        if (comptime @hasDecl(KeyboardImpl, "get_onlayoutchange")) return try KeyboardImpl.get_onlayoutchange(instance);
        return event_handlers.value(EventHandler, instance, "onlayoutchange");
    }

    pub fn set_onlayoutchange(instance: *runtime.Instance, value: EventHandler) anyerror!void {
        if (comptime @hasDecl(KeyboardImpl, "set_onlayoutchange")) return try KeyboardImpl.set_onlayoutchange(instance, value);
        try event_handlers.setValue(EventHandler, instance, "onlayoutchange", value);
    }

    pub fn call_unlock(instance: *runtime.Instance) anyerror!void {
        if (comptime !implemented.call_unlock) @compileError("KeyboardImpl declares no call_unlock: Keyboard.unlock is not implemented");
        return try KeyboardImpl.call_unlock(instance);
    }

    pub fn call_getLayoutMap(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_getLayoutMap) @compileError("KeyboardImpl declares no call_getLayoutMap: Keyboard.getLayoutMap is not implemented");
        return try KeyboardImpl.call_getLayoutMap(instance);
    }

    pub fn call_lock(instance: *runtime.Instance, keyCodes: webidl.Opt([]const runtime.DOMString)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_lock) @compileError("KeyboardImpl declares no call_lock: Keyboard.lock is not implemented");

        return try KeyboardImpl.call_lock(instance, keyCodes);
    }

    /// Nullable callback attributes with [LegacyTreatNonObjectAsNull].
    pub const legacy_treat_non_object_as_null = .{"set_onlayoutchange"};

    /// WebIDL sequence arguments: the slice parameters that are one sequence
    /// argument, converted in their place, never a variadic (bit i = argument i).
    pub const sequence_arguments = .{
        .{ "call_lock", 0b1 },
    };

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_getLayoutMap",
        "call_lock",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_onlayoutchange = true,
        .set_onlayoutchange = true,
        .call_unlock = @hasDecl(KeyboardImpl, "call_unlock"),
        .call_getLayoutMap = false, // KeyboardImpl.call_getLayoutMap is a NotImplemented stub
        .call_lock = @hasDecl(KeyboardImpl, "call_lock"),
    };
};
