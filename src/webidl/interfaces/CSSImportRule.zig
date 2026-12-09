//! Generated from: cssom.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const CSSImportRuleImpl = @import("impls").CSSImportRule;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const CSSRule = @import("interfaces").CSSRule;
const CSSStyleSheet = @import("interfaces").CSSStyleSheet;
const USVString = @import("typedefs").USVString;
const CSSOMString = @import("typedefs").CSSOMString;
const MediaList = @import("interfaces").MediaList;

pub const CSSImportRule = struct {
    pub const Meta = struct {
        pub const name = "CSSImportRule";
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
        pub const properties = webidl.exposure.attributes("CSSImportRule", implemented, .{
            .{ "href", "get_href", null },
            .{ "media", "get_media", "set_media" },
            .{ "styleSheet", "get_styleSheet", null },
            .{ "layerName", "get_layerName", null },
            .{ "supportsText", "get_supportsText", null },
        });

        /// [SameObject] attributes whose child the owner keeps (in its State, its rare
        /// data or its impl): the binding ties the child's wrapper to the owner's.
        pub const same_object_attributes = .{
            "media",
            "styleSheet",
        };

        /// [PutForwards] attributes: setting the attribute forwards to a property on the value
        /// Format: { "attrName", "forwardedProperty" }
        pub const put_forwards_attributes = webidl.exposure.rows(.{
            .{ implemented.get_media, .{ "media", "mediaText" } },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("CSSImportRule", implemented, .{
            .{ "href", "get_href", null },
            .{ "media", "get_media", "set_media" },
            .{ "styleSheet", "get_styleSheet", null },
            .{ "layerName", "get_layerName", null },
            .{ "supportsText", "get_supportsText", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("CSSImportRule", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            cached_media: ?*runtime.Instance = null,
            cached_styleSheet: ?*runtime.Instance = null,
            _internal: ?*CSSImportRuleImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_href = if (implemented.get_href) &get_href else null,
        .get_layerName = if (implemented.get_layerName) &get_layerName else null,
        .get_media = if (implemented.get_media) &get_media else null,
        .get_styleSheet = if (implemented.get_styleSheet) &get_styleSheet else null,
        .get_supportsText = if (implemented.get_supportsText) &get_supportsText else null,

        .set_media = if (implemented.set_media) &set_media else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("CSSImportRule has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(CSSImportRuleImpl, "init") and @hasDecl(CSSImportRuleImpl, "initOwn")) @compileError("CSSImportRuleImpl defines both init and initOwn");
        if (comptime @hasDecl(CSSImportRuleImpl, "init")) return CSSImportRuleImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(CSSImportRuleImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try CSSImportRuleImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(CSSImportRuleImpl, "init")) return false;
        if (comptime @hasDecl(CSSImportRuleImpl, "construction_args")) {
            inline for (CSSImportRuleImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(CSSImportRuleImpl, "deinit") and @hasDecl(CSSImportRuleImpl, "deinitOwn")) @compileError("CSSImportRuleImpl defines both deinit and deinitOwn");
        @import("dom").same_object_cache.end(State, instance);
        if (comptime @hasDecl(CSSImportRuleImpl, "deinit")) return CSSImportRuleImpl.deinit(instance);
        if (comptime @hasDecl(CSSImportRuleImpl, "deinitOwn")) CSSImportRuleImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "CSSImportRule")) {
            if (comptime @hasDecl(impls.CSSImportRule, "installHooks")) impls.CSSImportRule.installHooks();
        }
    }

    pub fn get_href(instance: *runtime.Instance) anyerror!runtime.USVString {
        if (comptime !implemented.get_href) @compileError("CSSImportRuleImpl declares no get_href: CSSImportRule.href is not implemented");
        return try CSSImportRuleImpl.get_href(instance);
    }

    /// Extended attributes: [SameObject], [PutForwards=mediaText]
    pub fn get_media(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_media) @compileError("CSSImportRuleImpl declares no get_media: CSSImportRule.media is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_media) |cached| {
            return cached;
        }
        const value = try CSSImportRuleImpl.get_media(instance);
        try @import("dom").same_object_cache.made(instance, value, "media", .per_miss);
        state.own.cached_media = value;
        return value;
    }

    /// Extended attributes: [SameObject], [PutForwards=mediaText]
    pub fn set_media(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
        // [PutForwards] - Get target object and set the forwarded property
        // Per WebIDL spec: setting 'media' forwards to 'mediaText' on the attribute's value
        const target = try get_media(instance);

        // Use JavaScript [[Set]] semantics to set the forwarded property
        // This respects prototype chain and user-defined setters
        try runtime.setPropertyOnInstance(target, "mediaText", value);
    }

    /// Extended attributes: [SameObject]
    pub fn get_styleSheet(instance: *runtime.Instance) anyerror!?*runtime.Instance {
        if (comptime !implemented.get_styleSheet) @compileError("CSSImportRuleImpl declares no get_styleSheet: CSSImportRule.styleSheet is not implemented");
        const state = instance.getState(State);
        // [SameObject] - Return cached instance
        if (state.own.cached_styleSheet) |cached| {
            return cached;
        }
        const value = try CSSImportRuleImpl.get_styleSheet(instance);
        if (value) |child| try @import("dom").same_object_cache.made(instance, child, "styleSheet", .impl_keeps);
        state.own.cached_styleSheet = value;
        return value;
    }

    pub fn get_layerName(instance: *runtime.Instance) anyerror!?CSSOMString {
        if (comptime !implemented.get_layerName) @compileError("CSSImportRuleImpl declares no get_layerName: CSSImportRule.layerName is not implemented");
        return try CSSImportRuleImpl.get_layerName(instance);
    }

    pub fn get_supportsText(instance: *runtime.Instance) anyerror!?CSSOMString {
        if (comptime !implemented.get_supportsText) @compileError("CSSImportRuleImpl declares no get_supportsText: CSSImportRule.supportsText is not implemented");
        return try CSSImportRuleImpl.get_supportsText(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_href = @hasDecl(CSSImportRuleImpl, "get_href"),
        .get_media = @hasDecl(CSSImportRuleImpl, "get_media"),
        .set_media = @hasDecl(CSSImportRuleImpl, "get_media"),
        .get_styleSheet = @hasDecl(CSSImportRuleImpl, "get_styleSheet"),
        .get_layerName = @hasDecl(CSSImportRuleImpl, "get_layerName"),
        .get_supportsText = @hasDecl(CSSImportRuleImpl, "get_supportsText"),
    };
};
