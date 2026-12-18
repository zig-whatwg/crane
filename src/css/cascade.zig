//! The cascade (CSS Cascade 5 sections 6-7) and the computed-value step
//! (section 4.4): from the declarations that apply to an element - each with
//! its origin, layer, specificity and position - and its parent's computed
//! style, the element's ComputedStyle.
//!
//! Priority is one u128, most significant first, in Blink's encoding
//! (core/css/resolver/cascade_priority.h): origin and importance (important
//! inverting the origins), tree context (important inverting it), the
//! element-attached flag, layer order (important inverting it), specificity,
//! scope proximity (CSS Cascade 6 3.1) and order of appearance. A longhand's cascaded value is the candidate
//! with the highest priority; `revert` and `revert-layer` discard candidates
//! and pick again (section 7.3).
//!
//! Logical longhands (CSS Logical 1) are mapped onto physical ones by the
//! element's writing-mode and direction, which cascade first - Blink's
//! "high priority" properties - so a logical and a physical declaration of
//! one side compete in one cascade.
//!
//! Computed values follow each property's "Computed value" line; the
//! adjustments between properties are CSS 2.1 9.7 (position, float and
//! display), CSS Display 4 2.7/2.8 (blockification) and CSS Overflow 3
//! (visible/clip fix-up). A border width keeps its length whatever the
//! border style (Backgrounds 3 3.3); only its resolved value is zero for a
//! side not drawn (ComputedStyle.serializeResolved).
//!
//! `revert-rule` (Cascade 5 7.3.6) rolls back to the cascade as if the
//! current style rule were not present (Chrome and Safari ship it). Stated:
//! there is no user origin (Crane has no user style sheets).
//!
//! The animation and transition origins (Cascade 5 6.2) carry the values
//! Web Animations composites (src/dom/animations/effect_stack.zig): the
//! animation origin sits above every normal declaration and below every
//! important one (6.3), the transition origin above everything. Their
//! declarations are never important.
//!
//! Spec: https://drafts.csswg.org/css-cascade-5/#cascading
//! Spec: https://drafts.csswg.org/css-cascade-5/#defaulting

const std = @import("std");
const builtin = @import("builtin");
const invariant = @import("invariant");
const Allocator = std.mem.Allocator;
const properties = @import("properties.zig");
const values = @import("style_values.zig");
const declarations_mod = @import("declarations.zig");
const computed_mod = @import("computed_style.zig");
const color_scheme_mod = @import("color_scheme.zig");
const custom_mod = @import("custom_properties.zig");
const registered_mod = @import("registered_properties.zig");
const substitution = @import("substitution.zig");
const custom_store_cache = @import("custom_store_cache.zig");

const Longhand = properties.Longhand;
const Value = values.Value;
const Keyword = values.Keyword;
const Length = values.Length;
const Display = values.Display;
const Declaration = declarations_mod.Declaration;
const DeclarationBlock = declarations_mod.DeclarationBlock;
pub const ComputedStyle = computed_mod.ComputedStyle;

/// Cascade 5 section 6.2, with HTML's author presentational hint origin
/// (section 6.5). Declared in ascending precedence of normal declarations.
pub const Origin = enum(u4) {
    user_agent = 1,
    user = 2,
    presentational_hint = 3,
    author = 4,
    /// H-R3-CASCADE-ORIGIN. Cascade 5 6.2 "Animation Origin": the composited values of animations
    /// (Web Animations 1 5.4.5).
    animation = 5,
    /// Cascade 5 6.2 "Transition Origin": above every other declaration,
    /// important ones included (CSS Transitions 1). Web Animations also
    /// computes keyframe values here, so no !important hides them (5.3.2).
    transition = 6,

    /// "For the purpose of the revert keyword (but not for the revert-layer
    /// keyword) [presentational hints are] considered part of the author
    /// origin." The animation origin is too (7.3.3: revert "in the
    /// animation origin" rolls back as the author origin's would), and so is
    /// the transition origin, whose only revert is a keyframe's.
    fn revertClass(self: Origin) u4 {
        return switch (self) {
            .presentational_hint, .author, .animation, .transition => 4,
            else => @backingInt(self),
        };
    }
};

/// The implicit final layer of unlayered declarations.
pub const unlayered: u16 = std.math.maxInt(u16);

/// Source.scope_proximity of a declaration with no scoping root.
pub const no_scope: u16 = std.math.maxInt(u16);

/// Plain identity for the tree scope where a value was declared. Zero is
/// the document scope; this never holds a DOM object or a borrowed pointer.
pub const TreeScopeRef = struct {
    serial: u64 = 0,
};

/// The declaration metadata a computed value may need. Copy this out of
/// candidates; their Source pointers are borrowed only during cascade().
pub const ValueSource = struct {
    tree_scope: TreeScopeRef = .{},
    tree_count_allowed: bool = true,
};

/// Where a block of declarations enters the cascade.
pub const Source = struct {
    origin: Origin,
    /// The layer's position in its origin's layer order; `unlayered` for
    /// declarations in no layer.
    layer: u16 = unlayered,
    /// The style rule's selector's specificity (Selectors 4 17: a, b, c).
    specificity: Specificity = .{},
    /// Order of appearance (section 6.1): later is greater.
    order: u32 = 0,
    /// Cascade 6 3.1 "Scope Proximity": the generational hops between a
    /// scoped style rule's scoping root and its subject - fewer wins, after
    /// specificity and before order of appearance. A declaration with no
    /// scoping root has "infinite proximity hops": the maximum.
    scope_proximity: u16 = no_scope,
    /// A style attribute's declarations.
    element_attached: bool = false,
    /// A block of the element's own - its style attribute's, a
    /// presentational hint its element state keeps - rather than a rule's:
    /// its owner rewrites it in place and a freed element's state hands its
    /// memory on, so the matched-properties cache keys and compares it by
    /// content, never by address (lane style1 b5).
    per_element: bool = false,
    /// Shadow-including tree context depth (batch 2; 0 is the document).
    tree_depth: u16 = 0,
    /// Whether this declaration may use Values 5 tree-counting inputs.
    tree_count_allowed: bool = true,
    tree_scope: TreeScopeRef = .{},
};

pub const Specificity = struct {
    a: u32 = 0,
    b: u32 = 0,
    c: u32 = 0,

    fn packed30(self: Specificity) u128 {
        const max: u32 = 1023;
        return (@as(u128, @min(self.a, max)) << 20) | (@as(u128, @min(self.b, max)) << 10) | @min(self.c, max);
    }
};

/// One block of declarations that applies to the element.
pub const Matched = struct {
    block: *const DeclarationBlock,
    source: Source,
};

/// What computing values needs beyond the declarations.
pub const Context = struct {
    allocator: Allocator,
    /// The flat-tree parent's computed style; null for the root element.
    parent: ?*const ComputedStyle,
    /// Content 3 / Values 5: synchronous, never saved in a computed value.
    content_attributes: ?@import("generated_content.zig").AttributeLookup = null,
    /// Fonts4/5: value-only capability inputs, borrowed for each call (Q46).
    system_fonts: ?@import("font_system.zig").Resolver = null,
    font_metric_ratios: ?@import("font_size_adjust.zig").MetricResolver = null,
    pseudo: ?[]const u8 = null,
    /// Q83: absent random input skips the candidate at the same availability
    /// boundary as missing metrics. Real DOM resolution supplies this lazily.
    random_base: ?@import("random_values.zig").Provider = null,
    /// Conditional 5 §7: synchronous per-axis eligibility. The note is
    /// rebound to each candidate's stack lifetime before computation.
    container: ?@import("math_values.zig").ContainerInput = null,
    /// Borrowed and called at most once, only for a tree-dependent value.
    tree_counts: ?struct { context: *anyopaque, get: *const fn (*anyopaque) @import("math_values.zig").TreeCounts } = null,
    /// The root element's computed font-size (rem); the initial 16px for
    /// the root itself.
    root_font_size: f64 = 16,
    root_line_height: ?f64 = null,
    root_vertical: bool = false,
    root_upright: bool = false,
    /// The viewport (vw, vh).
    viewport_width: f64 = 1024,
    viewport_height: f64 = 768,
    /// The element is the root element (Display 4 2.8).
    is_root: bool = false,
    /// The element's computed display is blockified whatever its parent: an
    /// HTML legend (adjust(), golden rule 2).
    blockify_display: bool = false,
    /// Position 4 §3.1: the element is in its node document's top layer -
    /// or, with `pseudo` "backdrop", the originating element is. The
    /// adjustments apply while the element is "rendered in the top layer"
    /// (§3.3): its overlay computes to auto as well (adjust()).
    top_layer: bool = false,
    /// CSS Color Adjustment 1 2.1, the page color scheme: the used color
    /// scheme of the page's supported color schemes - an element whose
    /// color-scheme is `normal` has it.
    page_color_scheme: color_scheme_mod.Scheme = .light,
    /// The user's preferred color scheme (the host's, as prefers-color-scheme
    /// reports it).
    preferred_color_scheme: color_scheme_mod.Scheme = .light,
    /// CSS Environment Variables 1: the document's environment variables,
    /// from the host (Codex row 121 installs the provider). Null: every
    /// name is undefined, so env() takes its fallback.
    environment: ?@import("substitution.zig").Environment = null,
    /// CSS Variables 1 §2.1: resolves a url() that substitution brought into
    /// a value against the consuming declaration's base URL.
    url_resolver: ?@import("pending_values.zig").BaseUrlResolver = null,
    /// The document's media values, for if()'s media() test (Codex row 123);
    /// borrowed for the call. Null: the defaults.
    media_values: ?*const @import("media_queries.zig").MediaValues = null,
    /// if()'s supports() test's selector() function: the check CSS.supports()
    /// and @supports use (src/selector is not a dependency of this module).
    /// Null: every selector() is false.
    selector_check: ?@import("supports.zig").SelectorCheck = null,
    /// Properties and Values API 1: the document's registrations, with
    /// their initial values computed (registered_properties.zig), borrowed
    /// for the call; the style retains it. Null when the document has none:
    /// every custom property is unregistered and nothing below reads it.
    registered: ?*registered_mod.Snapshot = null,
    /// What base appearance the element (or pseudo-element) can have, for
    /// the UA sheet's -internal-auto-base() (substitution.zig) and the
    /// inherited in-base-appearance bit (ComputedStyle.flags.in_base_appearance).
    appearance_support: AppearanceSupport = .none,
    /// Where the cascade records the inputs it read (lane style1 b2: the
    /// matched-properties cache's cacheability). Null: nothing is recorded.
    dependencies: ?*Dependencies = null,
    /// CSS Pseudo 4 §3.5 highlight inheritance, for a highlight
    /// pseudo-element (::selection, ::target-text, ::search-text,
    /// ::spelling-error, ::grammar-error, ::highlight()): every property -
    /// inherited or not - that the cascade gives no value, or `inherit` or
    /// `unset`, takes the value of `highlight_parent`, the corresponding
    /// highlight pseudo-element of the originating element's parent element
    /// (null at the root, where they take their initial values, except
    /// color, whose inherited value is currentColor: the originating
    /// element's color). `parent` stays the originating element's style:
    /// custom properties "inherit from the originating element", and the
    /// fonts, line-height and color-scheme are copied from it, whatever the
    /// highlight declares (§3.6, highlight_copied).
    highlight: bool = false,
    highlight_parent: ?*const ComputedStyle = null,
    /// GH #426: the document's custom-property store cache
    /// (custom_store_cache.zig), handed only by the style engine's
    /// matched-properties miss path. Null: every custom property is
    /// resolved here.
    custom_store: ?custom_store_cache.StoreCache.Use = null,
    /// CSS Mixins 1 §3: the custom functions a <dashed-function> can call
    /// (the style engine's tree-scoped lookup), borrowed for the call. Null:
    /// none is defined, every call is the guaranteed-invalid value.
    custom_functions: ?substitution.FunctionLookup = null,
};

/// What one cascade read beyond its matched declarations, its parent's
/// inherited values (the parent's custom property record included) and the
/// Context scalars a matched-properties cache compares - the root's
/// metrics, the viewport, the color schemes, the registrations. A style
/// that read any input below other than `parent_non_inherited` is the
/// element's own: no other element's cascade can be skipped for it.
///
/// Each field is set where the input is read - in the provider the cascade
/// was handed, so a read deep inside a value's computation (a container
/// unit inside a calc(), attr() inside a substitution) counts too (lesson
/// architecture-a-cached-flag-is-a-shortcut-only-once-every-writer-keeps-
/// it-exact). Blink's StyleResolverState flags that
/// MatchedPropertiesCache::IsStyleCacheable and IsCacheable read
/// (core/css/resolver/matched_properties_cache.cc, chromium b41b067a9d87);
/// WebKit's BuilderState flags that MatchedDeclarationsCache::isCacheable
/// reads (Source/WebCore/style/MatchedDeclarationsCache.cpp, d49abe63b03f).
pub const Dependencies = struct {
    /// attr() (Values 5 §7.7, Content 3): the element's attributes. Blink
    /// HasAttrFunction, WebKit hasAttrContent.
    attr: bool = false,
    /// sibling-index() / sibling-count() (Values 5 §9): the element's place
    /// among its siblings. Blink HasSiblingFunctions, WebKit
    /// useTreeCountingFunctions.
    tree_counts: bool = false,
    /// random() reading its provider (Values 5 §9.4: an element-dependent
    /// caching key). Blink HasElementDependentRandomFunctions, WebKit
    /// hasRandomCachingKeyMap. A `fixed` random() reads none.
    random: bool = false,
    /// Container units and queries (Conditional 5 §7): the nearest
    /// container. Blink HasContainerRelativeValue, WebKit
    /// isContainerDependent.
    container: bool = false,
    /// A system font keyword (Fonts 4 §2.7): the host's font settings.
    system_font: bool = false,
    /// A font's own metrics (Fonts 5 font-size-adjust from-font): the faces
    /// loaded now (WebKit: fontCascade().isCurrent(fontSelector)).
    font_metrics: bool = false,
    /// A non-inherited value taken from the parent: explicit `inherit` of
    /// a non-inherited longhand or of an `inherits: false` registered
    /// custom property. Cacheable, but a hit then needs the parent's
    /// non-inherited values too (Blink HasExplicitInheritance +
    /// NonInheritedEqual, WebKit hasExplicitlyInheritedProperties).
    parent_non_inherited: bool = false,

    /// No element-specific input was read.
    pub fn cacheable(self: Dependencies) bool {
        return !(self.attr or self.tree_counts or self.random or self.container or self.system_font or self.font_metrics);
    }
};

/// HTML 15.5.16 / CSS Forms 1 §2: which elements support base appearance.
/// A select (`appearance: base-select`) and its select popover,
/// ::picker(select), which "can only be rendered with base appearance if
/// its associated select is being rendered with base appearance". Every
/// other element has the bit its flat-tree parent has (Blink StyleAdjuster:
/// InBaseAppearance is inherited, and cleared only on an element that itself
/// supports base appearance - the nested select of a base select).
pub const AppearanceSupport = enum { none, select, picker };

const Candidate = struct {
    decl: *const Declaration,
    priority: u128,
    /// Borrowed from the caller's stable Matched slice. Candidates never
    /// escape the synchronous cascade or enter an owned computed value.
    source: *const Source,
};

/// Two token texts equal token by token, whitespace runs (and the comments
/// in them) normalized away at either end and to one between tokens - how a
/// style feature compares an unregistered custom property's computed value
/// (if()'s, and an @container query's against its container).
pub fn tokensEqual(a: []const u8, b: []const u8) bool {
    const tokenizer = @import("tokenizer.zig");
    var x = tokenizer.Tokenizer.init(a);
    var y = tokenizer.Tokenizer.init(b);
    x.skipWhitespace();
    y.skipWhitespace();
    while (true) {
        const s = x.next();
        const t = y.next();
        const s_space = s.token_type == .whitespace;
        const t_space = t.token_type == .whitespace;
        if (s_space or t_space) {
            if (s_space != t_space) return false;
            x.skipWhitespace();
            y.skipWhitespace();
            // Trailing whitespace on one side only.
            const s_end = x.peek().token_type == .eof;
            const t_end = y.peek().token_type == .eof;
            if (s_end != t_end) return false;
            continue;
        }
        if (s.token_type != t.token_type) return false;
        if (s.token_type == .eof) return true;
        if (!std.mem.eql(u8, s.value, t.value)) return false;
    }
}

/// One numeric value of `text` - a number, percentage or dimension token, or
/// a math function - computed with the shared math in `context` and
/// converted to canonical units (px, deg, s, Hz, dppx): a style range's
/// operand (CSS Conditional 5 6.2, steps 3-4), for if() in the element's own
/// context and for an @container query in its container's. Null when it is
/// no single numeric value.
pub fn numericOperand(allocator: Allocator, text: []const u8, context: @import("math_values.zig").Context) Allocator.Error!?substitution.Numeric {
    const math = @import("math_values.zig");
    var stream = properties.Stream.init(text);
    const token = stream.peek();
    const literal: ?math.Numeric = switch (token.token_type) {
        .number => .{ .value = token.numeric_value orelse return null, .unit = .number },
        .percentage => .{ .value = token.numeric_value orelse return null, .unit = .percent },
        .dimension => .{ .value = token.numeric_value orelse return null, .unit = math.Unit.parse(token.unit orelse return null) orelse return null },
        else => null,
    };
    const value: math.Numeric = if (literal) |n| blk: {
        _ = stream.next();
        if (!stream.atEnd()) return null;
        break :blk context.resolve(n);
    } else blk: {
        for ([_]math.Kind{ .number, .percentage, .length, .angle, .time, .resolution }) |kind| {
            var attempt = properties.Stream.init(text);
            const parsed = (try properties.mathValue(.{ .allocator = allocator }, &attempt, .{ .kind = kind })) orelse continue;
            defer parsed.release();
            if (!attempt.atEnd()) continue;
            const computed = try parsed.calculation.compute(allocator, context);
            defer computed.unref();
            const known = computed.knownNumber() orelse return null;
            break :blk context.resolve(known);
        }
        return null;
    };
    const dimension: substitution.Numeric.Dimension = switch (value.unit.base() orelse return .{ .value = value.value, .dimension = .number }) {
        .percent => .percentage,
        .length => if (value.unit == .px) .length else return null,
        .angle => .angle,
        .time => .time,
        .frequency => .frequency,
        .resolution => .resolution,
        .flex => return null,
    };
    return .{ .value = value.value, .dimension = dimension };
}

/// Cascade 5 6.1's priority of a declaration from `source`.
fn priority(source: Source, important: bool) u128 {
    // H-R3-CASCADE-ORIGIN. Origin and importance: normal UA < user < hints < author < animation
    // < important author < important hints < important user < important UA
    // < transition (Cascade 5 6.1, 6.3: "Important declarations from all
    // origins take precedence over animations").
    const origin: u128 = switch (source.origin) {
        .animation => 5,
        .transition => 16,
        else => if (important) 16 - @as(u128, @backingInt(source.origin)) else @backingInt(source.origin),
    };
    // "When comparing two declarations that are sourced from different
    // encapsulation contexts, then for normal rules the declaration from the
    // outer context wins, and for important rules the declaration from the
    // inner context wins."
    const tree: u128 = if (important) source.tree_depth else 0xFFFF - @as(u128, source.tree_depth);
    // "declarations that are attached directly to an element ... take
    // precedence over declarations the same importance that are mapped via
    // style rule."
    const attached: u128 = @intFromBool(source.element_attached);
    // "for normal rules the declaration whose cascade layer is latest in the
    // layer order wins, and for important rules the declaration whose
    // cascade layer is earliest wins."
    const layer: u128 = if (important) 0xFFFF - @as(u128, source.layer) else source.layer;
    // Cascade 6 3.1, after specificity: "the declaration with the fewest
    // generational or sibling-element hops between the scoping root and the
    // scoped style rule subject wins" - for important declarations too (the
    // criterion is not inverted). Unscoped declarations hold the maximum.
    const proximity: u128 = 0xFFFF - @as(u128, source.scope_proximity);
    return (origin << 112) | (tree << 96) | (attached << 95) | (layer << 79) | (source.specificity.packed30() << 49) | (proximity << 33) | source.order;
}

const LonghandSet = std.EnumSet(Longhand);

/// CSS Pseudo 4 2.1.2 and 2.2.4: the properties that apply to ::first-line
/// and ::first-letter. A declaration of any other longhand in a rule for one
/// of them is not applied: the pseudo-element keeps the value it inherits
/// (from its originating element) or its initial value, as Blink and Gecko
/// expose it through getComputedStyle; custom properties apply to both. The
/// lists are the spec's categories mapped onto Crane's longhands - all font
/// properties, color, opacity, all background properties, the typesetting
/// and inline layout properties that apply to inline boxes (letter-spacing,
/// text-transform, line-height) - and, for ::first-letter, also margin,
/// padding and border properties and float (CSS 2.2 5.12.2).
///
/// "User agents may apply other properties as well": three Crane longhands
/// outside those categories are applied, by browser majority (golden rule
/// 2), since WebKit filters neither pseudo-element (StyleAdjuster.cpp only
/// forces its display; PropertyAllowlist.cpp has no first-letter or
/// first-line list) and so counts for every property Blink or Gecko
/// applies: visibility (Blink's css_properties.json5 valid_for_first_letter
/// and valid_for_first_line) and fill, stroke and stroke-width (Gecko's
/// PropertyRestrictions svg_text_properties, servo/components/style/
/// properties/data.py). The text properties that apply to text and block
/// containers rather than inline boxes - white-space-collapse,
/// text-wrap-mode, text-indent - apply to neither, as in both
/// (css/css-pseudo/first-letter-allowed-properties.html and
/// first-line-allowed-properties.html: Chrome and Firefox pass every "should
/// not be applied" case, Safari fails position, border, margin, padding).
const first_line_longhands: LonghandSet = blk: {
    @setEvalBranchQuota(20_000);
    var set: LonghandSet = .initMany(&.{
        .color,                 .opacity,           .visibility,
        .letter_spacing,        .text_transform,    .line_height,
        .fill,                  .stroke,            .stroke_width,
        .background_color,      .background_image,  .background_position_x,
        .background_position_y, .background_size,   .background_repeat,
        .background_attachment, .background_origin, .background_clip,
    });
    // CSS Pseudo4 §§2.1.2/2.2.4: Text inline typesetting, Decoration,
    // and inline layout, with shipping applicability pinned by the tests.
    for ([_]Longhand{
        .word_spacing,
        .text_justify,
        .hyphenate_character,
        .hyphenate_limit_chars,
        .hanging_punctuation,
        .text_autospace,
        .text_decoration_line,
        .text_decoration_style,
        .text_decoration_color,
        .text_decoration_thickness,
        .text_decoration_inset,
        .text_decoration_skip_ink,
        .text_decoration_skip_spaces,
        .text_underline_position,
        .text_underline_offset,
        .text_shadow,
        .alignment_baseline,
        .baseline_shift,
        .baseline_source,
    }) |l| set.insert(l);
    for (std.enums.values(Longhand)) |l| {
        if (std.mem.startsWith(u8, @tagName(l), "font_")) set.insert(l);
    }
    break :blk set;
};

const first_letter_longhands: LonghandSet = blk: {
    @setEvalBranchQuota(20_000);
    var set = first_line_longhands;
    set.insert(.float);
    // Inline3 §7.3 applies initial-letter to ::first-letter only.
    set.insert(.initial_letter);
    // Shapes 1 §6 / Q30: Firefox and Safari apply these to ::first-letter
    // independently of floating (probe-batch-1026p).
    set.insert(.shape_outside);
    set.insert(.shape_margin);
    set.insert(.shape_image_threshold);
    for (std.enums.values(Longhand)) |l| {
        const name = @tagName(l);
        if (std.mem.startsWith(u8, name, "margin_") or std.mem.startsWith(u8, name, "padding_") or std.mem.startsWith(u8, name, "border_")) set.insert(l);
    }
    break :blk set;
};

/// CSS Pseudo 4 §3.6: "For any properties not listed above, but which are
/// required to resolve the values of applicable properties, their computed
/// values are copied from those of the originating element, ignoring any
/// values specified on the highlight pseudo-element itself" - color-scheme
/// (system colors), "font-size, font-family, etc." (em and the other
/// font-relative lengths) and line-height (lh). csswg-drafts#7591; WPT
/// css-pseudo/highlight-cascade/highlight-cascade-007.html and the
/// ::selection subtest of css-values/attr-pseudo-elem-invalidation.html;
/// Blink's StyleResolver::InitStyle clones the parent highlight's style and
/// then copies the originating style's (CopyHighlightPropertiesFrom). Custom
/// properties come from the originating element already (Context.highlight).
const highlight_copied: LonghandSet = blk: {
    @setEvalBranchQuota(100_000);
    var set: LonghandSet = .initMany(&.{ .color_scheme, .line_height });
    for (0..Longhand.count) |i| {
        const l: Longhand = @fromBackingInt(@intCast(i));
        if (std.mem.startsWith(u8, @tagName(l), "font_")) set.insert(l);
    }
    break :blk set;
};

/// What a highlight pseudo-element's own declarations may set: everything
/// but what it copies from its originating element.
const highlight_settable: LonghandSet = highlight_copied.complement();

/// A highlight pseudo-element's starting style: the parent highlight's
/// values, every property (§3.5), with highlight_copied's the originating
/// element's (§3.6).
fn highlightStyle(ctx: Context) Allocator.Error!*ComputedStyle {
    const style = try ComputedStyle.inheritingAll(ctx.allocator, ctx.highlight_parent);
    errdefer style.destroy();
    const originating = ctx.parent orelse return style;
    var it = highlight_copied.iterator();
    while (it.next()) |l| {
        const v = originating.get(l);
        v.retain();
        try style.set(l, v);
    }
    return style;
}

/// CSS Pseudo 4 §3.1.2: "Only a limited set of properties can be used on
/// the ::marker pseudo-element": "all font properties", "the white-space
/// property", "color", "text-combine-upright, unicode-bidi, direction",
/// "content", "all animation and transition properties", and, as all
/// three browsers apply them, line-height (a longhand of font), quotes,
/// cursor and the inherited text and text-decoration properties
/// (css/css-pseudo/parsing/marker-supported-properties.html: Chrome,
/// Firefox and Safari apply each of these and none of display, position,
/// float or list-style-*; Blink's css_properties.json5 valid_for_marker).
const marker_longhands: LonghandSet = blk: {
    @setEvalBranchQuota(100_000);
    var set: LonghandSet = .initMany(&.{
        .line_height,            .white_space_collapse,     .text_wrap_mode,      .color,
        .text_combine_upright,   .unicode_bidi,             .direction,           .content,
        .quotes,                 .hyphens,                  .letter_spacing,      .line_break,
        .overflow_wrap,          .tab_size,                 .text_transform,      .word_break,
        .word_spacing,           .text_decoration_skip_ink, .text_emphasis_style, .text_emphasis_color,
        .text_emphasis_position, .text_shadow,              .cursor,
    });
    for (0..Longhand.count) |i| {
        const l: Longhand = @fromBackingInt(@intCast(i));
        const name = @tagName(l);
        if (std.mem.startsWith(u8, name, "font_") or std.mem.startsWith(u8, name, "animation_") or std.mem.startsWith(u8, name, "transition_")) set.insert(l);
    }
    break :blk set;
};

/// The longhands that may apply to `pseudo`, or null when every one does.
/// Only ::first-letter, ::first-line and ::marker filter, so only they pay.
fn appliesTo(pseudo: ?[]const u8) ?*const LonghandSet {
    const name = pseudo orelse return null;
    if (std.mem.eql(u8, name, "first-letter")) return &first_letter_longhands;
    if (std.mem.eql(u8, name, "first-line")) return &first_line_longhands;
    if (std.mem.eql(u8, name, "marker")) return &marker_longhands;
    return null;
}

/// Position 4 §3.4: "User agents must have the following rule in their UA
/// stylesheet: `* { overlay: none !important; }`" - so "the overlay property
/// cannot be set by authors or users", and the UA sets `overlay: auto` "via
/// another UA-!important rule" while an element is in the top layer. Only
/// that origin's important declarations, and the transition origin above
/// every important one (Cascade 5 §6.2), can beat the universal rule: any
/// other declaration of overlay is never a candidate, which is exactly that
/// rule's effect without a declaration every element would match. (Blink
/// dropped its universal rule too, OverlayGlobalRuleRemoval: html.css
/// `dialog:modal, [popover]:popover-open { overlay: auto !important }`.)
fn overlaySettable(origin: Origin, important: bool) bool {
    return (origin == .user_agent and important) or origin == .transition;
}

/// The caller finishes appending matched batches before this call, and
/// keeps the slice and declaration blocks immutable until cascade returns.
/// Like Blink's MatchResult/CascadeMap, candidates refer back to their
/// matched declarations rather than duplicating all source data per property.
/// A declaration of a longhand outside `applies` is not a candidate.
pub fn collectCandidates(allocator: Allocator, matched: []const Matched, applies: ?*const LonghandSet) Allocator.Error!std.ArrayList(Candidate) {
    var candidates: std.ArrayList(Candidate) = .empty;
    errdefer candidates.deinit(allocator);
    for (matched) |*m| {
        invariant.assert(@intFromPtr(&m.source) >= @intFromPtr(matched.ptr), @src());
        invariant.assert(@intFromPtr(&m.source) + @sizeOf(Source) <= @intFromPtr(matched.ptr) + matched.len * @sizeOf(Matched), @src());
        var it = m.block.typed();
        while (it.next()) |d| {
            if (applies) |set| if (!set.contains(d.longhand)) continue;
            if (d.longhand == .overlay and !overlaySettable(m.source.origin, d.important)) continue;
            try candidates.append(allocator, .{
                .decl = d,
                .priority = priority(m.source, d.important),
                .source = &m.source,
            });
        }
    }
    // Both pointers identify ordered positions in stable contiguous slices:
    // Source in Matched, and Declaration in its block's Entry array (typed()
    // iterates forwards). They give the original insertion order without an
    // extra field, keeping Candidate at 32 bytes. No address escapes cascade.
    // This total order also avoids block sort's 512-candidate stack buffer.
    std.mem.sortUnstable(Candidate, candidates.items, {}, struct {
        fn lessThan(_: void, a: Candidate, b: Candidate) bool {
            // Cascade 5 §6.1: the last declaration wins, including two
            // declarations in one block that map to the same physical slot.
            if (a.priority != b.priority) return a.priority > b.priority;
            if (a.source != b.source) return @intFromPtr(a.source) > @intFromPtr(b.source);
            return @intFromPtr(a.decl) > @intFromPtr(b.decl);
        }
    }.lessThan);
    return candidates;
}

/// A custom property declaration that applies to the element (CSS
/// Variables 1 §2: "Custom properties are ordinary properties ... resolved
/// with the normal inheritance and cascade rules").
const CustomCandidate = struct {
    decl: *const declarations_mod.Custom,
    priority: u128,
    source: *const Source,
};

/// The custom property candidates of `matched`, by name (code units), each
/// name's strongest first with the same priority and tie-breaks as the
/// longhands' candidates. Only blocks that hold custom properties are read.
fn collectCustomCandidates(allocator: Allocator, matched: []const Matched) Allocator.Error!std.ArrayList(CustomCandidate) {
    var candidates: std.ArrayList(CustomCandidate) = .empty;
    errdefer candidates.deinit(allocator);
    for (matched) |*m| {
        if (m.block.custom_count == 0) continue;
        var it = m.block.customs();
        while (it.next()) |d| try candidates.append(allocator, .{ .decl = d, .priority = priority(m.source, d.important), .source = &m.source });
    }
    // By (name hash, name): equal names together, most compares settled by
    // an integer (GH #426); resolveCustomProperties puts its changes back in
    // code-point order for the records.
    std.mem.sortUnstable(CustomCandidate, candidates.items, {}, struct {
        fn lessThan(_: void, a: CustomCandidate, b: CustomCandidate) bool {
            if (a.decl.name.hash != b.decl.name.hash) return a.decl.name.hash < b.decl.name.hash;
            switch (std.mem.order(u8, a.decl.name.bytes, b.decl.name.bytes)) {
                .lt => return true,
                .gt => return false,
                .eq => {},
            }
            if (a.priority != b.priority) return a.priority > b.priority;
            if (a.source != b.source) return @intFromPtr(a.source) > @intFromPtr(b.source);
            return @intFromPtr(a.decl) > @intFromPtr(b.decl);
        }
    }.lessThan);
    return candidates;
}

/// Cascade 5 §§6–7.3: a property owns a priority-ordered fallback chain.
/// Like Blink's CascadeMap and WebKit's PropertyCascade, lookup starts at
/// that property's head. Candidate order and borrowed Source identity stay
/// unchanged; the separate links keep Candidate at 32 bytes.
pub const CandidateIndex = struct {
    const none = std.math.maxInt(usize);
    heads: [Longhand.count]usize = @splat(none),
    links: []usize,
    /// The longhands with a chain (a logical one until merge moves it).
    declared: LonghandSet = .empty,

    fn init(candidates: []const Candidate, links: []usize) CandidateIndex {
        invariant.assert(candidates.len == links.len, @src());
        var index: CandidateIndex = .{ .links = links };
        // Candidates are already strongest-first. Prepending backwards
        // preserves that order, including equal-priority declarations.
        var i = candidates.len;
        while (i > 0) {
            i -= 1;
            const property = @backingInt(candidates[i].decl.longhand);
            links[i] = index.heads[property];
            index.heads[property] = i;
            index.declared.insert(candidates[i].decl.longhand);
        }
        return index;
    }

    /// Logical 1 §4: merge a logical chain into its mapped physical chain
    /// only after writing-mode and direction have computed. Global sorted
    /// positions are sufficient to merge without recalculating priorities.
    fn merge(self: *CandidateIndex, logical: Longhand, physical: Longhand) void {
        var a = self.heads[@backingInt(logical)];
        if (a == none) return;
        self.heads[@backingInt(logical)] = none;
        self.declared.remove(logical);
        self.declared.insert(physical);
        var b = self.heads[@backingInt(physical)];
        var destination = &self.heads[@backingInt(physical)];
        while (a != none and b != none) {
            const use_a = a < b;
            const chosen = if (use_a) a else b;
            const next = self.links[chosen];
            destination.* = chosen;
            destination = &self.links[chosen];
            if (use_a) a = next else b = next;
        }
        destination.* = if (a != none) a else b;
    }
};

/// The cascade and the computed-value step for one element. The style is
/// the caller's (`destroy`). Matched blocks must remain stable for this call.
pub fn cascade(ctx: Context, matched: []const Matched) Allocator.Error!*ComputedStyle {
    return cascadeReporting(ctx, matched, null);
}

/// What a cascade tells the Debug check of a store hit about its custom
/// properties (storeCheck).
const CustomReport = struct {
    /// Every custom property it resolved read only what the store cache keys.
    shareable: bool = false,
};

/// Where a cascade may look its custom property records up in the store
/// cache (custom_store_cache.zig), and under which key hash; null where no
/// entry can stand for it: no cache handed, no parent, the root, a highlight
/// pseudo-element (whose inheritance is its own, Pseudo 4 §3.5), a cascade
/// recording no dependencies (no tracked providers: nothing would tell it an
/// element-specific read), or a custom declaration in a block of the
/// element's own (a style attribute's, compared by content elsewhere: on the
/// saved nytimes.com copy 46 of 53 such contents were distinct per walk, so
/// entries for them would serve nothing).
const StoreKey = struct {
    use: custom_store_cache.StoreCache.Use,
    hash: u64,

    fn of(ctx: Context, matched: []const Matched) ?StoreKey {
        const use = ctx.custom_store orelse return null;
        const parent = ctx.parent orelse return null;
        if (ctx.is_root or ctx.highlight or ctx.dependencies == null) return null;
        for (matched) |*m| if (m.block.custom_count != 0 and m.source.per_element) return null;
        return .{ .use = use, .hash = custom_store_cache.StoreCache.keyHash(parent, ctx.registered, matched) };
    }
};

fn cascadeReporting(ctx: Context, matched: []const Matched, report: ?*CustomReport) Allocator.Error!*ComputedStyle {
    const allocator = ctx.allocator;
    var candidates = try collectCandidates(allocator, matched, if (ctx.highlight) &highlight_settable else appliesTo(ctx.pseudo));
    defer candidates.deinit(allocator);
    var stack_links: [64]usize = undefined;
    const links = if (candidates.items.len <= stack_links.len)
        stack_links[0..candidates.items.len]
    else
        try allocator.alloc(usize, candidates.items.len);
    defer if (links.len > stack_links.len) allocator.free(links);
    // Custom properties: only when a matched block declares one - from the
    // store cache when an element with the same inputs resolved them already
    // (GH #426), else collected here.
    var custom_candidates: std.ArrayList(CustomCandidate) = .empty;
    defer custom_candidates.deinit(allocator);
    var declares_custom = false;
    for (matched) |*m| if (m.block.custom_count != 0) {
        declares_custom = true;
        break;
    };
    if (ctx.custom_store) |use| use.cache.noteGeneration(use.generation);
    const store_key: ?StoreKey = if (declares_custom) StoreKey.of(ctx, matched) else null;
    const stored: ?custom_store_cache.StoreCache.Found = if (store_key) |k|
        k.use.cache.find(k.use.generation, k.hash, ctx.parent.?, ctx.registered, matched)
    else
        null;
    if (declares_custom and stored == null) custom_candidates = try collectCustomCandidates(allocator, matched);
    var builder: Builder = .{
        .ctx = ctx,
        .candidates = candidates.items,
        .index = CandidateIndex.init(candidates.items, links),
        .custom_candidates = custom_candidates.items,
        .custom_stored = stored != null,
        // A miss the store may keep, or a Debug check asking: what the
        // custom properties read is tracked (a tracked provider's record()
        // is what sees an element-specific read).
        .custom_tracking = ctx.dependencies != null and stored == null and (store_key != null or report != null),
    };
    defer builder.deinit();
    if (ctx.dependencies != null) builder.track();
    // Every longhand starts at its default (Cascade 5 7.1) without a
    // per-longhand step: the inherited groups are the parent's, shared, and
    // the others the initial values (computed_style.zig, storage).
    const style = if (ctx.highlight)
        try highlightStyle(ctx)
    else
        try ComputedStyle.inheriting(allocator, ctx.parent);
    builder.style = style;
    errdefer style.destroy();
    if (ctx.registered) |r| {
        r.retain();
        style.registered = r;
    }
    // A hit: the records are the element's before any longhand is computed
    // - writing-mode, font-size and color may substitute one
    // (customValueCallback reads them) - and the read of the parent's
    // non-inherited records the entry's resolution made is the element's too.
    if (stored) |found| {
        if (found.custom) |r| {
            r.retain();
            style.custom = r;
        }
        if (found.custom_own) |r| {
            r.retain();
            style.custom_own = r;
        }
        if (found.parent_non_inherited) builder.record("parent_non_inherited");
    }
    try builder.run();
    if (report) |r| r.shareable = builder.custom_tracking and builder.custom_shareable;
    if (store_key) |k| if (stored == null) {
        const cache = k.use.cache;
        cache.resolved +%= @intCast(builder.custom_states.items.len);
        cache.restated +%= builder.custom_restated;
        if (builder.custom_shareable) cache.add(k.use.generation, k.hash, ctx.parent.?, ctx.registered, matched, style.custom, style.custom_own, builder.custom_parent_non_inherited);
    };
    if (comptime builtin.mode == .debug) if (stored != null) storeCheck(ctx, matched, style);
    return style;
}

/// Debug builds (the unit tests, the bug-finding WPT runner): a store hit
/// checked against the cascade it skipped - run in full, without the store -
/// by what readers see, not through the equality or the key the store relies
/// on (lesson testing-a-self-check-that-compares-through-the-predicate-it-
/// checks-proves-nothing-about-it): every longhand (as computed and as
/// serialized), the header flags, every custom property's name, text and
/// taint, field by field, and that the full cascade's custom properties read
/// nothing of the element's own. A difference is a wrong computed value:
/// stop there (the matched-properties cache's selfCheck, engine.zig).
fn storeCheck(ctx: Context, matched: []const Matched, style: *const ComputedStyle) void {
    var full = ctx;
    full.custom_store = null;
    var dependencies: Dependencies = .{};
    full.dependencies = &dependencies;
    var report: CustomReport = .{};
    const fresh = cascadeReporting(full, matched, &report) catch return;
    defer fresh.destroy();
    if (!report.shareable) std.debug.panic("custom-property store hit for a resolution whose custom properties read the element's own inputs", .{});
    if (style.firstDifference(fresh)) |l| std.debug.panic("custom-property store hit differs from the cascade in {s}", .{@tagName(l)});
    if (style.firstObservableDifference(fresh, ctx.allocator) catch return) |l| std.debug.panic("custom-property store hit differs from the cascade in {s} (serialized)", .{@tagName(l)});
    if (style.used_color_scheme != fresh.used_color_scheme or style.box_context != fresh.box_context or
        style.flags.subgrid_ineligible != fresh.flags.subgrid_ineligible or style.flags.in_base_appearance != fresh.flags.in_base_appearance or
        style.flags.forced_colors_active != fresh.flags.forced_colors_active or style.flags.in_forced_colors_mode != fresh.flags.in_forced_colors_mode or
        style.flags.forced_color != fresh.flags.forced_color or style.registered != fresh.registered)
        std.debug.panic("custom-property store hit differs from the cascade in its header flags", .{});
    const names = style.customNames(ctx.allocator) catch return;
    defer ctx.allocator.free(names);
    const fresh_names = fresh.customNames(ctx.allocator) catch return;
    defer ctx.allocator.free(fresh_names);
    if (names.len != fresh_names.len) std.debug.panic("custom-property store hit lists {d} custom properties, the cascade {d}", .{ names.len, fresh_names.len });
    for (names, fresh_names) |name, other| {
        if (!std.mem.eql(u8, name, other)) std.debug.panic("custom-property store hit lists custom property {s} where the cascade lists {s}", .{ name, other });
        const a = style.customValue(name).?;
        const b = fresh.customValue(other).?;
        if (!std.mem.eql(u8, a.bytes, b.bytes) or a.taint.len != b.taint.len) std.debug.panic("custom-property store hit differs from the cascade in custom property {s}", .{name});
        for (a.taint, b.taint) |x, y| if (x.start != y.start or x.end != y.end or x.kind != y.kind)
            std.debug.panic("custom-property store hit differs from the cascade in custom property {s}'s taint", .{name});
    }
}

/// How Builder.run defaults a longhand that no declaration touches (an
/// empty CandidateIndex chain). Cascade 5 7.1 "defaulting": an inherited
/// property takes its parent's computed value, any other its initial value.
pub const DefaultPath = enum {
    /// Today's specified() -> compute() walk: the safe answer.
    compute,
    /// The parent's computed value (initialComputed at the root): the
    /// style shares the parent's group (ComputedStyle.inheriting).
    inherit,
    /// The initial computed value: the group's static initial values.
    initial,
};

/// The longhands Builder.run computes eagerly in its high-priority prefix.
fn isHighPriority(l: Longhand) bool {
    return switch (l) {
        .writing_mode, .direction, .text_orientation, .color_scheme, .font_size, .line_height, .color => true,
        else => false,
    };
}

/// Whether a longhand whose initial value is `initial` may default without
/// the compute walk. An ALLOWLIST whose default is `.compute` (AGENTS.md:
/// gates default to the safe answer): `.initial` only for a value whose
/// computeValue result is the value itself in every element context.
/// Font-relative and viewport lengths (font metrics, the parent's em, the
/// viewport), math values (tree counts, random(), metrics), images, lists,
/// transforms and any tag added later are not proven and compute.
pub fn defaultPathFor(l: Longhand, initial: Value) DefaultPath {
    if (l.logical() != null or isHighPriority(l)) return .compute;
    if (l.inherited()) return .inherit;
    switch (l) {
        // computeValue reads element context for these initial values:
        // content's `normal` is `none` on ::before/::after (CSS Content 3),
        // and justify-items' `legacy` reads the parent (Align 3 7.1).
        .content, .justify_items => return .compute,
        else => {},
    }
    return switch (initial) {
        .keyword, .number, .integer, .display, .grid_flow, .image_repeat, .image_keyword, .position_visibility, .containment => .initial,
        // Align 3: only a lone `legacy` reads the parent.
        .alignment => |a| if (a.position == .legacy) .compute else .initial,
        // An absolute length is its own computed value; a percentage stays.
        .length => |len| if (len.unit == .px or len.unit == .percent) .initial else .compute,
        // Color 4 6.4: currentcolor stays symbolic outside `color` itself,
        // and an rgba color is already computed.
        .color => |c| switch (c) {
            .rgba, .current => .initial,
            else => .compute,
        },
        else => .compute,
    };
}

/// The longhands Builder.run computes after the high-priority prefix: every
/// physical one that is not high-priority.
const low_priority: LonghandSet = blk: {
    @setEvalBranchQuota(100_000);
    var set: LonghandSet = .empty;
    for (0..Longhand.count) |i| {
        const l: Longhand = @fromBackingInt(@intCast(i));
        if (l.logical() == null and !isHighPriority(l)) set.insert(l);
    }
    break :blk set;
};

/// The logical longhands, whose chains merge into physical ones.
const logical_longhands: LonghandSet = blk: {
    @setEvalBranchQuota(100_000);
    var set: LonghandSet = .empty;
    for (0..Longhand.count) |i| if (@as(Longhand, @fromBackingInt(@intCast(i))).logical() != null) set.insert(@fromBackingInt(@intCast(i)));
    break :blk set;
};

/// The untouched longhands whose default computes per element
/// (default_path .compute, high-priority ones aside).
const computed_when_untouched: LonghandSet = blk: {
    @setEvalBranchQuota(100_000);
    var set: LonghandSet = .empty;
    for (0..Longhand.count) |i| if (default_path[i] == .compute) set.insert(@fromBackingInt(@intCast(i)));
    break :blk set;
};

/// Each longhand's default path, from its initial computed value.
pub const default_path: [Longhand.count]DefaultPath = blk: {
    @setEvalBranchQuota(100_000);
    var out: [Longhand.count]DefaultPath = undefined;
    for (0..Longhand.count) |i| out[i] = defaultPathFor(@fromBackingInt(@intCast(i)), computed_mod.initial_values[i]);
    break :blk out;
};

const Builder = struct {
    ctx: Context,
    candidates: []const Candidate,
    index: CandidateIndex,
    style: *ComputedStyle = undefined,
    writing_mode: Keyword = .horizontal_tb,
    direction: Keyword = .ltr,
    /// The element color scheme, once color-scheme is computed.
    used_scheme: color_scheme_mod.Scheme = .light,
    cached_tree_counts: ?@import("math_values.zig").TreeCounts = null,
    pending: std.ArrayList(PendingResult) = .empty,
    custom_candidates: []const CustomCandidate = &.{},
    /// One per custom property name with candidates, sorted by name.
    custom_states: std.ArrayList(CustomState) = .empty,
    /// Values 5 Appendix A: the substitution contexts being guarded.
    guards: std.ArrayList(Guard) = .empty,
    /// font-size and line-height are computed once, by run() or earlier when
    /// a registered property's font-relative units pull them in.
    font_size_done: bool = false,
    line_height_done: bool = false,
    /// `appearance`, computed early (and once) when an -internal-auto-base()
    /// asks whether the element has base appearance: Blink's
    /// ResolveAutoBaseInto does LookupAndApply(appearance) first, with a
    /// cycle check. Elements whose declarations use no such function never
    /// leave `.unresolved` here.
    appearance_state: enum { unresolved, resolving, done } = .unresolved,
    /// The providers `track` replaced with recording wrappers.
    original: Original = .{},
    /// GH #426: this cascade took its custom property records from the store
    /// cache (custom_store_cache.zig). No custom state was made, and var()
    /// reads the style's records (customValueCallback).
    custom_stored: bool = false,
    /// Whether what the custom properties read is tracked: a miss the store
    /// may keep, or the Debug check of a hit (cascade, storeCheck).
    custom_tracking: bool = false,
    /// While tracking: every custom property resolved so far read only what
    /// the store keys - the parent's records, the registrations and the
    /// custom declarations - an allowlist, cleared by any candidate or read
    /// outside it (noteCustomCandidate, record, the callbacks below).
    custom_shareable: bool = true,
    /// Custom properties being resolved (resolveCustomGuarded): a read made
    /// while one is is that custom property's.
    custom_depth: u32 = 0,
    /// A custom property took an `inherits: false` property's value from the
    /// parent (its custom_own, in the store's key): a hit records it too.
    custom_parent_non_inherited: bool = false,
    /// Names given no state because their strongest declaration restates
    /// the parent's value (collectCustomStates).
    custom_restated: u32 = 0,

    const Original = struct {
        content_attributes: ?@import("generated_content.zig").AttributeLookup = null,
        random_base: ?@import("random_values.zig").Provider = null,
        container: ?@import("math_values.zig").ContainerInput = null,
    };

    /// With Context.dependencies set: the value computations get recording
    /// wrappers of the providers whose reads make a style the element's
    /// own, so a read anywhere below - inside a calc(), a substitution, a
    /// content list - is recorded where it happens. The Builder stays where
    /// it is for the cascade (cascade() keeps it on its stack).
    fn track(self: *Builder) void {
        if (self.ctx.content_attributes) |lookup| {
            self.original.content_attributes = lookup;
            self.ctx.content_attributes = .{ .context = self, .get = trackedAttribute, .scoped = if (lookup.scoped != null) trackedScopedAttribute else null };
        }
        if (self.ctx.random_base) |provider| {
            self.original.random_base = provider;
            self.ctx.random_base = .{ .context = self, .get = trackedRandom };
        }
        if (self.ctx.container) |input| {
            self.original.container = input;
            self.ctx.container = .{ .context = self, .get = trackedContainer, .note = input.note };
        }
    }

    fn record(self: *const Builder, comptime field: []const u8) void {
        if (self.ctx.dependencies) |deps| @field(deps, field) = true;
        // A read while a custom property resolves is that property's: the
        // store cache keeps no resolution that read the element's own
        // inputs. The providers hand their context as a const pointer; the
        // Builder itself lives on cascade()'s stack, writable.
        if (self.custom_depth > 0) {
            const builder = @constCast(self);
            if (comptime std.mem.eql(u8, field, "parent_non_inherited")) {
                builder.custom_parent_non_inherited = true;
            } else builder.custom_shareable = false;
        }
    }

    /// The store cache's allowlist for a custom property candidate the
    /// cascade visits: a CSS-wide keyword, a plain text, or a value whose
    /// only substitution functions are var() and env() (env() reads the
    /// document's environment, whose changes move the generation the store
    /// is keyed with), and no syntax registered for the name (a typed value
    /// computes against the element's font size, color scheme, siblings and
    /// containers). Everything else - attr(), if(), random-item(),
    /// -internal-auto-base(), any function added later - is the element's.
    fn noteCustomCandidate(self: *Builder, c: CustomCandidate, name: []const u8) void {
        if (!self.custom_tracking) return;
        const allowed: std.EnumSet(substitution.Id) = .initMany(&.{ .@"var", .env });
        const ok = switch (c.decl.value) {
            .css_wide => true,
            .text => self.typedRegistration(name) == null,
            .pending => |pending| pending.functions.subsetOf(allowed) and self.typedRegistration(name) == null,
        };
        if (!ok) self.custom_shareable = false;
    }

    /// A callback that reads the element's own context (its font size, the
    /// media values, its base appearance) during a custom property.
    fn noteElementRead(self: *Builder) void {
        if (self.custom_depth > 0) self.custom_shareable = false;
    }

    /// font-size-adjust's metrics provider, recording a from-font read.
    fn metricRatios(self: *const Builder, value: anytype) ?@import("font_size_adjust.zig").MetricResolver {
        if (value.fromFont()) self.record("font_metrics");
        return self.ctx.font_metric_ratios;
    }

    fn trackedAttribute(raw: *const anyopaque, name: []const u8) ?[]const u8 {
        const self: *const Builder = @ptrCast(@alignCast(raw));
        self.record("attr");
        const lookup = self.original.content_attributes.?;
        return lookup.get(lookup.context, name);
    }

    fn trackedScopedAttribute(raw: *const anyopaque, tree_scope: u64, map: ?*const substitution.NamespaceMap, prefix: ?[]const u8, local_name: []const u8) ?substitution.Attribute {
        const self: *const Builder = @ptrCast(@alignCast(raw));
        self.record("attr");
        const lookup = self.original.content_attributes.?;
        return lookup.scoped.?(lookup.context, tree_scope, map, prefix, local_name);
    }

    fn trackedRandom(raw: *anyopaque, key: @import("random_values.zig").CacheKey) Allocator.Error!f64 {
        const self: *const Builder = @ptrCast(@alignCast(raw));
        self.record("random");
        const provider = self.original.random_base.?;
        return provider.get(provider.context, key);
    }

    fn trackedContainer(raw: *anyopaque, axis: @import("math_values.zig").Context.ContainerAxis) @import("math_values.zig").Context.ContainerEligibility {
        const self: *const Builder = @ptrCast(@alignCast(raw));
        self.record("container");
        const input = self.original.container.?;
        return input.get(input.context, axis);
    }

    const CustomState = struct {
        name: *custom_mod.Text,
        /// The name's candidates: custom_candidates[first..end].
        first: usize,
        end: usize,
        status: enum { unresolved, resolving, done } = .unresolved,
        /// One reference, once done; null is the guaranteed-invalid value.
        value: ?*custom_mod.Text = null,
    };

    const GuardKind = substitution.GuardKind;

    const Guard = struct {
        kind: GuardKind,
        name: []const u8,
        /// The rest of the context's identity: 0 for the element's own; a
        /// custom function's for ("function", f) and for its hypothetical
        /// element's properties (substitution.Host.guard).
        owner: usize = 0,
        cyclic: bool = false,
    };

    const PendingResult = struct {
        value: *const @import("pending_values.zig").Pending,
        source: ValueSource,
        outcome: @import("pending_values.zig").Outcome,
    };
    fn deinit(self: *Builder) void {
        for (self.pending.items) |entry| entry.outcome.deinit(self.ctx.allocator);
        self.pending.deinit(self.ctx.allocator);
        for (self.custom_states.items) |state| if (state.value) |v| v.release();
        self.custom_states.deinit(self.ctx.allocator);
        self.guards.deinit(self.ctx.allocator);
    }

    // ------------------------------------------------------------------------
    // Custom properties (CSS Variables 1 §§2-3, Values 5 Appendix A)
    // ------------------------------------------------------------------------

    /// The custom property phase, before any longhand: unregistered custom
    /// properties depend only on one another and the environment, and any
    /// longhand may reference one. Like WebKit's Builder (applyCustomProperty
    /// on reference, applyCustomProperties for the rest) and Blink's
    /// StyleCascade LookupAndApply, a property referenced by var() is
    /// resolved when referenced, the others in order; each once.
    /// The custom property states, one per name with candidates, before any
    /// longhand: each resolves when a var() first reaches it.
    fn collectCustomStates(self: *Builder) Allocator.Error!void {
        const parent_record: ?*custom_mod.CustomProperties = if (self.ctx.parent) |p| p.custom else null;
        var first: usize = 0;
        while (first < self.custom_candidates.len) {
            const name = self.custom_candidates[first].decl.name;
            var end = first + 1;
            while (end < self.custom_candidates.len and sameName(self.custom_candidates[end].decl.name, name)) end += 1;
            if (parent_record) |r| if (self.restatesInherited(r, self.custom_candidates[first])) {
                self.custom_restated += 1;
                first = end;
                continue;
            };
            try self.custom_states.append(self.ctx.allocator, .{ .name = name, .first = first, .end = end });
            first = end;
        }
    }

    /// GH #426 (1e): whether the name's strongest declaration is a plain
    /// text that IS the value the parent's record holds for it - the very
    /// object, which the parent took from the same declaration - for an
    /// unregistered or untyped inherited property. That declaration wins
    /// (nothing stronger can exclude it) and computes to itself, so the
    /// element's value is the parent's, which is what var() and
    /// resolveCustomProperties read for a name with no state: making one
    /// would change nothing. Ladybird's declared_custom_properties leaves out
    /// "each value the parent already holds by identity" (custom_properties.rs,
    /// BSD-2-Clause, design only); Blink's HashTrieNode::Set: "It was a no-op,
    /// so no change needed" (core/style/style_variables.h, BSD).
    fn restatesInherited(self: *const Builder, parent_record: *const custom_mod.CustomProperties, strongest: CustomCandidate) bool {
        const text = switch (strongest.decl.value) {
            .text => |t| t,
            else => return false,
        };
        const name = strongest.decl.name.bytes;
        if (self.registration(name)) |reg| if (!reg.inherits or !reg.syntax.universal) return false;
        return switch (parent_record.lookupHashed(name, strongest.decl.name.hash)) {
            .value => |v| v == text,
            else => false,
        };
    }

    fn sameName(a: *const custom_mod.Text, b: *const custom_mod.Text) bool {
        return a == b or (a.hash == b.hash and std.mem.eql(u8, a.bytes, b.bytes));
    }

    /// Code-point order, which a record's entries keep (CustomProperties.create).
    fn byName(_: void, a: custom_mod.CustomProperties.Entry, b: custom_mod.CustomProperties.Entry) bool {
        return std.mem.order(u8, a.name.bytes, b.name.bytes) == .lt;
    }

    fn resolveCustomProperties(self: *Builder) Allocator.Error!void {
        // A store hit set the records already.
        if (self.custom_stored) return;
        const parent_record: ?*custom_mod.CustomProperties = if (self.ctx.parent) |p| p.custom else null;
        if (self.custom_candidates.len == 0) {
            // No declaration: the inherited map, shared (no copy), and no
            // non-inherited record (an unset registered property is its
            // initial value, which the snapshot holds).
            if (parent_record) |r| {
                r.retain();
                self.style.custom = r;
            }
            return;
        }
        const allocator = self.ctx.allocator;
        for (0..self.custom_states.items.len) |i| {
            if (self.custom_states.items[i].status == .unresolved) try self.resolveCustom(i);
        }
        // The records: the values this cascade changed over what the
        // element would take by default - the parent's inherited record, or
        // for an `inherits: false` registered property its initial value.
        var changes: std.ArrayList(custom_mod.CustomProperties.Entry) = .empty;
        defer changes.deinit(allocator);
        var own: std.ArrayList(custom_mod.CustomProperties.Entry) = .empty;
        defer own.deinit(allocator);
        for (self.custom_states.items) |state| {
            const reg = self.registration(state.name.bytes);
            if (reg != null and !reg.?.inherits) {
                if (!sameText(state.value, reg.?.initial)) try own.append(allocator, .{ .name = state.name, .value = state.value });
                continue;
            }
            const inherited: ?*custom_mod.Text = if (parent_record) |r| switch (r.lookupHashed(state.name.bytes, state.name.hash)) {
                .value => |v| v,
                .invalid => null,
                .absent => if (reg) |g| g.initial else null,
            } else if (reg) |g| g.initial else null;
            if (!sameText(state.value, inherited)) try changes.append(allocator, .{ .name = state.name, .value = state.value });
        }
        // The states are in hash order (collectCustomCandidates); a record's
        // entries are in code-point order.
        std.mem.sortUnstable(custom_mod.CustomProperties.Entry, own.items, {}, byName);
        std.mem.sortUnstable(custom_mod.CustomProperties.Entry, changes.items, {}, byName);
        if (own.items.len != 0) self.style.custom_own = try custom_mod.CustomProperties.create(allocator, null, own.items);
        if (changes.items.len == 0) {
            if (parent_record) |r| {
                r.retain();
                self.style.custom = r;
            }
            return;
        }
        self.style.custom = try custom_mod.CustomProperties.create(allocator, parent_record, changes.items);
    }

    /// The registration of `name` when it has a syntax other than the
    /// universal one - the properties whose computed value is typed.
    fn typedRegistration(self: *const Builder, name: []const u8) ?*const registered_mod.Snapshot.Entry {
        const reg = self.registration(name) orelse return null;
        return if (reg.syntax.universal) null else reg;
    }

    /// Properties and Values API 1 §2.4: `text` (the specified value with
    /// its arbitrary substitution functions substituted) parsed against the
    /// registration's syntax and computed; the computed value's
    /// serialization is what var() substitutes (Blink CustomProperty::
    /// ApplyValue -> ConvertRegisteredPropertyValue ->
    /// ConvertRegisteredPropertyVariableData; WebKit
    /// computeCustomPropertyValueForSyntax). A failed parse is invalid at
    /// computed-value time: unset. Retained.
    fn typedCustom(self: *Builder, name: []const u8, reg: *const registered_mod.Snapshot.Entry, text: []const u8, taint: []const substitution.TaintRange, pending: ?*const @import("pending_values.zig").Pending, unavailable: *bool) Allocator.Error!?*custom_mod.Text {
        // §2.5 / unit-cycles.html: font-relative units make font-size (and
        // lh line-height) a dependency. While that property is itself being
        // substituted - its var() reached here - both are in a cycle (Blink
        // StyleCascade HasFontSizeDependency -> CascadeResolver::
        // DetectCycle); otherwise it is computed first (WebKit: a font-size
        // dependency calls updateFont()).
        const deps = fontDependencies(text, self.ctx.is_root);
        if (deps.font_size or deps.line_height) {
            if (self.wouldCycle(.property, Longhand.font_size.name())) {
                self.markIfCyclic(.property, Longhand.font_size.name());
                return retained(self.defaultCustom(name));
            }
            if (deps.line_height and self.wouldCycle(.property, Longhand.line_height.name())) {
                self.markIfCyclic(.property, Longhand.line_height.name());
                return retained(self.defaultCustom(name));
            }
            try self.ensureFontSize();
            if (deps.line_height) try self.ensureLineHeight();
        }
        const allocator = self.ctx.allocator;
        const result = try self.computeTypedResult(allocator, reg, text, taint, pending);
        if (result.unavailable) {
            unavailable.* = true;
            return null;
        }
        const bytes = result.bytes orelse return retained(self.defaultCustom(name));
        errdefer allocator.free(bytes);
        // Computation reorders tokens, so taint covers the whole value when
        // any input token was tainted (both shipping browsers taint a var()
        // value as a whole when attr() produced tokens in it; RULINGS 1025t).
        const whole: []substitution.TaintRange = if (taint.len == 0) &.{} else blk: {
            const ranges = try allocator.alloc(substitution.TaintRange, 1);
            ranges[0] = .{ .start = 0, .end = bytes.len, .kind = .own };
            break :blk ranges;
        };
        errdefer if (whole.len != 0) allocator.free(whole);
        return try custom_mod.Text.adopt(allocator, bytes, whole);
    }

    /// `text` parsed against `reg`'s syntax and computed in this element's
    /// context, serialized (owned by `allocator`); null when the syntax
    /// does not match.
    fn computeTyped(self: *Builder, allocator: Allocator, reg: *const registered_mod.Snapshot.Entry, text: []const u8, taint: []const substitution.TaintRange, pending: ?*const @import("pending_values.zig").Pending) Allocator.Error!?[]u8 {
        return (try self.computeTypedResult(allocator, reg, text, taint, pending)).bytes;
    }

    // Q102: a synchronous return value, never a flag in custom storage.
    // Invalid syntax defaults; unavailable input retries the next candidate.
    const TypedResult = struct { bytes: ?[]u8 = null, unavailable: bool = false };

    fn computeTypedResult(self: *Builder, allocator: Allocator, reg: *const registered_mod.Snapshot.Entry, text: []const u8, taint: []const substitution.TaintRange, pending: ?*const @import("pending_values.zig").Pending) Allocator.Error!TypedResult {
        return self.computeSyntaxResult(allocator, &reg.syntax, text, taint, pending, .width);
    }

    /// `text` parsed against `definition` and computed in this element's
    /// context - `math_longhand`'s math (.width: the element's own) - its
    /// computed value serialized in `allocator`.
    fn computeSyntaxResult(self: *Builder, allocator: Allocator, definition: *const @import("syntax_definitions.zig").Definition, text: []const u8, taint: []const substitution.TaintRange, pending: ?*const @import("pending_values.zig").Pending, math_longhand: Longhand) Allocator.Error!TypedResult {
        // A declaration's own url()s resolve against its base (the
        // pending value keeps them); a query value's are left as written.
        var value = (if (pending) |p|
            try p.parseSyntax(allocator, definition, text, taint, self.ctx.url_resolver)
        else
            try definition.parseValue(.{ .allocator = allocator, .tainted_ranges = taint }, text)) orelse return .{};
        defer value.deinit();
        var computed = try value.compute(allocator, .{
            .math = self.mathContext(math_longhand),
            .color = .{ .scheme = self.used_scheme, .forced_colors = self.style.flags.forced_colors_active },
            .writing_mode = self.writing_mode,
            .direction = self.direction,
        });
        defer computed.deinit();
        // Q104 / Properties and Values API §2.4: registered values must
        // compute at their declaring element. Even an unresolved length
        // cannot enter inherited text and be reinterpreted by a consumer.
        if (self.ctx.container) |input| {
            if (unavailableContainerInput(input.note.*, false)) return .{ .unavailable = true };
        }
        var out: std.ArrayList(u8) = .empty;
        defer out.deinit(allocator);
        try computed.serialize(&out, allocator);
        return .{ .bytes = try out.toOwnedSlice(allocator) };
    }

    const FontDependencies = struct { font_size: bool = false, line_height: bool = false };

    /// Which of font-size and line-height a registered value's units read
    /// (the units syntax_values.isComputationallyIndependent rejects): em,
    /// ex, cap, ch, ic read font-size, lh line-height; their root forms read
    /// the root's, which is this element only on the root.
    fn fontDependencies(text: []const u8, is_root: bool) FontDependencies {
        var deps: FontDependencies = .{};
        var tokenizer = @import("tokenizer.zig").Tokenizer.init(text);
        while (true) {
            const token = tokenizer.next();
            if (token.token_type == .eof) return deps;
            if (token.token_type != .dimension) continue;
            const unit = token.unit orelse continue;
            const nameEql = @import("tokenizer.zig").nameEql;
            inline for (.{ "em", "ex", "cap", "ch", "ic" }) |u| if (nameEql(unit, u)) {
                deps.font_size = true;
            };
            if (nameEql(unit, "lh")) deps.line_height = true;
            if (is_root) {
                inline for (.{ "rem", "rex", "rcap", "rch", "ric" }) |u| if (nameEql(unit, u)) {
                    deps.font_size = true;
                };
                if (nameEql(unit, "rlh")) deps.line_height = true;
            }
        }
    }

    fn ensureFontSize(self: *Builder) Allocator.Error!void {
        if (self.font_size_done) return;
        self.font_size_done = true;
        _ = try self.computeAndStore(.font_size);
    }

    fn ensureLineHeight(self: *Builder) Allocator.Error!void {
        if (self.line_height_done) return;
        try self.ensureFontSize();
        self.line_height_done = true;
        _ = try self.computeAndStore(.line_height);
    }

    fn sameText(a: ?*custom_mod.Text, b: ?*custom_mod.Text) bool {
        if (a == null or b == null) return a == null and b == null;
        return a.?.eql(b.?);
    }

    /// The registration of custom property `name`, or null: unregistered.
    fn registration(self: *const Builder, name: []const u8) ?*const registered_mod.Snapshot.Entry {
        const snapshot = self.ctx.registered orelse return null;
        return snapshot.find(name);
    }

    /// The initial value of `name`: a registered property's computed
    /// initial value, else the guaranteed-invalid value (null). Borrowed.
    fn initialCustom(self: *const Builder, name: []const u8) ?*custom_mod.Text {
        const reg = self.registration(name) orelse return null;
        return reg.initial;
    }

    /// The parent's computed value of `name` ("inherit"); the initial value
    /// at the root. Borrowed.
    fn parentCustom(self: *const Builder, name: []const u8) ?*custom_mod.Text {
        const parent = self.ctx.parent orelse return self.initialCustom(name);
        // An `inherits: false` property's parent value is the parent's own
        // (custom_own): a non-inherited input (Blink HasExplicitInheritance).
        if (self.registration(name)) |reg| if (!reg.inherits) self.record("parent_non_inherited");
        return parent.customValueIn(name, self.ctx.registered);
    }

    /// What `name` computes to when no declaration applies, and for
    /// `unset`: the parent's value for an inherited property (every
    /// unregistered one), the initial value for an `inherits: false` one.
    fn defaultCustom(self: *const Builder, name: []const u8) ?*custom_mod.Text {
        if (self.registration(name)) |reg| if (!reg.inherits) return reg.initial;
        return self.parentCustom(name);
    }

    fn retained(text: ?*custom_mod.Text) ?*custom_mod.Text {
        if (text) |t| t.retain();
        return text;
    }

    /// The state of `name`, by (hash, name): the order collectCustomCandidates
    /// sorts the candidates in.
    fn findCustom(self: *const Builder, name: []const u8) ?usize {
        if (self.custom_states.items.len == 0) return null;
        const hash = custom_mod.nameHash(name);
        var lo: usize = 0;
        var hi = self.custom_states.items.len;
        while (lo < hi) {
            const mid = lo + (hi - lo) / 2;
            const at = self.custom_states.items[mid].name;
            const order: std.math.Order = if (at.hash != hash) std.math.order(at.hash, hash) else std.mem.order(u8, at.bytes, name);
            switch (order) {
                .eq => return mid,
                .lt => lo = mid + 1,
                .gt => hi = mid,
            }
        }
        return null;
    }

    /// Values 5 Appendix A, "guard" a substitution context: a context
    /// already guarded marks every context from it to the top cyclic.
    fn guard(self: *Builder, kind: GuardKind, name: []const u8) Allocator.Error!usize {
        return self.guardOwned(kind, name, 0);
    }

    fn guardOwned(self: *Builder, kind: GuardKind, name: []const u8, owner: usize) Allocator.Error!usize {
        self.markIfCyclicOwned(kind, name, owner);
        const at = self.guards.items.len;
        try self.guards.append(self.ctx.allocator, .{ .kind = kind, .name = name, .owner = owner });
        return at;
    }

    /// The guard's end; whether its context was marked cyclic.
    fn unguard(self: *Builder, at: usize) bool {
        const cyclic = self.guards.items[at].cyclic;
        self.guards.items.len = at;
        return cyclic;
    }

    /// Whether guarding (kind, name) now would find a cycle - a query that
    /// marks nothing.
    fn wouldCycle(self: *const Builder, kind: GuardKind, name: []const u8) bool {
        return self.wouldCycleOwned(kind, name, 0);
    }

    fn wouldCycleOwned(self: *const Builder, kind: GuardKind, name: []const u8, owner: usize) bool {
        for (self.guards.items) |g| if (g.kind == kind and g.owner == owner and std.mem.eql(u8, g.name, name)) return true;
        return false;
    }

    fn markIfCyclic(self: *Builder, kind: GuardKind, name: []const u8) void {
        self.markIfCyclicOwned(kind, name, 0);
    }

    fn markIfCyclicOwned(self: *Builder, kind: GuardKind, name: []const u8, owner: usize) void {
        // Blink CascadeResolver::DetectCycle: [cycle_start, top) is in the
        // cycle.
        for (self.guards.items, 0..) |g, k| if (g.kind == kind and g.owner == owner and std.mem.eql(u8, g.name, name)) {
            for (self.guards.items[k..]) |*entry| entry.cyclic = true;
            return;
        };
    }

    /// "Property replacement" of custom property `custom_states[i]`, under
    /// its ("property", name) guard. A cycle makes it guaranteed-invalid,
    /// fallback or not (Values 5: "When a cycle is detected, all
    /// participants in the cycle become invalid").
    fn resolveCustom(self: *Builder, i: usize) Allocator.Error!void {
        // Codex row 122 Q39 ruling: a referenced custom property's computed
        // value belongs to the element, so it is computed without the
        // caller's attribute guards (attr-cycle.html case 27: --y's raw
        // read of data-foo inside --x's attr(data-foo type(*)) is no
        // cycle); property guards still stack, so property cycles are
        // caught, and within one substitution chain every attr() lookup
        // stays guarded (Q24, probe 1025q). Blink keeps one stack
        // (CascadeResolver: style_cascade.cc ResolveAttrInto locks
        // {kAttribute, name}, ResolveVarInto -> LookupAndApply applies the
        // referenced property under the same resolver and returns false
        // when that caused a cycle), so there the result follows the order
        // custom properties are applied in; this makes it order-independent.
        const saved = try self.hideAttributeGuards();
        defer self.restoreGuards(saved);
        try self.resolveCustomGuarded(i);
    }

    /// The guard stack while attribute guards are hidden: the caller's
    /// whole stack, and where each guard of the view came from.
    const SavedGuards = struct {
        outer: ?std.ArrayList(Guard) = null,
        origin: []usize = &.{},
    };

    /// Replaces the guard stack with its property (and function) guards
    /// alone; restoreGuards puts the whole stack back, carrying any cycle
    /// mark made meanwhile to the guard it came from.
    fn hideAttributeGuards(self: *Builder) Allocator.Error!SavedGuards {
        var hidden: usize = 0;
        for (self.guards.items) |g| if (g.kind == .attribute) {
            hidden += 1;
        };
        if (hidden == 0) return .{};
        const allocator = self.ctx.allocator;
        const kept = self.guards.items.len - hidden;
        const origin = try allocator.alloc(usize, kept);
        errdefer allocator.free(origin);
        var view: std.ArrayList(Guard) = try .initCapacity(allocator, kept);
        for (self.guards.items, 0..) |g, k| if (g.kind != .attribute) {
            origin[view.items.len] = k;
            view.appendAssumeCapacity(g);
        };
        const outer = self.guards;
        self.guards = view;
        return .{ .outer = outer, .origin = origin };
    }

    fn restoreGuards(self: *Builder, saved: SavedGuards) void {
        const outer = saved.outer orelse return;
        for (self.guards.items[0..saved.origin.len], saved.origin) |g, k| if (g.cyclic) {
            outer.items[k].cyclic = true;
        };
        self.guards.deinit(self.ctx.allocator);
        self.guards = outer;
        self.ctx.allocator.free(saved.origin);
    }

    fn resolveCustomGuarded(self: *Builder, i: usize) Allocator.Error!void {
        self.custom_depth += 1;
        defer self.custom_depth -= 1;
        self.custom_states.items[i].status = .resolving;
        const name = self.custom_states.items[i].name.bytes;
        const at = try self.guard(.property, name);
        var value = self.computeCustom(i) catch |err| {
            _ = self.unguard(at);
            self.custom_states.items[i].status = .done;
            return err;
        };
        if (self.unguard(at)) {
            if (value) |v| v.release();
            // In a cycle: invalid at computed-value time - the
            // guaranteed-invalid value, or for a registered property with a
            // syntax, unset (Values 5 "Invalid Substitution"; unit-cycles.html).
            value = if (self.typedRegistration(name) != null) retained(self.defaultCustom(name)) else null;
        }
        self.custom_states.items[i].value = value;
        self.custom_states.items[i].status = .done;
    }

    /// Cascade 5 §§6-7.3 for one custom property, then its computed value
    /// (CSS Variables 1 §2: "specified value with variables substituted, or
    /// the guaranteed-invalid value"). Retained; null is the
    /// guaranteed-invalid value.
    fn computeCustom(self: *Builder, i: usize) Allocator.Error!?*custom_mod.Text {
        const state = self.custom_states.items[i];
        const name = state.name.bytes;
        var excluded = Exclusions{};
        var position = state.first;
        while (position < state.end) : (position += 1) {
            const c = self.custom_candidates[position];
            if (excluded.excludesSource(c.source, c.decl.important)) continue;
            self.noteCustomCandidate(c, name);
            var note: @import("math_values.zig").UnavailableNote = .{};
            const outer = self.ctx.container;
            defer self.ctx.container = outer;
            if (self.ctx.container) |*input| input.note = &note;
            const keyword: values.CssWide = switch (c.decl.value) {
                .css_wide => |k| k,
                .text => |t| {
                    if (self.typedRegistration(name)) |reg| {
                        var unavailable = false;
                        const result = try self.typedCustom(name, reg, t.bytes, t.taint, null, &unavailable);
                        if (unavailable) continue;
                        return result;
                    }
                    t.retain();
                    return t;
                },
                .pending => |pending| blk: {
                    // Q99: control math must not choose text using an
                    // unavailable placeholder. Restore the candidate's note
                    // before computing the selected typed value.
                    var control_note: @import("math_values.zig").UnavailableNote = .{};
                    const candidate_input = self.ctx.container;
                    defer self.ctx.container = candidate_input;
                    if (self.ctx.container) |*input| input.note = &control_note;
                    var host = self.substitutionHost(self.mathContext(.width));
                    host.tree_scope = c.source.tree_scope.serial;
                    const outcome = try pending.substituteCustom(self.ctx.allocator, host, name);
                    self.ctx.container = candidate_input;
                    if (unavailableContainerInput(control_note, false)) {
                        if (outcome == .substituted) {
                            self.ctx.allocator.free(outcome.substituted.text);
                            self.ctx.allocator.free(outcome.substituted.taint);
                        }
                        continue;
                    }
                    switch (outcome) {
                        // Values 5 "Invalid Substitution": an unregistered
                        // (or universal) custom property's computed value is
                        // the guaranteed-invalid value; a registered one with
                        // a syntax is unset.
                        .invalid => return if (self.typedRegistration(name) != null) retained(self.defaultCustom(name)) else null,
                        // Q83: missing random input skips the candidate.
                        .unavailable => continue,
                        .substituted => |result| {
                            // "If a property value, after property
                            // replacement, contains only a single CSS-wide
                            // keyword ..., its value is determined as if
                            // that keyword were its specified value all
                            // along."
                            if (substitution.soleKeyword(result.text)) |keyword| {
                                self.ctx.allocator.free(result.text);
                                self.ctx.allocator.free(result.taint);
                                break :blk values.CssWide.parse(keyword).?;
                            }
                            if (self.typedRegistration(name)) |reg| {
                                defer {
                                    self.ctx.allocator.free(result.text);
                                    self.ctx.allocator.free(result.taint);
                                }
                                var unavailable = false;
                                const typed = try self.typedCustom(name, reg, result.text, result.taint, pending, &unavailable);
                                if (unavailable) continue;
                                return typed;
                            }
                            errdefer {
                                self.ctx.allocator.free(result.text);
                                self.ctx.allocator.free(result.taint);
                            }
                            return try custom_mod.Text.adopt(self.ctx.allocator, result.text, result.taint);
                        },
                    }
                },
            };
            switch (keyword) {
                // §2.2: initial is the guaranteed-invalid value for an
                // unregistered property; a registered one's is its
                // registration's (Properties and Values API 1 §2.4).
                .initial => return retained(self.initialCustom(name)),
                .inherit => return retained(self.parentCustom(name)),
                // Unregistered custom properties are inherited, so unset is
                // inherit; a registered one follows its `inherits`.
                .unset => return retained(self.defaultCustom(name)),
                .revert => {
                    if (c.source.origin == .user_agent) return retained(self.defaultCustom(name));
                    excluded.revert_class_at_least = @min(excluded.revert_class_at_least, c.source.origin.revertClass());
                },
                .revert_layer => excluded.addLevel(c.source.*, c.decl.important),
                .revert_rule => excluded.addRule(c.source),
            }
        }
        // No declaration left: the default.
        return retained(self.defaultCustom(name));
    }

    /// substitution.Host's var() lookup: this element's custom property,
    /// resolved now if it is declared here and not yet, else the inherited
    /// value. A reference to one being resolved is a cycle.
    fn customValueCallback(context: *anyopaque, name: []const u8) substitution.Error!?substitution.Computed {
        const self: *Builder = @ptrCast(@alignCast(context));
        // A store hit: the records are the element's computed values, every
        // custom property resolved.
        if (self.custom_stored) {
            const value = self.style.customValueIn(name, self.ctx.registered) orelse return null;
            return value.computed();
        }
        if (self.findCustom(name)) |i| {
            switch (self.custom_states.items[i].status) {
                .done => {},
                .resolving => {
                    self.markIfCyclic(.property, name);
                    return null;
                },
                .unresolved => try self.resolveCustom(i),
            }
            const value = self.custom_states.items[i].value orelse return null;
            return value.computed();
        }
        // No declaration here: the default (inherited or initial).
        const value = self.defaultCustom(name) orelse return null;
        return value.computed();
    }

    /// inherit() (Values 5 §8.6, Codex row 123): the parent's computed value
    /// of `name`; at the root the initial value, guaranteed-invalid for an
    /// unregistered custom property.
    fn parentCustomValueCallback(context: *anyopaque, name: []const u8) substitution.Error!?substitution.Computed {
        const self: *Builder = @ptrCast(@alignCast(context));
        const value = self.parentCustom(name) orelse return null;
        return value.computed();
    }

    fn hasValueCallback(context: *anyopaque, name: []const u8) substitution.Error!substitution.Flagged(bool) {
        if (!custom_mod.isName(name)) return .{ .value = false, .tainted = false };
        const value = (try customValueCallback(context, name)) orelse return .{ .value = false, .tainted = false };
        return .{ .value = true, .tainted = value.taint.len != 0 };
    }

    /// style(name: value) (CSS Conditional 5 §6.2; Values 5 if()): the
    /// query value computed as `name`'s own value would be, compared with the
    /// element's computed value. A CSS-wide keyword computes as it does in a
    /// declaration (integrator probes 1025h/1025i, RULINGS.md - Chrome, the
    /// one browser shipping if(); Blink StyleCascade::EvalIfStyleFeature
    /// resolves the query value like a declaration of the property):
    /// `initial` is the property's initial value - guaranteed-invalid for an
    /// unregistered custom property, so it matches a missing one; `inherit`
    /// is the parent's computed value; `unset` is `inherit`, custom
    /// properties being inherited; `revert`, `revert-layer` and
    /// `revert-rule` make the feature false (row 123 Q5 ruling,
    /// tmp/plans/codex-condfns-questions.md). A registered property's
    /// initial value and `inherits` are its registration's.
    fn queryValueMatchesCallback(context: *anyopaque, name: []const u8, value_text: []const u8) substitution.Error!?substitution.Flagged(bool) {
        const self: *Builder = @ptrCast(@alignCast(context));
        if (!custom_mod.isName(name)) return null;
        if (custom_mod.cssWideKeyword(value_text)) |keyword| {
            const current = try customValueCallback(context, name);
            const expected: ?substitution.Computed = switch (keyword) {
                .initial => computedOf(self.initialCustom(name)),
                .inherit => computedOf(self.parentCustom(name)),
                .unset => computedOf(self.defaultCustom(name)),
                .revert, .revert_layer, .revert_rule => return .{ .value = false, .tainted = false },
            };
            const tainted = (if (current) |c| c.taint.len != 0 else false) or (if (expected) |e| e.taint.len != 0 else false);
            const equal = if (current == null or expected == null) current == null and expected == null else tokensEqual(current.?.text, expected.?.text);
            return .{ .value = equal, .tainted = tainted };
        }
        var arena = std.heap.ArenaAllocator.init(self.ctx.allocator);
        defer arena.deinit();
        var query = try self.substituteText(arena.allocator(), value_text);
        // A registered property with a syntax: the query value parsed and
        // computed under its registration (a mismatch matches nothing),
        // compared with the element's computed value.
        if (self.typedRegistration(name)) |reg| {
            query.text = (try self.computeTyped(arena.allocator(), reg, query.text, &.{}, null)) orelse return .{ .value = false, .tainted = query.tainted };
        }
        const value = (try customValueCallback(context, name)) orelse return .{ .value = false, .tainted = query.tainted };
        return .{ .value = tokensEqual(value.text, query.text), .tainted = query.tainted or value.taint.len != 0 };
    }

    fn computedOf(text: ?*custom_mod.Text) ?substitution.Computed {
        const t = text orelse return null;
        return t.computed();
    }

    fn numericValueCallback(context: *anyopaque, operand: []const u8) substitution.Error!?substitution.Flagged(substitution.Numeric) {
        const self: *Builder = @ptrCast(@alignCast(context));
        self.noteElementRead();
        var arena = std.heap.ArenaAllocator.init(self.ctx.allocator);
        defer arena.deinit();
        const a = arena.allocator();
        const text: Substituted = if (try substitution.customPropertyName(a, operand)) |name| blk: {
            const value = (try customValueCallback(context, name)) orelse return null;
            break :blk .{ .text = value.text, .tainted = value.taint.len != 0 };
        } else try self.substituteText(a, operand);
        const number = (try self.numeric(a, text.text)) orelse return null;
        return .{ .value = number, .tainted = text.tainted };
    }

    fn mediaCallback(context: *anyopaque, query_text: []const u8) substitution.Error!bool {
        const self: *Builder = @ptrCast(@alignCast(context));
        self.noteElementRead();
        const media = self.ctx.media_values orelse &@import("media_queries.zig").MediaValues{};
        return @import("media_queries.zig").MediaQueryList.evaluateTest(self.ctx.allocator, query_text, media);
    }

    fn supportsCallback(context: *anyopaque, text: []const u8, quirks: bool, namespaces: ?*const substitution.NamespaceMap) substitution.Error!bool {
        const self: *Builder = @ptrCast(@alignCast(context));
        return @import("supports.zig").evaluateTest(self.ctx.allocator, text, quirks, self.ctx.selector_check, namespaces);
    }

    /// substitution.Host's -internal-auto-base() question (a value with the
    /// function inside another; html.css has none).
    fn baseAppearanceCallback(context: *anyopaque) substitution.Error!bool {
        const self: *Builder = @ptrCast(@alignCast(context));
        self.noteElementRead();
        // An `appearance` whose own value asks: Blink's DetectCycle, the
        // substitution fails (invalid at computed-value time).
        if (self.appearance_state == .resolving) return error.Invalid;
        try self.ensureAppearance();
        return self.hasBaseAppearance();
    }

    /// The same question for a declaration whose whole value is one
    /// -internal-auto-base() (pending_values.Pending.AutoBase), asked with
    /// no call back into the compute path: an element that can have base
    /// appearance computed `appearance` at the head of run(), and every
    /// other one reads only the inherited bit (hasBaseAppearance).
    /// error.Invalid for an `appearance` declaration that asks (the cycle).
    fn autoBaseChoice(self: *const Builder) error{Invalid}!bool {
        if (self.appearance_state == .resolving) return error.Invalid;
        invariant.assert(self.ctx.appearance_support == .none or self.appearance_state == .done, @src());
        return self.hasBaseAppearance();
    }

    /// Compute `appearance` once: early, for an -internal-auto-base(), or
    /// at the head of run()'s low-priority pass.
    fn ensureAppearance(self: *Builder) Allocator.Error!void {
        if (self.appearance_state != .unresolved) return;
        self.appearance_state = .resolving;
        _ = try self.computeAndStore(.appearance);
        self.appearance_state = .done;
    }

    /// Whether the element has base appearance, once `appearance` is
    /// computed (Blink StyleCascade::ResolveAutoBaseInto and StyleAdjuster).
    fn hasBaseAppearance(self: *const Builder) bool {
        const inherited = if (self.ctx.parent) |p| p.flags.in_base_appearance else false;
        return switch (self.ctx.appearance_support) {
            .none => inherited,
            .select => self.style.keyword(.appearance) == .base_select,
            .picker => inherited and self.style.keyword(.appearance) == .base_select,
        };
    }

    const Substituted = struct { text: []const u8, tainted: bool };

    /// `text` with its arbitrary substitution functions substituted for
    /// this element, and whether that brought in taint; error.Invalid for
    /// the guaranteed-invalid value.
    fn substituteText(self: *Builder, allocator: Allocator, text: []const u8) substitution.Error!Substituted {
        const source = substitution.originalText(text);
        if (!substitution.mentionsFunction(source)) return .{ .text = source, .tainted = false };
        const nodes = try substitution.parse(allocator, source);
        const rendered = try substitution.substituteAndRender(allocator, nodes, self.substitutionHost(self.mathContext(.width)), .{});
        return .{ .text = rendered.text, .tainted = rendered.taint.len != 0 };
    }

    /// One numeric value of `text` - a number, percentage or dimension token,
    /// or a math function - computed with the shared math in this element's
    /// context and converted to canonical units.
    fn numeric(self: *Builder, allocator: Allocator, text: []const u8) Allocator.Error!?substitution.Numeric {
        return numericOperand(allocator, text, self.mathContext(.width));
    }

    /// attr() (Codex row 122): the element's attribute through the DOM's
    /// Context.content_attributes lookup (the originating element's for a
    /// pseudo-element), with the winning declaration's namespaces and tree
    /// scope. The lookup supplies the resolved origin for the cycle key.
    fn attributeCallback(context: *anyopaque, tree_scope: u64, map: ?*const substitution.NamespaceMap, prefix: ?[]const u8, local_name: []const u8) ?substitution.Attribute {
        const self: *Builder = @ptrCast(@alignCast(context));
        const lookup = self.ctx.content_attributes orelse return null;
        return lookup.attribute(tree_scope, map, prefix, local_name);
    }

    fn guardCallback(context: *anyopaque, kind: substitution.GuardKind, name: []const u8, owner: usize) Allocator.Error!usize {
        const self: *Builder = @ptrCast(@alignCast(context));
        return self.guardOwned(kind, name, owner);
    }

    fn unguardCallback(context: *anyopaque, at: usize) bool {
        const self: *Builder = @ptrCast(@alignCast(context));
        return self.unguard(at);
    }

    fn wouldCycleCallback(context: *anyopaque, kind: substitution.GuardKind, name: []const u8, owner: usize) bool {
        const self: *Builder = @ptrCast(@alignCast(context));
        return self.wouldCycleOwned(kind, name, owner);
    }

    /// substitution.Host.functions: the style engine's lookup, recording
    /// what choosing the body read (an @container condition makes the style
    /// the element's own).
    fn findFunctionCallback(context: *anyopaque, allocator: Allocator, tree_scope: u64, name: []const u8) Allocator.Error!?@import("custom_functions.zig").Function {
        const self: *Builder = @ptrCast(@alignCast(context));
        const lookup = self.ctx.custom_functions.?;
        const found = (try lookup.find(lookup.context, allocator, tree_scope, name)) orelse return null;
        if (found.container) self.record("container");
        return found;
    }

    /// substitution.Host.typed_value: a custom function's typed parameter,
    /// local or result (CSS Mixins 1 §3.1: registered with the parameter or
    /// return type) parsed and computed as a registered custom property's
    /// value is (Properties and Values API 1 §2.4; Blink ResolveTypedExpression
    /// -> ConvertRegisteredPropertyValue), its relative units resolved as the
    /// calling context's property resolves them - a function called in
    /// font-size takes the parent's font size (function-property-context.html;
    /// w3c/csswg-drafts#14338). In a custom property, font-relative units
    /// need the element's font-size first, as `typedCustom`'s do; while
    /// font-size is itself being substituted that is a cycle.
    fn typedValueCallback(context: *anyopaque, allocator: Allocator, calling: ?Longhand, definition: *const @import("syntax_definitions.zig").Definition, text: []const u8, taint: []const substitution.TaintRange) substitution.Error!?[]const u8 {
        const self: *Builder = @ptrCast(@alignCast(context));
        if (calling == null) {
            const deps = fontDependencies(text, self.ctx.is_root);
            if (deps.font_size or deps.line_height) {
                if (self.wouldCycle(.property, Longhand.font_size.name())) {
                    self.markIfCyclic(.property, Longhand.font_size.name());
                    return null;
                }
                if (deps.line_height and self.wouldCycle(.property, Longhand.line_height.name())) {
                    self.markIfCyclic(.property, Longhand.line_height.name());
                    return null;
                }
                try self.ensureFontSize();
                if (deps.line_height) try self.ensureLineHeight();
            }
        }
        const result = try self.computeSyntaxResult(allocator, definition, text, taint, null, calling orelse .width);
        if (result.unavailable) return error.Unavailable;
        return result.bytes;
    }
    fn resolvePending(self: *Builder, c: Candidate, l: Longhand) Allocator.Error!struct { assigned: properties.Assigned, unavailable: bool = false } {
        if (c.decl.value != .value or c.decl.value.value != .pending) return .{ .assigned = c.decl.value };
        var pending = c.decl.value.value.pending;
        // HTML 15.5.16: a UA declaration that is one -internal-auto-base()
        // had both arguments parsed with the sheet; the element's base
        // appearance picks one, with nothing substituted or parsed (WebKit
        // Style::SubstitutionResolver::trySimpleSubstitution's
        // InternalAutoBase case). Blink's ResolveAutoBaseInto chooses the
        // same argument. An argument with a substitution function of its
        // own is a pending value, substituted below as any other.
        if (pending.auto_base) |*auto_base| {
            const base = self.autoBaseChoice() catch return .{ .assigned = .{ .css_wide = .unset } };
            const chosen = auto_base.select(base, c.decl.longhand);
            if (chosen != .value or chosen.value != .pending) return .{ .assigned = chosen };
            pending = chosen.value.pending;
        }
        const source = ValueSource{ .tree_scope = c.source.tree_scope, .tree_count_allowed = c.source.tree_count_allowed };
        var found: ?usize = null;
        for (self.pending.items, 0..) |entry, index| if (entry.value == pending and std.meta.eql(entry.source, source)) {
            found = index;
            break;
        };
        const index = found orelse blk: {
            // Q98: every consumer of a pending shorthand shares this cached
            // outcome. Never cache text selected by an unavailable control
            // input, and never leave its note on a later candidate.
            var note: @import("math_values.zig").UnavailableNote = .{};
            const outer = self.ctx.container;
            defer self.ctx.container = outer;
            if (self.ctx.container) |*input| input.note = &note;
            // Pending key math may need counts; the selected assignment's
            // normal dependency query still runs below after substitution.
            var context = self.mathContext(l);
            if (!source.tree_count_allowed) context.tree_counts = .{ .index = 0, .count = 0 } else context.tree_count_provider = .{ .context = self, .get = pendingTreeCounts };
            var host = self.substitutionHost(context);
            host.tree_scope = source.tree_scope.serial;
            // CSS Mixins 1 §3: the calling context's property.
            host.calling_longhand = l;
            // Values 5 "replace substitution functions in a property": the
            // property's own ("property", name) context is guarded.
            const guarded = try self.guard(.property, l.name());
            var outcome = pending.resolve(self.ctx.allocator, host, self.ctx.url_resolver) catch |err| {
                _ = self.unguard(guarded);
                return err;
            };
            if (self.unguard(guarded)) {
                outcome.deinit(self.ctx.allocator);
                outcome = .invalid;
            }
            if (unavailableContainerInput(note, false)) {
                outcome.deinit(self.ctx.allocator);
                outcome = .unavailable;
            }
            errdefer outcome.deinit(self.ctx.allocator);
            const at = self.pending.items.len;
            try self.pending.append(self.ctx.allocator, .{ .value = pending, .source = source, .outcome = outcome });
            break :blk at;
        };
        return switch (self.pending.items[index].outcome) {
            .invalid => .{ .assigned = .{ .css_wide = .unset } },
            .unavailable => .{ .assigned = .{ .css_wide = .unset }, .unavailable = true },
            .resolved => |assignments| blk: {
                for (assignments) |assignment| if (assignment.longhand == c.decl.longhand) break :blk .{ .assigned = assignment.value };
                break :blk .{ .assigned = .{ .css_wide = .unset } };
            },
        };
    }

    /// What substitution reads from this element (substitution.Host): its
    /// custom properties, the environment and the math context.
    fn substitutionHost(self: *Builder, context: @import("math_values.zig").Context) substitution.Host {
        return .{
            .context = self,
            .custom_value = customValueCallback,
            .parent_custom_value = parentCustomValueCallback,
            .attribute = attributeCallback,
            .guard = guardCallback,
            .unguard = unguardCallback,
            .would_cycle = wouldCycleCallback,
            .has_value = hasValueCallback,
            .query_value_matches = queryValueMatchesCallback,
            .numeric_value = numericValueCallback,
            .media = mediaCallback,
            .supports = supportsCallback,
            .base_appearance = baseAppearanceCallback,
            .environment = self.ctx.environment,
            .math = context,
            .functions = if (self.ctx.custom_functions != null) .{ .context = self, .find = findFunctionCallback } else null,
            .typed_value = typedValueCallback,
        };
    }

    fn parentValue(self: *const Builder, l: Longhand) Value {
        if (self.ctx.highlight) {
            // At the root: "the inherited value of color is currentColor",
            // which computes to itself: down the highlight chain it is each
            // highlight's own originating element's color
            // (highlight-currentcolor-computed-visited.html, Chrome 12/12).
            if (l == .color) {
                const current = if (self.ctx.highlight_parent) |p| p.flags.highlight_current_color else true;
                if (current) if (self.ctx.parent) |originating| {
                    self.style.flags.highlight_current_color = true;
                    return originating.get(.color);
                };
            }
            // §3.6: font-size, line-height and color-scheme (computed early,
            // through here) are the originating element's.
            if (highlight_copied.contains(l)) if (self.ctx.parent) |originating| return originating.get(l);
            if (self.ctx.highlight_parent) |p| return p.get(l);
            // Every other property at the root: its initial value.
            return computed_mod.initialComputed(l);
        }
        if (self.ctx.parent) |p| return p.get(l);
        return computed_mod.initialComputed(l);
    }

    /// The physical longhand a candidate's declaration sets, for this
    /// element's writing mode and direction.
    fn target(self: *const Builder, l: Longhand) Longhand {
        const lg = l.logical() orelse return l;
        return properties.physicalOf(lg, self.writing_mode, self.direction);
    }

    /// Cascade 5 sections 6-7.3: the specified value of physical longhand
    /// `l` - its cascaded value through `revert` and `revert-layer`, or its
    /// default. Borrowed (not retained).
    fn specified(self: *Builder, l: Longhand) Allocator.Error!Specified {
        var excluded = Exclusions{};
        defer excluded.positions.deinit(self.ctx.allocator);
        return self.specifiedExcluding(l, &excluded);
    }

    fn specifiedExcluding(self: *Builder, l: Longhand, excluded: *Exclusions) Allocator.Error!Specified {
        while (true) {
            const picked = (try self.pick(l, excluded)) orelse return self.defaulted(l);
            const winner = picked.candidate;
            switch (picked.assigned) {
                .value => |v| return .{ .value = .{ .value = v, .position = picked.position, .source = .{
                    .tree_scope = winner.source.tree_scope,
                    .tree_count_allowed = winner.source.tree_count_allowed,
                } } },
                .css_wide => |k| switch (k) {
                    .initial => return .{ .initial = {} },
                    .inherit => return .{ .inherit = {} },
                    .unset => return self.unset(l),
                    // "revert: ... user-agent origin: Equivalent to unset.
                    // ... author origin: Rolls back the cascaded value to the
                    // user level."
                    .revert => {
                        if (winner.source.origin == .user_agent) return self.unset(l);
                        excluded.revert_class_at_least = winner.source.origin.revertClass();
                    },
                    // "revert-layer: ... rolled back to the earlier layer, so
                    // that the specified value is calculated as if no rules
                    // were specified in the current cascade layer - or
                    // between its normal and important levels."
                    .revert_layer => excluded.add(winner),
                    // Cascade 5 7.3.6: "as if the current style rule had not
                    // been present at all" - every declaration of the rule
                    // (one matched block) is passed over.
                    .revert_rule => excluded.addRule(winner.source),
                },
            }
        }
    }

    fn unset(self: *const Builder, l: Longhand) Specified {
        // CSS Pseudo 4 §3.5: in a highlight pseudo-element every property
        // inherits from the parent's highlight.
        if (self.ctx.highlight) return .{ .inherit = {} };
        return if (l.inherited()) .{ .inherit = {} } else .{ .initial = {} };
    }

    fn defaulted(self: *const Builder, l: Longhand) Specified {
        return self.unset(l);
    }

    fn pick(self: *Builder, l: Longhand, excluded: *const Exclusions) Allocator.Error!?struct { candidate: Candidate, assigned: properties.Assigned, position: usize } {
        var position = self.index.heads[@backingInt(l)];
        while (position != CandidateIndex.none) : (position = self.index.links[position]) {
            const c = self.candidates[position];
            if (excluded.excludes(c) or std.mem.indexOfScalar(usize, excluded.positions.items, position) != null) continue;
            // Q17/Q23–25: unavailable cap-height/ascent cannot enter scalar
            // consumers. Only geometry lengths may remain unresolved; the
            // next retained candidate/default wins, with no hidden CSSOM history.
            const preflight = try self.resolvePending(c, l);
            const assigned = preflight.assigned;
            const geometry_length = geometryLength(l);
            // Q25/Q83/Q88: this is the single unavailable-input decision,
            // after pending substitution has selected just its live branch.
            // Q59/Q92: a null font View is defensive; unavailable scalar
            // inputs are already excluded by this same decision.
            const unavailable = preflight.unavailable or (assigned == .value and
                (assigned.value.needsUnavailableMetrics(geometry_length) or
                    (self.ctx.random_base == null and assigned.value.needsRandomBase()) or
                    (assigned.value == .font_size_adjust and assigned.value.font_size_adjust.fromFont() and
                        (self.ctx.font_metric_ratios == null or @import("font_request.zig").fromComputed(self.style) == null))));
            if (unavailable) continue;
            return .{ .candidate = c, .assigned = assigned, .position = position };
        }
        return null;
    }

    fn mapLogicalChains(self: *Builder) void {
        var logical = self.index.declared;
        logical.setIntersection(logical_longhands);
        var it = logical.iterator();
        while (it.next()) |l| self.index.merge(l, self.target(l));
    }

    fn forcedColorsActive(self: *const Builder) bool {
        return if (self.ctx.media_values) |mv| mv.forced_colors else false;
    }

    /// CSS Color Adjustment 1 §3.1: the UA-origin forced text color (what an
    /// empty author stylesheet would yield for `color`, inherited down
    /// descendants such as `<button><em>` and `<a><em>`).
    fn computeUAForcedColor(self: *Builder) Allocator.Error!computed_mod.ForcedColor {
        var position = self.index.heads[@backingInt(Longhand.color)];
        while (position != CandidateIndex.none) : (position = self.index.links[position]) {
            const c = self.candidates[position];
            if (c.source.origin != .user_agent) continue;
            const preflight = try self.resolvePending(c, .color);
            if (preflight.unavailable) continue;
            switch (preflight.assigned) {
                .value => |v| {
                    if (v == .color) {
                        if (v.color.systemKeyword()) |sys| return computed_mod.ForcedColor.fromSystemColor(sys);
                    }
                    break;
                },
                .css_wide => |k| switch (k) {
                    .initial => return .canvastext,
                    .inherit, .unset, .revert => break,
                    .revert_layer, .revert_rule => continue,
                },
            }
        }
        if (self.ctx.parent) |p| return p.flags.forced_color;
        return .canvastext;
    }

    /// CSS Color Adjustment 1 §3.1: in forced colors mode with
    /// `forced-color-adjust: auto`, `color-scheme` computes to `light dark`.
    /// Reuses an inherited `light dark` value without allocating.
    fn forceLightDarkColorScheme(self: *Builder) Allocator.Error!Value {
        const existing = self.style.get(.color_scheme);
        if (existing == .color_scheme and
            existing.color_scheme.support.light and
            existing.color_scheme.support.dark and
            !existing.color_scheme.support.only and
            existing.color_scheme.support.first == .light and
            std.mem.eql(u8, existing.color_scheme.text.bytes, "light dark"))
        {
            return existing;
        }
        var support: color_scheme_mod.Support = .{};
        support.add(.light);
        support.add(.dark);
        const text = try values.SharedText.create(self.ctx.allocator, "light dark");
        try self.style.set(.color_scheme, .{ .color_scheme = .{ .text = text, .support = support } });
        return self.style.get(.color_scheme);
    }

    fn run(self: *Builder) Allocator.Error!void {
        // CSS Variables 1: the custom property states first - any longhand,
        // the high-priority ones included, may substitute one, which then
        // resolves when it is first reached.
        try self.collectCustomStates();
        // HTML 15.5.16: an element that can have base appearance (a select,
        // a drop-down select's picker) computes `appearance` before any
        // longhand, so its -internal-auto-base() declarations pick with no
        // call back into the compute path (autoBaseChoice). Blink's
        // ResolveAutoBaseInto applies `appearance` first too. Elements that
        // cannot have it never compute it early: their base appearance is
        // the parent's bit alone.
        if (self.ctx.appearance_support != .none) try self.ensureAppearance();
        // The high-priority longhands: the mapping of logical ones, then
        // color-scheme (what every system color resolves against - Blink
        // applies it before color too), then font-size (em), then color
        // (currentcolor).
        self.writing_mode = (try self.computeAndStore(.writing_mode)).keyword;
        self.direction = (try self.computeAndStore(.direction)).keyword;
        self.mapLogicalChains();
        _ = try self.computeAndStore(.text_orientation);
        // CSS Color Adjustment 1 §3: when forced-colors is active, compute
        // `forced-color-adjust` before `color-scheme` and `color` (zero work
        // on default `forced-colors: none` pages).
        const forced_active = self.forcedColorsActive();
        if (forced_active) {
            self.style.flags.forced_colors_active = true;
            if (self.ctx.highlight) {
                // CSS Pseudo 4 §3.5: highlight pseudo-elements cannot set
                // forced-color-adjust; they honor their originating element.
                if (self.ctx.parent) |orig| {
                    self.style.flags.in_forced_colors_mode = orig.flags.in_forced_colors_mode;
                    self.style.flags.forced_color = orig.flags.forced_color;
                }
            } else {
                const fca = (try self.computeAndStore(.forced_color_adjust)).keyword;
                self.style.flags.in_forced_colors_mode = (fca == .auto);
                self.style.flags.forced_color = try self.computeUAForcedColor();
            }
        }
        const scheme_value = if (self.style.flags.in_forced_colors_mode)
            try self.forceLightDarkColorScheme()
        else
            try self.computeAndStore(.color_scheme);
        self.used_scheme = self.elementColorScheme(scheme_value);
        self.style.used_color_scheme = self.used_scheme;
        try self.ensureFontSize();
        try self.ensureLineHeight();
        // The custom properties not yet reached by a var(): after font-size
        // and line-height, which a registered one's font-relative units read
        // (Blink StyleCascade::Apply applies custom properties after
        // UpdateFont and line-height, pulling them in earlier on demand).
        try self.resolveCustomProperties();
        _ = try self.computeAndStore(.color);
        // Untouched longhands already hold their defaults: the style began
        // with the parent's inherited groups (default_path .inherit: the
        // parent's value, initialComputed at the root) and the initial
        // non-inherited ones (.initial: what compute(.initial) yields for an
        // allowlisted longhand). As Blink's StyleCascade, WebKit's Builder
        // (propertyIsPresent) and Stylo's cascade, only the declared
        // longhands are visited - a longhand with candidates, even all of
        // them later skipped, takes specified() - with the untouched ones
        // whose default must compute; in Longhand order, as before.
        var todo = self.index.declared;
        todo.setUnion(computed_when_untouched);
        todo.setIntersection(low_priority);
        if (forced_active) todo.remove(.forced_color_adjust);
        // `appearance` through its guard (computed already when an
        // -internal-auto-base() asked for it).
        if (todo.contains(.appearance)) {
            todo.remove(.appearance);
            try self.ensureAppearance();
        }
        var it = todo.iterator();
        while (it.next()) |l| _ = try self.computeAndStore(l);
        try self.adjust();
    }

    /// CSS Color Adjustment 1 2.2, the element color scheme of a computed
    /// color-scheme: `normal` is the page color scheme; any other value is
    /// the used color scheme of the color scheme support it names, given
    /// the user's preference (2.3). An inherited value is the parent's, and
    /// so is its result (Blink's ColorScheme::ApplyInherit copies it).
    fn elementColorScheme(self: *const Builder, v: Value) color_scheme_mod.Scheme {
        return switch (v) {
            .color_scheme => |c| color_scheme_mod.used(c.support, self.ctx.preferred_color_scheme),
            else => self.ctx.page_color_scheme,
        };
    }

    /// Compute `l` and store it (holding its own reference).
    fn computeAndStore(self: *Builder, l: Longhand) Allocator.Error!Value {
        var excluded = Exclusions{};
        defer excluded.positions.deinit(self.ctx.allocator);
        while (true) {
            var note: @import("math_values.zig").UnavailableNote = .{};
            const outer = self.ctx.container;
            defer self.ctx.container = outer;
            if (self.ctx.container) |*input| input.note = &note;
            const spec = try self.specifiedExcluding(l, &excluded);
            // Preflight may have skipped candidates. Only this winner's
            // computation contributes to its post-compute decision.
            note = .{};
            const computed = try self.compute(l, spec);
            const geometry_length = geometryLength(l);
            if (unavailableContainerInput(note, geometry_length)) {
                computed.release();
                invariant.assert(spec == .value, @src());
                // Q97: one indexed candidate, never its whole layer. The
                // set allocates only on this uncommon retry path.
                try excluded.positions.append(self.ctx.allocator, spec.value.position);
                continue;
            }
            try self.style.set(l, computed);
            return self.style.get(l);
        }
    }

    /// Section 4.4: the computed value of `l` from its specified value.
    /// The result holds a reference.
    fn compute(self: *Builder, l: Longhand, spec: Specified) Allocator.Error!Value {
        const v: Value = switch (spec) {
            // "inherit: the property's specified and computed values are the
            // inherited value."
            .inherit => {
                // The root's color has no parent to inherit from: "the
                // inherited value is the initial value" (Cascade 5 7.3.2),
                // CanvasText in the root's own color scheme.
                if (self.ctx.parent == null and l == .color) return self.computeValue(l, l.info().initial, .{});
                // CSS Color Adjustment 1 §3.2: `preserve-parent-color` in
                // forced colors mode computes inherited `color` to the parent's
                // used color value.
                if (l == .color and self.style.flags.forced_colors_active and !self.ctx.highlight and
                    self.style.keyword(.forced_color_adjust) == .preserve_parent_color)
                {
                    const used = self.ctx.parent.?.effectiveCurrentColor();
                    used.retain();
                    return .{ .color = used };
                }
                // Explicit inheritance of a non-inherited property (Blink
                // HasExplicitInheritance).
                if (!l.inherited()) self.record("parent_non_inherited");
                const p = self.parentValue(l);
                p.retain();
                return p;
            },
            // color's initial value, CanvasText, is resolved in the
            // element's color scheme (Chrome 151 and Safari 27.0.1 answer
            // white for `color: initial` under `only dark`; Firefox 144
            // black).
            .initial => if (l == .color or l == .justify_items) l.info().initial else computed_mod.initialComputed(l),
            .value => |v| v.value,
        };
        const source: ValueSource = switch (spec) {
            .value => |specified_value| specified_value.source,
            .initial, .inherit => .{},
        };
        return self.computeValue(l, v, source);
    }

    fn fontSize(self: *const Builder) f64 {
        return self.style.get(.font_size).length.value;
    }

    fn computeValue(self: *Builder, l: Longhand, v: Value, source: ValueSource) Allocator.Error!Value {
        // Fonts4 §2.7: resolve the pending system value before the scalar
        // font-size/weight/width paths, retaining no borrowed provider data.
        if (v == .font_system) {
            self.record("system_font");
            const selected = try @import("font_system.zig").compute(self.ctx.allocator, self.ctx.system_fonts, v.font_system, l);
            defer selected.release();
            return self.computeValue(l, selected, source);
        }
        switch (l) {
            // Viewport 1 §3.1: "as specified, but with <percentage>
            // converted to the equivalent <number>". normal and 0 compute to
            // 1 in all three browsers (zoom-computed.html 13/13, wpt.fyi
            // 2026-11-11): golden rule 2. A calc() computes first and
            // returns here as its number.
            .zoom => switch (v) {
                .keyword => return .{ .number = 1 },
                .number => |n| return .{ .number = if (n == 0) 1 else n },
                .length => |len| return .{ .number = if (len.value == 0) 1 else len.value / 100 },
                else => {},
            },
            // Text Size Adjust 1 §2. Chrome, the one browser shipping the
            // unprefixed property, computes none to 100%
            // (text-size-adjust-computed.html 6/6): golden rule 2.
            .text_size_adjust => if (v.isKeyword(.none)) return .{ .length = Length.percent(100) },
            // Compat §3.4.6.3: <line-width> computes to an absolute length.
            // Chrome and Safari make thin, medium and thick 1/48, 3/48 and
            // 5/48 of the font size (Blink StyleBuilderConverter::
            // ConvertTextStrokeWidth, WebKit's convertTextStrokeWidth: the
            // border widths as ems); Firefox uses the border's 1, 3 and 5px.
            // Golden rule 2: the majority.
            ._webkit_text_stroke_width => if (v == .keyword) {
                const lines: f64 = switch (v.keyword) {
                    .thin => 1,
                    .thick => 5,
                    else => 3,
                };
                return Value.px(lines / 48 * self.fontSize());
            },
            else => {},
        }
        if (v == .box_numeric) return .{ .box_numeric = try v.box_numeric.compute(self.ctx.allocator, self.computationContext(l, v, source)) };
        // Gaps 1 §§4.1-4.3: each value as a plain value of `l` computes.
        if (v == .gap_list) return .{ .gap_list = try v.gap_list.compute(self.ctx.allocator, l, ComponentContext.init(self, source)) };
        // Color HDR 1 §3.3: a mix computes to its normalized percentages.
        if (v == .dynamic_range) return v.dynamic_range.compute(self.ctx.allocator, ComponentContext.init(self, source));
        if (v == .animation_list) {
            // CSS Scoping 1 tree-scoped references: animation-name keeps the
            // tree scope of its winning declaration (as font-family's named
            // families do, below), for the @keyframes lookup (lane anim1 C2).
            // List.compute stamps it on the list it makes and never writes
            // the declared list, which an unchanged list computes to (one
            // block can be matched from two trees: lane style1 b2).
            const scope: TreeScopeRef = if (l == .animation_name) source.tree_scope else .{};
            return .{ .animation_list = try v.animation_list.compute(self.ctx.allocator, self.computationContext(l, v, source), scope) };
        }
        if (v == .transform) return .{ .transform = try v.transform.compute(self.ctx.allocator, self.computationContext(l, v, source)) };
        if (v == .transform_list) return .{ .transform_list = try v.transform_list.compute(self.ctx.allocator, self.computationContext(l, v, source)) };
        if (v == .transform_origin) return .{ .transform_origin = try v.transform_origin.compute(self.ctx.allocator, self.computationContext(l, v, source)) };
        if (v == .grid_line) return .{ .grid_line = try v.grid_line.compute(self.ctx.allocator, self.computationContext(l, v, source)) };
        if (v == .counters) return .{ .counters = try v.counters.compute(self.ctx.allocator, self.computationContext(l, v, source)) };
        if (v == .palette_mix) return v.palette_mix.compute(self.ctx.allocator, self.computationContext(l, v, source));
        if (v == .motion_path) return .{ .motion_path = try v.motion_path.compute(self.ctx.allocator, ComponentContext.init(self, source), self.computationContext(l, v, source)) };
        if (v == .motion_rotation) return v.motion_rotation.compute(self.ctx.allocator, self.computationContext(l, v, source));
        if (v == .grid_tracks) return .{ .grid_tracks = try v.grid_tracks.compute(self.ctx.allocator, self.computationContext(l, v, source)) };
        if (v == .caret_pair) return .{ .caret_pair = try v.caret_pair.compute(self.ctx.allocator, .{
            .scheme = self.used_scheme,
            .math = self.computationContext(l, v, source),
            .forced_colors = self.style.flags.forced_colors_active,
        }) };
        if (v == .color) {
            // CSS Pseudo 4 §3.5: a highlight's `color: currentcolor` keeps
            // its currentColor for the highlights that inherit it.
            if (l == .color and self.ctx.highlight and v.color == .current) self.style.flags.highlight_current_color = true;
            // Color4 §6.4: currentcolor in color inherits. Every other
            // destination keeps it symbolic until the receiving element
            // resolves the value, including nested expression origins.
            var root_color: ?values.Color = null;
            defer if (root_color) |color| color.release();
            const current: ?values.Color = if (l != .color) null else if (self.ctx.parent) |parent|
                (if (self.style.flags.forced_colors_active and !self.ctx.highlight and
                    self.style.keyword(.forced_color_adjust) == .preserve_parent_color)
                    parent.effectiveCurrentColor()
                else
                    parent.get(.color).color)
            else blk: {
                // Cascade5 §7.3.2: the root inherits its initial color in
                // its own scheme, including a nested currentcolor origin.
                root_color = try l.info().initial.color.resolveComputed(self.ctx.allocator, .{
                    .scheme = self.used_scheme,
                    .forced_colors = self.style.flags.forced_colors_active,
                });
                break :blk root_color;
            };
            return .{ .color = try v.color.resolveComputed(self.ctx.allocator, .{
                .scheme = self.used_scheme,
                .current = current,
                .math = self.computationContext(l, v, source),
                .forced_colors = self.style.flags.forced_colors_active,
            }) };
        }

        if (v == .sizing_function) {
            const argument = try self.computeValue(l, v.sizing_function.argument, source);
            errdefer argument.release();
            return .{ .sizing_function = try values.SizingFunction.create(self.ctx.allocator, argument) };
        }
        if (v == .alignment) {
            const parent = if (self.ctx.parent) |p| p.get(l) else null;
            return .{ .alignment = v.alignment.computed(if (parent) |p| if (p == .alignment) p.alignment else null else null) };
        }
        if (v == .position_area) return .{ .position_area = v.position_area.computed() };
        if (v == .try_fallbacks) {
            v.retain();
            return .{ .try_fallbacks = .{ .list = v.try_fallbacks.list, .computed = true } };
        }
        if (v == .calculation) {
            const expression = try v.calculation.compute(self.ctx.allocator, self.computationContext(l, v, source));
            if (expression.computedNumber()) |number| {
                defer expression.unref();
                const scalar: Value = switch (number.unit) {
                    .number => if (expression.grammar.kind == .integer)
                        .{ .integer = @intFromFloat(number.value) }
                    else
                        .{ .number = number.value },
                    .px => Value.px(number.value),
                    .percent => .{ .length = Length.percent(number.value) },
                    else => {
                        // No scalar longhand currently consumes other dimensions.
                        expression.ref();
                        return .{ .calculation = expression };
                    },
                };
                return self.computeValue(l, scalar, source);
            }
            return .{ .calculation = expression };
        }
        if (l == .outline_width or l == .column_rule_width or l == .row_rule_width) {
            // UI 4 §3.4 computes width independently of outline-style:none.
            // Multicol 1 §4.4 likewise retains an undrawn rule's width.
            const px: f64 = switch (v) {
                .keyword => |k| switch (k) {
                    .thin => 1,
                    .thick => 5,
                    else => 3,
                },
                .length => |len| self.absolute(len, l),
                else => 0,
            };
            return Value.px(snapBorderWidth(px));
        }
        switch (l) {
            // Writing Modes 4 §5.1: retain the legacy spelling only until
            // computation (Blink/Gecko ship it; their specified forms differ).
            .text_orientation => if (v.isKeyword(.sideways_right)) return Value.kw(.sideways),
            // Legacy box-orient aliases are physical, not writing-mode relative.
            ._webkit_box_orient => {
                if (v.isKeyword(.inline_axis)) return Value.kw(.horizontal);
                if (v.isKeyword(.block_axis)) return Value.kw(.vertical);
            },
            // Q31/probe31: retain Chrome/Safari's specified overlay spelling,
            // then compute auto on all four axes as every browser does.
            .overflow_x, .overflow_y, .overflow_block, .overflow_inline => if (v.isKeyword(.overlay)) return Value.kw(.auto),
            // Overflow 5 §3.1.3: the omitted mode computes to links (Q12).
            .scroll_marker_group => if (v == .box_keywords) {
                var pair = v.box_keywords;
                if (pair.second == null) pair.second = .links;
                return .{ .box_keywords = pair };
            },
            .content => {
                if (v == .content) {
                    if (try v.content.compute(self.ctx.allocator, self.ctx.content_attributes)) |content| {
                        defer content.unref();
                        return .{ .content = try content.computeImages(self.ctx.allocator, ComponentContext.init(self, source)) };
                    }
                    // A guaranteed-invalid attr() invalidates the entire
                    // non-inherited declaration at computed-value time.
                    return self.computeValue(.content, Value.kw(.normal), source);
                }
                if (v.isKeyword(.normal)) if (self.ctx.pseudo) |pseudo| {
                    if (std.mem.eql(u8, pseudo, "before") or std.mem.eql(u8, pseudo, "after")) return Value.kw(.none);
                };
                // CSSOM exposes normal on ordinary elements in Chrome,
                // Firefox and Safari (CSS Content's contents is a used rule).
                return v;
            },
            .fill, .stroke => return @import("svg_paint.zig").compute(v, self.ctx.allocator, .{
                .scheme = self.used_scheme,
                .math = self.computationContext(l, v, source),
                .forced_colors = self.style.flags.forced_colors_active,
            }),
            .stroke_width => if (v == .number) return Value.px(v.number),
            // SVG 2 §13.5.7: a <number> stroke-dashoffset is a px length.
            .stroke_dashoffset => if (v == .number) return Value.px(v.number),
            // Lists 3 §3.3: a counter-style name keeps the tree scope that
            // named it (list_values.ScopedName). The document's scope (0)
            // stays the plain name: no allocation for the common case, and
            // a plain name never equals a scoped one.
            .list_style_type => if (v == .text and source.tree_scope.serial != 0 and @import("list_values.zig").namesCounterStyle(v.text.bytes))
                return .{ .scoped_name = try @import("list_values.zig").ScopedName.create(self.ctx.allocator, v.text, source.tree_scope) },
            // SVG 2 §13.5.6: "numbers converted to absolute lengths first".
            .stroke_dasharray => if (v == .number) return Value.px(v.number),
            // Borders 4 §3.7: "the corresponding superellipse() value".
            .corner_top_left_shape, .corner_top_right_shape, .corner_bottom_right_shape, .corner_bottom_left_shape, .corner_start_start_shape, .corner_start_end_shape, .corner_end_start_shape, .corner_end_end_shape => if (v == .keyword) {
                if (@import("corner_shape_values.zig").parameter(v.keyword)) |k| return .{ .number = k };
            },
            .font_size => return Value.px(self.computeFontSize(v)),
            .font_weight => return .{ .number = self.computeFontWeight(v) },
            .font_width => return @import("font_width.zig").compute(v),
            // CSS Writing Modes 4 §3.2.1.1: the obsolete SVG 1.1 values
            // compute to horizontal-tb (lr, lr-tb, rl, rl-tb) and vertical-rl
            // (tb, tb-rl).
            .writing_mode => if (v == .keyword) switch (v.keyword) {
                .lr, .lr_tb, .rl, .rl_tb => return Value.kw(.horizontal_tb),
                .tb, .tb_rl => return Value.kw(.vertical_rl),
                else => {},
            },
            // CSS Text4 §8.2: normal is zero in the computed value.
            .letter_spacing => if (v.isKeyword(.normal)) return Value.px(0),
            // CSS Text4 §8.1: normal computes to zero before inheritance.
            .word_spacing => if (v.isKeyword(.normal)) return Value.px(0),
            // Inline3 §4.2.3.1: Q12 C/S computed split resolves by the spec.
            .baseline_shift => if (v.isKeyword(.baseline)) return Value.px(0),
            .text_align, .text_align_last => return @import("text_values.zig").computeAlignment(l, v, if (self.ctx.is_root) null else self.ctx.parent),
            // Generated Content 3 §4.1 match-parent: "If the inherited value
            // is auto, computes to the content language of the parent ...
            // [which] serializes as match-parent. Otherwise, computes to the
            // inherited value." A content language is kept as the keyword
            // match-parent, so a parent's content language is inherited as
            // one too. The root's inherited value is the initial value, auto.
            .quotes => if (v.isKeyword(.match_parent)) {
                const inherited = self.parentValue(l);
                if (inherited.isKeyword(.auto) or inherited.isKeyword(.match_parent)) return Value.kw(.match_parent);
                inherited.retain();
                return inherited;
            },
            // CSS Shapes 1 §6.2 shares opacity's computed [0,1] clamp, and
            // so do Fill and Stroke 3's fill-opacity and stroke-opacity, SVG
            // 2's stop-opacity and Filter Effects 1's flood-opacity ("the
            // specified value converted to a number, clamped to [0,1]").
            .opacity, .shape_image_threshold, .fill_opacity, .stroke_opacity, .stop_opacity, .flood_opacity => return .{ .number = std.math.clamp(v.number, 0, 1) },
            // MathML Core §3.1: from the inherited math-depth (and, for
            // auto-add, math-style).
            .math_depth => {
                const inherited = self.parentValue(.math_depth);
                const depth: i32 = if (inherited == .integer) inherited.integer else 0;
                if (@import("math_depth.zig").compute(v, depth, self.parentValue(.math_style).isKeyword(.compact))) |n| return .{ .integer = n };
            },
            .line_height => switch (v) {
                .length => |len| if (len.unit == .percent) return Value.px(len.value / 100 * self.fontSize()),
                else => {},
            },
            .border_top_width, .border_right_width, .border_bottom_width, .border_left_width => {
                const px: f64 = switch (v) {
                    .keyword => |k| switch (k) {
                        .thin => 1,
                        .thick => 5,
                        else => 3,
                    },
                    .length => |len| self.absolute(len, l),
                    else => 0,
                };
                return Value.px(snapBorderWidth(px));
            },
            else => {},
        }
        switch (v) {
            .length => |len| {
                if (len.unit == .percent) return v;
                return Value.px(self.absolute(len, l));
            },
            .indent => |indent| {
                const offset = try self.computeValue(.margin_left, indent.offset, source);
                defer offset.release();
                return .{ .indent = try @import("text_indent.zig").Indent.create(self.ctx.allocator, offset, indent.flags) };
            },
            .filter => |value| return .{ .filter = try value.compute(self.ctx.allocator, ComponentContext.init(self, source)) },
            .box_shadow => |value| return .{ .box_shadow = try value.compute(self.ctx.allocator, ComponentContext.init(self, source)) },
            .text_values => |value| return .{ .text_values = try value.compute(self.ctx.allocator, ComponentContext.init(self, source)) },
            .decoration_keywords => |value| return value.compute(self.style.keyword(.writing_mode)).value(),
            .text_shadow => |value| return .{ .text_shadow = try value.compute(self.ctx.allocator, ComponentContext.init(self, source)) },
            .shape => |value| return .{ .shape = try value.compute(self.ctx.allocator, ComponentContext.init(self, source)) },
            .corner_radius => |value| return .{ .corner_radius = try value.compute(self.ctx.allocator, ComponentContext.init(self, source)) },
            .image_resolution => |value| return .{ .image_resolution = try value.compute(self.ctx.allocator, self.computationContext(l, v, source)) },
            .image_position => |value| return .{ .image_position = try value.compute(self.ctx.allocator, ComponentContext.init(self, source)) },
            .image_size => |value| return .{ .image_size = try value.compute(self.ctx.allocator, ComponentContext.init(self, source)) },
            .image_quad => |value| return .{ .image_quad = try value.compute(self.ctx.allocator, ComponentContext.init(self, source)) },
            .layers => |value| return .{ .layers = try value.compute(self.ctx.allocator, l, ComponentContext.init(self, source)) },
            .image => |value| return value.compute(self.ctx.allocator, self.used_scheme, ComponentContext.init(self, source)),
            .cursor => |value| return .{ .cursor = try value.compute(self.ctx.allocator, ComponentContext.init(self, source)) },
            .image_axis => |value| return .{ .image_axis = try value.compute(self.ctx.allocator, if (l == .background_position_x) 0 else 1, ComponentContext.init(self, source)) },
            .font_oblique => |value| return value.compute(self.ctx.allocator, self.computationContext(l, v, source)),
            .font_settings => |value| return .{ .font_settings = try value.compute(self.ctx.allocator, self.computationContext(l, v, source)) },
            .font_family => |family| return .{ .font_family = try family.capture(self.ctx.allocator, source.tree_scope) },
            .font_size_adjust => |font_adjust| return switch (try font_adjust.compute(self.ctx.allocator, self.computationContext(l, v, source), self.metricRatios(font_adjust), @import("font_request.zig").fromComputed(self.style))) {
                .value => |computed| computed,
                // The single unavailable decision skips real unavailable
                // candidates. Q87: a defensive failure computes as unset,
                // which for this inherited longhand is compute(.inherit):
                // the parent's value, retained. Written out rather than
                // calling compute(): a compute <-> computeValue recursion
                // stopped LLVM inlining compute into computeAndStore and
                // slowed every longhand of every element (Q212, lesson
                // debugging-a-hot-path-cost-can-be-a-call-graph-shape-...).
                .unavailable => blk: {
                    comptime std.debug.assert(Longhand.font_size_adjust.inherited());
                    const inherited = self.parentValue(l);
                    inherited.retain();
                    break :blk inherited;
                },
            },
            else => {
                v.retain();
                return v;
            },
        }
    }

    fn usedLineHeight(style: *const ComputedStyle) f64 {
        const em = style.get(.font_size).length.value;
        return switch (style.get(.line_height)) {
            .number => |n| n * em,
            .length => |length| length.value,
            else => em * 1.2, // Existing normal-line-height estimate, Q17.
        };
    }

    fn pendingTreeCounts(raw: *anyopaque) @import("math_values.zig").TreeCounts {
        const self: *Builder = @ptrCast(@alignCast(raw));
        self.record("tree_counts");
        if (self.cached_tree_counts == null) {
            self.cached_tree_counts = if (self.ctx.tree_counts) |provider| provider.get(provider.context) else .{ .index = 1, .count = 1 };
        }
        return self.cached_tree_counts.?;
    }

    /// Values 5 §10: the source restriction belongs to the winning value,
    /// including every nested expression. No inherited value is recomputed.
    fn computationContext(self: *Builder, l: Longhand, v: Value, source: ValueSource) @import("math_values.zig").Context {
        var context = self.mathContext(l);
        if (v.needsTreeCounts()) {
            if (!source.tree_count_allowed) {
                context.tree_counts = .{ .index = 0, .count = 0 };
            } else {
                self.record("tree_counts");
                if (self.cached_tree_counts == null) {
                    self.cached_tree_counts = if (self.ctx.tree_counts) |provider|
                        provider.get(provider.context)
                    else
                        .{ .index = 1, .count = 1 };
                }
                context.tree_counts = self.cached_tree_counts;
            }
        }
        return context;
    }

    fn mathContext(self: *const Builder, l: Longhand) @import("math_values.zig").Context {
        // Values 4 §6.1.1: font-affecting properties use parent metrics;
        // line-height additionally uses its parent's lh to avoid a cycle.
        const font_affecting = @import("font_values.zig").isFontAffecting(l);
        const parent_em = self.parentValue(.font_size).length.value;
        const em = if (font_affecting) parent_em else self.fontSize();
        const parent_lh = if (self.ctx.parent) |parent| usedLineHeight(parent) else 19.2;
        const own_lh = if (font_affecting or l == .line_height) parent_lh else usedLineHeight(self.style);
        const root_self = self.ctx.is_root and !font_affecting;
        const root_em = if (root_self) self.fontSize() else self.ctx.root_font_size;
        const mode = if (font_affecting) self.parentValue(.writing_mode).keyword else self.writing_mode;
        const orientation = if (font_affecting) self.parentValue(.text_orientation).keyword else self.style.keyword(.text_orientation);
        return .{
            .random_base = self.ctx.random_base,
            .container = self.ctx.container,
            .font_size = em,
            .root_font_size = root_em,
            .line_height = own_lh,
            .root_line_height = if (self.ctx.is_root)
                (if (font_affecting or l == .line_height) parent_lh else own_lh)
            else
                self.ctx.root_line_height orelse self.ctx.root_font_size * 1.2,
            .vertical = mode == .vertical_rl or mode == .vertical_lr,
            .upright = orientation == .upright,
            .root_vertical = if (root_self) self.writing_mode == .vertical_rl or self.writing_mode == .vertical_lr else self.ctx.root_vertical,
            .root_upright = if (root_self) self.style.keyword(.text_orientation) == .upright else self.ctx.root_upright,
            .viewport_vertical = self.writing_mode != .horizontal_tb,
            .viewport_width = self.ctx.viewport_width,
            .viewport_height = self.ctx.viewport_height,
            .percentage_basis = if (l == .font_size) parent_em else if (l == .line_height) self.fontSize() else null,
        };
    }

    /// CSS Values 4 section 6: a length's absolute value, in px, its em
    /// the element's own font size.
    fn absolute(self: *const Builder, len: Length, l: Longhand) f64 {
        if (len.unit == .px) return len.value;
        const unit: @import("math_values.zig").Unit = switch (len.unit) {
            .Q => .q,
            inline else => |u| @field(@import("math_values.zig").Unit, @tagName(u)),
        };
        return self.mathContext(l).resolve(.{ .value = len.value, .unit = unit }).value;
    }

    /// CSS Fonts 4 2.5 font-size, against the parent's computed size. The
    /// absolute-size table is the browsers' (Chrome, Firefox and Safari all
    /// answer 9/10/13/16/18/24/32/48px at a medium of 16px), and larger /
    /// smaller scale by their 1.2.
    fn computeFontSize(self: *const Builder, v: Value) f64 {
        const parent = self.parentValue(.font_size).length.value;
        return switch (v) {
            .keyword => |k| switch (k) {
                .xx_small => 9,
                .x_small => 10,
                .small => 13,
                .medium => 16,
                .large => 18,
                .x_large => 24,
                .xx_large => 32,
                .xxx_large => 48,
                .larger => parent * 1.2,
                .smaller => parent / 1.2,
                else => 16,
            },
            // "Percentages: refer to parent element's font size"; em and ex
            // likewise refer to the parent's font.
            .length => |len| self.absolute(len, .font_size),
            else => parent,
        };
    }

    /// CSS Fonts 4 2.4: normal and bold are 400 and 700; bolder and
    /// lighter are relative to the inherited weight, by its table.
    fn computeFontWeight(self: *const Builder, v: Value) f64 {
        const inherited = self.parentValue(.font_weight).number;
        return switch (v) {
            .number => |n| n,
            .keyword => |k| switch (k) {
                .normal => 400,
                .bold => 700,
                .bolder => if (inherited < 350) 400 else if (inherited < 550) 700 else if (inherited < 900) 900 else inherited,
                .lighter => if (inherited < 100) inherited else if (inherited < 550) 100 else if (inherited < 750) 400 else 700,
                else => 400,
            },
            else => 400,
        };
    }

    /// The adjustments between computed values.
    fn adjust(self: *Builder) Allocator.Error!void {
        const s = self.style;
        // Position 4 §3.1 "Top Layer Styling", for an element rendered in
        // the top layer (§3.3: in it, with overlay auto) and its ::backdrop:
        // "If its specified display property is contents, it computes to
        // block. If its specified position property is not absolute or
        // fixed, it computes to absolute." (Blink StyleAdjuster::
        // AdjustStyleForTopLayer; dialog top-layer-position.html passes in
        // Chrome 157, Firefox 160, Safari 27.2, fullscreen-display-contents
        // in Chrome and Firefox - wpt.fyi 6bdc2d37fd.)
        // Not the root element, and not a display:none box, as Blink's
        // StyleAdjuster::AdjustComputedStyle (`!is_document_element`, "the
        // fullscreen.css doesn't apply any style to them"; Gecko's UA sheet
        // puts only :not(:root):fullscreen in its top layer).
        const rendered_in_top_layer = self.ctx.top_layer and !self.ctx.is_root and s.display().box != .none and blk: {
            const overlay = if (self.ctx.pseudo != null)
                (if (self.ctx.parent) |p| p.keyword(.overlay) else .none)
            else
                s.keyword(.overlay);
            break :blk overlay == .auto;
        };
        if (rendered_in_top_layer) {
            const specified_position = s.keyword(.position);
            if (specified_position != .absolute and specified_position != .fixed) try s.set(.position, Value.kw(.absolute));
            if (s.display().box == .contents) try s.set(.display, .{ .display = Display.block_flow });
        }
        // CSS 2.1 9.7: "if position has the value absolute or fixed, ... the
        // computed value of float is none, and display is set according to
        // the table below" - blockified (Display 4 2.7).
        const position = s.keyword(.position);
        const out_of_flow = position == .absolute or position == .fixed;
        if (out_of_flow) try s.set(.float, Value.kw(.none));
        const floated = s.keyword(.float) != .none;
        var display = s.display();
        // "A parent with a grid or flex display value blockifies the box's
        // display type."
        const parent_blockifies = if (self.ctx.parent) |p| blockifiesChildren(p) else false;
        if (self.ctx.is_root or out_of_flow or floated or parent_blockifies) display = display.blockified();
        // HTML 15.3.13: a rendered legend's display "is expected to behave as
        // if its computed value was blockified. This does not change the
        // computed value." Chrome and Safari blockify the COMPUTED display of
        // every legend element, in a fieldset or not, except display:
        // contents: Blink StyleAdjuster::AdjustStyleForHTMLElement
        // (style_adjuster.cc; its comment concedes that HTML wants the
        // computed value left alone), WebKit Style::Adjuster::adjust
        // (`legendTag`). Gecko follows HTML. No newer spec is involved, so
        // the majority decides (golden rule 2): html/rendering/.../legend-display.html Chrome 28/80,
        // Firefox 80/80, Safari 28/80; css/css-transitions/starting-style-
        // adjustment.html, whose starting style display: inline must
        // blockify, passes in all three (wpt.fyi 2358bd4835).
        if (self.ctx.blockify_display and display.box != .contents) display = display.blockified();
        // Display 4 2.8: "a display of contents computes to block on the root
        // element."
        if (self.ctx.is_root and display.box == .contents) display = Display.block_flow;
        // Overflow 4 §5.3: clamping a vertical legacy box converts it after
        // blockification; its already-computed outer type is preserved.
        if (s.keyword(.@"continue") != .normal and s.keyword(._webkit_box_orient) == .vertical and
            display.box == .normal and display.legacy_webkit_box)
        {
            display.inner = .flow_root;
            display.legacy_webkit_box = false;
        }
        try s.set(.display, .{ .display = display });

        // Contain 2 §2: aliases share the computed flag set and shortest
        // serialization. No layout state or allocation is needed here.
        const containment = s.get(.contain).containment.computed();
        try s.set(.contain, .{ .containment = containment });
        const parent_box = if (self.ctx.parent) |p| p.box_context else .other;
        s.box_context = if (parent_box == .suppressed or display.box == .none)
            .suppressed
        else if (display.box == .contents)
            parent_box
        else if (display.inner == .grid)
            .grid
        else
            .other;
        // Grid 2 §9: a subgrid must be an in-flow grid item and cannot
        // establish an independent formatting context. Contain 2 §§3.3,
        // 3.5 and §4: layout/paint containment, including content-visibility.
        const content_visibility = s.keyword(.content_visibility);
        const independent = containment.layout or containment.paint or content_visibility == .auto or content_visibility == .hidden;
        s.flags.subgrid_ineligible = s.box_context != .suppressed and display.box == .normal and display.inner == .grid and
            (parent_box != .grid or out_of_flow or independent);

        // Overflow 3 §3.1: visible computes to auto when either axis is
        // scrollable. The current rule keeps clip as clip (row125 Q13).
        const ox = s.keyword(.overflow_x);
        const oy = s.keyword(.overflow_y);
        const x_plain = ox == .visible or ox == .clip;
        const y_plain = oy == .visible or oy == .clip;
        if (!x_plain or !y_plain) {
            try s.set(.overflow_x, Value.kw(fixOverflow(ox)));
            try s.set(.overflow_y, Value.kw(fixOverflow(oy)));
        }

        // HTML 15.5.16: whether the element is rendered with base appearance
        // - a base-select select, its picker when the select is one, and
        // what they contain (Blink StyleAdjuster's InBaseAppearance: set on
        // an element that supports base appearance and has it, inherited,
        // cleared on one that supports it and does not).
        s.flags.in_base_appearance = self.hasBaseAppearance();

        // CSS Color Adjustment 1 §3.1: computed-value adjustments in forced
        // colors mode when `forced-color-adjust` is `auto` (Blink StyleAdjuster
        // / StyleCascade; zero cost when `forced-colors: none`).
        if (s.flags.in_forced_colors_mode) {
            if (!s.get(.box_shadow).isKeyword(.none)) try s.set(.box_shadow, Value.kw(.none));
            if (!s.get(.text_shadow).isKeyword(.none)) try s.set(.text_shadow, Value.kw(.none));
            const bg_image = s.get(.background_image);
            if (!bg_image.isKeyword(.none) and bg_image.resourceUrls().len == 0) try s.set(.background_image, Value.kw(.none));
            if (!s.get(.scrollbar_color).isKeyword(.auto)) try s.set(.scrollbar_color, Value.kw(.auto));
            // accent-color: CSS Color Adjustment 1 §3.1 ("Additionally") says
            // it "computes to auto", unconditionally (the Editor's Draft of
            // 2026-10-30 too). Crane keeps a system color, as Chromium does,
            // because WPT forced-colors-mode/forced-colors-mode-50.html (in
            // the worklist) asserts that exception - the user's ruling
            // smalls3-12 (GitHub #72, 2026-12-01), which replaced smalls3-11
            // ("auto", the spec) once it showed that file would fail and
            // block. The two browsers that ship a forced colors mode split:
            // Chromium 1a444eb868a0 core/css/resolver/style_adjuster.cc
            // AdjustForForcedColorsMode resets it only when ShouldForceColor
            // (core/style/computed_style.h: not
            // IsSystemColorIncludingDeprecated); Gecko 364f744e37ec follows
            // the spec, reverting every author accent-color
            // (servo/components/style/properties/longhands.toml
            // `ignored_when_colors_disabled`, cascade.rs
            // tweak_when_ignoring_colors - "we ignore accent-color in
            // high-contrast-mode anyways"). WebKit has no forced colors mode
            // (c5a00e68aeab css/query/MediaQueryFeatures.cpp: forced-colors
            // always matches none). wpt.fyi runs do not turn forced colors
            // on, so all three show 0/1 there (2358bd4835, fe0710b861).
            const accent = s.get(.accent_color);
            if (accent == .color and !accent.color.isSystemColor()) try s.set(.accent_color, Value.kw(.auto));
            const fve = s.get(.font_variant_emoji);
            if (fve.isKeyword(.normal) or (fve == .text and std.mem.eql(u8, fve.text.bytes, "unicode"))) {
                const text = try values.SharedText.create(self.ctx.allocator, "text");
                try s.set(.font_variant_emoji, .{ .text = text });
            }
        }
    }
};

/// "A parent with a grid or flex display value blockifies the box's display
/// type" (Display 4 2.7): what adjust() reads of the parent's display, and
/// what a matched-properties cache hit compares (Blink
/// StyleAdjuster::IsCacheCompatible: the layout parent's blockifying).
pub fn blockifiesChildren(parent: *const ComputedStyle) bool {
    const pd = parent.display();
    return pd.box == .normal and (pd.inner == .flex or pd.inner == .grid);
}

fn fixOverflow(k: Keyword) Keyword {
    return switch (k) {
        .visible => .auto,
        else => k,
    };
}

/// CSS Values 4 "snap as a border width" at a device pixel ratio of 1: a
/// width between 0 and 1px is 1px, a larger one is floored.
fn snapBorderWidth(px: f64) f64 {
    if (px <= 0) return 0;
    if (px < 1) return 1;
    return @floor(px);
}

// Conditional Rules 5 §7 / Q136: geometry lengths may retain an unresolved
// eligible-container unit. Preflight and post-compute retry use the same
// classification, including compound values with geometry-length components.
fn geometryLength(l: Longhand) bool {
    return switch (l.info().grammar) {
        .length_percentage_auto, .length_percentage_nonneg, .size, .max_size, .line_width, .gap, .signed_length, .fit_tolerance => true,
        .column_size, .scroll_padding, .shape_outside, .transform_list, .transform_origin, .perspective => true,
        .box_overflow => l == .overflow_clip_margin,
        .gap_rule => l == .column_rule_width or l == .row_rule_width,
        .gap_inset => true,
        .table_spacing => true,
        .block_step_size => true,
        .object_view_box => true,
        .motion_position, .motion_path, .motion_distance => true,
        .image_position => l == .perspective_origin,
        else => false,
    };
}

/// Q25/Q95: unavailable inputs may remain only in a geometry length.
/// All scalar placeholders are discarded before any value is stored.
fn unavailableContainerInput(note: @import("math_values.zig").UnavailableNote, geometry_length: bool) bool {
    return note.scalar or (note.retained_length and !geometry_length);
}

const Specified = union(enum) {
    value: struct { value: Value, source: ValueSource, position: usize },
    initial,
    inherit,
};

const Exclusions = struct {
    /// Q97: exact indexed winners rejected after computation, stack-owned
    /// by the caller. Unlike revert-layer, this has no fixed depth limit.
    positions: std.ArrayList(usize) = .empty,
    /// Candidates of this revert class or later are discarded (`revert`).
    revert_class_at_least: u4 = 15,
    /// (origin, layer, important) levels `revert-layer` discarded.
    layers: [8]Level = undefined,
    count: usize = 0,
    /// The rules (matched blocks, by their Source) `revert-rule` discarded.
    rules: [8]*const Source = undefined,
    rule_count: usize = 0,

    const Level = struct { origin: Origin, layer: u16, important: bool };

    fn add(self: *Exclusions, c: Candidate) void {
        self.addLevel(c.source.*, c.decl.important);
    }

    fn addLevel(self: *Exclusions, source: Source, important: bool) void {
        if (self.count == self.layers.len) {
            // Deeper than any real chain: discard the whole origin.
            self.revert_class_at_least = @min(self.revert_class_at_least, source.origin.revertClass());
            return;
        }
        self.layers[self.count] = .{ .origin = source.origin, .layer = source.layer, .important = important };
        self.count += 1;
    }

    fn addRule(self: *Exclusions, source: *const Source) void {
        if (self.rule_count == self.rules.len) {
            // Deeper than any real chain: discard the rule's whole layer.
            self.addLevel(source.*, false);
            return;
        }
        self.rules[self.rule_count] = source;
        self.rule_count += 1;
    }

    fn excludes(self: *const Exclusions, c: Candidate) bool {
        return self.excludesSource(c.source, c.decl.important);
    }

    fn excludesSource(self: *const Exclusions, source_ref: *const Source, important: bool) bool {
        for (self.rules[0..self.rule_count]) |rule| if (rule == source_ref) return true;
        const source = source_ref.*;
        if (source.origin.revertClass() >= self.revert_class_at_least) return true;
        for (self.layers[0..self.count]) |lv| {
            if (lv.origin != source.origin or lv.layer != source.layer) continue;
            // An important level's revert-layer also passes the normal
            // declarations of its layer.
            if (lv.important or !important) return true;
        }
        return false;
    }
};

// ============================================================================
// Tests
// ============================================================================

const testing = std.testing;

const TestBlock = struct {
    block: DeclarationBlock,

    fn make(text: []const u8) !TestBlock {
        return .{ .block = try DeclarationBlock.parse(.{ .allocator = testing.allocator }, text) };
    }

    fn deinit(self: *TestBlock) void {
        self.block.deinit();
    }
};

fn resolved(style: *const ComputedStyle, l: Longhand) ![]u8 {
    var out: std.ArrayList(u8) = .empty;
    try style.serializeResolved(l, &out, testing.allocator);
    return out.toOwnedSlice(testing.allocator);
}

fn expectResolved(style: *const ComputedStyle, l: Longhand, expected: []const u8) !void {
    const text = try resolved(style, l);
    defer testing.allocator.free(text);
    try testing.expectEqualStrings(expected, text);
}

test "origin and importance: author over UA, important UA over everything" {
    var ua = try TestBlock.make("color: red; display: block; margin-left: 1px !important");
    defer ua.deinit();
    var author = try TestBlock.make("color: blue; margin-left: 5px");
    defer author.deinit();
    const style = try cascade(.{ .allocator = testing.allocator, .parent = null }, &.{
        .{ .block = &author.block, .source = .{ .origin = .author, .order = 2 } },
        .{ .block = &ua.block, .source = .{ .origin = .user_agent, .order = 1 } },
    });
    defer style.destroy();
    try expectResolved(style, .color, "rgb(0, 0, 255)");
    try expectResolved(style, .display, "block");
    try expectResolved(style, .margin_left, "1px");
}

test "specificity, then order of appearance, then the style attribute" {
    var a = try TestBlock.make("color: red; width: 1px");
    defer a.deinit();
    var b = try TestBlock.make("color: green; width: 2px");
    defer b.deinit();
    var attr = try TestBlock.make("width: 3px");
    defer attr.deinit();
    const style = try cascade(.{ .allocator = testing.allocator, .parent = null }, &.{
        .{ .block = &a.block, .source = .{ .origin = .author, .specificity = .{ .a = 1 }, .order = 1 } },
        .{ .block = &b.block, .source = .{ .origin = .author, .specificity = .{ .b = 5 }, .order = 2 } },
        .{ .block = &attr.block, .source = .{ .origin = .author, .element_attached = true, .order = 0 } },
    });
    defer style.destroy();
    try expectResolved(style, .color, "rgb(255, 0, 0)");
    try expectResolved(style, .width, "3px");
}

test "scope proximity: after specificity, before order of appearance; unscoped is farthest" {
    var near = try TestBlock.make("color: red; width: 1px; height: 1px !important");
    defer near.deinit();
    var far = try TestBlock.make("color: green; width: 2px; height: 2px !important");
    defer far.deinit();
    var unscoped = try TestBlock.make("color: blue; margin-top: 3px");
    defer unscoped.deinit();
    var specific = try TestBlock.make("width: 4px");
    defer specific.deinit();
    const style = try cascade(.{ .allocator = testing.allocator, .parent = null }, &.{
        .{ .block = &near.block, .source = .{ .origin = .author, .specificity = .{ .b = 1 }, .scope_proximity = 1, .order = 1 } },
        .{ .block = &far.block, .source = .{ .origin = .author, .specificity = .{ .b = 1 }, .scope_proximity = 3, .order = 2 } },
        .{ .block = &unscoped.block, .source = .{ .origin = .author, .specificity = .{ .b = 1 }, .order = 3 } },
        .{ .block = &specific.block, .source = .{ .origin = .author, .specificity = .{ .b = 2 }, .order = 0 } },
    });
    defer style.destroy();
    // Fewer hops wins over a later rule; an unscoped later rule loses too.
    try expectResolved(style, .color, "rgb(255, 0, 0)");
    // Specificity decides before proximity.
    try expectResolved(style, .width, "4px");
    // Important declarations: proximity is not inverted.
    try expectResolved(style, .height, "1px");
}

test "layers: later layers win for normal, earlier for important, unlayered last" {
    var first = try TestBlock.make("color: red; width: 1px !important");
    defer first.deinit();
    var second = try TestBlock.make("color: green; width: 2px !important");
    defer second.deinit();
    var plain = try TestBlock.make("margin-top: 7px");
    defer plain.deinit();
    var layered = try TestBlock.make("margin-top: 9px");
    defer layered.deinit();
    const style = try cascade(.{ .allocator = testing.allocator, .parent = null }, &.{
        .{ .block = &first.block, .source = .{ .origin = .author, .layer = 0, .order = 1 } },
        .{ .block = &second.block, .source = .{ .origin = .author, .layer = 1, .order = 2 } },
        .{ .block = &plain.block, .source = .{ .origin = .author, .order = 3 } },
        .{ .block = &layered.block, .source = .{ .origin = .author, .layer = 1, .order = 4, .specificity = .{ .a = 9 } } },
    });
    defer style.destroy();
    try expectResolved(style, .color, "rgb(0, 128, 0)");
    try expectResolved(style, .width, "1px");
    try expectResolved(style, .margin_top, "7px");
}

test "inheritance and the CSS-wide keywords" {
    var parent_block = try TestBlock.make("color: red; margin-left: 4px; font-size: 20px");
    defer parent_block.deinit();
    const parent = try cascade(.{ .allocator = testing.allocator, .parent = null, .is_root = true }, &.{.{ .block = &parent_block.block, .source = .{ .origin = .author } }});
    defer parent.destroy();
    var child_block = try TestBlock.make("margin-left: inherit; font-size: 2em; width: 1em; visibility: initial");
    defer child_block.deinit();
    const child = try cascade(.{ .allocator = testing.allocator, .parent = parent }, &.{.{ .block = &child_block.block, .source = .{ .origin = .author } }});
    defer child.destroy();
    try expectResolved(child, .color, "rgb(255, 0, 0)");
    try expectResolved(child, .margin_left, "4px");
    try expectResolved(child, .font_size, "40px");
    try expectResolved(child, .width, "40px");
    try expectResolved(child, .visibility, "visible");
    try expectResolved(parent, .display, "block");
}

test "revert rolls back to the UA origin; revert-layer to the earlier layer" {
    var ua = try TestBlock.make("display: block; color: red");
    defer ua.deinit();
    var low = try TestBlock.make("color: green");
    defer low.deinit();
    var high = try TestBlock.make("display: revert; color: revert-layer");
    defer high.deinit();
    const style = try cascade(.{ .allocator = testing.allocator, .parent = null }, &.{
        .{ .block = &ua.block, .source = .{ .origin = .user_agent } },
        .{ .block = &low.block, .source = .{ .origin = .author, .layer = 0, .order = 1 } },
        .{ .block = &high.block, .source = .{ .origin = .author, .layer = 1, .order = 2 } },
    });
    defer style.destroy();
    try expectResolved(style, .display, "block");
    try expectResolved(style, .color, "rgb(0, 128, 0)");
}

test "logical longhands map by writing mode and direction and cascade with physical ones" {
    var block = try TestBlock.make("margin-inline-start: 5px; margin-left: 3px; direction: rtl; padding-block: 2px");
    defer block.deinit();
    const style = try cascade(.{ .allocator = testing.allocator, .parent = null }, &.{.{ .block = &block.block, .source = .{ .origin = .author } }});
    defer style.destroy();
    // In rtl, inline-start is the right side.
    try expectResolved(style, .margin_right, "5px");
    try expectResolved(style, .margin_left, "3px");
    try expectResolved(style, .margin_inline_start, "5px");
    try expectResolved(style, .padding_top, "2px");
    try expectResolved(style, .padding_bottom, "2px");
}

test "computed adjustments: blockification, float, overflow, border widths" {
    var block = try TestBlock.make("display: inline-block; position: absolute; float: left; overflow-x: hidden; border-top: 2.5px solid; border-left-width: 0.5px; border-left-style: solid; border-right-width: 9px");
    defer block.deinit();
    const style = try cascade(.{ .allocator = testing.allocator, .parent = null }, &.{.{ .block = &block.block, .source = .{ .origin = .author } }});
    defer style.destroy();
    try expectResolved(style, .display, "block");
    try expectResolved(style, .float, "none");
    try expectResolved(style, .overflow_y, "auto");
    try expectResolved(style, .border_top_width, "2px");
    try expectResolved(style, .border_left_width, "1px");
    try expectResolved(style, .border_right_width, "0px");
}

test "values compute: font-size keywords, line-height, colors, opacity, rem" {
    var block = try TestBlock.make("font-size: small; line-height: 1.5; border-top-color: currentcolor; color: lime; opacity: 2; margin-top: 2rem; font-weight: bolder");
    defer block.deinit();
    const style = try cascade(.{ .allocator = testing.allocator, .parent = null, .root_font_size = 10 }, &.{.{ .block = &block.block, .source = .{ .origin = .author } }});
    defer style.destroy();
    try expectResolved(style, .font_size, "13px");
    try expectResolved(style, .line_height, "19.5px");
    try expectResolved(style, .border_top_color, "rgb(0, 255, 0)");
    try expectResolved(style, .opacity, "1");
    try expectResolved(style, .margin_top, "20px");
    try expectResolved(style, .font_weight, "700");
}

test "a flex container blockifies its children" {
    var parent_block = try TestBlock.make("display: inline-flex");
    defer parent_block.deinit();
    const parent = try cascade(.{ .allocator = testing.allocator, .parent = null }, &.{.{ .block = &parent_block.block, .source = .{ .origin = .author } }});
    defer parent.destroy();
    var child_block = try TestBlock.make("display: inline");
    defer child_block.deinit();
    const child = try cascade(.{ .allocator = testing.allocator, .parent = parent }, &.{.{ .block = &child_block.block, .source = .{ .origin = .author } }});
    defer child.destroy();
    try expectResolved(child, .display, "block");
}

test "blockify_display (a legend) blockifies the computed display, but not contents" {
    const cases = [_][2][]const u8{
        .{ "display: inline", "block" },
        .{ "display: inline-flex", "flex" },
        .{ "display: inline-grid", "grid" },
        .{ "display: contents", "contents" },
        .{ "display: none", "none" },
    };
    for (cases) |case| {
        var block = try TestBlock.make(case[0]);
        defer block.deinit();
        const style = try cascade(.{ .allocator = testing.allocator, .parent = null, .blockify_display = true }, &.{.{ .block = &block.block, .source = .{ .origin = .author } }});
        defer style.destroy();
        try expectResolved(style, .display, case[1]);
    }
    var plain = try TestBlock.make("display: inline");
    defer plain.deinit();
    const style = try cascade(.{ .allocator = testing.allocator, .parent = null }, &.{.{ .block = &plain.block, .source = .{ .origin = .author } }});
    defer style.destroy();
    try expectResolved(style, .display, "inline");
}

test "the top layer (Position 4 3.1): contents computes to block, static and relative to absolute, with overlay auto" {
    var overlay = try TestBlock.make("overlay: auto !important");
    defer overlay.deinit();
    const cases = [_][3][]const u8{
        .{ "position: static; display: contents", "absolute", "block" },
        .{ "position: relative; display: inline", "absolute", "block" },
        .{ "position: sticky", "absolute", "block" },
        .{ "position: fixed; display: contents", "fixed", "block" },
        .{ "position: absolute; display: inline-flex", "absolute", "flex" },
        // Blink leaves a display:none element alone (StyleAdjuster).
        .{ "display: none", "static", "none" },
    };
    for (cases) |case| {
        var block = try TestBlock.make(case[0]);
        defer block.deinit();
        const matched = [_]Matched{
            .{ .block = &overlay.block, .source = .{ .origin = .user_agent } },
            .{ .block = &block.block, .source = .{ .origin = .author } },
        };
        const style = try cascade(.{ .allocator = testing.allocator, .parent = null, .top_layer = true }, &matched);
        defer style.destroy();
        try expectResolved(style, .overlay, "auto");
        try expectResolved(style, .position, case[1]);
        try expectResolved(style, .display, case[2]);
    }
    // In the top layer but overlay none (its removal requested): no change.
    var plain = try TestBlock.make("position: relative; display: contents");
    defer plain.deinit();
    const outside = try cascade(.{ .allocator = testing.allocator, .parent = null, .top_layer = true }, &.{.{ .block = &plain.block, .source = .{ .origin = .author } }});
    defer outside.destroy();
    try expectResolved(outside, .position, "relative");
    try expectResolved(outside, .display, "contents");
    // The root element is left alone (Blink: "the fullscreen.css doesn't
    // apply any style to them").
    const matched_root = [_]Matched{
        .{ .block = &overlay.block, .source = .{ .origin = .user_agent } },
        .{ .block = &plain.block, .source = .{ .origin = .author } },
    };
    const root = try cascade(.{ .allocator = testing.allocator, .parent = null, .is_root = true, .top_layer = true }, &matched_root);
    defer root.destroy();
    try expectResolved(root, .position, "relative");
    // ::backdrop: its originating element's overlay decides.
    const originating = try cascade(.{ .allocator = testing.allocator, .parent = null, .top_layer = true }, &.{.{ .block = &overlay.block, .source = .{ .origin = .user_agent } }});
    defer originating.destroy();
    const backdrop = try cascade(.{ .allocator = testing.allocator, .parent = originating, .pseudo = "backdrop", .top_layer = true }, &.{.{ .block = &plain.block, .source = .{ .origin = .author } }});
    defer backdrop.destroy();
    try expectResolved(backdrop, .position, "absolute");
    try expectResolved(backdrop, .display, "block");
}

test "text values are shared, not leaked" {
    var block = try TestBlock.make("font-family: \"A B\", serif; background-image: url(x.png)");
    defer block.deinit();
    const parent = try cascade(.{ .allocator = testing.allocator, .parent = null }, &.{.{ .block = &block.block, .source = .{ .origin = .author } }});
    defer parent.destroy();
    const child = try cascade(.{ .allocator = testing.allocator, .parent = parent }, &.{});
    defer child.destroy();
    try expectResolved(child, .font_family, "A B, serif");
    try expectResolved(child, .background_image, "none");
}

test "color-scheme is inherited and computes as specified" {
    var parent_block = try TestBlock.make("color-scheme: only dark Purple");
    defer parent_block.deinit();
    const parent = try cascade(.{ .allocator = testing.allocator, .parent = null, .is_root = true }, &.{.{ .block = &parent_block.block, .source = .{ .origin = .author } }});
    defer parent.destroy();
    try expectResolved(parent, .color_scheme, "dark Purple only");
    const child = try cascade(.{ .allocator = testing.allocator, .parent = parent }, &.{});
    defer child.destroy();
    try expectResolved(child, .color_scheme, "dark Purple only");
    var reset_block = try TestBlock.make("color-scheme: initial");
    defer reset_block.deinit();
    const reset = try cascade(.{ .allocator = testing.allocator, .parent = parent }, &.{.{ .block = &reset_block.block, .source = .{ .origin = .author } }});
    defer reset.destroy();
    try expectResolved(reset, .color_scheme, "normal");
}

fn cascadeText(parent: ?*const ComputedStyle, text: []const u8, ctx_override: struct { is_root: bool = false, page: color_scheme_mod.Scheme = .light, preferred: color_scheme_mod.Scheme = .light }) !*ComputedStyle {
    var block = try TestBlock.make(text);
    defer block.deinit();
    return cascade(.{
        .allocator = testing.allocator,
        .parent = parent,
        .is_root = ctx_override.is_root,
        .page_color_scheme = ctx_override.page,
        .preferred_color_scheme = ctx_override.preferred,
    }, &.{.{ .block = &block.block, .source = .{ .origin = .author } }});
}

test "system colors compute against the element's used color scheme" {
    // CSS Color 4 15.5: "the computed and used value is the corresponding
    // color"; CSS Color Adjustment 1 2.4: system colors match the element
    // color scheme.
    const light = try cascadeText(null, "color: CanvasText; background-color: Canvas; color-scheme: only light", .{ .is_root = true });
    defer light.destroy();
    try expectResolved(light, .color, "rgb(0, 0, 0)");
    try expectResolved(light, .background_color, "rgb(255, 255, 255)");
    const dark = try cascadeText(null, "color: CanvasText; background-color: Canvas; border-top: 1px solid; color-scheme: only dark", .{ .is_root = true });
    defer dark.destroy();
    try testing.expectEqual(color_scheme_mod.Scheme.dark, dark.used_color_scheme);
    try expectResolved(dark, .color, "rgb(255, 255, 255)");
    try expectResolved(dark, .background_color, "rgb(18, 18, 18)");
    // currentcolor follows the element's color.
    try expectResolved(dark, .border_top_color, "rgb(255, 255, 255)");
    const link = try cascadeText(null, "color: LinkText; background-color: Menu; color-scheme: dark", .{ .is_root = true });
    defer link.destroy();
    try expectResolved(link, .color, "rgb(158, 158, 255)");
    // A deprecated system color is its standard color (Appendix A).
    try expectResolved(link, .background_color, "rgb(18, 18, 18)");
}

test "an inherited system color is the parent's resolved color" {
    // Chrome 151, Firefox 144 and Safari 27.0.1 (lane style4 probe): a light
    // parent's CanvasText reaches its dark child as rgb(0, 0, 0).
    const parent = try cascadeText(null, "color: CanvasText; color-scheme: light", .{ .is_root = true });
    defer parent.destroy();
    const child = try cascadeText(parent, "color-scheme: dark", .{});
    defer child.destroy();
    try testing.expectEqual(color_scheme_mod.Scheme.dark, child.used_color_scheme);
    try expectResolved(child, .color, "rgb(0, 0, 0)");
}

test "color's initial value is CanvasText in the element's own scheme" {
    // The root's default color follows its used scheme - the page's for
    // `normal` - and `color: initial` an element's own (Chrome and Safari;
    // Firefox answers black).
    const root = try cascadeText(null, "", .{ .is_root = true, .page = .dark });
    defer root.destroy();
    try testing.expectEqual(color_scheme_mod.Scheme.dark, root.used_color_scheme);
    try expectResolved(root, .color, "rgb(255, 255, 255)");
    const light_root = try cascadeText(null, "", .{ .is_root = true });
    defer light_root.destroy();
    const initial = try cascadeText(light_root, "color: initial; color-scheme: only dark", .{});
    defer initial.destroy();
    try expectResolved(initial, .color, "rgb(255, 255, 255)");
    // An element with no color declaration inherits it, whatever its scheme.
    const inherits = try cascadeText(light_root, "color-scheme: only dark", .{});
    defer inherits.destroy();
    try expectResolved(inherits, .color, "rgb(0, 0, 0)");
}

test "the element color scheme: normal is the page's, a list is resolved against the preference" {
    const cases = [_]struct { []const u8, color_scheme_mod.Scheme, color_scheme_mod.Scheme, color_scheme_mod.Scheme }{
        // text, page scheme, preference, expected
        .{ "color-scheme: normal", .dark, .light, .dark },
        .{ "color-scheme: normal", .light, .dark, .light },
        .{ "color-scheme: foo", .dark, .light, .light },
        .{ "color-scheme: foo dark", .light, .light, .dark },
        .{ "color-scheme: light dark", .light, .light, .light },
        .{ "color-scheme: light dark", .light, .dark, .dark },
        .{ "color-scheme: only dark light", .light, .light, .light },
    };
    for (cases) |case| {
        const style = try cascadeText(null, case[0], .{ .is_root = true, .page = case[1], .preferred = case[2] });
        defer style.destroy();
        testing.expectEqual(case[3], style.used_color_scheme) catch |err| {
            std.debug.print("{s} page {s} preferred {s}\n", .{ case[0], @tagName(case[1]), @tagName(case[2]) });
            return err;
        };
    }
}

const Cv1Cascade = @This();
const cv1HasSourceApi = @hasDecl(Cv1Cascade, "TreeScopeRef") and
    @hasDecl(Cv1Cascade, "ValueSource") and @hasDecl(Cv1Cascade, "collectCandidates");

fn cv1SourceSpecified(matched: []const Matched, longhand: Longhand, mode: Keyword, direction: Keyword) !Specified {
    var candidates = try Cv1Cascade.collectCandidates(testing.allocator, matched, null);
    defer candidates.deinit(testing.allocator);
    const links = try testing.allocator.alloc(usize, candidates.items.len);
    defer testing.allocator.free(links);
    var builder = Builder{
        .ctx = .{ .allocator = testing.allocator, .parent = null },
        .candidates = candidates.items,
        .index = CandidateIndex.init(candidates.items, links),
        .writing_mode = mode,
        .direction = direction,
    };
    defer builder.deinit();
    builder.mapLogicalChains();
    return builder.specified(longhand);
}

test "cv1 source defaults to the document and permits tree counts" {
    if (comptime !cv1HasSourceApi) return error.CascadeSourceApiNotImplemented;
    const source: Source = .{ .origin = .author };
    const value_source: Cv1Cascade.ValueSource = .{};
    try testing.expectEqual(@as(u64, 0), source.tree_scope.serial);
    try testing.expectEqual(@as(u64, 0), value_source.tree_scope.serial);
    try testing.expect(source.tree_count_allowed);
    try testing.expect(value_source.tree_count_allowed);
}

test "cv1 source candidate stays thirty two bytes" {
    try testing.expectEqual(@as(usize, 32), @sizeOf(Candidate));
}

test "cv1 source metadata belongs to the winning declaration and is copied out of candidates" {
    if (comptime !cv1HasSourceApi) return error.CascadeSourceApiNotImplemented;
    var low = try TestBlock.make("opacity:.2");
    defer low.deinit();
    var high = try TestBlock.make("opacity:.8");
    defer high.deinit();
    var matched = [_]Matched{
        .{ .block = &high.block, .source = .{ .origin = .author, .order = 2, .tree_scope = .{ .serial = 82 }, .tree_count_allowed = false } },
        .{ .block = &low.block, .source = .{ .origin = .author, .order = 1, .tree_scope = .{ .serial = 17 } } },
    };
    const specified = try cv1SourceSpecified(&matched, .opacity, .horizontal_tb, .ltr);
    matched[0].source.tree_scope.serial = 999;
    try testing.expectEqual(@as(f64, 0.8), specified.value.value.number);
    try testing.expectEqual(@as(u64, 82), specified.value.source.tree_scope.serial);
    try testing.expect(!specified.value.source.tree_count_allowed);
}

test "cv1 source revert and revert layer carry the fallback declaration source" {
    if (comptime !cv1HasSourceApi) return error.CascadeSourceApiNotImplemented;
    var ua = try TestBlock.make("display:block;opacity:.1");
    defer ua.deinit();
    var low = try TestBlock.make("opacity:.4");
    defer low.deinit();
    var high = try TestBlock.make("display:revert;opacity:revert-layer");
    defer high.deinit();
    const matched = [_]Matched{
        .{ .block = &ua.block, .source = .{ .origin = .user_agent, .tree_scope = .{ .serial = 3 } } },
        .{ .block = &low.block, .source = .{ .origin = .author, .layer = 0, .tree_scope = .{ .serial = 4 }, .tree_count_allowed = false } },
        .{ .block = &high.block, .source = .{ .origin = .author, .layer = 1, .tree_scope = .{ .serial = 5 } } },
    };
    const reverted = try cv1SourceSpecified(&matched, .display, .horizontal_tb, .ltr);
    try testing.expectEqual(@as(u64, 3), reverted.value.source.tree_scope.serial);
    const layered = try cv1SourceSpecified(&matched, .opacity, .horizontal_tb, .ltr);
    try testing.expectEqual(@as(u64, 4), layered.value.source.tree_scope.serial);
    try testing.expect(!layered.value.source.tree_count_allowed);
}

test "cv1 source logical remapping keeps the winning rule source" {
    if (comptime !cv1HasSourceApi) return error.CascadeSourceApiNotImplemented;
    var logical = try TestBlock.make("margin-inline-start:7px");
    defer logical.deinit();
    var physical = try TestBlock.make("margin-right:3px");
    defer physical.deinit();
    const matched = [_]Matched{
        .{ .block = &logical.block, .source = .{ .origin = .author, .order = 2, .tree_scope = .{ .serial = 72 } } },
        .{ .block = &physical.block, .source = .{ .origin = .author, .order = 1, .tree_scope = .{ .serial = 31 } } },
    };
    const specified = try cv1SourceSpecified(&matched, .margin_right, .horizontal_tb, .rtl);
    try testing.expectEqual(@as(f64, 7), specified.value.value.length.value);
    try testing.expectEqual(@as(u64, 72), specified.value.source.tree_scope.serial);
}

test "cv1 source initial and inherited defaults do not acquire the resetting rule source" {
    if (comptime !cv1HasSourceApi) return error.CascadeSourceApiNotImplemented;
    var block = try TestBlock.make("font-family:inherit;opacity:initial");
    defer block.deinit();
    const matched = [_]Matched{.{ .block = &block.block, .source = .{ .origin = .author, .tree_scope = .{ .serial = 29 }, .tree_count_allowed = false } }};
    try testing.expect((try cv1SourceSpecified(&matched, .font_family, .horizontal_tb, .ltr)) == .inherit);
    try testing.expect((try cv1SourceSpecified(&matched, .opacity, .horizontal_tb, .ltr)) == .initial);
    try testing.expect((try cv1SourceSpecified(&.{}, .font_family, .horizontal_tb, .ltr)) == .inherit);
    try testing.expect((try cv1SourceSpecified(&.{}, .opacity, .horizontal_tb, .ltr)) == .initial);
}

test "cv1 source borrows only after callers finish appending matched batches" {
    if (comptime !cv1HasSourceApi) return error.CascadeSourceApiNotImplemented;
    var first = try TestBlock.make("opacity:.2");
    defer first.deinit();
    var last = try TestBlock.make("opacity:.8");
    defer last.deinit();
    var matched: std.ArrayList(Matched) = .empty;
    defer matched.deinit(testing.allocator);
    try matched.appendSlice(testing.allocator, &.{.{ .block = &first.block, .source = .{ .origin = .author, .order = 1, .tree_scope = .{ .serial = 1 } } }});
    // Force the second batch to move storage before any candidate borrows it.
    try matched.ensureTotalCapacity(testing.allocator, matched.capacity + 32);
    try matched.appendSlice(testing.allocator, &.{.{ .block = &last.block, .source = .{ .origin = .author, .order = 2, .tree_scope = .{ .serial = 2 } } }});
    const specified = try cv1SourceSpecified(matched.items, .opacity, .horizontal_tb, .ltr);
    try testing.expectEqual(@as(u64, 2), specified.value.source.tree_scope.serial);
    const style = try cascade(.{ .allocator = testing.allocator, .parent = null }, matched.items);
    defer style.destroy();
    try expectResolved(style, .opacity, "0.8");
}

test "cv1 source inheritance retains parent values after declarations and parent style end" {
    if (comptime !cv1HasSourceApi) return error.CascadeSourceApiNotImplemented;
    try cv1SourceInheritanceRoundTrip(testing.allocator);
}

test "cv1 source candidate and inherited value allocation failures release everything" {
    if (comptime !cv1HasSourceApi) return error.CascadeSourceApiNotImplemented;
    try testing.checkAllAllocationFailures(testing.allocator, cv1SourceInheritanceRoundTrip, .{});
}

fn cv1SourceInheritanceRoundTrip(allocator: Allocator) !void {
    inline for (.{ "font-family:inherit", "color:red" }) |text| {
        const child = blk: {
            var parent_block = try DeclarationBlock.parse(.{ .allocator = allocator }, "font-family:parent-scope");
            defer parent_block.deinit();
            const parent = try cascade(.{ .allocator = allocator, .parent = null }, &.{.{ .block = &parent_block, .source = .{ .origin = .author, .tree_scope = .{ .serial = 37 } } }});
            defer parent.destroy();
            var child_block = try DeclarationBlock.parse(.{ .allocator = allocator }, text);
            defer child_block.deinit();
            const result = try cascade(.{ .allocator = allocator, .parent = parent }, &.{.{ .block = &child_block, .source = .{ .origin = .author, .tree_scope = .{ .serial = 91 } } }});
            errdefer result.destroy();
            try testing.expectEqual(parent.get(.font_family).font_family, result.get(.font_family).font_family);
            break :blk result;
        };
        defer child.destroy();
        var out: std.ArrayList(u8) = .empty;
        defer out.deinit(allocator);
        try child.serializeResolved(.font_family, &out, allocator);
        try testing.expectEqualStrings("parent-scope", out.items);
    }
}

test "cv1 index absent properties have empty heads without reading candidates" {
    if (comptime !@hasDecl(@This(), "CandidateIndex")) return error.CascadePropertyIndexMissing;
    const Index = @field(@This(), "CandidateIndex");
    var no_links: [0]usize = .{};
    const index = Index.init(&.{}, &no_links);
    for (index.heads) |head| try testing.expectEqual(Index.none, head);
}

test "cv1 index defaults inherit and initialize independently of unrelated declarations" {
    var parent_block = try TestBlock.make("color:green;font-family:parent-family;opacity:.2");
    defer parent_block.deinit();
    const parent = try cascade(.{ .allocator = testing.allocator, .parent = null }, &.{.{ .block = &parent_block.block, .source = .{ .origin = .author } }});
    defer parent.destroy();
    var child_block = try TestBlock.make("width:17px;margin-top:9px");
    defer child_block.deinit();
    const child = try cascade(.{ .allocator = testing.allocator, .parent = parent }, &.{.{ .block = &child_block.block, .source = .{ .origin = .author } }});
    defer child.destroy();
    try expectResolved(child, .color, "rgb(0, 128, 0)");
    try expectResolved(child, .font_family, "parent-family");
    try expectResolved(child, .opacity, "1");
    try expectResolved(child, .margin_left, "0px");
}

test "cv1 index retains origin importance layer specificity and appearance ordering" {
    const Case = struct { first: Source, second: Source, important: bool = false, expected: []const u8 };
    const cases = [_]Case{
        .{ .first = .{ .origin = .user_agent }, .second = .{ .origin = .author }, .expected = "2px" },
        .{ .first = .{ .origin = .user_agent }, .second = .{ .origin = .author }, .important = true, .expected = "1px" },
        .{ .first = .{ .origin = .author, .layer = 0 }, .second = .{ .origin = .author, .layer = 1 }, .expected = "2px" },
        .{ .first = .{ .origin = .author, .layer = 0 }, .second = .{ .origin = .author, .layer = 1 }, .important = true, .expected = "1px" },
        .{ .first = .{ .origin = .author, .specificity = .{ .a = 1 } }, .second = .{ .origin = .author, .specificity = .{ .b = 9 }, .order = 10 }, .expected = "1px" },
        .{ .first = .{ .origin = .author, .order = 7 }, .second = .{ .origin = .author, .order = 8 }, .expected = "2px" },
        .{ .first = .{ .origin = .author, .element_attached = true }, .second = .{ .origin = .author, .specificity = .{ .a = 9 }, .order = 10 }, .expected = "1px" },
    };
    for (cases) |case| {
        var first = try TestBlock.make(if (case.important) "margin-left:1px!important;color:red" else "margin-left:1px;color:red");
        defer first.deinit();
        var second = try TestBlock.make(if (case.important) "opacity:.5;margin-left:2px!important" else "opacity:.5;margin-left:2px");
        defer second.deinit();
        const style = try cascade(.{ .allocator = testing.allocator, .parent = null }, &.{
            .{ .block = &second.block, .source = case.second },
            .{ .block = &first.block, .source = case.first },
        });
        defer style.destroy();
        try expectResolved(style, .margin_left, case.expected);
        try expectResolved(style, .opacity, "0.5");
    }
}

test "cv1 index shadow priority preserves the actual winning tree scope" {
    inline for (.{ false, true }) |important| {
        var outer = try TestBlock.make(if (important) "opacity:.2!important" else "opacity:.2");
        defer outer.deinit();
        var inner = try TestBlock.make(if (important) "opacity:.8!important" else "opacity:.8");
        defer inner.deinit();
        const result = try cv1SourceSpecified(&.{
            .{ .block = &inner.block, .source = .{ .origin = .author, .tree_depth = 2, .tree_scope = .{ .serial = 88 } } },
            .{ .block = &outer.block, .source = .{ .origin = .author, .tree_depth = 0, .tree_scope = .{ .serial = 22 } } },
        }, .opacity, .horizontal_tb, .ltr);
        try testing.expectEqual(@as(u64, if (important) 88 else 22), result.value.source.tree_scope.serial);
        try testing.expectEqual(@as(f64, if (important) 0.8 else 0.2), result.value.value.number);
    }
}

test "cv1 index revert and revert layer traverse only the property's fallback chain" {
    var ua = try TestBlock.make("margin-left:1px;opacity:.1");
    defer ua.deinit();
    var low = try TestBlock.make("margin-left:3px;opacity:.3;color:green");
    defer low.deinit();
    var middle = try TestBlock.make("margin-left:revert;opacity:.5;display:block");
    defer middle.deinit();
    var high = try TestBlock.make("margin-left:revert-layer;opacity:revert-layer;width:99px");
    defer high.deinit();
    const matched = [_]Matched{
        .{ .block = &high.block, .source = .{ .origin = .author, .layer = 2, .tree_scope = .{ .serial = 4 } } },
        .{ .block = &ua.block, .source = .{ .origin = .user_agent, .tree_scope = .{ .serial = 1 } } },
        .{ .block = &middle.block, .source = .{ .origin = .author, .layer = 1, .tree_scope = .{ .serial = 3 } } },
        .{ .block = &low.block, .source = .{ .origin = .author, .layer = 0, .tree_scope = .{ .serial = 2 } } },
    };
    const margin = try cv1SourceSpecified(&matched, .margin_left, .horizontal_tb, .ltr);
    const opacity = try cv1SourceSpecified(&matched, .opacity, .horizontal_tb, .ltr);
    try testing.expectEqual(@as(f64, 1), margin.value.value.length.value);
    try testing.expectEqual(@as(u64, 1), margin.value.source.tree_scope.serial);
    try testing.expectEqual(@as(f64, 0.5), opacity.value.value.number);
    try testing.expectEqual(@as(u64, 3), opacity.value.source.tree_scope.serial);
}

test "cv1 index merges logical and physical chains after both mapping properties compute" {
    const Case = struct { mode: []const u8, direction: []const u8, inline_start: Longhand, block_start: Longhand };
    const cases = [_]Case{
        .{ .mode = "horizontal-tb", .direction = "ltr", .inline_start = .margin_left, .block_start = .margin_top },
        .{ .mode = "horizontal-tb", .direction = "rtl", .inline_start = .margin_right, .block_start = .margin_top },
        .{ .mode = "vertical-rl", .direction = "ltr", .inline_start = .margin_top, .block_start = .margin_right },
        .{ .mode = "vertical-rl", .direction = "rtl", .inline_start = .margin_bottom, .block_start = .margin_right },
        .{ .mode = "vertical-lr", .direction = "ltr", .inline_start = .margin_top, .block_start = .margin_left },
        .{ .mode = "vertical-lr", .direction = "rtl", .inline_start = .margin_bottom, .block_start = .margin_left },
        .{ .mode = "sideways-rl", .direction = "ltr", .inline_start = .margin_top, .block_start = .margin_right },
        .{ .mode = "sideways-rl", .direction = "rtl", .inline_start = .margin_bottom, .block_start = .margin_right },
        .{ .mode = "sideways-lr", .direction = "ltr", .inline_start = .margin_bottom, .block_start = .margin_left },
        .{ .mode = "sideways-lr", .direction = "rtl", .inline_start = .margin_top, .block_start = .margin_left },
    };
    for (cases) |case| {
        var physical = try TestBlock.make("margin:3px");
        defer physical.deinit();
        const text = try std.fmt.allocPrint(testing.allocator, "writing-mode:{s};direction:{s};margin-inline-start:7px;margin-block-start:11px", .{ case.mode, case.direction });
        defer testing.allocator.free(text);
        var logical = try TestBlock.make(text);
        defer logical.deinit();
        const style = try cascade(.{ .allocator = testing.allocator, .parent = null }, &.{
            .{ .block = &logical.block, .source = .{ .origin = .author, .order = 2 } },
            .{ .block = &physical.block, .source = .{ .origin = .author, .order = 1 } },
        });
        defer style.destroy();
        try expectResolved(style, case.inline_start, "7px");
        try expectResolved(style, case.block_start, "11px");
        try expectResolved(style, .margin_inline_start, "7px");
        try expectResolved(style, .margin_block_start, "11px");
    }
}

test "cv1 index preserves cross logical physical rollback and unavailable scalar fallback" {
    var low = try TestBlock.make("margin-inline-start:7px;opacity:.4;direction:rtl");
    defer low.deinit();
    var high = try TestBlock.make("margin-right:revert-layer;opacity:calc(1cap / 1px)");
    defer high.deinit();
    const style = try cascade(.{ .allocator = testing.allocator, .parent = null }, &.{
        .{ .block = &high.block, .source = .{ .origin = .author, .layer = 1 } },
        .{ .block = &low.block, .source = .{ .origin = .author, .layer = 0 } },
    });
    defer style.destroy();
    try expectResolved(style, .margin_right, "7px");
    try expectResolved(style, .opacity, "0.4");
}

test "cv1 index large candidate storage releases every allocation failure" {
    try cv1IndexLarge(testing.allocator);
    try testing.checkAllAllocationFailures(testing.allocator, cv1IndexLarge, .{});
}

fn cv1IndexLarge(allocator: Allocator) !void {
    var block = try DeclarationBlock.parse(.{ .allocator = allocator }, "opacity:.25;direction:rtl;margin-inline-start:7px");
    defer block.deinit();
    var matched: [80]Matched = undefined;
    for (&matched, 0..) |*entry, i| entry.* = .{ .block = &block, .source = .{ .origin = .author, .order = @intCast(i), .tree_scope = .{ .serial = i } } };
    const style = try cascade(.{ .allocator = allocator, .parent = null }, &matched);
    defer style.destroy();
    try testing.expectEqual(@as(f64, 0.25), style.get(.opacity).number);
    try testing.expectEqual(@as(f64, 7), style.get(.margin_right).length.value);
}

// Component computation for structured CSS image/shape values, without layout.
const ComponentContext = struct {
    builder: *Builder,
    source: ValueSource,
    writing_mode: values.Keyword,
    direction: values.Keyword,

    fn init(builder: *Builder, source: ValueSource) ComponentContext {
        return .{ .builder = builder, .source = source, .writing_mode = builder.writing_mode, .direction = builder.direction };
    }
    pub fn length(self: ComponentContext, value: Value) Allocator.Error!Value {
        return self.builder.computeValue(.margin_left, value, self.source);
    }
    pub fn color(self: ComponentContext, value: values.Color) Allocator.Error!values.Color {
        return value.resolveComputed(self.builder.ctx.allocator, .{
            .scheme = self.builder.used_scheme,
            .math = self.builder.computationContext(.filter, .{ .color = value }, self.source),
            .forced_colors = self.builder.style.flags.forced_colors_active,
        });
    }
    pub fn component(self: ComponentContext, longhand: Longhand, value: Value) Allocator.Error!Value {
        return self.builder.computeValue(longhand, value, self.source);
    }
};

// Q73/Q74: pin source capture separately from the nested Color consumer below.
test "ci1 nested component context copies its winning declaration source" {
    const allocator = testing.allocator;
    var block = try DeclarationBlock.parse(.{ .allocator = allocator }, "mask-size: 1em 2em");
    defer block.deinit();
    try testing.expect(block.entries.items.len > 0);
    var matched = [_]Matched{.{
        .block = &block,
        .source = .{ .origin = .author, .tree_scope = .{ .serial = 71 }, .tree_count_allowed = false },
    }};
    var candidates = try collectCandidates(allocator, &matched, null);
    defer candidates.deinit(allocator);
    const links = try allocator.alloc(usize, candidates.items.len);
    defer allocator.free(links);
    var builder = Builder{
        .ctx = .{ .allocator = allocator, .parent = null },
        .candidates = candidates.items,
        .index = CandidateIndex.init(candidates.items, links),
    };
    const style = try ComputedStyle.initial(allocator);
    defer style.destroy();
    builder.style = style;
    try builder.run();
    const winner = try builder.specified(.mask_size);
    try testing.expect(winner == .value);
    const context = ComponentContext.init(&builder, winner.value.source);
    matched[0].source.tree_scope.serial = 999;
    matched[0].source.tree_count_allowed = true;
    const length = try context.length(.{ .length = .{ .value = 2, .unit = .em } });
    defer length.release();
    try testing.expect(length.eql(Value.px(32)));
    const nested_value = try context.component(.mask_size, winner.value.value);
    defer nested_value.release();
    var out: std.ArrayList(u8) = .empty;
    defer out.deinit(allocator);
    try properties.serializeValue(.mask_size, nested_value, &out, allocator);
    try testing.expectEqualStrings("16px 32px", out.items);
    try testing.expectEqual(@as(u64, 71), context.source.tree_scope.serial);
    try testing.expect(!context.source.tree_count_allowed);
}

fn ci1NestedColorSource(allocator: Allocator, allowed: bool) !void {
    var low = try DeclarationBlock.parse(.{ .allocator = allocator }, "filter:drop-shadow(rgb(calc(sibling-index() * 20) 0 0) 1px 2px)");
    defer low.deinit();
    try testing.expect(low.get(.filter) != null);
    var high = try DeclarationBlock.parse(.{ .allocator = allocator }, "filter:revert");
    defer high.deinit();
    var matched = [_]Matched{
        .{ .block = &low, .source = .{ .origin = .user, .tree_scope = .{ .serial = 71 }, .tree_count_allowed = allowed } },
        .{ .block = &high, .source = .{ .origin = .author, .tree_scope = .{ .serial = 999 }, .tree_count_allowed = !allowed } },
    };
    const Probe = struct {
        calls: usize = 0,
        fn get(raw: *anyopaque) @import("math_values.zig").TreeCounts {
            const self: *@This() = @ptrCast(@alignCast(raw));
            self.calls += 1;
            return .{ .index = 3, .count = 7 };
        }
    };
    var probe: Probe = .{};
    var candidates = try collectCandidates(allocator, &matched, null);
    defer candidates.deinit(allocator);
    const links = try allocator.alloc(usize, candidates.items.len);
    defer allocator.free(links);
    var builder = Builder{
        .ctx = .{ .allocator = allocator, .parent = null, .tree_counts = .{ .context = &probe, .get = Probe.get } },
        .candidates = candidates.items,
        .index = CandidateIndex.init(candidates.items, links),
    };
    const style = try ComputedStyle.initial(allocator);
    defer style.destroy();
    builder.style = style;
    try builder.run();
    const winner = try builder.specified(.filter);
    try testing.expect(winner == .value);
    const context = ComponentContext.init(&builder, winner.value.source);
    matched[0].source.tree_scope.serial = 1234;
    matched[0].source.tree_count_allowed = !allowed;
    // Q74/Q93: the actual nested Color consumer sees the retained winner's
    // scope and permission even after the caller changes its Source record.
    try testing.expectEqual(@as(u64, 71), context.source.tree_scope.serial);
    try testing.expectEqual(allowed, context.source.tree_count_allowed);
    const nested = try context.component(.filter, winner.value.value);
    defer nested.release();
    var out: std.ArrayList(u8) = .empty;
    defer out.deinit(allocator);
    try nested.filter.serializeResolved(values.Color.black, &out, allocator);
    try testing.expectEqualStrings(if (allowed) "drop-shadow(rgb(60, 0, 0) 1px 2px 0px)" else "drop-shadow(rgb(0, 0, 0) 1px 2px 0px)", out.items);
    try testing.expectEqual(@as(usize, if (allowed) 1 else 0), probe.calls);
}

test "ci1 winning source survives to a nested typed filter color consumer" {
    try testing.checkAllAllocationFailures(testing.allocator, ci1NestedColorSource, .{false});
    try testing.checkAllAllocationFailures(testing.allocator, ci1NestedColorSource, .{true});
}

test "a defensive unavailable font-size-adjust computes as its inherited value" {
    var parent_block = try TestBlock.make("font-size-adjust: 0.4");
    defer parent_block.deinit();
    const parent = try cascade(.{ .allocator = testing.allocator, .parent = null, .is_root = true }, &.{.{ .block = &parent_block.block, .source = .{ .origin = .author } }});
    defer parent.destroy();
    var block = try TestBlock.make("font-size-adjust: cap-height from-font");
    defer block.deinit();
    var it = block.block.typed();
    const from_font = it.next().?.value.value;
    // No metric capability: Adjust.compute answers .unavailable, which the
    // cascade's pick() normally excludes before computeValue is reached.
    const style = try ComputedStyle.initial(testing.allocator);
    defer style.destroy();
    var no_links: [0]usize = .{};
    var builder: Builder = .{ .ctx = .{ .allocator = testing.allocator, .parent = parent }, .candidates = &.{}, .index = CandidateIndex.init(&.{}, &no_links), .style = style };
    defer builder.deinit();
    const v = try builder.computeValue(.font_size_adjust, from_font, .{});
    defer v.release();
    try testing.expect(std.meta.eql(parent.get(.font_size_adjust), v));
    // At the root the inherited value is the initial one.
    var root_builder: Builder = .{ .ctx = .{ .allocator = testing.allocator, .parent = null, .is_root = true }, .candidates = &.{}, .index = CandidateIndex.init(&.{}, &no_links), .style = style };
    defer root_builder.deinit();
    const root_value = try root_builder.computeValue(.font_size_adjust, from_font, .{});
    defer root_value.release();
    try testing.expect(std.meta.eql(computed_mod.initialComputed(.font_size_adjust), root_value));
}

/// The substitution Host of an element after its custom property phase, for
/// the if() style() query tests (rows 122/123 call these from a function's
/// replace; none of today's functions does).
fn withHost(allocator: Allocator, text: []const u8, parent_text: ?[]const u8, body: *const fn (substitution.Host) anyerror!void) !void {
    return withRegisteredHost(allocator, null, text, parent_text, body);
}

fn withRegisteredHost(allocator: Allocator, registered: ?*registered_mod.Snapshot, text: []const u8, parent_text: ?[]const u8, body: *const fn (substitution.Host) anyerror!void) !void {
    var parent: ?*ComputedStyle = null;
    defer if (parent) |p| p.destroy();
    if (parent_text) |pt| {
        var block = try DeclarationBlock.parse(.{ .allocator = allocator }, pt);
        defer block.deinit();
        parent = try cascade(.{ .allocator = allocator, .parent = null, .is_root = true, .registered = registered }, &.{.{ .block = &block, .source = .{ .origin = .author } }});
    }
    var block = try DeclarationBlock.parse(.{ .allocator = allocator }, text);
    defer block.deinit();
    const matched = [_]Matched{.{ .block = &block, .source = .{ .origin = .author } }};
    var candidates = try collectCandidates(allocator, &matched, null);
    defer candidates.deinit(allocator);
    const links = try allocator.alloc(usize, candidates.items.len);
    defer allocator.free(links);
    var customs = try collectCustomCandidates(allocator, &matched);
    defer customs.deinit(allocator);
    var builder: Builder = .{
        .ctx = .{ .allocator = allocator, .parent = parent, .selector_check = &hostTestSelectorCheck, .registered = registered },
        .candidates = candidates.items,
        .index = CandidateIndex.init(candidates.items, links),
        .custom_candidates = customs.items,
    };
    defer builder.deinit();
    const style = try ComputedStyle.initial(allocator);
    defer style.destroy();
    builder.style = style;
    try builder.collectCustomStates();
    try builder.resolveCustomProperties();
    try body(builder.substitutionHost(builder.mathContext(.width)));
}

/// A stand-in for src/selector's check, as supports.zig's tests use: a
/// selector with `:unknown` does not parse.
fn hostTestSelectorCheck(allocator: Allocator, text: []const u8, _: ?*const substitution.NamespaceMap) bool {
    _ = allocator;
    return text.len != 0 and std.mem.indexOf(u8, text, ":unknown") == null;
}

test "if() supports(selector(...)) asks the context's selector check, as CSS.supports() does" {
    try withHost(testing.allocator, "--a: 1", null, struct {
        fn body(host: substitution.Host) anyerror!void {
            const supports = host.supports.?;
            try testing.expect(try supports(host.context, "selector(h2 > p)", false, null));
            try testing.expect(!try supports(host.context, "selector(h2:unknown)", false, null));
            try testing.expect(try supports(host.context, "not selector(h2:unknown)", false, null));
        }
    }.body);
}

test "a referenced custom property resolves without the caller's attribute guards; property guards stay and marks map back" {
    // Codex row 122 Q39 ruling (integrator, 2026-10-26): a referenced custom
    // property's computed value belongs to the element, so computing it on
    // demand starts WITHOUT the caller's attribute guards (attr-cycle.html
    // case 27); property guards still stack, so property cycles are caught.
    var no_links: [0]usize = .{};
    var builder: Builder = .{ .ctx = .{ .allocator = testing.allocator, .parent = null }, .candidates = &.{}, .index = CandidateIndex.init(&.{}, &no_links) };
    defer builder.deinit();
    _ = try builder.guard(.property, "--x");
    _ = try builder.guard(.attribute, "data-foo");
    _ = try builder.guard(.property, "--w");
    const saved = try builder.hideAttributeGuards();
    try testing.expectEqual(@as(usize, 2), builder.guards.items.len);
    try testing.expect(!builder.wouldCycle(.attribute, "data-foo"));
    try testing.expect(builder.wouldCycle(.property, "--x"));
    // A cycle back to --w found inside marks --w (and what is above it).
    builder.markIfCyclic(.property, "--w");
    builder.restoreGuards(saved);
    try testing.expectEqual(@as(usize, 3), builder.guards.items.len);
    try testing.expect(!builder.guards.items[0].cyclic);
    try testing.expect(!builder.guards.items[1].cyclic);
    try testing.expect(builder.guards.items[2].cyclic);
    try testing.expect(builder.wouldCycle(.attribute, "data-foo"));
}

test "style() queries: hasValue reads custom properties only" {
    try withHost(testing.allocator, "--a: 1; --empty:; --bad: var(--missing)", "--inherited: x", struct {
        fn body(host: substitution.Host) anyerror!void {
            try testing.expect((try host.has_value.?(host.context, "--a")).value);
            // The empty value is a value; the guaranteed-invalid one is not.
            try testing.expect((try host.has_value.?(host.context, "--empty")).value);
            try testing.expect(!(try host.has_value.?(host.context, "--bad")).value);
            try testing.expect(!(try host.has_value.?(host.context, "--absent")).value);
            try testing.expect((try host.has_value.?(host.context, "--inherited")).value);
            try testing.expect(!(try host.has_value.?(host.context, "color")).value);
            try testing.expect(!(try host.has_value.?(host.context, "--a")).tainted);
        }
    }.body);
}

test "style() queries: queryValueMatches compares tokens, substituting the query first" {
    try withHost(testing.allocator, "--a: red  blue; --n: 10px; --bad: var(--missing)", null, struct {
        fn body(host: substitution.Host) anyerror!void {
            const matches = host.query_value_matches.?;
            try testing.expect((try matches(host.context, "--a", "red blue")).?.value);
            try testing.expect((try matches(host.context, "--a", "  red /* c */ blue ")).?.value);
            try testing.expect(!(try matches(host.context, "--a", "red")).?.value);
            try testing.expect((try matches(host.context, "--n", "var(--n)")).?.value);
            try testing.expect(!(try matches(host.context, "--bad", "x")).?.value);
            try testing.expect(!(try matches(host.context, "--a", "red blue")).?.tainted);
            // A failed substitution of the query is an error the caller catches.
            try testing.expectError(error.Invalid, matches(host.context, "--a", "var(--missing)"));
            // Not a custom property: unknown.
            try testing.expect((try matches(host.context, "color", "red")) == null);
        }
    }.body);
}

test "style() queries: a CSS-wide keyword query value is computed as the property's own value would be" {
    // integrator probes 1025h/1025i (RULINGS.md, Chrome - the one browser
    // shipping if()): style(--missing: initial) is true; initial is the
    // guaranteed-invalid value for an unregistered custom property, inherit
    // the parent's computed value, unset inherit (custom properties
    // inherit); revert and revert-layer are false (row 123 Q5 ruling).
    try withHost(testing.allocator, "--a: red; --empty:; --bad: var(--missing); --same: x; --differs: y", "--same: x; --differs: z", struct {
        fn body(host: substitution.Host) anyerror!void {
            const matches = host.query_value_matches.?;
            // initial: a missing or guaranteed-invalid property matches.
            try testing.expect((try matches(host.context, "--missing", "initial")).?.value);
            try testing.expect((try matches(host.context, "--missing", "INITIAL")).?.value);
            try testing.expect((try matches(host.context, "--bad", "initial")).?.value);
            try testing.expect(!(try matches(host.context, "--a", "initial")).?.value);
            // The empty value is a value, not the guaranteed-invalid one.
            try testing.expect(!(try matches(host.context, "--empty", "initial")).?.value);
            // inherit and unset: the parent's computed value.
            try testing.expect((try matches(host.context, "--same", "inherit")).?.value);
            try testing.expect(!(try matches(host.context, "--differs", "inherit")).?.value);
            try testing.expect((try matches(host.context, "--same", "unset")).?.value);
            try testing.expect(!(try matches(host.context, "--differs", "unset")).?.value);
            try testing.expect(!(try matches(host.context, "--a", "inherit")).?.value);
            // Missing on both: the parent's guaranteed-invalid equals ours.
            try testing.expect((try matches(host.context, "--missing", "inherit")).?.value);
            try testing.expect((try matches(host.context, "--missing", "unset")).?.value);
            // revert and revert-layer: false, whatever the value.
            try testing.expect(!(try matches(host.context, "--missing", "revert")).?.value);
            try testing.expect(!(try matches(host.context, "--a", "revert-layer")).?.value);
            // Still compared as tokens when the keyword is not the whole value.
            try testing.expect(!(try matches(host.context, "--missing", "initial x")).?.value);
        }
    }.body);
}

/// A snapshot of one registration, for the style() query tests: --len,
/// <length>, initial 10px, inherits as given.
fn lengthSnapshot(allocator: Allocator, inherits: bool) !*registered_mod.Snapshot {
    var definition = try @import("syntax_definitions.zig").parse(allocator, "<length>");
    defer definition.deinit();
    var initial = (try definition.parseValue(.{ .allocator = allocator }, "10px")).?;
    defer initial.deinit();
    return registered_mod.Snapshot.create(allocator, .{}, &.{.{ .name = "--len", .syntax_text = "<length>", .inherits = inherits, .initial_value = &initial }});
}

fn registeredQueries(allocator: Allocator) !void {
    const snapshot = try lengthSnapshot(allocator, false);
    defer snapshot.release();
    try withRegisteredHost(allocator, snapshot, "--len: calc(4px + 1em); font-size: 10px", "--len: 3px", struct {
        fn body(host: substitution.Host) anyerror!void {
            const matches = host.query_value_matches.?;
            // The query value is computed under the registration, in the
            // element's context (row 123 Q5: "plain feature computes the
            // query value under the property's registration").
            try testing.expect((try matches(host.context, "--len", "14px")).?.value);
            try testing.expect((try matches(host.context, "--len", "calc(7px * 2)")).?.value);
            try testing.expect((try matches(host.context, "--len", "1.4em")).?.value);
            try testing.expect(!(try matches(host.context, "--len", "13px")).?.value);
            // A value its syntax does not match is no match.
            try testing.expect(!(try matches(host.context, "--len", "red")).?.value);
            // initial is the registration's; inherits: false makes unset
            // initial; inherit is the parent's.
            try testing.expect(!(try matches(host.context, "--len", "initial")).?.value);
            try testing.expect((try matches(host.context, "--missing", "initial")).?.value);
            // A registered property at its initial value has a value (RULINGS 1025h).
            try testing.expect((try host.has_value.?(host.context, "--len")).value);
        }
    }.body);
    try withRegisteredHost(allocator, snapshot, "color: red", "--len: 3px", struct {
        fn body(host: substitution.Host) anyerror!void {
            const matches = host.query_value_matches.?;
            try testing.expect((try matches(host.context, "--len", "initial")).?.value);
            try testing.expect((try matches(host.context, "--len", "unset")).?.value);
            try testing.expect((try matches(host.context, "--len", "10px")).?.value);
            try testing.expect(!(try matches(host.context, "--len", "inherit")).?.value);
            try testing.expect((try host.has_value.?(host.context, "--len")).value);
        }
    }.body);
}

test "style() queries on a registered property compute the query value under its registration" {
    try registeredQueries(testing.allocator);
}

test "registered style() queries survive every allocation failure" {
    try testing.checkAllAllocationFailures(testing.allocator, registeredQueries, .{});
}

test "style() queries: a keyword query value at the root reads no parent" {
    try withHost(testing.allocator, "--a: red", null, struct {
        fn body(host: substitution.Host) anyerror!void {
            const matches = host.query_value_matches.?;
            try testing.expect((try matches(host.context, "--missing", "inherit")).?.value);
            try testing.expect(!(try matches(host.context, "--a", "inherit")).?.value);
            try testing.expect(!(try matches(host.context, "--a", "unset")).?.value);
        }
    }.body);
}

test "style() keyword queries survive every allocation failure" {
    try testing.checkAllAllocationFailures(testing.allocator, struct {
        fn run(allocator: Allocator) !void {
            try withHost(allocator, "--a: red; --same: x", "--same: x", struct {
                fn body(host: substitution.Host) anyerror!void {
                    const matches = host.query_value_matches.?;
                    try testing.expect((try matches(host.context, "--missing", "initial")).?.value);
                    try testing.expect((try matches(host.context, "--same", "inherit")).?.value);
                }
            }.body);
        }
    }.run, .{});
}

test "style() range queries: numericValue in canonical units, from a name or a literal" {
    try withHost(testing.allocator, "--len: 2in; --em: 2em; --angle: 0.5turn; --t: 250ms; --res: 2dppx; --pct: 40%; --num: 3; --calc: calc(1px + 1px); --word: big; --bad: var(--missing)", null, struct {
        fn body(host: substitution.Host) anyerror!void {
            const value = host.numeric_value.?;
            try testing.expectEqual(substitution.Numeric{ .value = 192, .dimension = .length }, (try value(host.context, "--len")).?.value);
            // Font-relative units resolve in the element's context (16px).
            try testing.expectEqual(substitution.Numeric{ .value = 32, .dimension = .length }, (try value(host.context, "--em")).?.value);
            try testing.expectEqual(substitution.Numeric{ .value = 180, .dimension = .angle }, (try value(host.context, "--angle")).?.value);
            try testing.expectEqual(substitution.Numeric{ .value = 0.25, .dimension = .time }, (try value(host.context, "--t")).?.value);
            try testing.expectEqual(substitution.Numeric{ .value = 2, .dimension = .resolution }, (try value(host.context, "--res")).?.value);
            try testing.expectEqual(substitution.Numeric{ .value = 40, .dimension = .percentage }, (try value(host.context, "--pct")).?.value);
            try testing.expectEqual(substitution.Numeric{ .value = 3, .dimension = .number }, (try value(host.context, "--num")).?.value);
            try testing.expectEqual(substitution.Numeric{ .value = 2, .dimension = .length }, (try value(host.context, "--calc")).?.value);
            try testing.expectEqual(substitution.Numeric{ .value = 1000, .dimension = .frequency }, (try value(host.context, "1khz")).?.value);
            try testing.expectEqual(substitution.Numeric{ .value = 10, .dimension = .length }, (try value(host.context, "calc(var(--num) * 1px + 7px)")).?.value);
            try testing.expect((try value(host.context, "--word")) == null);
            try testing.expect((try value(host.context, "--bad")) == null);
            try testing.expect((try value(host.context, "1px 2px")) == null);
            try testing.expectError(error.Invalid, value(host.context, "var(--missing)"));
        }
    }.body);
}

test "if() media() and supports() tests: true, false, or unknown (error.Invalid)" {
    try withHost(testing.allocator, "--a: 1", null, struct {
        fn body(host: substitution.Host) anyerror!void {
            const media = host.media.?;
            // The defaults: a 1024x768 screen.
            try testing.expect(try media(host.context, "width > 10px"));
            try testing.expect(try media(host.context, "(width > 10px) and (height > 10px)"));
            try testing.expect(!try media(host.context, "width < 10px"));
            try testing.expect(try media(host.context, "not (width < 10px)"));
            // Malformed, or unknown (general-enclosed): unknown to the caller.
            try testing.expectError(error.Invalid, media(host.context, "width >"));
            try testing.expectError(error.Invalid, media(host.context, "(frobnicate)"));
            try testing.expectError(error.Invalid, media(host.context, "screen"));
            const supports = host.supports.?;
            try testing.expect(try supports(host.context, "color: red", false, null));
            try testing.expect(try supports(host.context, "(color: red) and (width: 1px)", false, null));
            try testing.expect(!try supports(host.context, "color: 10px", false, null));
            try testing.expect(try supports(host.context, "not (color: 10px)", false, null));
            // The consuming declaration's quirks mode: unitless lengths.
            try testing.expect(try supports(host.context, "width: 10", true, null));
            try testing.expect(!try supports(host.context, "width: 10", false, null));
            try testing.expectError(error.Invalid, supports(host.context, "color red", false, null));
            try testing.expectError(error.Invalid, supports(host.context, "(color: red) and", false, null));
        }
    }.body);
}

test "Host.attribute reads the element's attribute through content_attributes, no namespace" {
    const Attributes = struct {
        fn get(_: *const anyopaque, name: []const u8) ?[]const u8 {
            if (std.mem.eql(u8, name, "data-size")) return "10px";
            return null;
        }
    };
    var marker: u8 = 0;
    const allocator = testing.allocator;
    var block = try DeclarationBlock.parse(.{ .allocator = allocator }, "color: red");
    defer block.deinit();
    const matched = [_]Matched{.{ .block = &block, .source = .{ .origin = .author } }};
    var candidates = try collectCandidates(allocator, &matched, null);
    defer candidates.deinit(allocator);
    const links = try allocator.alloc(usize, candidates.items.len);
    defer allocator.free(links);
    var builder: Builder = .{
        .ctx = .{ .allocator = allocator, .parent = null, .content_attributes = .{ .context = &marker, .get = Attributes.get } },
        .candidates = candidates.items,
        .index = CandidateIndex.init(candidates.items, links),
    };
    defer builder.deinit();
    const host = builder.substitutionHost(.{});
    // A synthetic attr()-like evaluation: the attribute, the canonical
    // local name, no namespace; a prefix or a missing attribute is null.
    const found = host.attribute.?(host.context, 7, null, null, "data-size").?;
    try testing.expectEqualStrings("10px", found.value);
    try testing.expect(found.namespace == null);
    try testing.expectEqualStrings("data-size", found.local_name);
    try testing.expect(host.attribute.?(host.context, 7, null, "svg", "data-size") == null);
    try testing.expect(host.attribute.?(host.context, 7, null, null, "missing") == null);
}

test "style() query functions leak nothing under allocation failure" {
    try testing.checkAllAllocationFailures(testing.allocator, struct {
        fn run(allocator: Allocator) !void {
            try withHost(allocator, "--a: red; --n: calc(1px + 2px)", null, struct {
                fn body(host: substitution.Host) anyerror!void {
                    _ = try host.query_value_matches.?(host.context, "--a", "red");
                    _ = try host.numeric_value.?(host.context, "--n");
                }
            }.body);
        }
    }.run, .{});
}
