//! Generated from: css-animation-worklet.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const WorkletAnimationEffectImpl = @import("impls").WorkletAnimationEffect;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const ComputedEffectTiming = @import("dictionaries").ComputedEffectTiming;
const EffectTiming = @import("dictionaries").EffectTiming;

pub const WorkletAnimationEffect = struct {
    pub const Meta = struct {
        pub const name = "WorkletAnimationEffect";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "AnimationWorklet" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .AnimationWorklet = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("WorkletAnimationEffect", implemented, .{
            .{ "localTime", "get_localTime", "set_localTime" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "getTiming", "call_getTiming", 0 },
            .{ "getComputedTiming", "call_getComputedTiming", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "getTiming",
            "getComputedTiming",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("WorkletAnimationEffect", implemented, .{
            .{ "localTime", "get_localTime", "set_localTime" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("WorkletAnimationEffect", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*WorkletAnimationEffectImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_localTime = if (implemented.get_localTime) &get_localTime else null,

        .set_localTime = if (implemented.set_localTime) &set_localTime else null,

        .call_getComputedTiming = if (implemented.call_getComputedTiming) &call_getComputedTiming else null,
        .call_getTiming = if (implemented.call_getTiming) &call_getTiming else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("WorkletAnimationEffect has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(WorkletAnimationEffectImpl, "init") and @hasDecl(WorkletAnimationEffectImpl, "initOwn")) @compileError("WorkletAnimationEffectImpl defines both init and initOwn");
        if (comptime @hasDecl(WorkletAnimationEffectImpl, "init")) return WorkletAnimationEffectImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(WorkletAnimationEffectImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try WorkletAnimationEffectImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(WorkletAnimationEffectImpl, "init")) return false;
        if (comptime @hasDecl(WorkletAnimationEffectImpl, "construction_args")) {
            inline for (WorkletAnimationEffectImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(WorkletAnimationEffectImpl, "deinit") and @hasDecl(WorkletAnimationEffectImpl, "deinitOwn")) @compileError("WorkletAnimationEffectImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(WorkletAnimationEffectImpl, "deinit")) return WorkletAnimationEffectImpl.deinit(instance);
        if (comptime @hasDecl(WorkletAnimationEffectImpl, "deinitOwn")) WorkletAnimationEffectImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "WorkletAnimationEffect")) {
            if (comptime @hasDecl(impls.WorkletAnimationEffect, "installHooks")) impls.WorkletAnimationEffect.installHooks();
        }
    }

    pub fn get_localTime(instance: *runtime.Instance) anyerror!?f64 {
        if (comptime !implemented.get_localTime) @compileError("WorkletAnimationEffectImpl declares no get_localTime: WorkletAnimationEffect.localTime is not implemented");
        return try WorkletAnimationEffectImpl.get_localTime(instance);
    }

    pub fn set_localTime(instance: *runtime.Instance, value: ?f64) anyerror!void {
        if (comptime !implemented.set_localTime) @compileError("WorkletAnimationEffectImpl declares no set_localTime: WorkletAnimationEffect.localTime is not implemented");
        try WorkletAnimationEffectImpl.set_localTime(instance, value);
    }

    pub fn call_getTiming(instance: *runtime.Instance) anyerror!EffectTiming {
        if (comptime !implemented.call_getTiming) @compileError("WorkletAnimationEffectImpl declares no call_getTiming: WorkletAnimationEffect.getTiming is not implemented");
        return try WorkletAnimationEffectImpl.call_getTiming(instance);
    }

    pub fn call_getComputedTiming(instance: *runtime.Instance) anyerror!ComputedEffectTiming {
        if (comptime !implemented.call_getComputedTiming) @compileError("WorkletAnimationEffectImpl declares no call_getComputedTiming: WorkletAnimationEffect.getComputedTiming is not implemented");
        return try WorkletAnimationEffectImpl.call_getComputedTiming(instance);
    }

    /// WebIDL `double` and `float` (not `unrestricted`): the values NaN and
    /// the infinities throw a TypeError for (bit i = argument i; an attribute
    /// setter's value is bit 0).
    pub const restricted_floats = .{
        .{ "set_localTime", 0b1 },
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_localTime = false, // hidden: WorkletAnimationEffectImpl.set_localTime is a NotImplemented stub
        .set_localTime = false, // WorkletAnimationEffectImpl.set_localTime is a NotImplemented stub
        .call_getTiming = false, // WorkletAnimationEffectImpl.call_getTiming is a NotImplemented stub
        .call_getComputedTiming = false, // WorkletAnimationEffectImpl.call_getComputedTiming is a NotImplemented stub
    };
};
