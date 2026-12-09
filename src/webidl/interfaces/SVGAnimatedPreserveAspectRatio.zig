//! Generated from: SVG.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const SVGAnimatedPreserveAspectRatioImpl = @import("impls").SVGAnimatedPreserveAspectRatio;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const SVGPreserveAspectRatio = @import("interfaces").SVGPreserveAspectRatio;

pub const SVGAnimatedPreserveAspectRatio = struct {
    pub const Meta = struct {
        pub const name = "SVGAnimatedPreserveAspectRatio";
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
        pub const properties = webidl.exposure.attributes("SVGAnimatedPreserveAspectRatio", implemented, .{
            .{ "baseVal", "get_baseVal", null },
            .{ "animVal", "get_animVal", null },
        });

        /// [SameObject] attributes whose child the owner keeps (in its State, its rare
        /// data or its impl): the binding ties the child's wrapper to the owner's.
        pub const same_object_attributes = .{
            "baseVal",
            "animVal",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("SVGAnimatedPreserveAspectRatio", implemented, .{
            .{ "baseVal", "get_baseVal", null },
            .{ "animVal", "get_animVal", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("SVGAnimatedPreserveAspectRatio", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            cached_baseVal: ?*runtime.Instance = null,
            cached_animVal: ?*runtime.Instance = null,
            _internal: ?*SVGAnimatedPreserveAspectRatioImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_animVal = if (implemented.get_animVal) &get_animVal else null,
        .get_baseVal = if (implemented.get_baseVal) &get_baseVal else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("SVGAnimatedPreserveAspectRatio has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(SVGAnimatedPreserveAspectRatioImpl, "init") and @hasDecl(SVGAnimatedPreserveAspectRatioImpl, "initOwn")) @compileError("SVGAnimatedPreserveAspectRatioImpl defines both init and initOwn");
        if (comptime @hasDecl(SVGAnimatedPreserveAspectRatioImpl, "init")) return SVGAnimatedPreserveAspectRatioImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(SVGAnimatedPreserveAspectRatioImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try SVGAnimatedPreserveAspectRatioImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(SVGAnimatedPreserveAspectRatioImpl, "init")) return false;
        if (comptime @hasDecl(SVGAnimatedPreserveAspectRatioImpl, "construction_args")) {
            inline for (SVGAnimatedPreserveAspectRatioImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(SVGAnimatedPreserveAspectRatioImpl, "deinit") and @hasDecl(SVGAnimatedPreserveAspectRatioImpl, "deinitOwn")) @compileError("SVGAnimatedPreserveAspectRatioImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(SVGAnimatedPreserveAspectRatioImpl, "deinit")) return SVGAnimatedPreserveAspectRatioImpl.deinit(instance);
        if (comptime @hasDecl(SVGAnimatedPreserveAspectRatioImpl, "deinitOwn")) SVGAnimatedPreserveAspectRatioImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "SVGAnimatedPreserveAspectRatio")) {
            if (comptime @hasDecl(impls.SVGAnimatedPreserveAspectRatio, "installHooks")) impls.SVGAnimatedPreserveAspectRatio.installHooks();
        }
    }

    /// Extended attributes: [SameObject]
    pub fn get_baseVal(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_baseVal) @compileError("SVGAnimatedPreserveAspectRatioImpl declares no get_baseVal: SVGAnimatedPreserveAspectRatio.baseVal is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_baseVal) |cached| {
            return cached;
        }
        const value = try SVGAnimatedPreserveAspectRatioImpl.get_baseVal(instance);
        try @import("dom").same_object_cache.made(instance, value, "baseVal", .per_miss);
        state.own.cached_baseVal = value;
        return value;
    }

    /// Extended attributes: [SameObject]
    pub fn get_animVal(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_animVal) @compileError("SVGAnimatedPreserveAspectRatioImpl declares no get_animVal: SVGAnimatedPreserveAspectRatio.animVal is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_animVal) |cached| {
            return cached;
        }
        const value = try SVGAnimatedPreserveAspectRatioImpl.get_animVal(instance);
        try @import("dom").same_object_cache.made(instance, value, "animVal", .per_miss);
        state.own.cached_animVal = value;
        return value;
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_baseVal = @hasDecl(SVGAnimatedPreserveAspectRatioImpl, "get_baseVal"),
        .get_animVal = @hasDecl(SVGAnimatedPreserveAspectRatioImpl, "get_animVal"),
    };
};
