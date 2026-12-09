//! Generated from: css-fonts.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const CSSFontFeatureValuesRuleImpl = @import("impls").CSSFontFeatureValuesRule;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const CSSRule = @import("interfaces").CSSRule;
const CSSFontFeatureValuesMap = @import("interfaces").CSSFontFeatureValuesMap;
const CSSStyleSheet = @import("interfaces").CSSStyleSheet;
const CSSOMString = @import("typedefs").CSSOMString;

pub const CSSFontFeatureValuesRule = struct {
    pub const Meta = struct {
        pub const name = "CSSFontFeatureValuesRule";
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
        pub const properties = webidl.exposure.attributes("CSSFontFeatureValuesRule", implemented, .{
            .{ "fontFamily", "get_fontFamily", "set_fontFamily" },
            .{ "annotation", "get_annotation", null },
            .{ "ornaments", "get_ornaments", null },
            .{ "stylistic", "get_stylistic", null },
            .{ "swash", "get_swash", null },
            .{ "characterVariant", "get_characterVariant", null },
            .{ "styleset", "get_styleset", null },
            .{ "historicalForms", "get_historicalForms", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("CSSFontFeatureValuesRule", implemented, .{
            .{ "fontFamily", "get_fontFamily", "set_fontFamily" },
            .{ "annotation", "get_annotation", null },
            .{ "ornaments", "get_ornaments", null },
            .{ "stylistic", "get_stylistic", null },
            .{ "swash", "get_swash", null },
            .{ "characterVariant", "get_characterVariant", null },
            .{ "styleset", "get_styleset", null },
            .{ "historicalForms", "get_historicalForms", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("CSSFontFeatureValuesRule", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*CSSFontFeatureValuesRuleImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_annotation = if (implemented.get_annotation) &get_annotation else null,
        .get_characterVariant = if (implemented.get_characterVariant) &get_characterVariant else null,
        .get_fontFamily = if (implemented.get_fontFamily) &get_fontFamily else null,
        .get_historicalForms = if (implemented.get_historicalForms) &get_historicalForms else null,
        .get_ornaments = if (implemented.get_ornaments) &get_ornaments else null,
        .get_styleset = if (implemented.get_styleset) &get_styleset else null,
        .get_stylistic = if (implemented.get_stylistic) &get_stylistic else null,
        .get_swash = if (implemented.get_swash) &get_swash else null,

        .set_fontFamily = if (implemented.set_fontFamily) &set_fontFamily else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("CSSFontFeatureValuesRule has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(CSSFontFeatureValuesRuleImpl, "init") and @hasDecl(CSSFontFeatureValuesRuleImpl, "initOwn")) @compileError("CSSFontFeatureValuesRuleImpl defines both init and initOwn");
        if (comptime @hasDecl(CSSFontFeatureValuesRuleImpl, "init")) return CSSFontFeatureValuesRuleImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(CSSFontFeatureValuesRuleImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try CSSFontFeatureValuesRuleImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(CSSFontFeatureValuesRuleImpl, "init")) return false;
        if (comptime @hasDecl(CSSFontFeatureValuesRuleImpl, "construction_args")) {
            inline for (CSSFontFeatureValuesRuleImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(CSSFontFeatureValuesRuleImpl, "deinit") and @hasDecl(CSSFontFeatureValuesRuleImpl, "deinitOwn")) @compileError("CSSFontFeatureValuesRuleImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(CSSFontFeatureValuesRuleImpl, "deinit")) return CSSFontFeatureValuesRuleImpl.deinit(instance);
        if (comptime @hasDecl(CSSFontFeatureValuesRuleImpl, "deinitOwn")) CSSFontFeatureValuesRuleImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "CSSFontFeatureValuesRule")) {
            if (comptime @hasDecl(impls.CSSFontFeatureValuesRule, "installHooks")) impls.CSSFontFeatureValuesRule.installHooks();
        }
    }

    pub fn get_fontFamily(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_fontFamily) @compileError("CSSFontFeatureValuesRuleImpl declares no get_fontFamily: CSSFontFeatureValuesRule.fontFamily is not implemented");
        return try CSSFontFeatureValuesRuleImpl.get_fontFamily(instance);
    }

    pub fn set_fontFamily(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_fontFamily) @compileError("CSSFontFeatureValuesRuleImpl declares no set_fontFamily: CSSFontFeatureValuesRule.fontFamily is not implemented");
        try CSSFontFeatureValuesRuleImpl.set_fontFamily(instance, value);
    }

    pub fn get_annotation(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_annotation) @compileError("CSSFontFeatureValuesRuleImpl declares no get_annotation: CSSFontFeatureValuesRule.annotation is not implemented");
        return try CSSFontFeatureValuesRuleImpl.get_annotation(instance);
    }

    pub fn get_ornaments(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_ornaments) @compileError("CSSFontFeatureValuesRuleImpl declares no get_ornaments: CSSFontFeatureValuesRule.ornaments is not implemented");
        return try CSSFontFeatureValuesRuleImpl.get_ornaments(instance);
    }

    pub fn get_stylistic(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_stylistic) @compileError("CSSFontFeatureValuesRuleImpl declares no get_stylistic: CSSFontFeatureValuesRule.stylistic is not implemented");
        return try CSSFontFeatureValuesRuleImpl.get_stylistic(instance);
    }

    pub fn get_swash(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_swash) @compileError("CSSFontFeatureValuesRuleImpl declares no get_swash: CSSFontFeatureValuesRule.swash is not implemented");
        return try CSSFontFeatureValuesRuleImpl.get_swash(instance);
    }

    pub fn get_characterVariant(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_characterVariant) @compileError("CSSFontFeatureValuesRuleImpl declares no get_characterVariant: CSSFontFeatureValuesRule.characterVariant is not implemented");
        return try CSSFontFeatureValuesRuleImpl.get_characterVariant(instance);
    }

    pub fn get_styleset(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_styleset) @compileError("CSSFontFeatureValuesRuleImpl declares no get_styleset: CSSFontFeatureValuesRule.styleset is not implemented");
        return try CSSFontFeatureValuesRuleImpl.get_styleset(instance);
    }

    pub fn get_historicalForms(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_historicalForms) @compileError("CSSFontFeatureValuesRuleImpl declares no get_historicalForms: CSSFontFeatureValuesRule.historicalForms is not implemented");
        return try CSSFontFeatureValuesRuleImpl.get_historicalForms(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_fontFamily = @hasDecl(CSSFontFeatureValuesRuleImpl, "get_fontFamily"),
        .set_fontFamily = @hasDecl(CSSFontFeatureValuesRuleImpl, "set_fontFamily"),
        .get_annotation = @hasDecl(CSSFontFeatureValuesRuleImpl, "get_annotation"),
        .get_ornaments = @hasDecl(CSSFontFeatureValuesRuleImpl, "get_ornaments"),
        .get_stylistic = @hasDecl(CSSFontFeatureValuesRuleImpl, "get_stylistic"),
        .get_swash = @hasDecl(CSSFontFeatureValuesRuleImpl, "get_swash"),
        .get_characterVariant = @hasDecl(CSSFontFeatureValuesRuleImpl, "get_characterVariant"),
        .get_styleset = @hasDecl(CSSFontFeatureValuesRuleImpl, "get_styleset"),
        .get_historicalForms = false, // CSSFontFeatureValuesRuleImpl.get_historicalForms is a NotImplemented stub
    };
};
