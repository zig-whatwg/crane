//! Generated from: css-fonts-5.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const CSSFontFaceDescriptorsImpl = @import("impls").CSSFontFaceDescriptors;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const CSSStyleDeclaration = @import("interfaces").CSSStyleDeclaration;
const CSSOMString = @import("typedefs").CSSOMString;
const CSSRule = @import("interfaces").CSSRule;

pub const CSSFontFaceDescriptors = struct {
    pub const Meta = struct {
        pub const name = "CSSFontFaceDescriptors";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = CSSStyleDeclaration.State;
        pub const ParentInterface = CSSStyleDeclaration;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier = "Window" } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{ .Window = true };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("CSSFontFaceDescriptors", implemented, .{
            .{ "src", "get_src", "set_src" },
            .{ "fontFamily", "get_fontFamily", "set_fontFamily" },
            .{ "font-family", "get_font_family", "set_font_family" },
            .{ "fontStyle", "get_fontStyle", "set_fontStyle" },
            .{ "font-style", "get_font_style", "set_font_style" },
            .{ "fontWeight", "get_fontWeight", "set_fontWeight" },
            .{ "font-weight", "get_font_weight", "set_font_weight" },
            .{ "fontStretch", "get_fontStretch", "set_fontStretch" },
            .{ "font-stretch", "get_font_stretch", "set_font_stretch" },
            .{ "fontWidth", "get_fontWidth", "set_fontWidth" },
            .{ "font-width", "get_font_width", "set_font_width" },
            .{ "fontSize", "get_fontSize", "set_fontSize" },
            .{ "font-size", "get_font_size", "set_font_size" },
            .{ "sizeAdjust", "get_sizeAdjust", "set_sizeAdjust" },
            .{ "size-adjust", "get_size_adjust", "set_size_adjust" },
            .{ "unicodeRange", "get_unicodeRange", "set_unicodeRange" },
            .{ "unicode-range", "get_unicode_range", "set_unicode_range" },
            .{ "fontFeatureSettings", "get_fontFeatureSettings", "set_fontFeatureSettings" },
            .{ "font-feature-settings", "get_font_feature_settings", "set_font_feature_settings" },
            .{ "fontVariationSettings", "get_fontVariationSettings", "set_fontVariationSettings" },
            .{ "font-variation-settings", "get_font_variation_settings", "set_font_variation_settings" },
            .{ "fontNamedInstance", "get_fontNamedInstance", "set_fontNamedInstance" },
            .{ "font-named-instance", "get_font_named_instance", "set_font_named_instance" },
            .{ "fontDisplay", "get_fontDisplay", "set_fontDisplay" },
            .{ "font-display", "get_font_display", "set_font_display" },
            .{ "fontLanguageOverride", "get_fontLanguageOverride", "set_fontLanguageOverride" },
            .{ "font-language-override", "get_font_language_override", "set_font_language_override" },
            .{ "ascentOverride", "get_ascentOverride", "set_ascentOverride" },
            .{ "ascent-override", "get_ascent_override", "set_ascent_override" },
            .{ "descentOverride", "get_descentOverride", "set_descentOverride" },
            .{ "descent-override", "get_descent_override", "set_descent_override" },
            .{ "lineGapOverride", "get_lineGapOverride", "set_lineGapOverride" },
            .{ "line-gap-override", "get_line_gap_override", "set_line_gap_override" },
            .{ "superscriptPositionOverride", "get_superscriptPositionOverride", "set_superscriptPositionOverride" },
            .{ "superscript-position-override", "get_superscript_position_override", "set_superscript_position_override" },
            .{ "subscriptPositionOverride", "get_subscriptPositionOverride", "set_subscriptPositionOverride" },
            .{ "subscript-position-override", "get_subscript_position_override", "set_subscript_position_override" },
            .{ "superscriptSizeOverride", "get_superscriptSizeOverride", "set_superscriptSizeOverride" },
            .{ "superscript-size-override", "get_superscript_size_override", "set_superscript_size_override" },
            .{ "subscriptSizeOverride", "get_subscriptSizeOverride", "set_subscriptSizeOverride" },
            .{ "subscript-size-override", "get_subscript_size_override", "set_subscript_size_override" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{});

        /// Methods defined/overridden by this interface
        pub const own_methods = .{};

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{
            "item",
            "getPropertyValue",
            "getPropertyPriority",
            "setProperty",
            "removeProperty",
        };

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("CSSFontFaceDescriptors", implemented, .{
            .{ "src", "get_src", "set_src" },
            .{ "fontFamily", "get_fontFamily", "set_fontFamily" },
            .{ "font-family", "get_font_family", "set_font_family" },
            .{ "fontStyle", "get_fontStyle", "set_fontStyle" },
            .{ "font-style", "get_font_style", "set_font_style" },
            .{ "fontWeight", "get_fontWeight", "set_fontWeight" },
            .{ "font-weight", "get_font_weight", "set_font_weight" },
            .{ "fontStretch", "get_fontStretch", "set_fontStretch" },
            .{ "font-stretch", "get_font_stretch", "set_font_stretch" },
            .{ "fontWidth", "get_fontWidth", "set_fontWidth" },
            .{ "font-width", "get_font_width", "set_font_width" },
            .{ "fontSize", "get_fontSize", "set_fontSize" },
            .{ "font-size", "get_font_size", "set_font_size" },
            .{ "sizeAdjust", "get_sizeAdjust", "set_sizeAdjust" },
            .{ "size-adjust", "get_size_adjust", "set_size_adjust" },
            .{ "unicodeRange", "get_unicodeRange", "set_unicodeRange" },
            .{ "unicode-range", "get_unicode_range", "set_unicode_range" },
            .{ "fontFeatureSettings", "get_fontFeatureSettings", "set_fontFeatureSettings" },
            .{ "font-feature-settings", "get_font_feature_settings", "set_font_feature_settings" },
            .{ "fontVariationSettings", "get_fontVariationSettings", "set_fontVariationSettings" },
            .{ "font-variation-settings", "get_font_variation_settings", "set_font_variation_settings" },
            .{ "fontNamedInstance", "get_fontNamedInstance", "set_fontNamedInstance" },
            .{ "font-named-instance", "get_font_named_instance", "set_font_named_instance" },
            .{ "fontDisplay", "get_fontDisplay", "set_fontDisplay" },
            .{ "font-display", "get_font_display", "set_font_display" },
            .{ "fontLanguageOverride", "get_fontLanguageOverride", "set_fontLanguageOverride" },
            .{ "font-language-override", "get_font_language_override", "set_font_language_override" },
            .{ "ascentOverride", "get_ascentOverride", "set_ascentOverride" },
            .{ "ascent-override", "get_ascent_override", "set_ascent_override" },
            .{ "descentOverride", "get_descentOverride", "set_descentOverride" },
            .{ "descent-override", "get_descent_override", "set_descent_override" },
            .{ "lineGapOverride", "get_lineGapOverride", "set_lineGapOverride" },
            .{ "line-gap-override", "get_line_gap_override", "set_line_gap_override" },
            .{ "superscriptPositionOverride", "get_superscriptPositionOverride", "set_superscriptPositionOverride" },
            .{ "superscript-position-override", "get_superscript_position_override", "set_superscript_position_override" },
            .{ "subscriptPositionOverride", "get_subscriptPositionOverride", "set_subscriptPositionOverride" },
            .{ "subscript-position-override", "get_subscript_position_override", "set_subscript_position_override" },
            .{ "superscriptSizeOverride", "get_superscriptSizeOverride", "set_superscriptSizeOverride" },
            .{ "superscript-size-override", "get_superscript_size_override", "set_superscript_size_override" },
            .{ "subscriptSizeOverride", "get_subscriptSizeOverride", "set_subscriptSizeOverride" },
            .{ "subscript-size-override", "get_subscript_size_override", "set_subscript_size_override" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("CSSFontFaceDescriptors", implemented, .{});

        pub const has_constructor = false;

        /// WebIDL 2.5.6 special operations, own or inherited (the derived-most):
        /// the function that runs each. The binding installs indexed and named
        /// property handlers from this table (webidl.SpecialOperations).
        pub const special_operations: webidl.SpecialOperations = .{
            .indexed_getter = .{ .function = "call_item" },
        };
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*CSSFontFaceDescriptorsImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_ascentOverride = if (implemented.get_ascentOverride) &get_ascentOverride else null,
        .get_ascent_override = if (implemented.get_ascent_override) &get_ascent_override else null,
        .get_descentOverride = if (implemented.get_descentOverride) &get_descentOverride else null,
        .get_descent_override = if (implemented.get_descent_override) &get_descent_override else null,
        .get_fontDisplay = if (implemented.get_fontDisplay) &get_fontDisplay else null,
        .get_fontFamily = if (implemented.get_fontFamily) &get_fontFamily else null,
        .get_fontFeatureSettings = if (implemented.get_fontFeatureSettings) &get_fontFeatureSettings else null,
        .get_fontLanguageOverride = if (implemented.get_fontLanguageOverride) &get_fontLanguageOverride else null,
        .get_fontNamedInstance = if (implemented.get_fontNamedInstance) &get_fontNamedInstance else null,
        .get_fontSize = if (implemented.get_fontSize) &get_fontSize else null,
        .get_fontStretch = if (implemented.get_fontStretch) &get_fontStretch else null,
        .get_fontStyle = if (implemented.get_fontStyle) &get_fontStyle else null,
        .get_fontVariationSettings = if (implemented.get_fontVariationSettings) &get_fontVariationSettings else null,
        .get_fontWeight = if (implemented.get_fontWeight) &get_fontWeight else null,
        .get_fontWidth = if (implemented.get_fontWidth) &get_fontWidth else null,
        .get_font_display = if (implemented.get_font_display) &get_font_display else null,
        .get_font_family = if (implemented.get_font_family) &get_font_family else null,
        .get_font_feature_settings = if (implemented.get_font_feature_settings) &get_font_feature_settings else null,
        .get_font_language_override = if (implemented.get_font_language_override) &get_font_language_override else null,
        .get_font_named_instance = if (implemented.get_font_named_instance) &get_font_named_instance else null,
        .get_font_size = if (implemented.get_font_size) &get_font_size else null,
        .get_font_stretch = if (implemented.get_font_stretch) &get_font_stretch else null,
        .get_font_style = if (implemented.get_font_style) &get_font_style else null,
        .get_font_variation_settings = if (implemented.get_font_variation_settings) &get_font_variation_settings else null,
        .get_font_weight = if (implemented.get_font_weight) &get_font_weight else null,
        .get_font_width = if (implemented.get_font_width) &get_font_width else null,
        .get_lineGapOverride = if (implemented.get_lineGapOverride) &get_lineGapOverride else null,
        .get_line_gap_override = if (implemented.get_line_gap_override) &get_line_gap_override else null,
        .get_sizeAdjust = if (implemented.get_sizeAdjust) &get_sizeAdjust else null,
        .get_size_adjust = if (implemented.get_size_adjust) &get_size_adjust else null,
        .get_src = if (implemented.get_src) &get_src else null,
        .get_subscriptPositionOverride = if (implemented.get_subscriptPositionOverride) &get_subscriptPositionOverride else null,
        .get_subscriptSizeOverride = if (implemented.get_subscriptSizeOverride) &get_subscriptSizeOverride else null,
        .get_subscript_position_override = if (implemented.get_subscript_position_override) &get_subscript_position_override else null,
        .get_subscript_size_override = if (implemented.get_subscript_size_override) &get_subscript_size_override else null,
        .get_superscriptPositionOverride = if (implemented.get_superscriptPositionOverride) &get_superscriptPositionOverride else null,
        .get_superscriptSizeOverride = if (implemented.get_superscriptSizeOverride) &get_superscriptSizeOverride else null,
        .get_superscript_position_override = if (implemented.get_superscript_position_override) &get_superscript_position_override else null,
        .get_superscript_size_override = if (implemented.get_superscript_size_override) &get_superscript_size_override else null,
        .get_unicodeRange = if (implemented.get_unicodeRange) &get_unicodeRange else null,
        .get_unicode_range = if (implemented.get_unicode_range) &get_unicode_range else null,

        .set_ascentOverride = if (implemented.set_ascentOverride) &set_ascentOverride else null,
        .set_ascent_override = if (implemented.set_ascent_override) &set_ascent_override else null,
        .set_descentOverride = if (implemented.set_descentOverride) &set_descentOverride else null,
        .set_descent_override = if (implemented.set_descent_override) &set_descent_override else null,
        .set_fontDisplay = if (implemented.set_fontDisplay) &set_fontDisplay else null,
        .set_fontFamily = if (implemented.set_fontFamily) &set_fontFamily else null,
        .set_fontFeatureSettings = if (implemented.set_fontFeatureSettings) &set_fontFeatureSettings else null,
        .set_fontLanguageOverride = if (implemented.set_fontLanguageOverride) &set_fontLanguageOverride else null,
        .set_fontNamedInstance = if (implemented.set_fontNamedInstance) &set_fontNamedInstance else null,
        .set_fontSize = if (implemented.set_fontSize) &set_fontSize else null,
        .set_fontStretch = if (implemented.set_fontStretch) &set_fontStretch else null,
        .set_fontStyle = if (implemented.set_fontStyle) &set_fontStyle else null,
        .set_fontVariationSettings = if (implemented.set_fontVariationSettings) &set_fontVariationSettings else null,
        .set_fontWeight = if (implemented.set_fontWeight) &set_fontWeight else null,
        .set_fontWidth = if (implemented.set_fontWidth) &set_fontWidth else null,
        .set_font_display = if (implemented.set_font_display) &set_font_display else null,
        .set_font_family = if (implemented.set_font_family) &set_font_family else null,
        .set_font_feature_settings = if (implemented.set_font_feature_settings) &set_font_feature_settings else null,
        .set_font_language_override = if (implemented.set_font_language_override) &set_font_language_override else null,
        .set_font_named_instance = if (implemented.set_font_named_instance) &set_font_named_instance else null,
        .set_font_size = if (implemented.set_font_size) &set_font_size else null,
        .set_font_stretch = if (implemented.set_font_stretch) &set_font_stretch else null,
        .set_font_style = if (implemented.set_font_style) &set_font_style else null,
        .set_font_variation_settings = if (implemented.set_font_variation_settings) &set_font_variation_settings else null,
        .set_font_weight = if (implemented.set_font_weight) &set_font_weight else null,
        .set_font_width = if (implemented.set_font_width) &set_font_width else null,
        .set_lineGapOverride = if (implemented.set_lineGapOverride) &set_lineGapOverride else null,
        .set_line_gap_override = if (implemented.set_line_gap_override) &set_line_gap_override else null,
        .set_sizeAdjust = if (implemented.set_sizeAdjust) &set_sizeAdjust else null,
        .set_size_adjust = if (implemented.set_size_adjust) &set_size_adjust else null,
        .set_src = if (implemented.set_src) &set_src else null,
        .set_subscriptPositionOverride = if (implemented.set_subscriptPositionOverride) &set_subscriptPositionOverride else null,
        .set_subscriptSizeOverride = if (implemented.set_subscriptSizeOverride) &set_subscriptSizeOverride else null,
        .set_subscript_position_override = if (implemented.set_subscript_position_override) &set_subscript_position_override else null,
        .set_subscript_size_override = if (implemented.set_subscript_size_override) &set_subscript_size_override else null,
        .set_superscriptPositionOverride = if (implemented.set_superscriptPositionOverride) &set_superscriptPositionOverride else null,
        .set_superscriptSizeOverride = if (implemented.set_superscriptSizeOverride) &set_superscriptSizeOverride else null,
        .set_superscript_position_override = if (implemented.set_superscript_position_override) &set_superscript_position_override else null,
        .set_superscript_size_override = if (implemented.set_superscript_size_override) &set_superscript_size_override else null,
        .set_unicodeRange = if (implemented.set_unicodeRange) &set_unicodeRange else null,
        .set_unicode_range = if (implemented.set_unicode_range) &set_unicode_range else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("CSSFontFaceDescriptors has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(CSSFontFaceDescriptorsImpl, "init") and @hasDecl(CSSFontFaceDescriptorsImpl, "initOwn")) @compileError("CSSFontFaceDescriptorsImpl defines both init and initOwn");
        if (comptime @hasDecl(CSSFontFaceDescriptorsImpl, "init")) return CSSFontFaceDescriptorsImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try Meta.ParentInterface.initChain(allocator, StateType, vtable_ptr, ctx, args);
        if (comptime @hasDecl(CSSFontFaceDescriptorsImpl, "initOwn")) {
            errdefer {
                Meta.ParentInterface.deinitChain(instance);
                runtime.gc.releaseStorage(instance);
            }
            try CSSFontFaceDescriptorsImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(CSSFontFaceDescriptorsImpl, "init")) return false;
        if (comptime @hasDecl(CSSFontFaceDescriptorsImpl, "construction_args")) {
            inline for (CSSFontFaceDescriptorsImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(CSSFontFaceDescriptorsImpl, "deinit") and @hasDecl(CSSFontFaceDescriptorsImpl, "deinitOwn")) @compileError("CSSFontFaceDescriptorsImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(CSSFontFaceDescriptorsImpl, "deinit")) return CSSFontFaceDescriptorsImpl.deinit(instance);
        if (comptime @hasDecl(CSSFontFaceDescriptorsImpl, "deinitOwn")) CSSFontFaceDescriptorsImpl.deinitOwn(instance);
        Meta.ParentInterface.deinitChain(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "CSSFontFaceDescriptors")) {
            if (comptime @hasDecl(impls.CSSFontFaceDescriptors, "installHooks")) impls.CSSFontFaceDescriptors.installHooks();
        }
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn get_src(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_src) @compileError("CSSFontFaceDescriptorsImpl declares no get_src: CSSFontFaceDescriptors.src is not implemented");
        return try CSSFontFaceDescriptorsImpl.get_src(instance);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn set_src(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_src) @compileError("CSSFontFaceDescriptorsImpl declares no set_src: CSSFontFaceDescriptors.src is not implemented");
        try CSSFontFaceDescriptorsImpl.set_src(instance, value);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn get_fontFamily(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_fontFamily) @compileError("CSSFontFaceDescriptorsImpl declares no get_fontFamily: CSSFontFaceDescriptors.fontFamily is not implemented");
        return try CSSFontFaceDescriptorsImpl.get_fontFamily(instance);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn set_fontFamily(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_fontFamily) @compileError("CSSFontFaceDescriptorsImpl declares no set_fontFamily: CSSFontFaceDescriptors.fontFamily is not implemented");
        try CSSFontFaceDescriptorsImpl.set_fontFamily(instance, value);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn get_font_family(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_font_family) @compileError("CSSFontFaceDescriptorsImpl declares no get_font_family: CSSFontFaceDescriptors.font-family is not implemented");
        return try CSSFontFaceDescriptorsImpl.get_font_family(instance);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn set_font_family(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_font_family) @compileError("CSSFontFaceDescriptorsImpl declares no set_font_family: CSSFontFaceDescriptors.font-family is not implemented");
        try CSSFontFaceDescriptorsImpl.set_font_family(instance, value);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn get_fontStyle(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_fontStyle) @compileError("CSSFontFaceDescriptorsImpl declares no get_fontStyle: CSSFontFaceDescriptors.fontStyle is not implemented");
        return try CSSFontFaceDescriptorsImpl.get_fontStyle(instance);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn set_fontStyle(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_fontStyle) @compileError("CSSFontFaceDescriptorsImpl declares no set_fontStyle: CSSFontFaceDescriptors.fontStyle is not implemented");
        try CSSFontFaceDescriptorsImpl.set_fontStyle(instance, value);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn get_font_style(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_font_style) @compileError("CSSFontFaceDescriptorsImpl declares no get_font_style: CSSFontFaceDescriptors.font-style is not implemented");
        return try CSSFontFaceDescriptorsImpl.get_font_style(instance);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn set_font_style(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_font_style) @compileError("CSSFontFaceDescriptorsImpl declares no set_font_style: CSSFontFaceDescriptors.font-style is not implemented");
        try CSSFontFaceDescriptorsImpl.set_font_style(instance, value);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn get_fontWeight(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_fontWeight) @compileError("CSSFontFaceDescriptorsImpl declares no get_fontWeight: CSSFontFaceDescriptors.fontWeight is not implemented");
        return try CSSFontFaceDescriptorsImpl.get_fontWeight(instance);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn set_fontWeight(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_fontWeight) @compileError("CSSFontFaceDescriptorsImpl declares no set_fontWeight: CSSFontFaceDescriptors.fontWeight is not implemented");
        try CSSFontFaceDescriptorsImpl.set_fontWeight(instance, value);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn get_font_weight(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_font_weight) @compileError("CSSFontFaceDescriptorsImpl declares no get_font_weight: CSSFontFaceDescriptors.font-weight is not implemented");
        return try CSSFontFaceDescriptorsImpl.get_font_weight(instance);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn set_font_weight(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_font_weight) @compileError("CSSFontFaceDescriptorsImpl declares no set_font_weight: CSSFontFaceDescriptors.font-weight is not implemented");
        try CSSFontFaceDescriptorsImpl.set_font_weight(instance, value);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn get_fontStretch(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_fontStretch) @compileError("CSSFontFaceDescriptorsImpl declares no get_fontStretch: CSSFontFaceDescriptors.fontStretch is not implemented");
        return try CSSFontFaceDescriptorsImpl.get_fontStretch(instance);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn set_fontStretch(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_fontStretch) @compileError("CSSFontFaceDescriptorsImpl declares no set_fontStretch: CSSFontFaceDescriptors.fontStretch is not implemented");
        try CSSFontFaceDescriptorsImpl.set_fontStretch(instance, value);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn get_font_stretch(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_font_stretch) @compileError("CSSFontFaceDescriptorsImpl declares no get_font_stretch: CSSFontFaceDescriptors.font-stretch is not implemented");
        return try CSSFontFaceDescriptorsImpl.get_font_stretch(instance);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn set_font_stretch(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_font_stretch) @compileError("CSSFontFaceDescriptorsImpl declares no set_font_stretch: CSSFontFaceDescriptors.font-stretch is not implemented");
        try CSSFontFaceDescriptorsImpl.set_font_stretch(instance, value);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn get_fontWidth(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_fontWidth) @compileError("CSSFontFaceDescriptorsImpl declares no get_fontWidth: CSSFontFaceDescriptors.fontWidth is not implemented");
        return try CSSFontFaceDescriptorsImpl.get_fontWidth(instance);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn set_fontWidth(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_fontWidth) @compileError("CSSFontFaceDescriptorsImpl declares no set_fontWidth: CSSFontFaceDescriptors.fontWidth is not implemented");
        try CSSFontFaceDescriptorsImpl.set_fontWidth(instance, value);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn get_font_width(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_font_width) @compileError("CSSFontFaceDescriptorsImpl declares no get_font_width: CSSFontFaceDescriptors.font-width is not implemented");
        return try CSSFontFaceDescriptorsImpl.get_font_width(instance);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn set_font_width(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_font_width) @compileError("CSSFontFaceDescriptorsImpl declares no set_font_width: CSSFontFaceDescriptors.font-width is not implemented");
        try CSSFontFaceDescriptorsImpl.set_font_width(instance, value);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn get_fontSize(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_fontSize) @compileError("CSSFontFaceDescriptorsImpl declares no get_fontSize: CSSFontFaceDescriptors.fontSize is not implemented");
        return try CSSFontFaceDescriptorsImpl.get_fontSize(instance);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn set_fontSize(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_fontSize) @compileError("CSSFontFaceDescriptorsImpl declares no set_fontSize: CSSFontFaceDescriptors.fontSize is not implemented");
        try CSSFontFaceDescriptorsImpl.set_fontSize(instance, value);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn get_font_size(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_font_size) @compileError("CSSFontFaceDescriptorsImpl declares no get_font_size: CSSFontFaceDescriptors.font-size is not implemented");
        return try CSSFontFaceDescriptorsImpl.get_font_size(instance);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn set_font_size(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_font_size) @compileError("CSSFontFaceDescriptorsImpl declares no set_font_size: CSSFontFaceDescriptors.font-size is not implemented");
        try CSSFontFaceDescriptorsImpl.set_font_size(instance, value);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn get_sizeAdjust(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_sizeAdjust) @compileError("CSSFontFaceDescriptorsImpl declares no get_sizeAdjust: CSSFontFaceDescriptors.sizeAdjust is not implemented");
        return try CSSFontFaceDescriptorsImpl.get_sizeAdjust(instance);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn set_sizeAdjust(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_sizeAdjust) @compileError("CSSFontFaceDescriptorsImpl declares no set_sizeAdjust: CSSFontFaceDescriptors.sizeAdjust is not implemented");
        try CSSFontFaceDescriptorsImpl.set_sizeAdjust(instance, value);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn get_size_adjust(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_size_adjust) @compileError("CSSFontFaceDescriptorsImpl declares no get_size_adjust: CSSFontFaceDescriptors.size-adjust is not implemented");
        return try CSSFontFaceDescriptorsImpl.get_size_adjust(instance);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn set_size_adjust(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_size_adjust) @compileError("CSSFontFaceDescriptorsImpl declares no set_size_adjust: CSSFontFaceDescriptors.size-adjust is not implemented");
        try CSSFontFaceDescriptorsImpl.set_size_adjust(instance, value);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn get_unicodeRange(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_unicodeRange) @compileError("CSSFontFaceDescriptorsImpl declares no get_unicodeRange: CSSFontFaceDescriptors.unicodeRange is not implemented");
        return try CSSFontFaceDescriptorsImpl.get_unicodeRange(instance);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn set_unicodeRange(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_unicodeRange) @compileError("CSSFontFaceDescriptorsImpl declares no set_unicodeRange: CSSFontFaceDescriptors.unicodeRange is not implemented");
        try CSSFontFaceDescriptorsImpl.set_unicodeRange(instance, value);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn get_unicode_range(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_unicode_range) @compileError("CSSFontFaceDescriptorsImpl declares no get_unicode_range: CSSFontFaceDescriptors.unicode-range is not implemented");
        return try CSSFontFaceDescriptorsImpl.get_unicode_range(instance);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn set_unicode_range(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_unicode_range) @compileError("CSSFontFaceDescriptorsImpl declares no set_unicode_range: CSSFontFaceDescriptors.unicode-range is not implemented");
        try CSSFontFaceDescriptorsImpl.set_unicode_range(instance, value);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn get_fontFeatureSettings(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_fontFeatureSettings) @compileError("CSSFontFaceDescriptorsImpl declares no get_fontFeatureSettings: CSSFontFaceDescriptors.fontFeatureSettings is not implemented");
        return try CSSFontFaceDescriptorsImpl.get_fontFeatureSettings(instance);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn set_fontFeatureSettings(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_fontFeatureSettings) @compileError("CSSFontFaceDescriptorsImpl declares no set_fontFeatureSettings: CSSFontFaceDescriptors.fontFeatureSettings is not implemented");
        try CSSFontFaceDescriptorsImpl.set_fontFeatureSettings(instance, value);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn get_font_feature_settings(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_font_feature_settings) @compileError("CSSFontFaceDescriptorsImpl declares no get_font_feature_settings: CSSFontFaceDescriptors.font-feature-settings is not implemented");
        return try CSSFontFaceDescriptorsImpl.get_font_feature_settings(instance);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn set_font_feature_settings(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_font_feature_settings) @compileError("CSSFontFaceDescriptorsImpl declares no set_font_feature_settings: CSSFontFaceDescriptors.font-feature-settings is not implemented");
        try CSSFontFaceDescriptorsImpl.set_font_feature_settings(instance, value);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn get_fontVariationSettings(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_fontVariationSettings) @compileError("CSSFontFaceDescriptorsImpl declares no get_fontVariationSettings: CSSFontFaceDescriptors.fontVariationSettings is not implemented");
        return try CSSFontFaceDescriptorsImpl.get_fontVariationSettings(instance);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn set_fontVariationSettings(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_fontVariationSettings) @compileError("CSSFontFaceDescriptorsImpl declares no set_fontVariationSettings: CSSFontFaceDescriptors.fontVariationSettings is not implemented");
        try CSSFontFaceDescriptorsImpl.set_fontVariationSettings(instance, value);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn get_font_variation_settings(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_font_variation_settings) @compileError("CSSFontFaceDescriptorsImpl declares no get_font_variation_settings: CSSFontFaceDescriptors.font-variation-settings is not implemented");
        return try CSSFontFaceDescriptorsImpl.get_font_variation_settings(instance);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn set_font_variation_settings(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_font_variation_settings) @compileError("CSSFontFaceDescriptorsImpl declares no set_font_variation_settings: CSSFontFaceDescriptors.font-variation-settings is not implemented");
        try CSSFontFaceDescriptorsImpl.set_font_variation_settings(instance, value);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn get_fontNamedInstance(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_fontNamedInstance) @compileError("CSSFontFaceDescriptorsImpl declares no get_fontNamedInstance: CSSFontFaceDescriptors.fontNamedInstance is not implemented");
        return try CSSFontFaceDescriptorsImpl.get_fontNamedInstance(instance);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn set_fontNamedInstance(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_fontNamedInstance) @compileError("CSSFontFaceDescriptorsImpl declares no set_fontNamedInstance: CSSFontFaceDescriptors.fontNamedInstance is not implemented");
        try CSSFontFaceDescriptorsImpl.set_fontNamedInstance(instance, value);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn get_font_named_instance(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_font_named_instance) @compileError("CSSFontFaceDescriptorsImpl declares no get_font_named_instance: CSSFontFaceDescriptors.font-named-instance is not implemented");
        return try CSSFontFaceDescriptorsImpl.get_font_named_instance(instance);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn set_font_named_instance(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_font_named_instance) @compileError("CSSFontFaceDescriptorsImpl declares no set_font_named_instance: CSSFontFaceDescriptors.font-named-instance is not implemented");
        try CSSFontFaceDescriptorsImpl.set_font_named_instance(instance, value);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn get_fontDisplay(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_fontDisplay) @compileError("CSSFontFaceDescriptorsImpl declares no get_fontDisplay: CSSFontFaceDescriptors.fontDisplay is not implemented");
        return try CSSFontFaceDescriptorsImpl.get_fontDisplay(instance);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn set_fontDisplay(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_fontDisplay) @compileError("CSSFontFaceDescriptorsImpl declares no set_fontDisplay: CSSFontFaceDescriptors.fontDisplay is not implemented");
        try CSSFontFaceDescriptorsImpl.set_fontDisplay(instance, value);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn get_font_display(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_font_display) @compileError("CSSFontFaceDescriptorsImpl declares no get_font_display: CSSFontFaceDescriptors.font-display is not implemented");
        return try CSSFontFaceDescriptorsImpl.get_font_display(instance);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn set_font_display(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_font_display) @compileError("CSSFontFaceDescriptorsImpl declares no set_font_display: CSSFontFaceDescriptors.font-display is not implemented");
        try CSSFontFaceDescriptorsImpl.set_font_display(instance, value);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn get_fontLanguageOverride(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_fontLanguageOverride) @compileError("CSSFontFaceDescriptorsImpl declares no get_fontLanguageOverride: CSSFontFaceDescriptors.fontLanguageOverride is not implemented");
        return try CSSFontFaceDescriptorsImpl.get_fontLanguageOverride(instance);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn set_fontLanguageOverride(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_fontLanguageOverride) @compileError("CSSFontFaceDescriptorsImpl declares no set_fontLanguageOverride: CSSFontFaceDescriptors.fontLanguageOverride is not implemented");
        try CSSFontFaceDescriptorsImpl.set_fontLanguageOverride(instance, value);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn get_font_language_override(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_font_language_override) @compileError("CSSFontFaceDescriptorsImpl declares no get_font_language_override: CSSFontFaceDescriptors.font-language-override is not implemented");
        return try CSSFontFaceDescriptorsImpl.get_font_language_override(instance);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn set_font_language_override(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_font_language_override) @compileError("CSSFontFaceDescriptorsImpl declares no set_font_language_override: CSSFontFaceDescriptors.font-language-override is not implemented");
        try CSSFontFaceDescriptorsImpl.set_font_language_override(instance, value);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn get_ascentOverride(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_ascentOverride) @compileError("CSSFontFaceDescriptorsImpl declares no get_ascentOverride: CSSFontFaceDescriptors.ascentOverride is not implemented");
        return try CSSFontFaceDescriptorsImpl.get_ascentOverride(instance);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn set_ascentOverride(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_ascentOverride) @compileError("CSSFontFaceDescriptorsImpl declares no set_ascentOverride: CSSFontFaceDescriptors.ascentOverride is not implemented");
        try CSSFontFaceDescriptorsImpl.set_ascentOverride(instance, value);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn get_ascent_override(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_ascent_override) @compileError("CSSFontFaceDescriptorsImpl declares no get_ascent_override: CSSFontFaceDescriptors.ascent-override is not implemented");
        return try CSSFontFaceDescriptorsImpl.get_ascent_override(instance);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn set_ascent_override(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_ascent_override) @compileError("CSSFontFaceDescriptorsImpl declares no set_ascent_override: CSSFontFaceDescriptors.ascent-override is not implemented");
        try CSSFontFaceDescriptorsImpl.set_ascent_override(instance, value);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn get_descentOverride(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_descentOverride) @compileError("CSSFontFaceDescriptorsImpl declares no get_descentOverride: CSSFontFaceDescriptors.descentOverride is not implemented");
        return try CSSFontFaceDescriptorsImpl.get_descentOverride(instance);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn set_descentOverride(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_descentOverride) @compileError("CSSFontFaceDescriptorsImpl declares no set_descentOverride: CSSFontFaceDescriptors.descentOverride is not implemented");
        try CSSFontFaceDescriptorsImpl.set_descentOverride(instance, value);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn get_descent_override(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_descent_override) @compileError("CSSFontFaceDescriptorsImpl declares no get_descent_override: CSSFontFaceDescriptors.descent-override is not implemented");
        return try CSSFontFaceDescriptorsImpl.get_descent_override(instance);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn set_descent_override(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_descent_override) @compileError("CSSFontFaceDescriptorsImpl declares no set_descent_override: CSSFontFaceDescriptors.descent-override is not implemented");
        try CSSFontFaceDescriptorsImpl.set_descent_override(instance, value);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn get_lineGapOverride(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_lineGapOverride) @compileError("CSSFontFaceDescriptorsImpl declares no get_lineGapOverride: CSSFontFaceDescriptors.lineGapOverride is not implemented");
        return try CSSFontFaceDescriptorsImpl.get_lineGapOverride(instance);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn set_lineGapOverride(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_lineGapOverride) @compileError("CSSFontFaceDescriptorsImpl declares no set_lineGapOverride: CSSFontFaceDescriptors.lineGapOverride is not implemented");
        try CSSFontFaceDescriptorsImpl.set_lineGapOverride(instance, value);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn get_line_gap_override(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_line_gap_override) @compileError("CSSFontFaceDescriptorsImpl declares no get_line_gap_override: CSSFontFaceDescriptors.line-gap-override is not implemented");
        return try CSSFontFaceDescriptorsImpl.get_line_gap_override(instance);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn set_line_gap_override(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_line_gap_override) @compileError("CSSFontFaceDescriptorsImpl declares no set_line_gap_override: CSSFontFaceDescriptors.line-gap-override is not implemented");
        try CSSFontFaceDescriptorsImpl.set_line_gap_override(instance, value);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn get_superscriptPositionOverride(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_superscriptPositionOverride) @compileError("CSSFontFaceDescriptorsImpl declares no get_superscriptPositionOverride: CSSFontFaceDescriptors.superscriptPositionOverride is not implemented");
        return try CSSFontFaceDescriptorsImpl.get_superscriptPositionOverride(instance);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn set_superscriptPositionOverride(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_superscriptPositionOverride) @compileError("CSSFontFaceDescriptorsImpl declares no set_superscriptPositionOverride: CSSFontFaceDescriptors.superscriptPositionOverride is not implemented");
        try CSSFontFaceDescriptorsImpl.set_superscriptPositionOverride(instance, value);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn get_superscript_position_override(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_superscript_position_override) @compileError("CSSFontFaceDescriptorsImpl declares no get_superscript_position_override: CSSFontFaceDescriptors.superscript-position-override is not implemented");
        return try CSSFontFaceDescriptorsImpl.get_superscript_position_override(instance);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn set_superscript_position_override(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_superscript_position_override) @compileError("CSSFontFaceDescriptorsImpl declares no set_superscript_position_override: CSSFontFaceDescriptors.superscript-position-override is not implemented");
        try CSSFontFaceDescriptorsImpl.set_superscript_position_override(instance, value);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn get_subscriptPositionOverride(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_subscriptPositionOverride) @compileError("CSSFontFaceDescriptorsImpl declares no get_subscriptPositionOverride: CSSFontFaceDescriptors.subscriptPositionOverride is not implemented");
        return try CSSFontFaceDescriptorsImpl.get_subscriptPositionOverride(instance);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn set_subscriptPositionOverride(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_subscriptPositionOverride) @compileError("CSSFontFaceDescriptorsImpl declares no set_subscriptPositionOverride: CSSFontFaceDescriptors.subscriptPositionOverride is not implemented");
        try CSSFontFaceDescriptorsImpl.set_subscriptPositionOverride(instance, value);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn get_subscript_position_override(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_subscript_position_override) @compileError("CSSFontFaceDescriptorsImpl declares no get_subscript_position_override: CSSFontFaceDescriptors.subscript-position-override is not implemented");
        return try CSSFontFaceDescriptorsImpl.get_subscript_position_override(instance);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn set_subscript_position_override(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_subscript_position_override) @compileError("CSSFontFaceDescriptorsImpl declares no set_subscript_position_override: CSSFontFaceDescriptors.subscript-position-override is not implemented");
        try CSSFontFaceDescriptorsImpl.set_subscript_position_override(instance, value);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn get_superscriptSizeOverride(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_superscriptSizeOverride) @compileError("CSSFontFaceDescriptorsImpl declares no get_superscriptSizeOverride: CSSFontFaceDescriptors.superscriptSizeOverride is not implemented");
        return try CSSFontFaceDescriptorsImpl.get_superscriptSizeOverride(instance);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn set_superscriptSizeOverride(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_superscriptSizeOverride) @compileError("CSSFontFaceDescriptorsImpl declares no set_superscriptSizeOverride: CSSFontFaceDescriptors.superscriptSizeOverride is not implemented");
        try CSSFontFaceDescriptorsImpl.set_superscriptSizeOverride(instance, value);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn get_superscript_size_override(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_superscript_size_override) @compileError("CSSFontFaceDescriptorsImpl declares no get_superscript_size_override: CSSFontFaceDescriptors.superscript-size-override is not implemented");
        return try CSSFontFaceDescriptorsImpl.get_superscript_size_override(instance);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn set_superscript_size_override(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_superscript_size_override) @compileError("CSSFontFaceDescriptorsImpl declares no set_superscript_size_override: CSSFontFaceDescriptors.superscript-size-override is not implemented");
        try CSSFontFaceDescriptorsImpl.set_superscript_size_override(instance, value);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn get_subscriptSizeOverride(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_subscriptSizeOverride) @compileError("CSSFontFaceDescriptorsImpl declares no get_subscriptSizeOverride: CSSFontFaceDescriptors.subscriptSizeOverride is not implemented");
        return try CSSFontFaceDescriptorsImpl.get_subscriptSizeOverride(instance);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn set_subscriptSizeOverride(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_subscriptSizeOverride) @compileError("CSSFontFaceDescriptorsImpl declares no set_subscriptSizeOverride: CSSFontFaceDescriptors.subscriptSizeOverride is not implemented");
        try CSSFontFaceDescriptorsImpl.set_subscriptSizeOverride(instance, value);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn get_subscript_size_override(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_subscript_size_override) @compileError("CSSFontFaceDescriptorsImpl declares no get_subscript_size_override: CSSFontFaceDescriptors.subscript-size-override is not implemented");
        return try CSSFontFaceDescriptorsImpl.get_subscript_size_override(instance);
    }

    /// Extended attributes: [LegacyNullToEmptyString]
    pub fn set_subscript_size_override(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_subscript_size_override) @compileError("CSSFontFaceDescriptorsImpl declares no set_subscript_size_override: CSSFontFaceDescriptors.subscript-size-override is not implemented");
        try CSSFontFaceDescriptorsImpl.set_subscript_size_override(instance, value);
    }

    /// WebIDL [LegacyNullToEmptyString]: the values null converts to "" for
    /// (bit i = argument i; an attribute setter's value is bit 0).
    pub const legacy_null_to_empty = .{
        .{ "set_src", 0b1 },
        .{ "set_fontFamily", 0b1 },
        .{ "set_font_family", 0b1 },
        .{ "set_fontStyle", 0b1 },
        .{ "set_font_style", 0b1 },
        .{ "set_fontWeight", 0b1 },
        .{ "set_font_weight", 0b1 },
        .{ "set_fontStretch", 0b1 },
        .{ "set_font_stretch", 0b1 },
        .{ "set_fontWidth", 0b1 },
        .{ "set_font_width", 0b1 },
        .{ "set_fontSize", 0b1 },
        .{ "set_font_size", 0b1 },
        .{ "set_sizeAdjust", 0b1 },
        .{ "set_size_adjust", 0b1 },
        .{ "set_unicodeRange", 0b1 },
        .{ "set_unicode_range", 0b1 },
        .{ "set_fontFeatureSettings", 0b1 },
        .{ "set_font_feature_settings", 0b1 },
        .{ "set_fontVariationSettings", 0b1 },
        .{ "set_font_variation_settings", 0b1 },
        .{ "set_fontNamedInstance", 0b1 },
        .{ "set_font_named_instance", 0b1 },
        .{ "set_fontDisplay", 0b1 },
        .{ "set_font_display", 0b1 },
        .{ "set_fontLanguageOverride", 0b1 },
        .{ "set_font_language_override", 0b1 },
        .{ "set_ascentOverride", 0b1 },
        .{ "set_ascent_override", 0b1 },
        .{ "set_descentOverride", 0b1 },
        .{ "set_descent_override", 0b1 },
        .{ "set_lineGapOverride", 0b1 },
        .{ "set_line_gap_override", 0b1 },
        .{ "set_superscriptPositionOverride", 0b1 },
        .{ "set_superscript_position_override", 0b1 },
        .{ "set_subscriptPositionOverride", 0b1 },
        .{ "set_subscript_position_override", 0b1 },
        .{ "set_superscriptSizeOverride", 0b1 },
        .{ "set_superscript_size_override", 0b1 },
        .{ "set_subscriptSizeOverride", 0b1 },
        .{ "set_subscript_size_override", 0b1 },
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_src = @hasDecl(CSSFontFaceDescriptorsImpl, "get_src"),
        .set_src = @hasDecl(CSSFontFaceDescriptorsImpl, "set_src"),
        .get_fontFamily = @hasDecl(CSSFontFaceDescriptorsImpl, "get_fontFamily"),
        .set_fontFamily = @hasDecl(CSSFontFaceDescriptorsImpl, "set_fontFamily"),
        .get_font_family = @hasDecl(CSSFontFaceDescriptorsImpl, "get_font_family"),
        .set_font_family = @hasDecl(CSSFontFaceDescriptorsImpl, "set_font_family"),
        .get_fontStyle = @hasDecl(CSSFontFaceDescriptorsImpl, "get_fontStyle"),
        .set_fontStyle = @hasDecl(CSSFontFaceDescriptorsImpl, "set_fontStyle"),
        .get_font_style = @hasDecl(CSSFontFaceDescriptorsImpl, "get_font_style"),
        .set_font_style = @hasDecl(CSSFontFaceDescriptorsImpl, "set_font_style"),
        .get_fontWeight = @hasDecl(CSSFontFaceDescriptorsImpl, "get_fontWeight"),
        .set_fontWeight = @hasDecl(CSSFontFaceDescriptorsImpl, "set_fontWeight"),
        .get_font_weight = @hasDecl(CSSFontFaceDescriptorsImpl, "get_font_weight"),
        .set_font_weight = @hasDecl(CSSFontFaceDescriptorsImpl, "set_font_weight"),
        .get_fontStretch = @hasDecl(CSSFontFaceDescriptorsImpl, "get_fontStretch"),
        .set_fontStretch = @hasDecl(CSSFontFaceDescriptorsImpl, "set_fontStretch"),
        .get_font_stretch = @hasDecl(CSSFontFaceDescriptorsImpl, "get_font_stretch"),
        .set_font_stretch = @hasDecl(CSSFontFaceDescriptorsImpl, "set_font_stretch"),
        .get_fontWidth = @hasDecl(CSSFontFaceDescriptorsImpl, "get_fontWidth"),
        .set_fontWidth = @hasDecl(CSSFontFaceDescriptorsImpl, "set_fontWidth"),
        .get_font_width = @hasDecl(CSSFontFaceDescriptorsImpl, "get_font_width"),
        .set_font_width = @hasDecl(CSSFontFaceDescriptorsImpl, "set_font_width"),
        .get_fontSize = @hasDecl(CSSFontFaceDescriptorsImpl, "get_fontSize"),
        .set_fontSize = @hasDecl(CSSFontFaceDescriptorsImpl, "set_fontSize"),
        .get_font_size = @hasDecl(CSSFontFaceDescriptorsImpl, "get_font_size"),
        .set_font_size = @hasDecl(CSSFontFaceDescriptorsImpl, "set_font_size"),
        .get_sizeAdjust = @hasDecl(CSSFontFaceDescriptorsImpl, "get_sizeAdjust"),
        .set_sizeAdjust = @hasDecl(CSSFontFaceDescriptorsImpl, "set_sizeAdjust"),
        .get_size_adjust = @hasDecl(CSSFontFaceDescriptorsImpl, "get_size_adjust"),
        .set_size_adjust = @hasDecl(CSSFontFaceDescriptorsImpl, "set_size_adjust"),
        .get_unicodeRange = @hasDecl(CSSFontFaceDescriptorsImpl, "get_unicodeRange"),
        .set_unicodeRange = @hasDecl(CSSFontFaceDescriptorsImpl, "set_unicodeRange"),
        .get_unicode_range = @hasDecl(CSSFontFaceDescriptorsImpl, "get_unicode_range"),
        .set_unicode_range = @hasDecl(CSSFontFaceDescriptorsImpl, "set_unicode_range"),
        .get_fontFeatureSettings = @hasDecl(CSSFontFaceDescriptorsImpl, "get_fontFeatureSettings"),
        .set_fontFeatureSettings = @hasDecl(CSSFontFaceDescriptorsImpl, "set_fontFeatureSettings"),
        .get_font_feature_settings = @hasDecl(CSSFontFaceDescriptorsImpl, "get_font_feature_settings"),
        .set_font_feature_settings = @hasDecl(CSSFontFaceDescriptorsImpl, "set_font_feature_settings"),
        .get_fontVariationSettings = @hasDecl(CSSFontFaceDescriptorsImpl, "get_fontVariationSettings"),
        .set_fontVariationSettings = @hasDecl(CSSFontFaceDescriptorsImpl, "set_fontVariationSettings"),
        .get_font_variation_settings = @hasDecl(CSSFontFaceDescriptorsImpl, "get_font_variation_settings"),
        .set_font_variation_settings = @hasDecl(CSSFontFaceDescriptorsImpl, "set_font_variation_settings"),
        .get_fontNamedInstance = @hasDecl(CSSFontFaceDescriptorsImpl, "get_fontNamedInstance"),
        .set_fontNamedInstance = @hasDecl(CSSFontFaceDescriptorsImpl, "set_fontNamedInstance"),
        .get_font_named_instance = @hasDecl(CSSFontFaceDescriptorsImpl, "get_font_named_instance"),
        .set_font_named_instance = @hasDecl(CSSFontFaceDescriptorsImpl, "set_font_named_instance"),
        .get_fontDisplay = @hasDecl(CSSFontFaceDescriptorsImpl, "get_fontDisplay"),
        .set_fontDisplay = @hasDecl(CSSFontFaceDescriptorsImpl, "set_fontDisplay"),
        .get_font_display = @hasDecl(CSSFontFaceDescriptorsImpl, "get_font_display"),
        .set_font_display = @hasDecl(CSSFontFaceDescriptorsImpl, "set_font_display"),
        .get_fontLanguageOverride = @hasDecl(CSSFontFaceDescriptorsImpl, "get_fontLanguageOverride"),
        .set_fontLanguageOverride = @hasDecl(CSSFontFaceDescriptorsImpl, "set_fontLanguageOverride"),
        .get_font_language_override = @hasDecl(CSSFontFaceDescriptorsImpl, "get_font_language_override"),
        .set_font_language_override = @hasDecl(CSSFontFaceDescriptorsImpl, "set_font_language_override"),
        .get_ascentOverride = @hasDecl(CSSFontFaceDescriptorsImpl, "get_ascentOverride"),
        .set_ascentOverride = @hasDecl(CSSFontFaceDescriptorsImpl, "set_ascentOverride"),
        .get_ascent_override = @hasDecl(CSSFontFaceDescriptorsImpl, "get_ascent_override"),
        .set_ascent_override = @hasDecl(CSSFontFaceDescriptorsImpl, "set_ascent_override"),
        .get_descentOverride = @hasDecl(CSSFontFaceDescriptorsImpl, "get_descentOverride"),
        .set_descentOverride = @hasDecl(CSSFontFaceDescriptorsImpl, "set_descentOverride"),
        .get_descent_override = @hasDecl(CSSFontFaceDescriptorsImpl, "get_descent_override"),
        .set_descent_override = @hasDecl(CSSFontFaceDescriptorsImpl, "set_descent_override"),
        .get_lineGapOverride = @hasDecl(CSSFontFaceDescriptorsImpl, "get_lineGapOverride"),
        .set_lineGapOverride = @hasDecl(CSSFontFaceDescriptorsImpl, "set_lineGapOverride"),
        .get_line_gap_override = @hasDecl(CSSFontFaceDescriptorsImpl, "get_line_gap_override"),
        .set_line_gap_override = @hasDecl(CSSFontFaceDescriptorsImpl, "set_line_gap_override"),
        .get_superscriptPositionOverride = @hasDecl(CSSFontFaceDescriptorsImpl, "get_superscriptPositionOverride"),
        .set_superscriptPositionOverride = @hasDecl(CSSFontFaceDescriptorsImpl, "set_superscriptPositionOverride"),
        .get_superscript_position_override = @hasDecl(CSSFontFaceDescriptorsImpl, "get_superscript_position_override"),
        .set_superscript_position_override = @hasDecl(CSSFontFaceDescriptorsImpl, "set_superscript_position_override"),
        .get_subscriptPositionOverride = @hasDecl(CSSFontFaceDescriptorsImpl, "get_subscriptPositionOverride"),
        .set_subscriptPositionOverride = @hasDecl(CSSFontFaceDescriptorsImpl, "set_subscriptPositionOverride"),
        .get_subscript_position_override = @hasDecl(CSSFontFaceDescriptorsImpl, "get_subscript_position_override"),
        .set_subscript_position_override = @hasDecl(CSSFontFaceDescriptorsImpl, "set_subscript_position_override"),
        .get_superscriptSizeOverride = @hasDecl(CSSFontFaceDescriptorsImpl, "get_superscriptSizeOverride"),
        .set_superscriptSizeOverride = @hasDecl(CSSFontFaceDescriptorsImpl, "set_superscriptSizeOverride"),
        .get_superscript_size_override = @hasDecl(CSSFontFaceDescriptorsImpl, "get_superscript_size_override"),
        .set_superscript_size_override = @hasDecl(CSSFontFaceDescriptorsImpl, "set_superscript_size_override"),
        .get_subscriptSizeOverride = @hasDecl(CSSFontFaceDescriptorsImpl, "get_subscriptSizeOverride"),
        .set_subscriptSizeOverride = @hasDecl(CSSFontFaceDescriptorsImpl, "set_subscriptSizeOverride"),
        .get_subscript_size_override = @hasDecl(CSSFontFaceDescriptorsImpl, "get_subscript_size_override"),
        .set_subscript_size_override = @hasDecl(CSSFontFaceDescriptorsImpl, "set_subscript_size_override"),
    };

    pub const call_item = CSSStyleDeclaration.call_item;

    pub const get_length = CSSStyleDeclaration.get_length;
};
