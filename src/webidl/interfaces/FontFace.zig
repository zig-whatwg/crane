//! Generated from: css-font-loading.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const FontFaceImpl = @import("impls").FontFace;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const FontFaceLoadStatus = @import("enums").FontFaceLoadStatus;
const CSSOMString = @import("typedefs").CSSOMString;
const FontFaceVariations = @import("interfaces").FontFaceVariations;
const CSSOMStringOrBufferSource = @import("typedefs").CSSOMStringOrBufferSource;
const FontFacePalettes = @import("interfaces").FontFacePalettes;
const FontFaceDescriptors = @import("dictionaries").FontFaceDescriptors;
const FontFaceFeatures = @import("interfaces").FontFaceFeatures;

pub const FontFace = struct {
    pub const Meta = struct {
        pub const name = "FontFace";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "Exposed", .value = .{ .identifier_list = &.{ "Window", "Worker" } } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{
            .Window = true,
            .Worker = true,
        };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("FontFace", implemented, .{
            .{ "family", "get_family", "set_family" },
            .{ "style", "get_style", "set_style" },
            .{ "weight", "get_weight", "set_weight" },
            .{ "stretch", "get_stretch", "set_stretch" },
            .{ "unicodeRange", "get_unicodeRange", "set_unicodeRange" },
            .{ "featureSettings", "get_featureSettings", "set_featureSettings" },
            .{ "variationSettings", "get_variationSettings", "set_variationSettings" },
            .{ "display", "get_display", "set_display" },
            .{ "ascentOverride", "get_ascentOverride", "set_ascentOverride" },
            .{ "descentOverride", "get_descentOverride", "set_descentOverride" },
            .{ "lineGapOverride", "get_lineGapOverride", "set_lineGapOverride" },
            .{ "status", "get_status", null },
            .{ "loaded", "get_loaded", null },
            .{ "features", "get_features", null },
            .{ "variations", "get_variations", null },
            .{ "palettes", "get_palettes", null },
            .{ "width", "get_width", "set_width" },
        });

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "load", "call_load", 0 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "load",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("FontFace", implemented, .{
            .{ "family", "get_family", "set_family" },
            .{ "style", "get_style", "set_style" },
            .{ "weight", "get_weight", "set_weight" },
            .{ "stretch", "get_stretch", "set_stretch" },
            .{ "unicodeRange", "get_unicodeRange", "set_unicodeRange" },
            .{ "featureSettings", "get_featureSettings", "set_featureSettings" },
            .{ "variationSettings", "get_variationSettings", "set_variationSettings" },
            .{ "display", "get_display", "set_display" },
            .{ "ascentOverride", "get_ascentOverride", "set_ascentOverride" },
            .{ "descentOverride", "get_descentOverride", "set_descentOverride" },
            .{ "lineGapOverride", "get_lineGapOverride", "set_lineGapOverride" },
            .{ "status", "get_status", null },
            .{ "loaded", "get_loaded", null },
            .{ "features", "get_features", null },
            .{ "variations", "get_variations", null },
            .{ "palettes", "get_palettes", null },
            .{ "width", "get_width", "set_width" },
        });

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("FontFace", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*FontFaceImpl.InternalState = null,
        },
    );

    const delegates = .{
        .get_ascentOverride = if (implemented.get_ascentOverride) &get_ascentOverride else null,
        .get_descentOverride = if (implemented.get_descentOverride) &get_descentOverride else null,
        .get_display = if (implemented.get_display) &get_display else null,
        .get_family = if (implemented.get_family) &get_family else null,
        .get_featureSettings = if (implemented.get_featureSettings) &get_featureSettings else null,
        .get_features = if (implemented.get_features) &get_features else null,
        .get_lineGapOverride = if (implemented.get_lineGapOverride) &get_lineGapOverride else null,
        .get_loaded = if (implemented.get_loaded) &get_loaded else null,
        .get_palettes = if (implemented.get_palettes) &get_palettes else null,
        .get_status = if (implemented.get_status) &get_status else null,
        .get_stretch = if (implemented.get_stretch) &get_stretch else null,
        .get_style = if (implemented.get_style) &get_style else null,
        .get_unicodeRange = if (implemented.get_unicodeRange) &get_unicodeRange else null,
        .get_variationSettings = if (implemented.get_variationSettings) &get_variationSettings else null,
        .get_variations = if (implemented.get_variations) &get_variations else null,
        .get_weight = if (implemented.get_weight) &get_weight else null,
        .get_width = if (implemented.get_width) &get_width else null,

        .set_ascentOverride = if (implemented.set_ascentOverride) &set_ascentOverride else null,
        .set_descentOverride = if (implemented.set_descentOverride) &set_descentOverride else null,
        .set_display = if (implemented.set_display) &set_display else null,
        .set_family = if (implemented.set_family) &set_family else null,
        .set_featureSettings = if (implemented.set_featureSettings) &set_featureSettings else null,
        .set_lineGapOverride = if (implemented.set_lineGapOverride) &set_lineGapOverride else null,
        .set_stretch = if (implemented.set_stretch) &set_stretch else null,
        .set_style = if (implemented.set_style) &set_style else null,
        .set_unicodeRange = if (implemented.set_unicodeRange) &set_unicodeRange else null,
        .set_variationSettings = if (implemented.set_variationSettings) &set_variationSettings else null,
        .set_weight = if (implemented.set_weight) &set_weight else null,
        .set_width = if (implemented.set_width) &set_width else null,

        .call_load = if (implemented.call_load) &call_load else null,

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
            if (comptime !takesConstructionArg(field_name)) @compileError("FontFace has no construction argument '" ++ field_name ++ "'");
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
        if (comptime @hasDecl(FontFaceImpl, "init") and @hasDecl(FontFaceImpl, "initOwn")) @compileError("FontFaceImpl defines both init and initOwn");
        if (comptime @hasDecl(FontFaceImpl, "init")) return FontFaceImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(FontFaceImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try FontFaceImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(FontFaceImpl, "init")) return false;
        if (comptime @hasDecl(FontFaceImpl, "construction_args")) {
            inline for (FontFaceImpl.construction_args) |arg| {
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
        if (comptime @hasDecl(FontFaceImpl, "deinit") and @hasDecl(FontFaceImpl, "deinitOwn")) @compileError("FontFaceImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(FontFaceImpl, "deinit")) return FontFaceImpl.deinit(instance);
        if (comptime @hasDecl(FontFaceImpl, "deinitOwn")) FontFaceImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "FontFace")) {
            if (comptime @hasDecl(impls.FontFace, "installHooks")) impls.FontFace.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 2;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, family: CSSOMString, source: CSSOMStringOrBufferSource, descriptors: webidl.Opt(FontFaceDescriptors)) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("FontFaceImpl declares no call_constructor: FontFace's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(FontFaceImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try FontFaceImpl.call_constructor(instance, family, source, descriptors);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try FontFaceImpl.call_constructor(ctx, family, source, descriptors);
        }
    }

    pub fn get_family(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_family) @compileError("FontFaceImpl declares no get_family: FontFace.family is not implemented");
        return try FontFaceImpl.get_family(instance);
    }

    pub fn set_family(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_family) @compileError("FontFaceImpl declares no set_family: FontFace.family is not implemented");
        try FontFaceImpl.set_family(instance, value);
    }

    pub fn get_style(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_style) @compileError("FontFaceImpl declares no get_style: FontFace.style is not implemented");
        return try FontFaceImpl.get_style(instance);
    }

    pub fn set_style(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_style) @compileError("FontFaceImpl declares no set_style: FontFace.style is not implemented");
        try FontFaceImpl.set_style(instance, value);
    }

    pub fn get_weight(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_weight) @compileError("FontFaceImpl declares no get_weight: FontFace.weight is not implemented");
        return try FontFaceImpl.get_weight(instance);
    }

    pub fn set_weight(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_weight) @compileError("FontFaceImpl declares no set_weight: FontFace.weight is not implemented");
        try FontFaceImpl.set_weight(instance, value);
    }

    pub fn get_stretch(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_stretch) @compileError("FontFaceImpl declares no get_stretch: FontFace.stretch is not implemented");
        return try FontFaceImpl.get_stretch(instance);
    }

    pub fn set_stretch(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_stretch) @compileError("FontFaceImpl declares no set_stretch: FontFace.stretch is not implemented");
        try FontFaceImpl.set_stretch(instance, value);
    }

    pub fn get_unicodeRange(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_unicodeRange) @compileError("FontFaceImpl declares no get_unicodeRange: FontFace.unicodeRange is not implemented");
        return try FontFaceImpl.get_unicodeRange(instance);
    }

    pub fn set_unicodeRange(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_unicodeRange) @compileError("FontFaceImpl declares no set_unicodeRange: FontFace.unicodeRange is not implemented");
        try FontFaceImpl.set_unicodeRange(instance, value);
    }

    pub fn get_featureSettings(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_featureSettings) @compileError("FontFaceImpl declares no get_featureSettings: FontFace.featureSettings is not implemented");
        return try FontFaceImpl.get_featureSettings(instance);
    }

    pub fn set_featureSettings(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_featureSettings) @compileError("FontFaceImpl declares no set_featureSettings: FontFace.featureSettings is not implemented");
        try FontFaceImpl.set_featureSettings(instance, value);
    }

    pub fn get_variationSettings(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_variationSettings) @compileError("FontFaceImpl declares no get_variationSettings: FontFace.variationSettings is not implemented");
        return try FontFaceImpl.get_variationSettings(instance);
    }

    pub fn set_variationSettings(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_variationSettings) @compileError("FontFaceImpl declares no set_variationSettings: FontFace.variationSettings is not implemented");
        try FontFaceImpl.set_variationSettings(instance, value);
    }

    pub fn get_display(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_display) @compileError("FontFaceImpl declares no get_display: FontFace.display is not implemented");
        return try FontFaceImpl.get_display(instance);
    }

    pub fn set_display(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_display) @compileError("FontFaceImpl declares no set_display: FontFace.display is not implemented");
        try FontFaceImpl.set_display(instance, value);
    }

    pub fn get_ascentOverride(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_ascentOverride) @compileError("FontFaceImpl declares no get_ascentOverride: FontFace.ascentOverride is not implemented");
        return try FontFaceImpl.get_ascentOverride(instance);
    }

    pub fn set_ascentOverride(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_ascentOverride) @compileError("FontFaceImpl declares no set_ascentOverride: FontFace.ascentOverride is not implemented");
        try FontFaceImpl.set_ascentOverride(instance, value);
    }

    pub fn get_descentOverride(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_descentOverride) @compileError("FontFaceImpl declares no get_descentOverride: FontFace.descentOverride is not implemented");
        return try FontFaceImpl.get_descentOverride(instance);
    }

    pub fn set_descentOverride(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_descentOverride) @compileError("FontFaceImpl declares no set_descentOverride: FontFace.descentOverride is not implemented");
        try FontFaceImpl.set_descentOverride(instance, value);
    }

    pub fn get_lineGapOverride(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_lineGapOverride) @compileError("FontFaceImpl declares no get_lineGapOverride: FontFace.lineGapOverride is not implemented");
        return try FontFaceImpl.get_lineGapOverride(instance);
    }

    pub fn set_lineGapOverride(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_lineGapOverride) @compileError("FontFaceImpl declares no set_lineGapOverride: FontFace.lineGapOverride is not implemented");
        try FontFaceImpl.set_lineGapOverride(instance, value);
    }

    pub fn get_status(instance: *runtime.Instance) anyerror!FontFaceLoadStatus {
        if (comptime !implemented.get_status) @compileError("FontFaceImpl declares no get_status: FontFace.status is not implemented");
        return try FontFaceImpl.get_status(instance);
    }

    pub fn get_loaded(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.get_loaded) @compileError("FontFaceImpl declares no get_loaded: FontFace.loaded is not implemented");
        return try FontFaceImpl.get_loaded(instance);
    }

    pub fn get_features(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_features) @compileError("FontFaceImpl declares no get_features: FontFace.features is not implemented");
        return try FontFaceImpl.get_features(instance);
    }

    pub fn get_variations(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_variations) @compileError("FontFaceImpl declares no get_variations: FontFace.variations is not implemented");
        return try FontFaceImpl.get_variations(instance);
    }

    pub fn get_palettes(instance: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime !implemented.get_palettes) @compileError("FontFaceImpl declares no get_palettes: FontFace.palettes is not implemented");
        return try FontFaceImpl.get_palettes(instance);
    }

    pub fn get_width(instance: *runtime.Instance) anyerror!CSSOMString {
        if (comptime !implemented.get_width) @compileError("FontFaceImpl declares no get_width: FontFace.width is not implemented");
        return try FontFaceImpl.get_width(instance);
    }

    pub fn set_width(instance: *runtime.Instance, value: CSSOMString) anyerror!void {
        if (comptime !implemented.set_width) @compileError("FontFaceImpl declares no set_width: FontFace.width is not implemented");
        try FontFaceImpl.set_width(instance, value);
    }

    pub fn call_load(instance: *runtime.Instance) anyerror!runtime.JSValue {
        if (comptime !implemented.call_load) @compileError("FontFaceImpl declares no call_load: FontFace.load is not implemented");
        return try FontFaceImpl.call_load(instance);
    }

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    /// So does a promise-typed attribute's getter.
    pub const promise_returning = .{
        "get_loaded",
        "call_load",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .get_family = @hasDecl(FontFaceImpl, "get_family"),
        .set_family = @hasDecl(FontFaceImpl, "set_family"),
        .get_style = @hasDecl(FontFaceImpl, "get_style"),
        .set_style = @hasDecl(FontFaceImpl, "set_style"),
        .get_weight = @hasDecl(FontFaceImpl, "get_weight"),
        .set_weight = @hasDecl(FontFaceImpl, "set_weight"),
        .get_stretch = @hasDecl(FontFaceImpl, "get_stretch"),
        .set_stretch = @hasDecl(FontFaceImpl, "set_stretch"),
        .get_unicodeRange = @hasDecl(FontFaceImpl, "get_unicodeRange"),
        .set_unicodeRange = @hasDecl(FontFaceImpl, "set_unicodeRange"),
        .get_featureSettings = @hasDecl(FontFaceImpl, "get_featureSettings"),
        .set_featureSettings = @hasDecl(FontFaceImpl, "set_featureSettings"),
        .get_variationSettings = @hasDecl(FontFaceImpl, "get_variationSettings"),
        .set_variationSettings = @hasDecl(FontFaceImpl, "set_variationSettings"),
        .get_display = @hasDecl(FontFaceImpl, "get_display"),
        .set_display = @hasDecl(FontFaceImpl, "set_display"),
        .get_ascentOverride = @hasDecl(FontFaceImpl, "get_ascentOverride"),
        .set_ascentOverride = @hasDecl(FontFaceImpl, "set_ascentOverride"),
        .get_descentOverride = @hasDecl(FontFaceImpl, "get_descentOverride"),
        .set_descentOverride = @hasDecl(FontFaceImpl, "set_descentOverride"),
        .get_lineGapOverride = @hasDecl(FontFaceImpl, "get_lineGapOverride"),
        .set_lineGapOverride = @hasDecl(FontFaceImpl, "set_lineGapOverride"),
        .get_status = @hasDecl(FontFaceImpl, "get_status"),
        .get_loaded = @hasDecl(FontFaceImpl, "get_loaded"),
        .get_features = false, // FontFaceImpl.get_features is a NotImplemented stub
        .get_variations = false, // FontFaceImpl.get_variations is a NotImplemented stub
        .get_palettes = false, // FontFaceImpl.get_palettes is a NotImplemented stub
        .get_width = @hasDecl(FontFaceImpl, "get_width"),
        .set_width = @hasDecl(FontFaceImpl, "set_width"),
        .call_load = @hasDecl(FontFaceImpl, "call_load"),
        .call_constructor = @hasDecl(FontFaceImpl, "call_constructor"),
    };
};
