//! Generated from: cssom.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const CSSGroupingRuleImpl = @import("impls").CSSGroupingRule;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const CSSRule = @import("interfaces").CSSRule;
const CSSStyleSheet = @import("interfaces").CSSStyleSheet;
const CSSOMString = @import("typedefs").CSSOMString;
const CSSRuleList = @import("interfaces").CSSRuleList;

pub const CSSGroupingRule = struct {
    pub const Meta = struct {
        pub const name = "CSSGroupingRule";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = CSSRule.State;
        pub const ParentInterface = CSSRule;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("CSSGroupingRule", implemented, .{
            .{ "cssRules", "get_cssRules", null },
        });

        /// [SameObject] attributes whose child the owner keeps (in its State, its rare
        /// data or its impl): the binding ties the child's wrapper to the owner's.
        pub const same_object_attributes = .{
            "cssRules",
        };

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "insertRule", "call_insertRule", 1 },
            .{ "deleteRule", "call_deleteRule", 1 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "insertRule",
            "deleteRule",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("CSSGroupingRule", implemented, .{
            .{ "cssRules", "get_cssRules", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("CSSGroupingRule", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            cached_cssRules: ?*runtime.Instance = null,
            _internal: ?*CSSGroupingRuleImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_cssRules = if (implemented.get_cssRules) &get_cssRules else null,

        .call_deleteRule = if (implemented.call_deleteRule) &call_deleteRule else null,
        .call_insertRule = if (implemented.call_insertRule) &call_insertRule else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("CSSGroupingRule has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(CSSGroupingRuleImpl, "init") and @hasDecl(CSSGroupingRuleImpl, "initOwn")) @compileError("CSSGroupingRuleImpl defines both init and initOwn");
        if (comptime @hasDecl(CSSGroupingRuleImpl, "init")) return CSSGroupingRuleImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(CSSGroupingRuleImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try CSSGroupingRuleImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(CSSGroupingRuleImpl, "init")) return false;
        if (comptime @hasDecl(CSSGroupingRuleImpl, "construction_args")) {
            inline for (CSSGroupingRuleImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(CSSGroupingRuleImpl, "deinit") and @hasDecl(CSSGroupingRuleImpl, "deinitOwn")) @compileError("CSSGroupingRuleImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(CSSGroupingRuleImpl, "deinit")) return CSSGroupingRuleImpl.deinit(instance);
        if (comptime @hasDecl(CSSGroupingRuleImpl, "deinitOwn")) CSSGroupingRuleImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "CSSGroupingRule")) {
            if (comptime @hasDecl(impls.CSSGroupingRule, "installHooks")) impls.CSSGroupingRule.installHooks();
        }
    }

    /// Extended attributes: [SameObject]
    pub fn get_cssRules(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_cssRules) @compileError("CSSGroupingRuleImpl declares no get_cssRules: CSSGroupingRule.cssRules is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_cssRules) |cached| {
            return cached;
        }
        const value = try CSSGroupingRuleImpl.get_cssRules(instance);
        try @import("dom").same_object_cache.made(instance, value, "cssRules", .per_miss);
        state.own.cached_cssRules = value;
        return value;
    }

    pub fn call_insertRule(instance: *runtime.Instance, rule: CSSOMString, index: webidl.Opt(u32)) anyerror!u32 {
        if (comptime !implemented.call_insertRule) @compileError("CSSGroupingRuleImpl declares no call_insertRule: CSSGroupingRule.insertRule is not implemented");

        return try CSSGroupingRuleImpl.call_insertRule(instance, rule, index);
    }

    pub fn call_deleteRule(instance: *runtime.Instance, index: u32) anyerror!void {
        if (comptime !implemented.call_deleteRule) @compileError("CSSGroupingRuleImpl declares no call_deleteRule: CSSGroupingRule.deleteRule is not implemented");

        return try CSSGroupingRuleImpl.call_deleteRule(instance, index);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_cssRules = @hasDecl(CSSGroupingRuleImpl, "get_cssRules"),
        .call_insertRule = @hasDecl(CSSGroupingRuleImpl, "call_insertRule"),
        .call_deleteRule = @hasDecl(CSSGroupingRuleImpl, "call_deleteRule"),
    };
};
