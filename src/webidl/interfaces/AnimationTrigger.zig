//! Generated from: animation-triggers.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const AnimationTriggerImpl = @import("impls").AnimationTrigger;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const AnimationTriggerBehavior = @import("enums").AnimationTriggerBehavior;
const AnimationTriggerOptions = @import("dictionaries").AnimationTriggerOptions;
const AnimationTimeline = @import("interfaces").AnimationTimeline;

pub const AnimationTrigger = struct {
    pub const Meta = struct {
        pub const name = "AnimationTrigger";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("AnimationTrigger", implemented, .{
            .{ "timeline", "get_timeline", "set_timeline" },
            .{ "behavior", "get_behavior", "set_behavior" },
            .{ "activationRangeStart", "get_activationRangeStart", "set_activationRangeStart" },
            .{ "activationRangeEnd", "get_activationRangeEnd", "set_activationRangeEnd" },
            .{ "activeRangeStart", "get_activeRangeStart", "set_activeRangeStart" },
            .{ "activeRangeEnd", "get_activeRangeEnd", "set_activeRangeEnd" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("AnimationTrigger", implemented, .{
            .{ "timeline", "get_timeline", "set_timeline" },
            .{ "behavior", "get_behavior", "set_behavior" },
            .{ "activationRangeStart", "get_activationRangeStart", "set_activationRangeStart" },
            .{ "activationRangeEnd", "get_activationRangeEnd", "set_activationRangeEnd" },
            .{ "activeRangeStart", "get_activeRangeStart", "set_activeRangeStart" },
            .{ "activeRangeEnd", "get_activeRangeEnd", "set_activeRangeEnd" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("AnimationTrigger", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*AnimationTriggerImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_activationRangeEnd = if (implemented.get_activationRangeEnd) &get_activationRangeEnd else null,
        .get_activationRangeStart = if (implemented.get_activationRangeStart) &get_activationRangeStart else null,
        .get_activeRangeEnd = if (implemented.get_activeRangeEnd) &get_activeRangeEnd else null,
        .get_activeRangeStart = if (implemented.get_activeRangeStart) &get_activeRangeStart else null,
        .get_behavior = if (implemented.get_behavior) &get_behavior else null,
        .get_timeline = if (implemented.get_timeline) &get_timeline else null,

        .set_activationRangeEnd = if (implemented.set_activationRangeEnd) &set_activationRangeEnd else null,
        .set_activationRangeStart = if (implemented.set_activationRangeStart) &set_activationRangeStart else null,
        .set_activeRangeEnd = if (implemented.set_activeRangeEnd) &set_activeRangeEnd else null,
        .set_activeRangeStart = if (implemented.set_activeRangeStart) &set_activeRangeStart else null,
        .set_behavior = if (implemented.set_behavior) &set_behavior else null,
        .set_timeline = if (implemented.set_timeline) &set_timeline else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("AnimationTrigger has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(AnimationTriggerImpl, "init") and @hasDecl(AnimationTriggerImpl, "initOwn")) @compileError("AnimationTriggerImpl defines both init and initOwn");
        if (comptime @hasDecl(AnimationTriggerImpl, "init")) return AnimationTriggerImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(AnimationTriggerImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try AnimationTriggerImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(AnimationTriggerImpl, "init")) return false;
        if (comptime @hasDecl(AnimationTriggerImpl, "construction_args")) {
            inline for (AnimationTriggerImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(AnimationTriggerImpl, "deinit") and @hasDecl(AnimationTriggerImpl, "deinitOwn")) @compileError("AnimationTriggerImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(AnimationTriggerImpl, "deinit")) return AnimationTriggerImpl.deinit(instance);
        if (comptime @hasDecl(AnimationTriggerImpl, "deinitOwn")) AnimationTriggerImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "AnimationTrigger")) {
            if (comptime @hasDecl(impls.AnimationTrigger, "installHooks")) impls.AnimationTrigger.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 0;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, options: webidl.Opt(AnimationTriggerOptions)) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("AnimationTriggerImpl declares no call_constructor: AnimationTrigger's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(AnimationTriggerImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try AnimationTriggerImpl.call_constructor(instance, options);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try AnimationTriggerImpl.call_constructor(ctx, options);
        }
    }

    pub fn get_timeline(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_timeline) @compileError("AnimationTriggerImpl declares no get_timeline: AnimationTrigger.timeline is not implemented");
        return try AnimationTriggerImpl.get_timeline(instance);
    }

    pub fn set_timeline(instance: *runtime.Instance, value: *runtime.Instance) anyerror!void {
        if (comptime !implemented.set_timeline) @compileError("AnimationTriggerImpl declares no set_timeline: AnimationTrigger.timeline is not implemented");
        try AnimationTriggerImpl.set_timeline(instance, value);
    }

    pub fn get_behavior(instance: *runtime.Instance) anyerror!AnimationTriggerBehavior {
        if (comptime !implemented.get_behavior) @compileError("AnimationTriggerImpl declares no get_behavior: AnimationTrigger.behavior is not implemented");
        return try AnimationTriggerImpl.get_behavior(instance);
    }

    pub fn set_behavior(instance: *runtime.Instance, value: AnimationTriggerBehavior) anyerror!void {
        if (comptime !implemented.set_behavior) @compileError("AnimationTriggerImpl declares no set_behavior: AnimationTrigger.behavior is not implemented");
        try AnimationTriggerImpl.set_behavior(instance, value);
    }

    pub fn get_activationRangeStart(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_activationRangeStart) @compileError("AnimationTriggerImpl declares no get_activationRangeStart: AnimationTrigger.activationRangeStart is not implemented");
        return try AnimationTriggerImpl.get_activationRangeStart(instance);
    }

    pub fn set_activationRangeStart(instance: *runtime.Instance, value: runtime.JSValue) anyerror!void {
        if (comptime !implemented.set_activationRangeStart) @compileError("AnimationTriggerImpl declares no set_activationRangeStart: AnimationTrigger.activationRangeStart is not implemented");
        try AnimationTriggerImpl.set_activationRangeStart(instance, value);
    }

    pub fn get_activationRangeEnd(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_activationRangeEnd) @compileError("AnimationTriggerImpl declares no get_activationRangeEnd: AnimationTrigger.activationRangeEnd is not implemented");
        return try AnimationTriggerImpl.get_activationRangeEnd(instance);
    }

    pub fn set_activationRangeEnd(instance: *runtime.Instance, value: runtime.JSValue) anyerror!void {
        if (comptime !implemented.set_activationRangeEnd) @compileError("AnimationTriggerImpl declares no set_activationRangeEnd: AnimationTrigger.activationRangeEnd is not implemented");
        try AnimationTriggerImpl.set_activationRangeEnd(instance, value);
    }

    pub fn get_activeRangeStart(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_activeRangeStart) @compileError("AnimationTriggerImpl declares no get_activeRangeStart: AnimationTrigger.activeRangeStart is not implemented");
        return try AnimationTriggerImpl.get_activeRangeStart(instance);
    }

    pub fn set_activeRangeStart(instance: *runtime.Instance, value: runtime.JSValue) anyerror!void {
        if (comptime !implemented.set_activeRangeStart) @compileError("AnimationTriggerImpl declares no set_activeRangeStart: AnimationTrigger.activeRangeStart is not implemented");
        try AnimationTriggerImpl.set_activeRangeStart(instance, value);
    }

    pub fn get_activeRangeEnd(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_activeRangeEnd) @compileError("AnimationTriggerImpl declares no get_activeRangeEnd: AnimationTrigger.activeRangeEnd is not implemented");
        return try AnimationTriggerImpl.get_activeRangeEnd(instance);
    }

    pub fn set_activeRangeEnd(instance: *runtime.Instance, value: runtime.JSValue) anyerror!void {
        if (comptime !implemented.set_activeRangeEnd) @compileError("AnimationTriggerImpl declares no set_activeRangeEnd: AnimationTrigger.activeRangeEnd is not implemented");
        try AnimationTriggerImpl.set_activeRangeEnd(instance, value);
    }

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "set_timeline", 0, "AnimationTimeline" },
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_timeline = false, // AnimationTriggerImpl.get_timeline is a NotImplemented stub
        .set_timeline = false, // AnimationTriggerImpl.set_timeline is a NotImplemented stub
        .get_behavior = false, // AnimationTriggerImpl.get_behavior is a NotImplemented stub
        .set_behavior = false, // AnimationTriggerImpl.set_behavior is a NotImplemented stub
        .get_activationRangeStart = false, // AnimationTriggerImpl.get_activationRangeStart is a NotImplemented stub
        .set_activationRangeStart = false, // AnimationTriggerImpl.set_activationRangeStart is a NotImplemented stub
        .get_activationRangeEnd = false, // AnimationTriggerImpl.get_activationRangeEnd is a NotImplemented stub
        .set_activationRangeEnd = false, // AnimationTriggerImpl.set_activationRangeEnd is a NotImplemented stub
        .get_activeRangeStart = false, // AnimationTriggerImpl.get_activeRangeStart is a NotImplemented stub
        .set_activeRangeStart = false, // AnimationTriggerImpl.set_activeRangeStart is a NotImplemented stub
        .get_activeRangeEnd = false, // AnimationTriggerImpl.get_activeRangeEnd is a NotImplemented stub
        .set_activeRangeEnd = false, // AnimationTriggerImpl.set_activeRangeEnd is a NotImplemented stub
        .call_constructor = @hasDecl(AnimationTriggerImpl, "call_constructor"),
    };
};
