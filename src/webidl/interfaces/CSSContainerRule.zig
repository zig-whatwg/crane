//! Generated from: css-conditional-5.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const CSSContainerRuleImpl = @import("impls").CSSContainerRule;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const CSSConditionRule = @import("interfaces").CSSConditionRule;
const CSSStyleSheet = @import("interfaces").CSSStyleSheet;
const CSSOMString = @import("typedefs").CSSOMString;
const CSSContainerCondition = @import("dictionaries").CSSContainerCondition;
const CSSRule = @import("interfaces").CSSRule;
const CSSRuleList = @import("interfaces").CSSRuleList;

pub const CSSContainerRule = struct {
    pub const Meta = struct {
        pub const name = "CSSContainerRule";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = CSSConditionRule.State;
        pub const ParentInterface = CSSConditionRule;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("CSSContainerRule", implemented, .{
            .{ "containerName", "get_containerName", null },
            .{ "containerQuery", "get_containerQuery", null },
            .{ "conditions", "get_conditions", null },
        });

        /// FrozenArray<T> attributes: their getters return the array as a JSValue, and
        /// the binding gives each isolated world a frozen array of its own.
        pub const frozen_array_attributes = .{
            "conditions",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "insertRule",
            "deleteRule",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("CSSContainerRule", implemented, .{
            .{ "containerName", "get_containerName", null },
            .{ "containerQuery", "get_containerQuery", null },
            .{ "conditions", "get_conditions", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("CSSContainerRule", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*CSSContainerRuleImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_conditions = if (implemented.get_conditions) &get_conditions else null,
        .get_containerName = if (implemented.get_containerName) &get_containerName else null,
        .get_containerQuery = if (implemented.get_containerQuery) &get_containerQuery else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("CSSContainerRule has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(CSSContainerRuleImpl, "init") and @hasDecl(CSSContainerRuleImpl, "initOwn")) @compileError("CSSContainerRuleImpl defines both init and initOwn");
        if (comptime @hasDecl(CSSContainerRuleImpl, "init")) return CSSContainerRuleImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(CSSContainerRuleImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try CSSContainerRuleImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(CSSContainerRuleImpl, "init")) return false;
        if (comptime @hasDecl(CSSContainerRuleImpl, "construction_args")) {
            inline for (CSSContainerRuleImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(CSSContainerRuleImpl, "deinit") and @hasDecl(CSSContainerRuleImpl, "deinitOwn")) @compileError("CSSContainerRuleImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(CSSContainerRuleImpl, "deinit")) return CSSContainerRuleImpl.deinit(instance);
        if (comptime @hasDecl(CSSContainerRuleImpl, "deinitOwn")) CSSContainerRuleImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "CSSContainerRule")) {
            if (comptime @hasDecl(impls.CSSContainerRule, "installHooks")) impls.CSSContainerRule.installHooks();
        }
    }

    pub fn get_containerName(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_containerName) @compileError("CSSContainerRuleImpl declares no get_containerName: CSSContainerRule.containerName is not implemented");
        return try CSSContainerRuleImpl.get_containerName(instance);
    }

    pub fn get_containerQuery(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_containerQuery) @compileError("CSSContainerRuleImpl declares no get_containerQuery: CSSContainerRule.containerQuery is not implemented");
        return try CSSContainerRuleImpl.get_containerQuery(instance);
    }

    pub fn get_conditions(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_conditions) @compileError("CSSContainerRuleImpl declares no get_conditions: CSSContainerRule.conditions is not implemented");
        return try CSSContainerRuleImpl.get_conditions(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_containerName = @hasDecl(CSSContainerRuleImpl, "get_containerName"),
        .get_containerQuery = @hasDecl(CSSContainerRuleImpl, "get_containerQuery"),
        .get_conditions = @hasDecl(CSSContainerRuleImpl, "get_conditions"),
    };
};
