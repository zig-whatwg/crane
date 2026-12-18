//! A CSS style sheet as the style engine holds it (CSSOM 6.1 "CSS style
//! sheet": its owner node and owner rule, title, alternate and disabled
//! flags, media, location and origin-clean flag, the constructed and
//! disallow-modification flags, its CSS rules), and its rules compiled for
//! matching.
//!
//! Blink's split: a CSSStyleSheet holds the sheet's state over a
//! StyleSheetContents, whose rule tree a RuleSet indexes. Here the state is a
//! `SheetRecord`, COUNTED: held by what the sheet is associated with - the
//! style or link element (HTML "create a CSS style sheet"), the @import rule
//! that fetched it - and by the CSSStyleSheet object made for it, so a sheet
//! script still holds after its owner let it go ("remove a CSS style sheet")
//! stays readable, with no owner. Its CSS rules are a tree of `rules.Rule`,
//! parsed the first time the cascade or CSSOM needs them: a page that never
//! reads style never parses its sheets beyond the @import scan its loads
//! already do (design section 5.4). The sheet keeps its text, base URL and
//! parser mode from its creation for that parse.
//!
//! Compiling (CSS Cascade 5 section 5 "Filtering", CSS Conditional 3) is
//! `Contents`: an index into the rule tree - each complex selector of a style
//! rule one `RuleData` with its specificity, its declarations, its layer and
//! its chain of @media conditions; @supports decided at parse time; @import
//! rules with their media and layer, and the sheets the loader attached to
//! them. It is made again whenever `contents_version` moves (every CSSOM
//! edit, every import arriving), and points into the tree only while it is
//! current.
//!
//! @starting-style's style rules are indexed with the rest, marked: they
//! apply only to the starting style (CSS Transitions 2 3.3), never to an
//! after-change style; its name-defining rules (@keyframes, @font-face,
//! @layer, @property) behave as if they were outside it.
//!
//! @scope's style rules are indexed with the rest, each with its @scope
//! rule's index into `Contents.scopes` (Cascade 6 3.5): the engine finds
//! their scoping roots and limits as it matches them (engine.zig).
//!
//! Stated deviations: @container (it needs layout) rules are
//! skipped; a sheet whose @namespace declares the
//! HTML namespace as default matches only HTML elements, the approximation
//! the HTML UA sheet needs (every rule of it is in that namespace), and a
//! prefixed namespace makes its selectors invalid as before.
//!
//! Spec: https://drafts.csswg.org/cssom-1/#css-style-sheets
//! Spec: https://drafts.csswg.org/css-cascade-5/#filtering
//! Spec: https://drafts.csswg.org/css-conditional-3/#processing

const std = @import("std");
const builtin = @import("builtin");
const Allocator = std.mem.Allocator;
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const css = @import("css");
const selector = @import("selector");
const rules_mod = @import("rules.zig");
const inspector_probes = @import("../inspector_probes.zig");

const DeclarationBlock = css.declarations.DeclarationBlock;
const MediaQueryList = css.media_queries.MediaQueryList;
const MediaValues = css.media_queries.MediaValues;
pub const Rule = rules_mod.Rule;
pub const ObjectLink = rules_mod.ObjectLink;

/// What a sheet is parsed with, captured when it is created.
pub const ParseMode = struct {
    quirks: bool = false,
};

/// Resolves a url() in the sheet against its base URL.
pub const UrlResolver = css.properties.UrlResolver;

/// What a url() in a sheet is resolved with: the sheet's base URL, and an
/// object of the realm to run the URL parser in.
pub const UrlContext = struct {
    instance: *runtime.Instance,
    base: []const u8,

    pub fn resolver(self: *const UrlContext) UrlResolver {
        return .{ .context = self, .resolve = &resolveUrl };
    }
};

/// A url() in a sheet, parsed against the sheet's base URL (CSS Values 4
/// 4.5.1); null when it does not parse (it stays as written).
fn resolveUrl(context: *const anyopaque, allocator: Allocator, url: []const u8) ?[]u8 {
    const ctx: *const UrlContext = @ptrCast(@alignCast(context));
    const webidl = @import("webidl");
    const base_arg = if (ctx.base.len > 0) webidl.Opt(runtime.USVString).passed(ctx.base) else webidl.Opt(runtime.USVString).notPassed();
    const parsed = (interfaces.URL.call_static_parse(ctx.instance, url, base_arg) catch null) orelse return null;
    defer runtime.Instance.deinit(parsed);
    const href = interfaces.URL.get_href(parsed) catch return null;
    defer ctx.instance.ctx.allocator.free(href);
    return allocator.dupe(u8, href) catch null;
}

pub const SheetRecord = struct {
    allocator: Allocator,
    refs: u32 = 1,
    /// CSSOM "owner node": the element the sheet is associated with, a raw
    /// back link (the element holds this record); null once removed.
    owner_node: ?*runtime.Instance = null,
    /// CSSOM "owner CSS rule": the @import rule whose sheet this is, a raw
    /// back link (the rule holds this record); its parent sheet is this
    /// sheet's "parent CSS style sheet".
    owner_rule: ?*Rule = null,
    /// CSSOM "title", "alternate flag", "disabled flag".
    title: []u8 = &.{},
    alternate: bool = false,
    disabled: bool = false,
    /// CSSOM "media", as text; parsed when first evaluated.
    media_text: []u8 = &.{},
    media: ?MediaQueryList = null,
    media_parsed: bool = false,
    /// CSSOM "location": the URL it was fetched from; null for an embedded
    /// sheet (a style element's).
    location: ?[]u8 = null,
    /// The sheet's base URL ("style sheet base URL"): its location, or the
    /// node document's base URL when it has none.
    base_url: []u8 = &.{},
    /// The fetched response's Referrer-Policy. Empty means the request
    /// client's policy; embedded sheets have no response policy of their
    /// own. Kept with the sheet after its owner is detached.
    referrer_policy: @import("fetch").internal.ReferrerPolicy = .empty,
    /// CSS Syntax's resulting encoding, the environment of later imports.
    /// Immutable static metadata, retained after parsing or detachment.
    /// Null for sheets created from Unicode text rather than fetched bytes.
    encoding: ?*const css.rules.stylesheet_encoding.Encoding = null,
    /// CSSOM "origin-clean flag".
    origin_clean: bool = true,
    /// CSSOM "constructed flag", "disallow modification flag", and
    /// "constructor document" (a raw back link with its generation).
    constructed: bool = false,
    disallow_modification: bool = false,
    constructor_document: ?*runtime.Instance = null,
    constructor_document_generation: u64 = 0,
    mode: ParseMode = .{},
    /// The text, until it is parsed.
    text: ?[]u8 = null,
    /// CSSOM "CSS rules", once parsed; each held.
    rules: ?std.ArrayList(*Rule) = null,
    /// Immutable namespace snapshot for subsequent CSSOM declarations.
    namespaces: ?*css.namespace_map.NamespaceMap = null,
    namespaces_version: u64 = 0,
    /// The @import rules as parsed, by the index the loader delivers their
    /// sheets by (null where CSS dropped one the loader still fetches);
    /// each held, so an import a CSSOM edit removed still finds its rule.
    import_slots: std.ArrayList(?*Rule) = .empty,
    /// The compiled index of `rules`, and the version it was made at.
    compiled: ?*Contents = null,
    compiled_version: u64 = 0,
    /// Moves whenever what the sheet contributes changes (an import
    /// arriving, a CSSOM edit, its media or disabled flag): the engine
    /// compares it with what it built from.
    contents_version: u64 = 1,
    /// The CSSStyleSheet object made for this sheet.
    object: ObjectLink = .{},
    /// The number DevTools names this sheet by (its CSS.StyleSheetId,
    /// "style-sheet-<process>-<n>": src/devtools/style_sheet_ids.zig), given
    /// the first time DevTools names it; 0 until then. Blink keeps it in a
    /// WeakIdentifierMap over the CSSStyleSheet (IdentifiersFactory::
    /// IdForCSSStyleSheet): one number per sheet for its life, never reused.
    inspector_id: u64 = 0,
    /// The document of an inspector style sheet (StyleEngine.inspectorSheet;
    /// Blink's sheet owned by the document): a raw back link, the
    /// document's engine holds the sheet. Null for every other sheet.
    inspector_document: ?*runtime.Instance = null,

    pub const Options = struct {
        owner_node: ?*runtime.Instance = null,
        title: []const u8 = "",
        alternate: bool = false,
        media: []const u8 = "",
        location: ?[]const u8 = null,
        base_url: []const u8 = "",
        referrer_policy: @import("fetch").internal.ReferrerPolicy = .empty,
        encoding: ?*const css.rules.stylesheet_encoding.Encoding = null,
        origin_clean: bool = true,
        mode: ParseMode = .{},
    };

    /// HTML "create a CSS style sheet" with `text` as its contents. The
    /// caller holds the one reference it returns with.
    pub fn create(allocator: Allocator, text: []const u8, options: Options) Allocator.Error!*SheetRecord {
        const self = try allocator.create(SheetRecord);
        errdefer allocator.destroy(self);
        self.* = .{ .allocator = allocator, .owner_node = options.owner_node, .alternate = options.alternate, .origin_clean = options.origin_clean, .mode = options.mode, .referrer_policy = options.referrer_policy, .encoding = options.encoding };
        errdefer self.freeStrings();
        self.title = try allocator.dupe(u8, options.title);
        self.media_text = try allocator.dupe(u8, options.media);
        self.base_url = try allocator.dupe(u8, options.base_url);
        if (options.location) |l| self.location = try allocator.dupe(u8, l);
        self.text = try allocator.dupe(u8, text);
        return self;
    }

    fn freeStrings(self: *SheetRecord) void {
        self.allocator.free(self.title);
        self.allocator.free(self.media_text);
        self.allocator.free(self.base_url);
        if (self.location) |l| self.allocator.free(l);
        self.location = null;
        if (self.text) |t| self.allocator.free(t);
        self.text = null;
    }

    pub fn ref(self: *SheetRecord) void {
        self.refs += 1;
    }

    /// One holder lets the sheet go; the last frees it, and its rules (an
    /// import's sheet goes with its rule, unless something else holds it).
    pub fn unref(self: *SheetRecord) void {
        self.refs -= 1;
        if (self.refs > 0) return;
        self.dropCompiled();
        for (self.import_slots.items) |slot| if (slot) |r| r.unref();
        self.import_slots.deinit(self.allocator);
        if (self.rules) |*list| {
            for (list.items) |r| {
                @import("font_loading.zig").disconnectRule(r);
                r.parent_sheet = null;
                r.unref();
            }
            list.deinit(self.allocator);
        }
        if (self.media) |*m| m.deinit();
        if (self.namespaces) |map| map.release();
        self.freeStrings();
        self.allocator.destroy(self);
    }

    /// CSSOM "remove a CSS style sheet" step 2, for the owner letting the
    /// sheet go: "Set the CSS style sheet's parent CSS style sheet, owner
    /// node and owner CSS rule to null." The caller then drops its hold.
    pub fn detach(self: *SheetRecord) void {
        if (self.rules) |list| for (list.items) |rule| @import("font_loading.zig").disconnectRule(rule);
        self.owner_node = null;
        self.owner_rule = null;
    }

    /// CSSOM "parent CSS style sheet": the sheet whose @import rule this
    /// sheet is.
    pub fn parentSheet(self: *const SheetRecord) ?*SheetRecord {
        const rule = self.owner_rule orelse return null;
        return rule.sheet();
    }

    /// The constructor document, while it lives.
    pub fn constructorDocument(self: *const SheetRecord) ?*runtime.Instance {
        const document = self.constructor_document orelse return null;
        if (runtime.SlabAllocator.generationOf(document) != self.constructor_document_generation) return null;
        return document;
    }

    /// What the sheet contributes changed.
    pub fn changed(self: *SheetRecord) void {
        self.contents_version +%= 1;
        @import("resource_loading.zig").sheetChanged(self);
        @import("engine.zig").animationsSheetChanged(self);
    }

    /// The media changed (the owner's media attribute, MediaList).
    pub fn setMedia(self: *SheetRecord, text: []const u8) Allocator.Error!void {
        const copy = try self.allocator.dupe(u8, text);
        self.allocator.free(self.media_text);
        self.media_text = copy;
        if (self.media) |*m| m.deinit();
        self.media = null;
        self.media_parsed = false;
        self.changed();
    }

    /// The parsed media list (empty when the text is).
    pub fn mediaList(self: *SheetRecord) ?*const MediaQueryList {
        if (!self.media_parsed) {
            self.media_parsed = true;
            if (std.mem.trim(u8, self.media_text, " \t\n\r\x0c").len != 0) {
                self.media = MediaQueryList.parse(self.allocator, self.media_text) catch null;
            }
        }
        return if (self.media) |*m| m else null;
    }

    /// Whether the sheet's media matches (an empty media list matches).
    pub fn mediaMatches(self: *SheetRecord, values: *const MediaValues) bool {
        const media = self.mediaList() orelse return true;
        return media.matches(values);
    }

    /// The options the sheet's text and rules are parsed with; `context`
    /// lives as long as the parse.
    pub fn parseOptions(self: *const SheetRecord, context: *const UrlContext) css.properties.ParseOptions {
        return .{ .allocator = self.allocator, .quirks = self.mode.quirks, .url_resolver = context.resolver() };
    }

    /// CSS Values 4 §4.5.4: the declaring sheet supplies referrer metadata.
    /// Capture it at the parse, after a fetched sheet's response policy has
    /// arrived. This owned reference lives through the synchronous parse;
    /// each resulting URL keeps its own reference independently of the sheet.
    pub fn resourceSource(self: *const SheetRecord, text: []const u8) Allocator.Error!?*css.style_values.ResourceSource {
        if (!@import("resource_loading.zig").mayHaveResources(text)) return null;
        return try css.style_values.ResourceSource.create(self.allocator, .{
            .base_url = self.base_url,
            .referrer = self.location,
            .referrer_policy = switch (self.referrer_policy) {
                .empty => "",
                .no_referrer => "no-referrer",
                .no_referrer_when_downgrade => "no-referrer-when-downgrade",
                .same_origin => "same-origin",
                .origin => "origin",
                .strict_origin => "strict-origin",
                .origin_when_cross_origin => "origin-when-cross-origin",
                .strict_origin_when_cross_origin => "strict-origin-when-cross-origin",
                .unsafe_url => "unsafe-url",
            },
            .origin_clean = self.origin_clean,
        });
    }

    /// The URL context for this sheet's url()s, the URL parser run on
    /// `instance`.
    pub fn urlContext(self: *const SheetRecord, instance: *runtime.Instance) UrlContext {
        return .{ .instance = instance, .base = self.base_url };
    }

    /// CSSOM "CSS rules": parsed from the kept text on first use.
    /// `instance` is an object of the realm url()s are parsed in.
    pub fn rulesOf(self: *SheetRecord, instance: *runtime.Instance) Allocator.Error!*std.ArrayList(*Rule) {
        var context = self.urlContext(instance);
        return self.rulesWith(self.parseOptions(&context));
    }

    pub fn rulesWith(self: *SheetRecord, options: css.properties.ParseOptions) Allocator.Error!*std.ArrayList(*Rule) {
        if (self.rules) |*list| return list;
        const source = try self.resourceSource(self.text orelse "");
        defer if (source) |value| value.unref();
        var sourced = options;
        sourced.resource_source = source;
        var list: std.ArrayList(*Rule) = .empty;
        errdefer {
            for (list.items) |r| r.unref();
            list.deinit(self.allocator);
        }
        var slots: std.ArrayList(?*Rule) = .empty;
        errdefer {
            for (slots.items) |slot| if (slot) |r| r.unref();
            slots.deinit(self.allocator);
        }
        try rules_mod.parseSheet(.{ .parse = sourced }, self.text orelse "", &list, &slots);
        for (list.items) |r| r.parent_sheet = self;
        self.rules = list;
        self.import_slots = slots;
        // Retain raw stylesheet source text only while DevTools has adopted a
        // Browser (`titlesObserved`), so `CSS.getStyleSheetText` and source
        // line ranges work with zero memory overhead on normal pages.
        if (!inspector_probes.titlesObserved()) {
            if (self.text) |t| self.allocator.free(t);
            self.text = null;
        }
        return &self.rules.?;
    }

    /// The CURRENT sheet's bindings, borrowed. Pending declarations and
    /// ParseContext retain their snapshot when CSSOM changes this sheet.
    pub fn namespaceMap(self: *SheetRecord, instance: *runtime.Instance) Allocator.Error!?*css.namespace_map.NamespaceMap {
        const list = try self.rulesOf(instance);
        if (self.namespaces_version == self.contents_version) return self.namespaces;
        const current = try rules_mod.namespaceMap(self.allocator, list.items);
        if (self.namespaces) |old| old.release();
        self.namespaces = current;
        self.namespaces_version = self.contents_version;
        return current;
    }

    /// CSSOM "set sheet's CSS rules to rules" (replace(), replaceSync()):
    /// the old rules lose their parent sheet.
    pub fn setRules(self: *SheetRecord, new_rules: std.ArrayList(*Rule)) void {
        if (self.rules) |*list| {
            for (list.items) |r| {
                @import("font_loading.zig").disconnectRule(r);
                r.parent_sheet = null;
                r.unref();
            }
            list.deinit(self.allocator);
        }
        if (self.text) |t| self.allocator.free(t);
        self.text = null;
        for (new_rules.items) |r| r.parent_sheet = self;
        self.rules = new_rules;
        self.changed();
    }

    fn dropCompiled(self: *SheetRecord) void {
        if (self.compiled) |c| c.destroy();
        self.compiled = null;
    }

    /// The sheet's rules, compiled for matching (and parsed first, if they
    /// are not yet), made again when the rules have changed.
    pub fn contentsOf(self: *SheetRecord, options: css.properties.ParseOptions) Allocator.Error!*Contents {
        if (self.compiled) |c| if (self.compiled_version == self.contents_version) return c;
        self.dropCompiled();
        const list = try self.rulesWith(options);
        self.compiled = try Contents.compile(self.allocator, list.items);
        self.compiled_version = self.contents_version;
        return self.compiled.?;
    }

    /// The import at `index` was fetched: `child` is its sheet (the hold is
    /// taken). Its rule is the one parsed at that index, still in the rules
    /// or not; with none (CSS dropped it), the sheet goes.
    pub fn attachImport(self: *SheetRecord, options: css.properties.ParseOptions, index: usize, child: *SheetRecord) Allocator.Error!void {
        _ = self.rulesWith(options) catch |err| {
            child.unref();
            return err;
        };
        const rule = (if (index < self.import_slots.items.len) self.import_slots.items[index] else null) orelse return child.unref();
        const import = &rule.data.import;
        if (import.child) |old| {
            old.owner_rule = null;
            old.unref();
        }
        import.child = child;
        child.owner_rule = rule;
        self.changed();
    }

    /// The import reached by `path` (indices of @import rules, outermost
    /// first), or null.
    pub fn importAt(self: *SheetRecord, path: []const u16) ?*SheetRecord {
        var record: *SheetRecord = self;
        for (path) |index| {
            if (index >= record.import_slots.items.len) return null;
            const rule = record.import_slots.items[index] orelse return null;
            record = rule.data.import.child orelse return null;
        }
        return record;
    }
};

/// What a MediaList is a view of: a sheet's media, or an @media or
/// @import rule's media query list. Held by the MediaList.
pub const MediaOf = union(enum) {
    sheet: *SheetRecord,
    rule: *Rule,
};

/// What a CSSRuleList lists: a sheet's CSS rules, or a group rule's child
/// CSS rules. Held by the list.
pub const RulesOf = union(enum) {
    sheet: *SheetRecord,
    rule: *Rule,
};

/// One complex selector of a style rule: what the cascade matches.
pub const RuleData = struct {
    complex: *const selector.ComplexSelector,
    specificity: css.cascade.Specificity,
    block: *const DeclarationBlock,
    /// The rule's position among the sheet's rules (order of appearance).
    position: u32,
    /// The rule's layer, an index into `Contents.layers`; null unlayered.
    layer: ?u16,
    /// The innermost @media condition around the rule, an index into
    /// `Contents.conditions`; null for none.
    condition: ?u32,
    /// The pseudo-element the rule styles: the one the subject compound
    /// names - for ::slotted() and ::part(), the one after them - if any.
    pseudo: ?[]const u8,
    /// The rule is inside an @starting-style rule: it applies only to the
    /// starting style (CSS Transitions 2 3.3).
    starting: bool = false,
    /// The innermost @scope rule around the rule, an index into
    /// `Contents.scopes`: a scoped style rule (Cascade 6 3.5.3). Null for
    /// every rule outside @scope, which matching checks first and nothing
    /// else.
    scope: ?u32 = null,
    /// The ids, classes and type names its ancestor compounds require
    /// (ancestor_filter.Hashes): what the update walk's ancestor filter
    /// rejects it on before it is matched ([ruling load119-34]).
    ancestor_hashes: @import("ancestor_filter.zig").Hashes = .{},
};

/// An @scope rule (Cascade 6 3.5): its boundaries' selectors, in the rule
/// tree, and the @scope rule around it (3.5.5 "Scope Nesting": its
/// <scope-start> is matched relative to that rule's scoping roots).
pub const ScopeData = struct {
    /// <scope-start>; null: the implicit scope (3.5.4, the owner node's
    /// parent element, the shadow host, or the tree's root).
    start: ?*const selector.SelectorList,
    /// <scope-end>; null: no scoping limits.
    end: ?*const selector.SelectorList,
    parent: ?u32,
};

/// One conditional group rule around a rule: an @media rule's list, or an
/// @container rule's conditions (CSS Conditional 5 5.4), in the rule tree.
pub const Condition = struct {
    /// The @media rule's list; null for an @container rule.
    media: ?*const MediaQueryList = null,
    /// The @container rule's conditions, compiled for evaluation when the
    /// sheet is (OWNED: Contents.destroy frees it); null for an @media rule.
    container: ?*css.container_queries.Compiled = null,
    parent: ?u32,
};

/// The element whose style is being resolved, as an @container condition
/// asks (CSS Conditional 5 5.4: "filtered by its condition to only match
/// when the container query is true for their element's query container"):
/// `holds` selects that element's query container for the condition and
/// evaluates the query against it.
pub const ContainerQueries = struct {
    context: *anyopaque,
    holds: *const fn (context: *anyopaque, conditions: *const css.container_queries.Compiled) bool,
};

/// A CSS-connected font rule and its existing conditional-rule chain.
/// The rule tree owns the rule; this index borrows it until recompilation.
pub const FontRuleData = struct {
    rule: *Rule,
    condition: ?u32,
};

/// A valid @property and its enclosing media conditions. The rule tree owns
/// the record; this ordered index borrows it until recompilation.
pub const PropertyRuleData = struct { rule: *Rule, condition: ?u32 };

/// A @keyframes rule (CSS Animations 1 section 3) with its @media condition
/// and its layer, an index into `Contents.layers` (null unlayered): the
/// style engine picks the rule an animation-name refers to by layer order,
/// then order of appearance (Cascade 5 6.4: at-rules "use the layer order
/// when resolving collisions"). The rule tree owns the rule; this ordered
/// index borrows it until recompilation.
pub const KeyframesRuleData = struct { rule: *Rule, condition: ?u32, layer: ?u16 };

/// An @function rule (CSS Mixins 1 §2.1) with its @media condition and its
/// layer (an index into `Contents.layers`, null unlayered): the style
/// engine finds the rule a <dashed-function> names by layer order, then
/// order of appearance (§2.1.1: "the rule in the stronger cascade layer
/// wins, and rules defined later win within the same layer"). Its body's
/// declaration runs are `Contents.function_bodies[body_start..body_end]`.
/// The rule tree owns the rule; this index borrows it until recompilation.
pub const FunctionRuleData = struct { rule: *Rule, condition: ?u32, layer: ?u16, body_start: u32, body_end: u32 };

/// One CSSFunctionDeclarations run of an @function body, in order, with the
/// conditional rules around it inside the body (an index into
/// `Contents.conditions` whose chain stops at the function: the function's
/// own condition is its rule's). CSS Mixins 1 §4.1: "Conditional group
/// rules within @function are processed as normal" - evaluated when the
/// function is called (Blink FlattenFunctionBody; WebKit evaluates its
/// @container blocks at call time too).
pub const FunctionBodyEntry = struct { block: *const DeclarationBlock, condition: ?u32 };

/// An @import rule, as the cascade substitutes its sheet.
pub const ImportRule = struct {
    media: *const MediaQueryList,
    /// The rule's layer (`layer` / `layer(name)`), an index into `layers`.
    layer: ?u16,
    /// The sheet the loader fetched for it.
    child: ?*SheetRecord,
};

pub const Contents = struct {
    allocator: Allocator,
    /// The style rules indexed, in order (the tree holds them).
    style_rules: std.ArrayList(*Rule) = .empty,
    /// CSS Font Loading 3 §4.2: font faces in stylesheet order. Empty
    /// until a font rule is compiled; ordinary sheets allocate nothing.
    font_rules: std.ArrayList(FontRuleData) = .empty,
    /// Properties and Values §2.1: registration order ignores layer rank.
    property_rules: std.ArrayList(PropertyRuleData) = .empty,
    /// CSS Animations 1 §3: the @keyframes rules, in order of appearance.
    keyframes_rules: std.ArrayList(KeyframesRuleData) = .empty,
    /// CSS Mixins 1 §2.1: the @function rules, in order of appearance, and
    /// their bodies' declaration runs.
    function_rules: std.ArrayList(FunctionRuleData) = .empty,
    function_bodies: std.ArrayList(FunctionBodyEntry) = .empty,
    rules: std.ArrayList(RuleData) = .empty,
    conditions: std.ArrayList(Condition) = .empty,
    /// The sheet's layer names, as dotted paths (anonymous layers get a
    /// name no author can write), in order of first declaration.
    layers: std.ArrayList([]u8) = .empty,
    imports: std.ArrayList(ImportRule) = .empty,
    /// The @scope rules, in order (RuleData.scope indexes this).
    scopes: std.ArrayList(ScopeData) = .empty,
    /// The sheet's default namespace is HTML's: it matches HTML elements
    /// only (stated in the file comment).
    html_only: bool = false,
    /// Some style rule is inside an @starting-style rule (RuleData.starting).
    starting_rules: bool = false,
    /// A global at-rule the sheet keeps no list of - @font-feature-values,
    /// @counter-style, @font-palette-values, @view-transition, @position-try,
    /// @page: a change of this sheet reaches every style
    /// (StyleEngine.scopedRebuild, [ruling load119-26]).
    other_global_rules: bool = false,
    buckets: Buckets,
    /// A sheet parsed on its own (`parse`: the UA sheet) owns its tree.
    owned_tree: ?std.ArrayList(*Rule) = null,

    pub const Buckets = struct {
        id: std.StringHashMapUnmanaged(std.ArrayList(u32)) = .empty,
        class: std.StringHashMapUnmanaged(std.ArrayList(u32)) = .empty,
        tag: std.StringHashMapUnmanaged(std.ArrayList(u32)) = .empty,
        attribute: std.StringHashMapUnmanaged(std.ArrayList(u32)) = .empty,
        universal: std.ArrayList(u32) = .empty,
        pseudo: std.ArrayList(u32) = .empty,
        /// Rules whose subject compound has ::slotted() (CSS Scoping 3.2.2),
        /// matched against the elements assigned to the sheet's slots.
        slotted: std.ArrayList(u32) = .empty,
        /// Rules whose subject compound has ::part() (CSS Shadow Parts
        /// 4.1), matched against the parts of the sheet's tree's hosts.
        part: std.ArrayList(u32) = .empty,
        /// Blink RuleSet::AddRule / WebKit RuleSet::addRule dedicated
        /// pseudo-class buckets: rules whose subject compound requires a
        /// top-level :autofill, :focus/:focus-visible, :root, or
        /// :link/:visited/:any-link stay out of `universal` (and out of
        /// id/class/attribute/tag buckets for :autofill, :focus and :root),
        /// so ordinary elements never evaluate them.
        autofill: std.ArrayList(u32) = .empty,
        focus: std.ArrayList(u32) = .empty,
        root: std.ArrayList(u32) = .empty,
        link: std.ArrayList(u32) = .empty,
        /// The ::before, ::after and ::marker rules (also in `pseudo`),
        /// filed by their subject compound's ID, class, attribute name or
        /// type as an element's rules are: a request for one of those
        /// pseudo-elements, and the question whether a rule can match one
        /// at all, read only the rules the element's own keys select
        /// (Blink's RuleSet buckets a pseudo-element rule by its subject
        /// compound, rule_set.cc ExtractBestSelectorValues).
        generated: Keyed = .{},
        /// Debug builds: the rules filed under a key their subject
        /// compound's :is() or :where() arguments share (`sharedArgumentKey`),
        /// which style resolution checks match no element without that key
        /// (engine.checkArgumentKeyed).
        argument_keyed: if (builtin.mode == .debug) std.ArrayList(ArgumentKeyed) else void = if (builtin.mode == .debug) .empty else {},

        pub const ArgumentKeyed = struct { index: u32, key: BucketKey, generated: bool };

        /// Rules filed by a key of their subject compound.
        pub const Keyed = struct {
            id: std.StringHashMapUnmanaged(std.ArrayList(u32)) = .empty,
            class: std.StringHashMapUnmanaged(std.ArrayList(u32)) = .empty,
            tag: std.StringHashMapUnmanaged(std.ArrayList(u32)) = .empty,
            attribute: std.StringHashMapUnmanaged(std.ArrayList(u32)) = .empty,
            universal: std.ArrayList(u32) = .empty,

            fn deinit(self: *Keyed, allocator: Allocator) void {
                inline for (.{ &self.id, &self.class, &self.tag, &self.attribute }) |map| {
                    var it = map.valueIterator();
                    while (it.next()) |list| list.deinit(allocator);
                    map.deinit(allocator);
                }
                self.universal.deinit(allocator);
            }

            /// Every rule a key of `element` selects, the universal ones
            /// first; in quirks mode every ID and class rule, which match
            /// ASCII case-insensitively.
            pub fn collect(self: *const Keyed, element: ElementKeys, quirks: bool, out: *std.ArrayList(u32), allocator: Allocator) Allocator.Error!void {
                try out.appendSlice(allocator, self.universal.items);
                if (quirks) {
                    inline for (.{ &self.id, &self.class }) |map| {
                        var it = map.valueIterator();
                        while (it.next()) |list| try out.appendSlice(allocator, list.items);
                    }
                } else {
                    if (element.id.len != 0) if (self.id.get(element.id)) |list| try out.appendSlice(allocator, list.items);
                    try element.collectClasses(&self.class, out, allocator);
                }
                if (self.tag.get(element.local_name_lower)) |list| try out.appendSlice(allocator, list.items);
                try element.collectAttributes(&self.attribute, out, allocator);
            }
        };

        fn deinit(self: *Buckets, allocator: Allocator) void {
            if (builtin.mode == .debug) self.argument_keyed.deinit(allocator);
            self.generated.deinit(allocator);
            inline for (.{ &self.id, &self.class, &self.tag, &self.attribute }) |map| {
                var it = map.valueIterator();
                while (it.next()) |list| list.deinit(allocator);
                map.deinit(allocator);
            }
            self.universal.deinit(allocator);
            self.pseudo.deinit(allocator);
            self.slotted.deinit(allocator);
            self.part.deinit(allocator);
            self.autofill.deinit(allocator);
            self.focus.deinit(allocator);
            self.root.deinit(allocator);
            self.link.deinit(allocator);
        }
    };

    /// A sheet of its own: `text` parsed into a tree this owns, compiled.
    pub fn parse(allocator: Allocator, text: []const u8, options: struct { quirks: bool = false, url_resolver: ?UrlResolver = null, user_agent: bool = false }) Allocator.Error!*Contents {
        var tree: std.ArrayList(*Rule) = .empty;
        var tree_owned = true;
        defer if (tree_owned) {
            for (tree.items) |r| r.unref();
            tree.deinit(allocator);
        };
        try rules_mod.parseSheet(.{ .parse = .{ .allocator = allocator, .quirks = options.quirks, .url_resolver = options.url_resolver, .user_agent = options.user_agent } }, text, &tree, null);
        const self = try compile(allocator, tree.items);
        self.owned_tree = tree;
        tree_owned = false;
        return self;
    }

    /// The index of the rule tree `items` (a sheet's top-level rules).
    pub fn compile(allocator: Allocator, items: []const *Rule) Allocator.Error!*Contents {
        const self = try allocator.create(Contents);
        self.* = .{ .allocator = allocator, .buckets = .{} };
        errdefer self.destroy();
        var compiler: Compiler = .{ .contents = self };
        try compiler.ruleList(items, null, null);
        return self;
    }

    pub fn destroy(self: *Contents) void {
        const a = self.allocator;
        self.style_rules.deinit(a);
        self.font_rules.deinit(a);
        self.property_rules.deinit(a);
        self.keyframes_rules.deinit(a);
        self.function_rules.deinit(a);
        self.function_bodies.deinit(a);
        self.rules.deinit(a);
        for (self.conditions.items) |c| if (c.container) |compiled| {
            compiled.deinit();
            a.destroy(compiled);
        };
        self.conditions.deinit(a);
        for (self.layers.items) |name| a.free(name);
        self.layers.deinit(a);
        self.imports.deinit(a);
        self.scopes.deinit(a);
        self.buckets.deinit(a);
        if (self.owned_tree) |*tree| {
            for (tree.items) |r| r.unref();
            tree.deinit(a);
        }
        a.destroy(self);
    }

    /// Whether the condition chain ending at `condition` holds, for a
    /// name-defining rule (@font-face, @property, @keyframes): an @container
    /// rule around it does not constrain it (CSS Conditional 5 5.4: "Global,
    /// name-defining at-rules ... defined inside container queries are not
    /// constrained by the container query conditions").
    pub fn conditionHolds(self: *const Contents, condition: ?u32, values: *const MediaValues) bool {
        var current = condition;
        while (current) |index| {
            const c = &self.conditions.items[index];
            if (c.media) |media| if (!media.matches(values)) return false;
            current = c.parent;
        }
        return true;
    }

    /// Whether the condition chain ending at `condition` has an @container
    /// condition: what it holds for depends on the element.
    pub fn conditionReadsContainer(self: *const Contents, condition: ?u32) bool {
        var current = condition;
        while (current) |index| {
            const c = &self.conditions.items[index];
            if (c.container != null) return true;
            current = c.parent;
        }
        return false;
    }

    /// Whether the condition chain ending at `condition` holds for a style
    /// rule matched against the element `queries` answers for: every @media
    /// list matches, and every @container condition is true for that
    /// element's query container (5.4: nested container queries "apply when
    /// all of the wrapping container queries are true for that element").
    pub fn conditionHoldsFor(self: *const Contents, condition: ?u32, values: *const MediaValues, queries: ?ContainerQueries) bool {
        var current = condition;
        while (current) |index| {
            const c = &self.conditions.items[index];
            if (c.media) |media| if (!media.matches(values)) return false;
            if (c.container) |conditions| {
                const q = queries orelse return false;
                if (!q.holds(q.context, conditions)) return false;
            }
            current = c.parent;
        }
        return true;
    }

    /// The rules that can match an element with these id, classes, local
    /// name and attribute names (Blink's RuleSet buckets: a rule is filed
    /// under the most selective simple selector of its subject compound).
    /// In quirks mode ids and classes match case-insensitively, so every id
    /// and class rule is a candidate.
    pub fn collectCandidates(self: *const Contents, element: ElementKeys, pseudo: ?[]const u8, quirks: bool, out: *std.ArrayList(u32), allocator: Allocator) Allocator.Error!void {
        if (pseudo) |name| {
            if (isGenerated(name)) return self.buckets.generated.collect(element, quirks, out, allocator);
            return out.appendSlice(allocator, self.buckets.pseudo.items);
        }
        try out.appendSlice(allocator, self.buckets.universal.items);
        // Dedicated pseudo-class buckets (Blink RuleSet::AddRule): :autofill
        // only on an element the autofill predicate matches (HTML 4.16.3,
        // the one selector matching reads); :focus/:focus-visible only when
        // focused; :root only on the document element; :link/:visited only
        // on link-capable elements with href.
        if (element.is_autofilled and self.buckets.autofill.items.len != 0) try out.appendSlice(allocator, self.buckets.autofill.items);
        if (element.is_focused and self.buckets.focus.items.len != 0) try out.appendSlice(allocator, self.buckets.focus.items);
        if (element.is_root and self.buckets.root.items.len != 0) try out.appendSlice(allocator, self.buckets.root.items);
        if (element.is_link and self.buckets.link.items.len != 0) try out.appendSlice(allocator, self.buckets.link.items);
        if (quirks) {
            inline for (.{ &self.buckets.id, &self.buckets.class }) |map| {
                var it = map.valueIterator();
                while (it.next()) |list| try out.appendSlice(allocator, list.items);
            }
        } else {
            if (element.id.len != 0) if (self.buckets.id.get(element.id)) |list| try out.appendSlice(allocator, list.items);
            try element.collectClasses(&self.buckets.class, out, allocator);
        }
        if (self.buckets.tag.get(element.local_name_lower)) |list| try out.appendSlice(allocator, list.items);
        try element.collectAttributes(&self.buckets.attribute, out, allocator);
    }
};

/// What the buckets key on, of one element.
pub const ElementKeys = struct {
    id: []const u8,
    class_name: []const u8,
    local_name_lower: []const u8,
    /// Lowercased attribute local names.
    attribute_names: []const []const u8,
    /// False when `attribute_names` is not all of them (an element with
    /// more names than style resolution collects, or a name it cannot
    /// lowercase in its buffer): every rule filed under an attribute name
    /// is then a candidate (GitHub #425).
    all_attribute_names: bool = true,

    is_focused: bool = false,
    is_root: bool = false,
    is_link: bool = false,
    /// The element matches :autofill (HTML 4.16.3: an input the user agent
    /// autofilled), read through the same predicate selector matching uses
    /// (dom.html_pseudo_classes `.autofill`).
    is_autofilled: bool = false,
    /// The element's distinct class tokens, split once for its whole
    /// resolution - every sheet and every generated-content request reads
    /// them - from its class value's token list (attribute_values.Table
    /// ClassNames, the split DOM queries and class selectors share). Blink's
    /// ElementRuleCollector::CollectMatchingRules loops over
    /// `element.ClassNames()`, the element's SpaceSplitString split once per
    /// value, for each RuleSet's ClassRules (core/css/
    /// element_rule_collector.cc; read for the design). Null: no token list
    /// (no values table, more tokens than the engine's buffer), and
    /// `class_name` is split here (GitHub #119, [rulings load119-6, -7]).
    classes: ?[]const []const u8 = null,
    /// Debug builds: the values table's count of passes over class values'
    /// bytes (attribute_values.Table.class_scans), which every split of
    /// `class_name` here adds to - the tests that bound those passes see
    /// the candidate collection's too (GitHub #119, [ruling load119-7]).
    /// Null in every other build.
    class_scans: ?*usize = null,

    fn noteClassSplit(self: ElementKeys) void {
        if (self.class_name.len == 0) return;
        if (self.class_scans) |count| count.* += 1;
    }

    /// Whether the element carries `key` as collecting candidates reads it:
    /// in quirks mode every ID and class rule is a candidate. Debug builds'
    /// check of the rules filed by their :is() arguments' shared key
    /// (engine.checkArgumentKeyed).
    pub fn carries(self: ElementKeys, key: BucketKey, quirks: bool) bool {
        switch (key.kind) {
            .id => return quirks or std.mem.eql(u8, self.id, key.value),
            .class => {
                if (quirks) return true;
                if (self.classes) |tokens| {
                    for (tokens) |class| if (std.mem.eql(u8, class, key.value)) return true;
                    return false;
                }
                var words = std.mem.tokenizeAny(u8, self.class_name, " \t\n\r\x0c");
                while (words.next()) |class| if (std.mem.eql(u8, class, key.value)) return true;
                return false;
            },
            .attribute => {
                if (!self.all_attribute_names) return true;
                for (self.attribute_names) |name| if (std.mem.eql(u8, name, key.value)) return true;
                return false;
            },
            .tag => return std.mem.eql(u8, self.local_name_lower, key.value),
        }
    }

    /// Append the rules `attributes` files under the element's attribute
    /// names - all of them when the element's list is not complete.
    fn collectAttributes(self: ElementKeys, attributes: *const std.StringHashMapUnmanaged(std.ArrayList(u32)), out: *std.ArrayList(u32), allocator: Allocator) Allocator.Error!void {
        if (!self.all_attribute_names) {
            var it = attributes.valueIterator();
            while (it.next()) |list| try out.appendSlice(allocator, list.items);
            return;
        }
        for (self.attribute_names) |name| {
            if (attributes.get(name)) |list| try out.appendSlice(allocator, list.items);
        }
    }
    /// Append the rules `classes` files under each of the element's class
    /// tokens - its token list, or `class_name` split here.
    fn collectClasses(self: ElementKeys, classes: *const std.StringHashMapUnmanaged(std.ArrayList(u32)), out: *std.ArrayList(u32), allocator: Allocator) Allocator.Error!void {
        if (self.classes) |tokens| {
            for (tokens) |class| {
                if (classes.get(class)) |list| try out.appendSlice(allocator, list.items);
            }
            return;
        }
        self.noteClassSplit();
        var words = std.mem.tokenizeAny(u8, self.class_name, " \t\n\r\x0c");
        while (words.next()) |class| {
            if (classes.get(class)) |list| try out.appendSlice(allocator, list.items);
        }
    }
};

const Compiler = struct {
    contents: *Contents,
    position: u32 = 0,
    anonymous_layers: u32 = 0,
    /// Inside an @starting-style rule.
    starting: bool = false,
    /// The innermost @scope rule being indexed (`Contents.scopes`).
    scope: ?u32 = null,

    /// Index a list of rules of the tree (CSS's ordering constraints were
    /// applied when the tree was built: an @import or @namespace here
    /// stands where one may).
    fn ruleList(self: *Compiler, items: []const *Rule, condition: ?u32, layer: ?u16) Allocator.Error!void {
        for (items) |rule| switch (rule.data) {
            .style => |*style| {
                try self.styleRule(rule, condition, layer);
                try self.ruleList(style.children.items, condition, layer);
            },
            .nested_declarations => try self.styleRule(rule, condition, layer),
            // CSS Conditional 5 5.4: its style rules match only where its
            // conditions are true for the element's query container
            // (`Contents.conditionHoldsFor`); name-defining rules inside
            // are not constrained (`conditionHolds`).
            .container => |*c| {
                const a = self.contents.allocator;
                const index: u32 = @intCast(self.contents.conditions.items.len);
                try self.contents.conditions.ensureUnusedCapacity(a, 1);
                // Ours until the condition list holds it - then Contents.destroy
                // frees it, so this block's errdefer must end before that.
                const compiled = held: {
                    const made = try a.create(css.container_queries.Compiled);
                    errdefer a.destroy(made);
                    made.* = try css.container_queries.compile(a, &c.conditions);
                    break :held made;
                };
                self.contents.conditions.appendAssumeCapacity(.{ .container = compiled, .parent = condition });
                try self.ruleList(c.children.items, index, layer);
            },
            // Cascade 6 3.5: the style rules inside are scoped style rules
            // (3.5.3), the @scope rule's own scope index recorded on each;
            // name-defining rules inside "are not scoped or otherwise
            // affected", and the style rules inside those (an @layer
            // block's) are scoped (3.5.5).
            .scope => |*s| {
                const index: u32 = @intCast(self.contents.scopes.items.len);
                try self.contents.scopes.append(self.contents.allocator, .{
                    .start = if (s.parsed) |parsed| (if (parsed.start) |*b| b.matching() else null) else null,
                    .end = if (s.parsed) |parsed| (if (parsed.end) |*b| b.matching() else null) else null,
                    .parent = self.scope,
                });
                const outer = self.scope;
                self.scope = index;
                defer self.scope = outer;
                try self.ruleList(s.children.items, condition, layer);
            },
            .import => |*import| {
                // Cascade 5 2: `layer` puts the imported sheet in a new
                // anonymous layer, `layer(name)` in that layer.
                const import_layer: ?u16 = if (import.layer) |name| try self.declareLayer(null, name) else null;
                try self.contents.imports.append(self.contents.allocator, .{ .media = &import.media, .layer = import_layer, .child = import.child });
            },
            .namespace => {}, // URI constraints are already in each parsed selector.
            // A statement declares its layers' order.
            .layer_statement => |l| for (l.names) |name| {
                _ = try self.declareLayer(layer, name);
            },
            .media => |*m| {
                const index: u32 = @intCast(self.contents.conditions.items.len);
                try self.contents.conditions.append(self.contents.allocator, .{ .media = &m.list, .parent = condition });
                try self.ruleList(m.children.items, index, layer);
            },
            // CSS Conditional 3 6.1: decided once, when parsed.
            .supports => |*s| if (s.holds) try self.ruleList(s.children.items, condition, layer),
            .layer_block => |*l| {
                const sub = try self.declareLayer(layer, l.name orelse "");
                try self.ruleList(l.children.items, condition, sub);
            },
            // CSS Transitions 2 3.3: its style rules cascade "as any other
            // grouped style rules without introducing any new ordering", for
            // the starting style only; its name-defining rules as if outside.
            .starting_style => |*group| {
                const outer = self.starting;
                self.starting = true;
                defer self.starting = outer;
                try self.ruleList(group.children.items, condition, layer);
            },
            // CSS Font Loading 3 §4.2: @font-face is indexed in the same
            // conditional context, but contributes no selector or layer rank.
            .font_face => try self.contents.font_rules.append(self.contents.allocator, .{ .rule = rule, .condition = condition }),
            .property => try self.contents.property_rules.append(self.contents.allocator, .{ .rule = rule, .condition = condition }),
            // Fonts 4 §6.9: feature maps contribute no element selector.
            // Fonts4 §9.2: palette descriptors contribute no selector.
            .page, .margin, .font_feature_values, .counter_style, .font_palette_values => self.contents.other_global_rules = true,
            // View Transitions 2 §8.3: read for cross-document transitions,
            // which no navigation here starts; it styles nothing.
            .view_transition => self.contents.other_global_rules = true,
            // Anchor Position 1 §6.5 applies these only while trying a
            // geometry-dependent fallback; they are not author rules.
            .position_try => self.contents.other_global_rules = true,
            // CSS Animations 1 §3: a @keyframes rule, for the style engine's
            // animation-name lookup (lane anim1 C2); its keyframe blocks are
            // read from the rule tree when an animation is made from it.
            .keyframes => try self.contents.keyframes_rules.append(self.contents.allocator, .{ .rule = rule, .condition = condition, .layer = layer }),
            .keyframe => {},
            // CSS Mixins 1 §2.1.2: a custom function is called from any
            // element's value, so a change of it reaches every style (Blink
            // RuleSetFlag::kFunctionRules invalidates every
            // AffectedByCSSFunction style). Its body is read when it is
            // called, never matched.
            .function => |*f| {
                self.contents.other_global_rules = true;
                const start: u32 = @intCast(self.contents.function_bodies.items.len);
                try self.functionBody(f.children.items, null);
                try self.contents.function_rules.append(self.contents.allocator, .{
                    .rule = rule,
                    .condition = condition,
                    .layer = layer,
                    .body_start = start,
                    .body_end = @intCast(self.contents.function_bodies.items.len),
                });
            },
            .function_declarations => {},
        };
    }

    /// CSS Mixins 1 §4.1: an @function body's runs in order, each with the
    /// conditional rules around it compiled into `Contents.conditions`
    /// (@media and @container), an @supports decided when parsed
    /// (Conditional 3 6.1).
    fn functionBody(self: *Compiler, items: []const *Rule, condition: ?u32) Allocator.Error!void {
        const a = self.contents.allocator;
        for (items) |rule| switch (rule.data) {
            .function_declarations => |*block| try self.contents.function_bodies.append(a, .{ .block = block, .condition = condition }),
            .media => |*m| {
                const index: u32 = @intCast(self.contents.conditions.items.len);
                try self.contents.conditions.append(a, .{ .media = &m.list, .parent = condition });
                try self.functionBody(m.children.items, index);
            },
            .supports => |*s| if (s.holds) try self.functionBody(s.children.items, condition),
            .container => |*c| {
                const index: u32 = @intCast(self.contents.conditions.items.len);
                try self.contents.conditions.ensureUnusedCapacity(a, 1);
                const compiled = held: {
                    const made = try a.create(css.container_queries.Compiled);
                    errdefer a.destroy(made);
                    made.* = try css.container_queries.compile(a, &c.conditions);
                    break :held made;
                };
                self.contents.conditions.appendAssumeCapacity(.{ .container = compiled, .parent = condition });
                try self.functionBody(c.children.items, index);
            },
            else => {},
        };
    }

    /// Cascade 5 6.4.2: a layer named `name` inside `parent` - its index,
    /// declared now if it is new. An empty name is a new anonymous layer.
    fn declareLayer(self: *Compiler, parent: ?u16, name: []const u8) Allocator.Error!?u16 {
        const a = self.contents.allocator;
        var full: std.ArrayList(u8) = .empty;
        defer full.deinit(a);
        if (parent) |p| {
            try full.appendSlice(a, self.contents.layers.items[p]);
            try full.append(a, '.');
        }
        if (name.len == 0) {
            self.anonymous_layers += 1;
            try full.print(a, "\x00anonymous{d}", .{self.anonymous_layers});
        } else {
            for (name) |c| if (c == ' ' or c == '\t' or c == '\n') return parent;
            try full.appendSlice(a, name);
        }
        // Declaring "a.b" also declares "a".
        var start: usize = 0;
        var result: ?u16 = parent;
        while (true) {
            const dot = std.mem.indexOfScalarPos(u8, full.items, start, '.');
            const prefix = if (dot) |d| full.items[0..d] else full.items;
            result = try self.layerIndex(prefix);
            start = (dot orelse break) + 1;
        }
        return result;
    }

    fn layerIndex(self: *Compiler, path: []const u8) Allocator.Error!u16 {
        for (self.contents.layers.items, 0..) |existing, i| if (std.mem.eql(u8, existing, path)) return @intCast(i);
        const copy = try self.contents.allocator.dupe(u8, path);
        errdefer self.contents.allocator.free(copy);
        try self.contents.layers.append(self.contents.allocator, copy);
        return @intCast(self.contents.layers.items.len - 1);
    }

    fn styleRule(self: *Compiler, rule: *Rule, condition: ?u32, layer: ?u16) Allocator.Error!void {
        const a = self.contents.allocator;
        const selectors = rule.matchingSelectors().?;
        const block = rule.block().?;
        try self.contents.style_rules.append(a, rule);
        const position = self.position;
        self.position += 1;
        for (selectors.selectors) |*complex| {
            const spec = complex.calculateSpecificity();
            const index: u32 = @intCast(self.contents.rules.items.len);
            try self.contents.rules.append(a, .{
                .complex = complex,
                .specificity = .{ .a = spec.id, .b = spec.class, .c = spec.element },
                .block = block,
                .position = position,
                .layer = layer,
                .condition = condition,
                .pseudo = styledPseudoElementOf(&complex.compound),
                .starting = self.starting,
                .scope = self.scope,
                .ancestor_hashes = .ofComplex(complex),
            });
            if (self.starting) self.contents.starting_rules = true;
            try self.bucket(index, complex);
        }
    }

    /// File rule `index` under its subject compound's most selective simple
    /// selector: dedicated pseudo-class buckets (:autofill, :focus/:focus-visible,
    /// :root) first (at most one element per document matches them, matching
    /// Blink's RuleSet::AddRule and WebKit's RuleSet::addRule), else ID, class,
    /// attribute name, type, :link/:visited/:any-link, or universal.
    fn bucket(self: *Compiler, index: u32, complex: *const selector.ComplexSelector) Allocator.Error!void {
        const a = self.contents.allocator;
        const b = &self.contents.buckets;
        if (pseudoElementOf(&complex.compound)) |name| {
            if (std.mem.eql(u8, name, "slotted")) return b.slotted.append(a, index);
            if (std.mem.eql(u8, name, "part")) return b.part.append(a, index);
            try b.pseudo.append(a, index);
            if (!isGenerated(name)) return;
            // The subject compound's most selective key, in the element
            // rules' order: ID, class, attribute name, type.
            var id: ?[]const u8 = null;
            var class: ?[]const u8 = null;
            var attribute: ?[]const u8 = null;
            var tag: ?[]const u8 = null;
            for (complex.compound.simple_selectors) |*simple| switch (simple.*) {
                .Id => |sel| id = id orelse sel.id,
                .Class => |sel| class = class orelse sel.class_name,
                .Attribute => |sel| if (sel.namespace == .none) {
                    attribute = attribute orelse sel.lower_name;
                },
                .Type => |sel| tag = tag orelse sel.lower_name,
                else => {},
            };
            const g = &b.generated;
            const key: ?struct { map: *std.StringHashMapUnmanaged(std.ArrayList(u32)), value: []const u8 } =
                if (id) |k| .{ .map = &g.id, .value = k } else if (class) |k| .{ .map = &g.class, .value = k } else if (attribute) |k| .{ .map = &g.attribute, .value = k } else if (tag) |k| .{ .map = &g.tag, .value = k } else null;
            const found = key orelse {
                const shared = sharedArgumentKey(&complex.compound) orelse return g.universal.append(a, index);
                return self.fileByArgumentKey(index, shared, true);
            };
            const slot = try found.map.getOrPut(a, found.value);
            if (!slot.found_existing) slot.value_ptr.* = .empty;
            return slot.value_ptr.append(a, index);
        }
        var id: ?[]const u8 = null;
        var class: ?[]const u8 = null;
        var attribute: ?[]const u8 = null;
        var tag: ?[]const u8 = null;
        var has_focus = false;
        var has_root = false;
        var has_link = false;
        for (complex.compound.simple_selectors) |*simple| switch (simple.*) {
            .Id => |s| id = id orelse s.id,
            .Class => |s| class = class orelse s.class_name,
            .Attribute => |s| if (s.namespace == .none) {
                attribute = attribute orelse s.lower_name;
            },
            .Type => |s| tag = tag orelse s.lower_name,
            .PseudoClass => |p| switch (p.kind) {
                .Autofill => return b.autofill.append(a, index),
                .Focus, .FocusVisible => has_focus = true,
                .Root => has_root = true,
                .Link, .Visited, .AnyLink => has_link = true,
                else => {},
            },
            else => {},
        };
        if (has_focus) return b.focus.append(a, index);
        if (has_root) return b.root.append(a, index);
        const target: ?struct { map: *std.StringHashMapUnmanaged(std.ArrayList(u32)), key: []const u8 } =
            if (id) |k| .{ .map = &b.id, .key = k } else if (class) |k| .{ .map = &b.class, .key = k } else if (attribute) |k| .{ .map = &b.attribute, .key = k } else if (tag) |k| .{ .map = &b.tag, .key = k } else null;
        const t = target orelse {
            // A key every argument of a top-level :is() or :where() names
            // is as selective as one of the compound's own, and more than
            // :link's bucket.
            if (sharedArgumentKey(&complex.compound)) |shared| return self.fileByArgumentKey(index, shared, false);
            if (has_link) return b.link.append(a, index);
            return b.universal.append(a, index);
        };
        const slot = try t.map.getOrPut(a, t.key);
        if (!slot.found_existing) slot.value_ptr.* = .empty;
        try slot.value_ptr.append(a, index);
    }

    /// File rule `index` under `key`, a key its subject compound's :is() or
    /// :where() arguments share: with the element rules, or with the
    /// ::before, ::after and ::marker rules (`generated`).
    fn fileByArgumentKey(self: *Compiler, index: u32, key: BucketKey, generated: bool) Allocator.Error!void {
        const a = self.contents.allocator;
        const b = &self.contents.buckets;
        const map = if (generated) switch (key.kind) {
            .id => &b.generated.id,
            .class => &b.generated.class,
            .attribute => &b.generated.attribute,
            .tag => &b.generated.tag,
        } else switch (key.kind) {
            .id => &b.id,
            .class => &b.class,
            .attribute => &b.attribute,
            .tag => &b.tag,
        };
        if (builtin.mode == .debug) try b.argument_keyed.append(a, .{ .index = index, .key = key, .generated = generated });
        const slot = try map.getOrPut(a, key.value);
        if (!slot.found_existing) slot.value_ptr.* = .empty;
        try slot.value_ptr.append(a, index);
    }
};

/// A key the buckets file rules under: an ID, a class, an attribute's local
/// name (lowercased, in no namespace) or a type's lowercased local name -
/// what `ElementKeys` collects candidates by.
pub const BucketKey = struct {
    kind: Kind,
    value: []const u8,

    pub const Kind = enum { id, class, attribute, tag };

    fn eql(a: BucketKey, b: BucketKey) bool {
        return a.kind == b.kind and std.mem.eql(u8, a.value, b.value);
    }
};

/// Keys every element a compound matches carries - some of them: a set of
/// at most `capacity`, so any one of its keys files a rule soundly.
const KeySet = struct {
    items: [capacity]BucketKey = undefined,
    len: u8 = 0,

    const capacity = 16;

    fn add(self: *KeySet, key: BucketKey) void {
        if (self.len == capacity or self.has(key)) return;
        self.items[self.len] = key;
        self.len += 1;
    }

    fn has(self: *const KeySet, key: BucketKey) bool {
        for (self.items[0..self.len]) |known| if (known.eql(key)) return true;
        return false;
    }

    /// Keep only the keys `other` holds too.
    fn intersect(self: *KeySet, other: *const KeySet) void {
        var kept: u8 = 0;
        for (self.items[0..self.len]) |key| if (other.has(key)) {
            self.items[kept] = key;
            kept += 1;
        };
        self.len = kept;
    }

    /// The most selective key, in the buckets' order: ID, class, attribute
    /// name, type.
    fn best(self: *const KeySet) ?BucketKey {
        inline for (.{ BucketKey.Kind.id, .class, .attribute, .tag }) |kind| {
            for (self.items[0..self.len]) |key| if (key.kind == kind) return key;
        }
        return null;
    }
};

/// How deep :is() and :where() lists nested in each other are read for a
/// shared key; a deeper one gives none.
const max_argument_depth = 8;

/// The most selective key every argument of one of `compound`'s top-level
/// :is() or :where() names in its subject compound, or null ([rulings
/// load119-38, load119-39] (iv-c)). An element matching the compound
/// matches one argument, so it carries a key they all name. This is the
/// narrow case of Gecko's disjoint buckets, where the rule lands in one
/// bucket and no element meets it twice: Stylo inserts a rule whose
/// multi-argument :is()/:where() names a bucket per argument into each of
/// those buckets, skipping one equal to the last (servo/components/style/
/// selector_map.rs, find_bucket and specific_bucket_for). Blink reads a
/// single-argument list only (rule_set.cc, ExtractBucketingValues:
/// CSSSelectorList::IsSingleComplexSelector). Both read for the design, no
/// code taken (MPL 2.0, LGPL).
///
/// - An argument naming none of the others' keys leaves the rule where it
///   was; :where()'s zero specificity is the cascade's, untouched here.
/// - A forgiving list's argument that failed to parse was dropped from the
///   list (Selectors 4 3.4: it matches nothing) and constrains nothing.
/// - CSS Nesting's `&` reaches here as :is(<parent>) (selector/nesting.zig),
///   or :where(:scope), which names no key.
/// - A featureless shadow host matches no ID, class, attribute or type
///   selector, so no rule filed under a key could match it
///   (engine.matchHostRules reads the universal rules alone).
fn sharedArgumentKey(compound: *const selector.CompoundSelector) ?BucketKey {
    var keys: KeySet = .{};
    for (compound.simple_selectors) |*simple| switch (simple.*) {
        .PseudoClass => |pseudo| switch (pseudo.kind) {
            .Is, .Where => |list| sharedKeys(list, 0, &keys),
            else => {},
        },
        else => {},
    };
    return keys.best();
}

/// Adds to `out` the keys every argument of `list` names.
fn sharedKeys(list: *const selector.SelectorList, depth: u8, out: *KeySet) void {
    if (list.selectors.len == 0 or depth == max_argument_depth) return;
    var shared: KeySet = .{};
    compoundKeys(&list.selectors[0].compound, depth + 1, &shared);
    for (list.selectors[1..]) |*complex| {
        if (shared.len == 0) return;
        var keys: KeySet = .{};
        compoundKeys(&complex.compound, depth + 1, &keys);
        shared.intersect(&keys);
    }
    for (shared.items[0..shared.len]) |key| out.add(key);
}

/// Adds to `out` the keys of `compound` (an :is() or :where() argument's
/// subject compound): its ID, class, attribute-name and type selectors, and
/// the keys its own top-level :is() and :where() share.
fn compoundKeys(compound: *const selector.CompoundSelector, depth: u8, out: *KeySet) void {
    for (compound.simple_selectors) |*simple| switch (simple.*) {
        .Id => |s| out.add(.{ .kind = .id, .value = s.id }),
        .Class => |s| out.add(.{ .kind = .class, .value = s.class_name }),
        .Attribute => |s| if (s.namespace == .none) out.add(.{ .kind = .attribute, .value = s.lower_name }),
        .Type => |s| out.add(.{ .kind = .tag, .value = s.lower_name }),
        .PseudoClass => |pseudo| switch (pseudo.kind) {
            .Is, .Where => |list| sharedKeys(list, depth, out),
            else => {},
        },
        else => {},
    };
}

/// ::before, ::after and ::marker: the pseudo-elements that make a box of
/// their own wherever a rule gives them one (CSS Pseudo 4).
pub fn isGenerated(name: []const u8) bool {
    return std.mem.eql(u8, name, "before") or std.mem.eql(u8, name, "after") or std.mem.eql(u8, name, "marker");
}

fn pseudoElementOf(compound: *const selector.CompoundSelector) ?[]const u8 {
    for (compound.simple_selectors) |*simple| switch (simple.*) {
        .PseudoElement => |p| return p.name,
        else => {},
    };
    return null;
}

/// The pseudo-element a rule styles: the compound's, or - after ::slotted()
/// or ::part(), which select elements - the one that follows, if any.
fn styledPseudoElementOf(compound: *const selector.CompoundSelector) ?[]const u8 {
    var found: ?[]const u8 = null;
    for (compound.simple_selectors) |*simple| switch (simple.*) {
        .PseudoElement => |p| {
            const selects_element = std.mem.eql(u8, p.name, "slotted") or std.mem.eql(u8, p.name, "part");
            if (found == null and selects_element) {
                found = "";
                continue;
            }
            return p.name;
        },
        else => {},
    };
    return null;
}

// ============================================================================
// Tests
// ============================================================================

const testing = std.testing;

test "compiling: rules bucketed by their subject, invalid selectors dropped, conditions kept" {
    const contents = try Contents.parse(testing.allocator,
        \\@charset "utf-8";
        \\@import url(a.css) screen;
        \\#x { color: red }
        \\.a.b { color: red }
        \\div > p { color: red }
        \\[hidden] { display: none }
        \\* { margin: 0 }
        \\p::before { color: red }
        \\!bad { color: red }
        \\@import url(late.css);
        \\@media print { span { color: blue } }
        \\@supports (display: block) { em { color: green } }
        \\@supports (bogus: nope) { strong { color: green } }
    , .{});
    defer contents.destroy();
    try testing.expectEqual(@as(usize, 1), contents.imports.items.len);
    try testing.expectEqual(@as(usize, 8), contents.rules.items.len);
    try testing.expect(contents.buckets.id.get("x") != null);
    try testing.expect(contents.buckets.class.get("a") != null);
    try testing.expect(contents.buckets.tag.get("p") != null);
    try testing.expect(contents.buckets.attribute.get("hidden") != null);
    try testing.expectEqual(@as(usize, 1), contents.buckets.universal.items.len);
    try testing.expectEqual(@as(usize, 1), contents.buckets.pseudo.items.len);
    const span = contents.rules.items[6];
    try testing.expect(span.condition != null);
    try testing.expect(!contents.conditionHolds(span.condition, &.{}));
    try testing.expect(contents.conditionHolds(span.condition, &.{ .media_type = .print }));
}

test "::before, ::after and ::marker rules are filed by their subject's key; other pseudo-elements stay in one list" {
    const contents = try Contents.parse(testing.allocator,
        \\.a::before { content: "a" }
        \\#x::after { content: "x" }
        \\li::marker { color: red }
        \\::before { content: "" }
        \\input::placeholder { color: red }
        \\[data-k]::after { content: "k" }
    , .{});
    defer contents.destroy();
    try testing.expectEqual(@as(usize, 6), contents.buckets.pseudo.items.len);
    var out: std.ArrayList(u32) = .empty;
    defer out.deinit(testing.allocator);
    // An element with class a: the universal rule and .a's.
    try contents.collectCandidates(.{ .id = "", .class_name = "b a", .local_name_lower = "div", .attribute_names = &.{} }, "before", false, &out, testing.allocator);
    try testing.expectEqualSlices(u32, &.{ 3, 0 }, out.items);
    // An element with none of the keys: the universal rule alone.
    out.clearRetainingCapacity();
    try contents.collectCandidates(.{ .id = "y", .class_name = "", .local_name_lower = "span", .attribute_names = &.{} }, "after", false, &out, testing.allocator);
    try testing.expectEqualSlices(u32, &.{3}, out.items);
    // ID, type and attribute keys.
    out.clearRetainingCapacity();
    try contents.collectCandidates(.{ .id = "x", .class_name = "", .local_name_lower = "li", .attribute_names = &.{"data-k"} }, "after", false, &out, testing.allocator);
    try testing.expectEqualSlices(u32, &.{ 3, 1, 2, 5 }, out.items);
    // Quirks mode: every ID and class rule (they match case-insensitively).
    out.clearRetainingCapacity();
    try contents.collectCandidates(.{ .id = "", .class_name = "A", .local_name_lower = "div", .attribute_names = &.{} }, "before", true, &out, testing.allocator);
    try testing.expect(std.mem.indexOfScalar(u32, out.items, 0) != null);
    // Any other pseudo-element: the whole list.
    out.clearRetainingCapacity();
    try contents.collectCandidates(.{ .id = "", .class_name = "", .local_name_lower = "input", .attribute_names = &.{} }, "placeholder", false, &out, testing.allocator);
    try testing.expectEqual(@as(usize, 6), out.items.len);
}

test "::slotted() and ::part() rules are filed apart, with the pseudo-element they style" {
    const contents = try Contents.parse(testing.allocator,
        \\slot::slotted(span) { color: red }
        \\::slotted(*)::before { color: red }
        \\x-a::part(label) { color: red }
        \\x-a::part(label)::after { color: red }
        \\p::before { color: red }
    , .{});
    defer contents.destroy();
    try testing.expectEqual(@as(usize, 2), contents.buckets.slotted.items.len);
    try testing.expectEqual(@as(usize, 2), contents.buckets.part.items.len);
    try testing.expectEqual(@as(usize, 1), contents.buckets.pseudo.items.len);
    try testing.expect(contents.rules.items[0].pseudo == null);
    try testing.expectEqualStrings("before", contents.rules.items[1].pseudo.?);
    try testing.expect(contents.rules.items[2].pseudo == null);
    try testing.expectEqualStrings("after", contents.rules.items[3].pseudo.?);
    try testing.expectEqualStrings("before", contents.rules.items[4].pseudo.?);
}

test "dedicated pseudo-class buckets keep :autofill, :focus/:focus-visible, :root, and :link out of universal" {
    const contents = try Contents.parse(testing.allocator,
        \\:autofill { color: red }
        \\input:autofill { color: red }
        \\:focus-visible { outline: auto }
        \\input.field:focus { color: blue }
        \\:root { color: black }
        \\:link { color: green }
        \\:visited { color: purple }
        \\:is(:focus, .a) { color: orange }
    , .{});
    defer contents.destroy();
    try testing.expectEqual(@as(usize, 2), contents.buckets.autofill.items.len);
    try testing.expectEqual(@as(usize, 2), contents.buckets.focus.items.len);
    try testing.expectEqual(@as(usize, 1), contents.buckets.root.items.len);
    try testing.expectEqual(@as(usize, 2), contents.buckets.link.items.len);
    // Only :is(:focus, .a) remains universal.
    try testing.expectEqual(@as(usize, 1), contents.buckets.universal.items.len);
    // An ordinary unfocused non-root non-link input gets only universal (1 rule).
    var out: std.ArrayList(u32) = .empty;
    defer out.deinit(testing.allocator);
    try contents.collectCandidates(.{ .id = "", .class_name = "field", .local_name_lower = "input", .attribute_names = &.{} }, null, false, &out, testing.allocator);
    try testing.expectEqual(@as(usize, 1), out.items.len);
    // Focusing it adds the 2 focus bucket rules.
    out.clearRetainingCapacity();
    try contents.collectCandidates(.{ .id = "", .class_name = "field", .local_name_lower = "input", .attribute_names = &.{}, .is_focused = true }, null, false, &out, testing.allocator);
    try testing.expectEqual(@as(usize, 3), out.items.len);
    // Root element gets root bucket; link element gets link bucket.
    out.clearRetainingCapacity();
    try contents.collectCandidates(.{ .id = "", .class_name = "", .local_name_lower = "html", .attribute_names = &.{}, .is_root = true }, null, false, &out, testing.allocator);
    try testing.expectEqual(@as(usize, 2), out.items.len);
    out.clearRetainingCapacity();
    try contents.collectCandidates(.{ .id = "", .class_name = "", .local_name_lower = "a", .attribute_names = &.{"href"}, .is_link = true }, null, false, &out, testing.allocator);
    try testing.expectEqual(@as(usize, 3), out.items.len);
    // An autofilled input gets the 2 autofill bucket rules (lane smalls3
    // item 1c: the bucket was filled and never read).
    out.clearRetainingCapacity();
    try contents.collectCandidates(.{ .id = "", .class_name = "field", .local_name_lower = "input", .attribute_names = &.{}, .is_autofilled = true }, null, false, &out, testing.allocator);
    try testing.expectEqual(@as(usize, 3), out.items.len);
}

test "@starting-style: its style rules are indexed in order, marked; its name-defining rules as if outside" {
    const contents = try Contents.parse(testing.allocator,
        \\a { color: red }
        \\@starting-style {
        \\  b { color: red }
        \\  @layer inner { c { color: red } }
        \\  @keyframes k { from { color: red } }
        \\}
        \\d { color: red; @starting-style { color: blue } }
    , .{});
    defer contents.destroy();
    try testing.expect(contents.starting_rules);
    const starting = [_]bool{ false, true, true, false, true };
    try testing.expectEqual(starting.len, contents.rules.items.len);
    for (starting, contents.rules.items, 0..) |expected, rule, i| {
        try testing.expectEqual(expected, rule.starting);
        // One order of appearance for both: no new ordering.
        try testing.expectEqual(@as(u32, @intCast(i)), rule.position);
    }
    try testing.expectEqualStrings("inner", contents.layers.items[0]);
    try testing.expectEqual(@as(usize, 1), contents.keyframes_rules.items.len);
    const plain = try Contents.parse(testing.allocator, "a { color: red }", .{});
    defer plain.destroy();
    try testing.expect(!plain.starting_rules);
}

test "@scope: its style rules are indexed with their scope, nested scopes chained, name-defining rules unscoped" {
    const contents = try Contents.parse(testing.allocator,
        \\a { color: red }
        \\@scope (.x) to (.y) {
        \\  b { color: red }
        \\  @layer l { c { color: red } }
        \\  @scope (.z) { d { color: red } }
        \\  @keyframes k { from { color: red } }
        \\  color: blue;
        \\}
        \\@scope { e { color: red } }
    , .{});
    defer contents.destroy();
    try testing.expectEqual(@as(usize, 3), contents.scopes.items.len);
    try testing.expect(contents.scopes.items[0].start != null and contents.scopes.items[0].end != null);
    try testing.expectEqual(@as(?u32, null), contents.scopes.items[0].parent);
    try testing.expectEqual(@as(?u32, 0), contents.scopes.items[1].parent);
    try testing.expect(contents.scopes.items[2].start == null and contents.scopes.items[2].end == null);
    const expected = [_]?u32{ null, 0, 0, 1, 0, 2 };
    try testing.expectEqual(expected.len, contents.rules.items.len);
    for (expected, contents.rules.items) |scope, rule| try testing.expectEqual(scope, rule.scope);
    try testing.expectEqual(@as(usize, 1), contents.keyframes_rules.items.len);
    // Cascade 6 3.5.3: the implied :scope anchor adds no specificity, and
    // 3.5.6: scoped declarations match the root with none.
    try testing.expectEqual(css.cascade.Specificity{ .c = 1 }, contents.rules.items[1].specificity);
    try testing.expectEqual(css.cascade.Specificity{}, contents.rules.items[4].specificity);
}

test "layers: names declared in order, nested names dotted, statements first" {
    const contents = try Contents.parse(testing.allocator,
        \\@layer reset, base;
        \\@layer base { a { color: red } }
        \\@layer reset.type { b { color: red } }
        \\@layer { c { color: red } }
        \\d { color: red }
    , .{});
    defer contents.destroy();
    try testing.expectEqualStrings("reset", contents.layers.items[0]);
    try testing.expectEqualStrings("base", contents.layers.items[1]);
    try testing.expectEqualStrings("reset.type", contents.layers.items[2]);
    try testing.expectEqual(@as(?u16, 1), contents.rules.items[0].layer);
    try testing.expectEqual(@as(?u16, 2), contents.rules.items[1].layer);
    try testing.expect(contents.rules.items[2].layer != null);
    try testing.expectEqual(@as(?u16, null), contents.rules.items[3].layer);
}

test "an @import whose URL holds a parenthesis keeps its media" {
    const contents = try Contents.parse(testing.allocator, "@import url('a.css?pipe=trickle(d1)'); @import url(b.css) print; p { color: red }", .{});
    defer contents.destroy();
    try testing.expectEqual(@as(usize, 2), contents.imports.items.len);
    try testing.expectEqual(@as(usize, 0), contents.imports.items[0].media.queries.len);
    try testing.expectEqual(@as(usize, 1), contents.imports.items[1].media.queries.len);
}

test "a default namespace constrains selectors rather than the whole sheet" {
    const contents = try Contents.parse(testing.allocator, "@namespace \"http://www.w3.org/1999/xhtml\"; div { display: block }", .{});
    defer contents.destroy();
    try testing.expect(!contents.html_only);
    const simples = contents.rules.items[0].complex.compound.simple_selectors;
    try testing.expectEqualStrings("http://www.w3.org/1999/xhtml", simples[1].NamespaceURI.uri);
}

test "a record parses lazily, keeps its media, and owns its imports" {
    const record = try SheetRecord.create(testing.allocator, "@import url(a.css); @import url(b.css); p { color: red }", .{ .media = "print" });
    defer record.unref();
    try testing.expect(record.rules == null);
    try testing.expect(!record.mediaMatches(&.{}));
    const options: css.properties.ParseOptions = .{ .allocator = testing.allocator };
    const contents = try record.contentsOf(options);
    try testing.expectEqual(@as(usize, 1), contents.rules.items.len);
    try testing.expect(record.text == null);
    const child = try SheetRecord.create(testing.allocator, "q { color: blue }", .{});
    try record.attachImport(options, 1, child);
    try testing.expect(record.importAt(&.{1}) == child);
    try testing.expect(record.importAt(&.{0}) == null);
    try testing.expect(child.owner_rule != null);
    try testing.expect(child.parentSheet() == record);
    // The import's arrival moved the version: the index is made again, and
    // sees the child.
    const again = try record.contentsOf(options);
    try testing.expect(again.imports.items[1].child == child);
    try record.setMedia("");
    try testing.expect(record.mediaMatches(&.{}));
}

test "a record a second holder keeps outlives its owner's hold, its rules readable" {
    const record = try SheetRecord.create(testing.allocator, "@media print { a { color: red } }", .{});
    const rules = try record.rulesWith(.{ .allocator = testing.allocator });
    try testing.expectEqual(@as(usize, 1), rules.items.len);
    record.ref(); // the CSSStyleSheet object's hold
    record.detach();
    record.unref(); // the owner lets it go
    try testing.expectEqual(@as(usize, 1), record.rules.?.items.len);
    try testing.expect(record.rules.?.items[0].parent_sheet == record);
    record.unref();
}
