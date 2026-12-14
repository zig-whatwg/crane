//! The style engine (tmp/plans/style-design.md section 3.2): the sheets a
//! document applies, matched against its elements and cascaded into each
//! element's computed style, resolved lazily when something reads it. The
//! pure layer - values, properties, declaration blocks, media queries, the
//! cascade - is src/css.

/// The pure layer this engine drives.
pub const css = @import("css");
pub const hooks = @import("hooks.zig");
pub const sheet = @import("sheet.zig");
pub const rules = @import("rules.zig");
pub const objects = @import("objects.zig");
pub const cssom = @import("cssom.zig");
pub const adopted = @import("adopted.zig");
pub const element_style = @import("element_style.zig");
pub const environment_variables = @import("environment_variables.zig");
pub const ua_sheet = @import("ua_sheet.zig");
pub const engine = @import("engine.zig");
pub const ancestor_filter = @import("ancestor_filter.zig");
pub const inline_style = @import("inline_style.zig");
pub const typed_om = @import("typed_om.zig");
pub const content_visibility = @import("content_visibility.zig");
pub const font_hints = @import("font_hints.zig");
pub const matched_properties_cache = @import("matched_properties_cache.zig");
pub const highlights = @import("highlights.zig");
pub const css_attributes = @import("css_attributes.zig");
pub const inspect = @import("inspect.zig");

pub const StyleEngine = engine.StyleEngine;
pub const SheetRecord = sheet.SheetRecord;
pub const Rule = rules.Rule;
pub const MediaOf = sheet.MediaOf;
pub const RulesOf = sheet.RulesOf;
pub const ElementStyle = element_style.ElementStyle;
pub const computedStyle = engine.computedStyle;
/// What computedStyle answers: a computed style held until released.
pub const HeldStyle = engine.HeldStyle;
pub const hasComputedStyle = engine.hasComputedStyle;
pub const isBeingRendered = engine.isBeingRendered;
pub const reportMediaQueryChanges = engine.reportMediaQueryChanges;
pub const scopeSheets = engine.scopeSheets;
pub const slotAssignmentChanged = engine.slotAssignmentChanged;
pub const dynamicStateChanged = engine.dynamicStateChanged;
pub const inlineValue = inline_style.inlineValue;

/// What a computed CSSStyleDeclaration is of (getComputedStyle's construction
/// argument, CSSOM 7.2 steps 2-3): its element and pseudo-element.
pub const ComputedFor = struct {
    element: *@import("runtime").Instance,
    /// The pseudo-element's name, lowercase, without colons; null for the
    /// element itself. Borrowed for construction (copied).
    pseudo: ?[]const u8 = null,
    /// Step 3.2: the pseudo-element did not parse (or is ::slotted or
    /// ::part) - obj is null, and the declarations are empty.
    no_object: bool = false,
};

/// A sheet of `document` was made, removed or changed one of its flags.
pub fn sheetsChanged(document: *@import("runtime").Instance) void {
    if (hooks.engineOf(document)) |e| e.sheetsChanged();
}

/// A style sheet a load fetched (src/html/style_sheet_loading.zig): `text`
/// at `url`, for `owner` - a link element's own sheet when `path` is empty,
/// else the sheet of the @import rule `path` names (each index an @import
/// rule's among its sheet's, outermost first). The loader has already
/// decoded the response using CSS Syntax 3 section 3.2, before scanning
/// its @imports; these Unicode characters must not be decoded again.
pub fn deliverSheet(owner: *@import("runtime").Instance, path: []const u16, text: []const u8, url: []const u8, origin_clean: bool, encoding: ?*const css.rules.stylesheet_encoding.Encoding) void {
    if (path.len == 0) {
        hooks.linkSheetArrived(owner, text, url, origin_clean);
        // CSS Cascade 5 section 2.2: even an import inserted after loading
        // inherits the parent's resulting encoding, not the document's.
        if (hooks.sheetOf(owner)) |record| record.encoding = encoding;
        return;
    }
    const root = hooks.sheetOf(owner) orelse return;
    deliverImport(owner, root, path, text, url, origin_clean, encoding);
}

/// An @import's sheet arrived for the import reached from `root` by `path`
/// (`path.len` >= 1; the last index is the rule's import slot in its sheet):
/// it becomes the rule's sheet. `owner` is the node the sheet tree loads
/// for (its realm parses the sheet's url()s). A sheet an inserted @import's
/// load holds (`root`, held by the loader) may no longer be `owner`'s.
pub fn deliverImport(owner: *@import("runtime").Instance, root: *SheetRecord, path: []const u16, text: []const u8, url: []const u8, origin_clean: bool, encoding: ?*const css.rules.stylesheet_encoding.Encoding) void {
    const allocator = owner.ctx.allocator;
    const parent = root.importAt(path[0 .. path.len - 1]) orelse return;
    const child = SheetRecord.create(allocator, text, .{ .location = url, .base_url = url, .origin_clean = origin_clean, .mode = root.mode, .encoding = encoding }) catch return;
    var url_context = parent.urlContext(owner);
    parent.attachImport(parent.parseOptions(&url_context), path[path.len - 1], child) catch return;
    const document = (@import("interfaces").Node.get_ownerDocument(owner) catch null) orelse return;
    sheetsChanged(document);
}

/// Metadata of the response just delivered above, before the lazy rule
/// parse. Keeping it on the actual child sheet avoids confusing an
/// @import's policy with its parent's, and survives removal of the owner.
pub fn setDeliveredSheetPolicy(owner: *@import("runtime").Instance, path: []const u16, policy: @import("fetch").internal.ReferrerPolicy) void {
    const root = hooks.sheetOf(owner) orelse return;
    setDeliveredImportPolicy(root, path, policy);
}

/// As setDeliveredSheetPolicy, for the import reached from `root`.
pub fn setDeliveredImportPolicy(root: *SheetRecord, path: []const u16, policy: @import("fetch").internal.ReferrerPolicy) void {
    const delivered = root.importAt(path) orelse return;
    delivered.referrer_policy = policy;
}

// No refAllDecls here: the dom module's own tests are not V8-linked, and
// the resolver's functions reach the engine. Each file's tests run as it
// is imported; tests/v8/style_engine_test.zig drives the resolver.

// Q73/Q95 and CP-UA-TEST-DISCOVERY: discover the engine and ua_sheet
// pure inline tests without forcing resolver functions that reach the engine.
// Deliberately not refAllDecls.
test {
    _ = engine;
    _ = ua_sheet;
    _ = matched_properties_cache;
    _ = css_attributes;
}
