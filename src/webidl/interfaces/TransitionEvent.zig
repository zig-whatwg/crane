//! Generated from: css-transitions.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const TransitionEventImpl = @import("impls").TransitionEvent;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const Event = @import("interfaces").Event;
const TransitionEventInit = @import("dictionaries").TransitionEventInit;
const CSSOMString = @import("typedefs").CSSOMString;
const EventTarget = @import("interfaces").EventTarget;
const CSSTransition = @import("interfaces").CSSTransition;
const DOMHighResTimeStamp = @import("typedefs").DOMHighResTimeStamp;
const EventInit = @import("dictionaries").EventInit;
const DOMString = @import("typedefs").DOMString;

pub const TransitionEvent = struct {
    pub const Meta = struct {
        pub const name = "TransitionEvent";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = Event.State;
        pub const ParentInterface = Event;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("TransitionEvent", implemented, .{
            .{ "propertyName", "get_propertyName", null },
            .{ "elapsedTime", "get_elapsedTime", null },
            .{ "pseudoElement", "get_pseudoElement", null },
            .{ "animation", "get_animation", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "composedPath",
            "stopPropagation",
            "stopImmediatePropagation",
            "preventDefault",
            "initEvent",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("TransitionEvent", implemented, .{
            .{ "propertyName", "get_propertyName", null },
            .{ "elapsedTime", "get_elapsedTime", null },
            .{ "pseudoElement", "get_pseudoElement", null },
            .{ "animation", "get_animation", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("TransitionEvent", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
        /// Member-level [Exposed] overrides; unlisted members inherit the interface.
        pub const exposed_members = .{
            .{ "animation", .{"Window"} },
        };
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            propertyName: typedefs.CSSOMString = undefined,
            elapsedTime: f64 = undefined,
            pseudoElement: typedefs.CSSOMString = undefined,
            animation: ?*runtime.Instance = null,
            _internal: ?*TransitionEventImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_animation = if (implemented.get_animation) &get_animation else null,
        .get_elapsedTime = if (implemented.get_elapsedTime) &get_elapsedTime else null,
        .get_propertyName = if (implemented.get_propertyName) &get_propertyName else null,
        .get_pseudoElement = if (implemented.get_pseudoElement) &get_pseudoElement else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("TransitionEvent has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(TransitionEventImpl, "init") and @hasDecl(TransitionEventImpl, "initOwn")) @compileError("TransitionEventImpl defines both init and initOwn");
        if (comptime @hasDecl(TransitionEventImpl, "init")) return TransitionEventImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(TransitionEventImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try TransitionEventImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(TransitionEventImpl, "init")) return false;
        if (comptime @hasDecl(TransitionEventImpl, "construction_args")) {
            inline for (TransitionEventImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(TransitionEventImpl, "deinit") and @hasDecl(TransitionEventImpl, "deinitOwn")) @compileError("TransitionEventImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(TransitionEventImpl, "deinit")) return TransitionEventImpl.deinit(instance);
        if (comptime @hasDecl(TransitionEventImpl, "deinitOwn")) TransitionEventImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "TransitionEvent")) {
            if (comptime @hasDecl(impls.TransitionEvent, "installHooks")) impls.TransitionEvent.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 1;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, @"type": CSSOMString, transitionEventInitDict: webidl.Opt(TransitionEventInit)) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("TransitionEventImpl declares no call_constructor: TransitionEvent's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(TransitionEventImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try TransitionEventImpl.call_constructor(instance, @"type", transitionEventInitDict);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try TransitionEventImpl.call_constructor(ctx, @"type", transitionEventInitDict);
        }
    }

    pub fn get_propertyName(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_propertyName) @compileError("TransitionEventImpl declares no get_propertyName: TransitionEvent.propertyName is not implemented");
        return try TransitionEventImpl.get_propertyName(instance);
    }

    pub fn get_elapsedTime(instance: *runtime.Instance) anyerror!f64 {
        if (comptime !implemented.get_elapsedTime) @compileError("TransitionEventImpl declares no get_elapsedTime: TransitionEvent.elapsedTime is not implemented");
        return try TransitionEventImpl.get_elapsedTime(instance);
    }

    pub fn get_pseudoElement(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_pseudoElement) @compileError("TransitionEventImpl declares no get_pseudoElement: TransitionEvent.pseudoElement is not implemented");
        return try TransitionEventImpl.get_pseudoElement(instance);
    }

    /// Extended attributes: [Exposed=Window]
    pub fn get_animation(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_animation) @compileError("TransitionEventImpl declares no get_animation: TransitionEvent.animation is not implemented");
        return try TransitionEventImpl.get_animation(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_propertyName = @hasDecl(TransitionEventImpl, "get_propertyName"),
        .get_elapsedTime = @hasDecl(TransitionEventImpl, "get_elapsedTime"),
        .get_pseudoElement = @hasDecl(TransitionEventImpl, "get_pseudoElement"),
        .get_animation = @hasDecl(TransitionEventImpl, "get_animation"),
        .call_constructor = @hasDecl(TransitionEventImpl, "call_constructor"),
    };
};
