//! Generated from: css-fonts.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const CSSFontPaletteValuesRuleImpl = @import("impls").CSSFontPaletteValuesRule;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const CSSRule = @import("interfaces").CSSRule;
const CSSStyleSheet = @import("interfaces").CSSStyleSheet;
const CSSOMString = @import("typedefs").CSSOMString;

pub const CSSFontPaletteValuesRule = struct {
    pub const Meta = struct {
        pub const name = "CSSFontPaletteValuesRule";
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
        pub const properties = webidl.exposure.attributes("CSSFontPaletteValuesRule", implemented, .{
            .{ "name", "get_name", null },
            .{ "fontFamily", "get_fontFamily", null },
            .{ "basePalette", "get_basePalette", null },
            .{ "overrideColors", "get_overrideColors", null },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("CSSFontPaletteValuesRule", implemented, .{
            .{ "name", "get_name", null },
            .{ "fontFamily", "get_fontFamily", null },
            .{ "basePalette", "get_basePalette", null },
            .{ "overrideColors", "get_overrideColors", null },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("CSSFontPaletteValuesRule", implemented, .{});

        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*CSSFontPaletteValuesRuleImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_basePalette = if (implemented.get_basePalette) &get_basePalette else null,
        .get_fontFamily = if (implemented.get_fontFamily) &get_fontFamily else null,
        .get_name = if (implemented.get_name) &get_name else null,
        .get_overrideColors = if (implemented.get_overrideColors) &get_overrideColors else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("CSSFontPaletteValuesRule has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(CSSFontPaletteValuesRuleImpl, "init") and @hasDecl(CSSFontPaletteValuesRuleImpl, "initOwn")) @compileError("CSSFontPaletteValuesRuleImpl defines both init and initOwn");
        if (comptime @hasDecl(CSSFontPaletteValuesRuleImpl, "init")) return CSSFontPaletteValuesRuleImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(CSSFontPaletteValuesRuleImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try CSSFontPaletteValuesRuleImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(CSSFontPaletteValuesRuleImpl, "init")) return false;
        if (comptime @hasDecl(CSSFontPaletteValuesRuleImpl, "construction_args")) {
            inline for (CSSFontPaletteValuesRuleImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(CSSFontPaletteValuesRuleImpl, "deinit") and @hasDecl(CSSFontPaletteValuesRuleImpl, "deinitOwn")) @compileError("CSSFontPaletteValuesRuleImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(CSSFontPaletteValuesRuleImpl, "deinit")) return CSSFontPaletteValuesRuleImpl.deinit(instance);
        if (comptime @hasDecl(CSSFontPaletteValuesRuleImpl, "deinitOwn")) CSSFontPaletteValuesRuleImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "CSSFontPaletteValuesRule")) {
            if (comptime @hasDecl(impls.CSSFontPaletteValuesRule, "installHooks")) impls.CSSFontPaletteValuesRule.installHooks();
        }
    }

    pub fn get_name(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_name) @compileError("CSSFontPaletteValuesRuleImpl declares no get_name: CSSFontPaletteValuesRule.name is not implemented");
        return try CSSFontPaletteValuesRuleImpl.get_name(instance);
    }

    pub fn get_fontFamily(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_fontFamily) @compileError("CSSFontPaletteValuesRuleImpl declares no get_fontFamily: CSSFontPaletteValuesRule.fontFamily is not implemented");
        return try CSSFontPaletteValuesRuleImpl.get_fontFamily(instance);
    }

    pub fn get_basePalette(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_basePalette) @compileError("CSSFontPaletteValuesRuleImpl declares no get_basePalette: CSSFontPaletteValuesRule.basePalette is not implemented");
        return try CSSFontPaletteValuesRuleImpl.get_basePalette(instance);
    }

    pub fn get_overrideColors(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_overrideColors) @compileError("CSSFontPaletteValuesRuleImpl declares no get_overrideColors: CSSFontPaletteValuesRule.overrideColors is not implemented");
        return try CSSFontPaletteValuesRuleImpl.get_overrideColors(instance);
    }

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_name = @hasDecl(CSSFontPaletteValuesRuleImpl, "get_name"),
        .get_fontFamily = @hasDecl(CSSFontPaletteValuesRuleImpl, "get_fontFamily"),
        .get_basePalette = @hasDecl(CSSFontPaletteValuesRuleImpl, "get_basePalette"),
        .get_overrideColors = @hasDecl(CSSFontPaletteValuesRuleImpl, "get_overrideColors"),
    };
};
