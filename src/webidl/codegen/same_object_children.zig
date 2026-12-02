//! The [SameObject] children a generated cache is the ONE owner of - the
//! impl makes the child on each cache miss and keeps nothing - and those of
//! them that are LIVE COLLECTIONS of their owner (lane keptchild1, queue 116 /
//! GitHub #77 and #83; rulings keptchild1-1, -5, -6).
//!
//! A generated [SameObject] getter draws the edge that keeps its child FIRST
//! and names it in its cache only once it is drawn
//! (dom.same_object_cache.made). The edge can fail: the child's wrap ran out
//! of memory (ruling traceerr1-4). The child then goes back by what it is to
//! its owner, and IDL cannot say that, so it is declared here:
//!
//! - an entry: the impl made it for this miss (`made_by` says where) - a
//!   failed keep frees it whole, or nothing ever would
//!   (same_object_cache.Made.per_miss);
//! - no entry, the default: the impl may keep it itself (DOMQuad's points,
//!   Document.plugins, which is embeds' object) - a failed keep leaves it
//!   to the impl, uncached (Made.impl_keeps). Freeing such a child would
//!   free it under its impl, so the default is the safe answer (AGENTS.md,
//!   "a safe-to-dispose gate is an allowlist"; [ruling leak2-5]'s rule).
//!
//! A reflected token list with no impl getter of its own (dom.reflection's
//! getTokenList makes one per call) is made per miss by construction:
//! codegen declares it so itself, no entry needed.
//!
//! `collection` marks a child that holds its owner - a live collection
//! rooted at it (dom.node_holds.MemberHold) - which the owner keeps as
//! WebKit keeps one (same_object_cache.keepCollection): weakly, its cache
//! read through the child's generation (`cached_<name>_generation`,
//! same_object_cache.liveChild) when it is in the generated State; the
//! rare-data ones clear themselves (same_object_cache.collectionFreed).
//!
//! Codegen refuses an entry that names one of its definer's own attributes
//! that is not a regular [SameObject] attribute returning a platform object
//! (`check`): a spec update that retypes a member, or drops its
//! [SameObject], fails the generation loudly. An entry whose definer has no
//! such attribute at all - a member a spec update renames or removes, or a
//! codegen test fixture's small Element or Document - matches no getter, so
//! that getter takes the safe default (impl_keeps) and the regenerated
//! output shows the change.

const std = @import("std");
const types = @import("types.zig");

pub const Entry = struct {
    /// The interface or mixin that declares the attribute: an includer's
    /// generated getter finds it by its mixin.
    definer: []const u8,
    attribute: []const u8,
    /// The child holds its owner: a live collection rooted at it.
    collection: bool = false,
    /// Which impl makes the child on each call: the evidence.
    made_by: []const u8,
};

pub const entries = [_]Entry{
    .{ .definer = "Element", .attribute = "classList", .made_by = "impls/Element.zig get_classList: a new DOMTokenList (interfaces.DOMTokenList.init)" },
    .{ .definer = "Element", .attribute = "part", .made_by = "impls/Element.zig get_part: a new DOMTokenList (interfaces.DOMTokenList.init)" },
    .{ .definer = "ParentNode", .attribute = "children", .collection = true, .made_by = "impls/ParentNode.zig get_children: a new HTMLCollection made live over the node's children (dom.live_collections.elementChildren)" },
    .{ .definer = "HTMLOrSVGOrMathMLElement", .attribute = "dataset", .made_by = "impls/HTMLOrSVGOrMathMLElement.zig get_dataset: a new DOMStringMap (interfaces.DOMStringMap.initWith)" },
    .{ .definer = "ElementCSSInlineStyle", .attribute = "attributeStyleMap", .made_by = "impls/ElementCSSInlineStyle.zig get_attributeStyleMap: a new StylePropertyMap (dom.style.typed_om.inlineMap)" },
    .{ .definer = "ElementCSSInlineStyle", .attribute = "style", .made_by = "impls/ElementCSSInlineStyle.zig get_style: a new CSSStyleProperties for an SVG or MathML element (an HTML element's is impl-kept: writer.zig impl_kept_same_object, no generated cache)" },
    .{ .definer = "SVGElement", .attribute = "className", .made_by = "impls/SVGElement.zig get_className: a new SVGAnimatedString (interfaces.SVGAnimatedString.initWith)" },
    .{ .definer = "Node", .attribute = "childNodes", .collection = true, .made_by = "impls/Node.zig get_childNodes: a new NodeList made live over the node's children (dom.node_lists.childNodes)" },
    .{ .definer = "Document", .attribute = "implementation", .made_by = "impls/Document.zig get_implementation: a new DOMImplementation (interfaces.DOMImplementation.initWith; the impl keeps no copy since lane keptchild1)" },
    .{ .definer = "Document", .attribute = "applets", .made_by = "impls/Document.zig get_applets: a new, empty HTMLCollection (no root: it holds nothing)" },
    .{ .definer = "Document", .attribute = "anchors", .collection = true, .made_by = "impls/Document.zig get_anchors: documentCollection, a new HTMLCollection live over the document" },
    .{ .definer = "Document", .attribute = "embeds", .collection = true, .made_by = "impls/Document.zig get_embeds: documentCollection, a new HTMLCollection live over the document (plugins returns this object: no entry, impl_keeps)" },
    .{ .definer = "Document", .attribute = "forms", .collection = true, .made_by = "impls/Document.zig get_forms: documentCollection, a new HTMLCollection live over the document" },
    .{ .definer = "Document", .attribute = "images", .collection = true, .made_by = "impls/Document.zig get_images: documentCollection, a new HTMLCollection live over the document" },
    .{ .definer = "Document", .attribute = "links", .collection = true, .made_by = "impls/Document.zig get_links: documentCollection, a new HTMLCollection live over the document" },
    .{ .definer = "Document", .attribute = "scripts", .collection = true, .made_by = "impls/Document.zig get_scripts: documentCollection, a new HTMLCollection live over the document" },
    .{ .definer = "HTMLMapElement", .attribute = "areas", .collection = true, .made_by = "impls/HTMLMapElement.zig get_areas: dom.live_collections.newCollection, a new HTMLCollection live over the map" },
    .{ .definer = "HTMLDataListElement", .attribute = "options", .collection = true, .made_by = "impls/HTMLDataListElement.zig get_options: dom.live_collections.newCollection, a new HTMLCollection live over the datalist" },
};

/// The entry for `definer`'s `attribute`, or null (the default: the impl
/// may keep the child itself).
pub fn lookup(definer: []const u8, attribute: []const u8) ?Entry {
    for (entries) |entry| {
        if (std.mem.eql(u8, entry.definer, definer) and std.mem.eql(u8, entry.attribute, attribute)) return entry;
    }
    return null;
}

pub const CheckError = error{SameObjectChild};

/// Why `attr` cannot be an entry, or null when it can: a regular (not
/// static) [SameObject] attribute whose getter returns a platform object
/// (`return_type`, writer.getterReturnType's answer).
pub fn refusal(attr: types.Attribute, return_type: []const u8) ?[]const u8 {
    if (attr.static) return "it is static";
    const same_object = for (attr.extAttrs) |ext| {
        if (std.mem.eql(u8, ext.name, "SameObject")) break true;
    } else false;
    if (!same_object) return "it is not [SameObject]";
    if (!std.mem.eql(u8, return_type, "*runtime.Instance")) return "its getter does not return a platform object";
    return null;
}

/// The entries `definer` declares, checked against its own attributes: an
/// entry naming one of them must be one `refusal` allows; one naming none
/// matches no getter (the default applies). `types_of` answers an
/// attribute's getter return type.
pub fn check(definer: []const u8, own_attributes: []const types.Attribute, list: []const Entry, types_of: anytype) CheckError!void {
    for (list) |entry| {
        if (!std.mem.eql(u8, entry.definer, definer)) continue;
        const attr = for (own_attributes) |a| {
            if (std.mem.eql(u8, a.name, entry.attribute)) break a;
        } else continue;
        if (refusal(attr, types_of.returnType(attr))) |why| {
            std.debug.print("codegen: same_object_children.zig: {s}.{s} cannot be declared made per miss: {s}\n", .{ entry.definer, entry.attribute, why });
            return error.SameObjectChild;
        }
    }
}

const testing = std.testing;

const AllTyped = struct {
    answer: []const u8,

    fn returnType(self: AllTyped, attr: types.Attribute) []const u8 {
        _ = attr;
        return self.answer;
    }
};

test "an entry naming an attribute of its definer names a regular [SameObject] one that returns a platform object" {
    var same_object = [_]types.ExtendedAttribute{.{ .name = "SameObject" }};
    const attributes = [_]types.Attribute{
        .{ .name = "kept", .idlType = .{ .type = "DOMTokenList" }, .readonly = true, .extAttrs = &same_object },
        .{ .name = "plain", .idlType = .{ .type = "DOMTokenList" }, .readonly = true },
        .{ .name = "shared", .idlType = .{ .type = "DOMTokenList" }, .readonly = true, .static = true, .extAttrs = &same_object },
    };
    const instance_typed: AllTyped = .{ .answer = "*runtime.Instance" };
    try check("Box", &attributes, &.{.{ .definer = "Box", .attribute = "kept", .made_by = "x" }}, instance_typed);
    // Another definer's entries are not this one's.
    try check("Box", &attributes, &.{.{ .definer = "Other", .attribute = "missing", .made_by = "x" }}, instance_typed);
    // An attribute the definer does not have matches no getter.
    try check("Box", &attributes, &.{.{ .definer = "Box", .attribute = "missing", .made_by = "x" }}, instance_typed);
    try testing.expectError(error.SameObjectChild, check("Box", &attributes, &.{.{ .definer = "Box", .attribute = "plain", .made_by = "x" }}, instance_typed));
    try testing.expectError(error.SameObjectChild, check("Box", &attributes, &.{.{ .definer = "Box", .attribute = "shared", .made_by = "x" }}, instance_typed));
    try testing.expectError(error.SameObjectChild, check("Box", &attributes, &.{.{ .definer = "Box", .attribute = "kept", .made_by = "x" }}, AllTyped{ .answer = "runtime.DOMString" }));
}

test "every entry names its definer and attribute, says which impl makes it, and is listed once" {
    for (entries, 0..) |entry, i| {
        try testing.expect(entry.definer.len > 0);
        try testing.expect(entry.attribute.len > 0);
        try testing.expect(entry.made_by.len > 0);
        for (entries[i + 1 ..]) |other| {
            try testing.expect(!(std.mem.eql(u8, entry.definer, other.definer) and std.mem.eql(u8, entry.attribute, other.attribute)));
        }
    }
    // Document.plugins returns embeds' object: never made per miss.
    try testing.expect(lookup("Document", "plugins") == null);
    try testing.expect(lookup("Document", "embeds") != null);
}
