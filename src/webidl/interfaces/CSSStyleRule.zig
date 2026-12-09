//! Generated from: cssom.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const CSSStyleRuleImpl = @import("impls").CSSStyleRule;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const CSSGroupingRule = @import("interfaces").CSSGroupingRule;
const CSSStyleSheet = @import("interfaces").CSSStyleSheet;
const CSSOMString = @import("typedefs").CSSOMString;
const CSSRule = @import("interfaces").CSSRule;
const StylePropertyMap = @import("interfaces").StylePropertyMap;
const CSSRuleList = @import("interfaces").CSSRuleList;
const CSSStyleProperties = @import("interfaces").CSSStyleProperties;

pub const CSSStyleRule = struct {
    pub const Meta = struct {
        pub const name = "CSSStyleRule";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = CSSGroupingRule.State;
        pub const ParentInterface = CSSGroupingRule;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("CSSStyleRule", implemented, .{
            .{ "selectorText", "get_selectorText", "set_selectorText" },
            .{ "style", "get_style", "set_style" },
            .{ "styleMap", "get_styleMap", null },
        });

        /// [SameObject] attributes whose child the owner keeps (in its State, its rare
        /// data or its impl): the binding ties the child's wrapper to the owner's.
        pub const same_object_attributes = .{
            "style",
            "styleMap",
        };

        /// [PutForwards] attributes: setting the attribute forwards to a property on the value
        /// Format: { "attrName", "forwardedProperty" }
        pub const put_forwards_attributes = webidl.exposure.rows(.{
            .{ implemented.get_style, .{ "style", "cssText" } },
        });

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
        pub const eager_properties = webidl.exposure.attributes("CSSStyleRule", implemented, .{
            .{ "selectorText", "get_selectorText", "set_selectorText" },
            .{ "style", "get_style", "set_style" },
            .{ "styleMap", "get_styleMap", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("CSSStyleRule", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            cached_style: ?*runtime.Instance = null,
            cached_styleMap: ?*runtime.Instance = null,
            _internal: ?*CSSStyleRuleImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_selectorText = if (implemented.get_selectorText) &get_selectorText else null,
        .get_style = if (implemented.get_style) &get_style else null,
        .get_styleMap = if (implemented.get_styleMap) &get_styleMap else null,

        .set_selectorText = if (implemented.set_selectorText) &set_selectorText else null,
        .set_style = if (implemented.set_style) &set_style else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("CSSStyleRule has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(CSSStyleRuleImpl, "init") and @hasDecl(CSSStyleRuleImpl, "initOwn")) @compileError("CSSStyleRuleImpl defines both init and initOwn");
        if (comptime @hasDecl(CSSStyleRuleImpl, "init")) return CSSStyleRuleImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(CSSStyleRuleImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try CSSStyleRuleImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(CSSStyleRuleImpl, "init")) return false;
        if (comptime @hasDecl(CSSStyleRuleImpl, "construction_args")) {
            inline for (CSSStyleRuleImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(CSSStyleRuleImpl, "deinit") and @hasDecl(CSSStyleRuleImpl, "deinitOwn")) @compileError("CSSStyleRuleImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(CSSStyleRuleImpl, "deinit")) return CSSStyleRuleImpl.deinit(instance);
        if (comptime @hasDecl(CSSStyleRuleImpl, "deinitOwn")) CSSStyleRuleImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "CSSStyleRule")) {
            if (comptime @hasDecl(impls.CSSStyleRule, "installHooks")) impls.CSSStyleRule.installHooks();
        }
    }

    pub fn get_selectorText(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_selectorText) @compileError("CSSStyleRuleImpl declares no get_selectorText: CSSStyleRule.selectorText is not implemented");
        return try CSSStyleRuleImpl.get_selectorText(instance);
    }

    pub fn set_selectorText(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_selectorText) @compileError("CSSStyleRuleImpl declares no set_selectorText: CSSStyleRule.selectorText is not implemented");
        try CSSStyleRuleImpl.set_selectorText(instance, value);
    }

    /// Extended attributes: [SameObject], [PutForwards=cssText]
    pub fn get_style(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_style) @compileError("CSSStyleRuleImpl declares no get_style: CSSStyleRule.style is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_style) |cached| {
            return cached;
        }
        const value = try CSSStyleRuleImpl.get_style(instance);
        try @import("dom").same_object_cache.made(instance, value, "style", .per_miss);
        state.own.cached_style = value;
        return value;
    }

    /// Extended attributes: [SameObject], [PutForwards=cssText]
    pub fn set_style(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [PutForwards] - Get target object and set the forwarded property
        // Per WebIDL spec: setting 'style' forwards to 'cssText' on the attribute's value
        const target = try get_style(instance);

        // Use JavaScript [[Set]] semantics to set the forwarded property
        // This respects prototype chain and user-defined setters
        try runtime.setPropertyOnInstance(target, "cssText", value);
    }

    /// Extended attributes: [SameObject]
    pub fn get_styleMap(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_styleMap) @compileError("CSSStyleRuleImpl declares no get_styleMap: CSSStyleRule.styleMap is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_styleMap) |cached| {
            return cached;
        }
        const value = try CSSStyleRuleImpl.get_styleMap(instance);
        try @import("dom").same_object_cache.made(instance, value, "styleMap", .per_miss);
        state.own.cached_styleMap = value;
        return value;
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_selectorText = @hasDecl(CSSStyleRuleImpl, "get_selectorText"),
        .set_selectorText = @hasDecl(CSSStyleRuleImpl, "set_selectorText"),
        .get_style = @hasDecl(CSSStyleRuleImpl, "get_style"),
        .set_style = @hasDecl(CSSStyleRuleImpl, "get_style"),
        .get_styleMap = @hasDecl(CSSStyleRuleImpl, "get_styleMap"),
    };
};
