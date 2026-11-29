//! CSS Display 3 "containing block chain" from computed style alone: whether
//! one element is a descendant of another in an element's chain of
//! successive containing blocks (CSS 2 10.1, CSS Position 3 2.1).
//!
//! Crane lays nothing out (docs/platform-protocol.md 6.9, D3), but the
//! chain's SHAPE - which box contains which - is a function of computed
//! style, the box each element generates and the flat tree, not of any
//! geometry. This is Blink's LayoutObject::Container() walk
//! (third_party/blink/renderer/core/layout/layout_object.h:1891 and
//! layout_object.cc ContainerForAbsolutePosition / ContainerForFixedPosition
//! / ComputeIsFixedContainer / ComputeIsAbsoluteContainer @354c2ed714),
//! reproduced over computed style (algorithm only, no code copied):
//!
//! - a static, relative or sticky box's container is its parent box;
//! - an absolute box's is the nearest ancestor box that contains absolutely
//!   positioned descendants (`containsAbsolute`);
//! - a fixed box's is the nearest that contains fixed-position descendants
//!   (`containsFixed`), else the viewport, which no element is.
//!
//! "Generates a box" is the style engine's: display none on the element or
//! a flat-tree ancestor, display: contents on the element, skipped contents
//! and a document with no browsing context generate none (Blink: no
//! LayoutObject). Its one user is Intersection Observer 3.2.10 step 6, whose
//! in-chain targets still get Crane's stand-in geometry (see the caller).
const std = @import("std");
const runtime = @import("runtime");
const css = @import("css");
const style_engine = @import("style/engine.zig");
const element_data = @import("element_data.zig");

const Instance = runtime.Instance;
const ComputedStyle = css.computed_style.ComputedStyle;
const Display = css.style_values.Display;

/// Whether `ancestor` is in `descendant`'s containing block chain: walking
/// up from `descendant`'s box, container by container, reaches
/// `ancestor`'s box. False when either generates no box, and for
/// `descendant == ancestor` (Blink's ComputeRelationship: root == target is
/// kInvalid).
pub fn isContainingBlockAncestor(descendant: *Instance, ancestor: *Instance) bool {
    if (descendant == ancestor) return false;
    if (!style_engine.generatesPrincipalBox(descendant)) return false;
    if (!style_engine.generatesPrincipalBox(ancestor)) return false;
    var current = descendant;
    while (true) {
        const next = container(current) orelse return false;
        if (next == ancestor) return true;
        current = next;
    }
}

/// Blink LayoutObject::Container for `element`'s box: null for the
/// viewport (the document element's container, and a fixed box's when no
/// ancestor contains it) and when the box's style cannot be read.
fn container(element: *Instance) ?*Instance {
    const position = positionOf(element) orelse return null;
    var candidate = style_engine.flatTreeParentElement(element);
    while (candidate) |ancestor| : (candidate = style_engine.flatTreeParentElement(ancestor)) {
        // A display: contents ancestor generates no box of its own: the
        // walk goes on to its parent (Blink's layout tree has no object for
        // it).
        const held = (style_engine.computedStyle(ancestor, null) catch return null) orelse return null;
        defer held.release();
        const style = held.style;
        if (style.display().box == .contents) continue;
        switch (position) {
            .in_flow => return ancestor,
            .absolute => if (containsAbsolute(ancestor, style)) return ancestor,
            .fixed => if (containsFixed(ancestor, style)) return ancestor,
        }
    }
    return null;
}

const Position = enum { in_flow, absolute, fixed };

/// The box's positioning scheme. An SVG element inside an SVG fragment is
/// not laid out by CSS boxes, and 'position' does not apply to it (SVG 2
/// 6.1, "applies to"): its container is its parent.
fn positionOf(element: *Instance) ?Position {
    if (svgContent(element)) return .in_flow;
    const held = (style_engine.computedStyle(element, null) catch return null) orelse return null;
    defer held.release();
    return switch (held.style.keyword(.position)) {
        .absolute => .absolute,
        .fixed => .fixed,
        else => .in_flow,
    };
}

/// ComputeIsAbsoluteContainer: a fixed-position container, a positioned
/// box, or one whose will-change names position (CSS Will Change 1 3: a
/// property whose non-initial value would make a containing block makes
/// one when will-change names it).
fn containsAbsolute(element: *Instance, style: *const ComputedStyle) bool {
    if (containsFixed(element, style)) return true;
    if (svgContent(element)) return false;
    if (style.keyword(.position) != .static) return true;
    return willChangeNames(style, &.{"position"});
}

/// ComputeIsFixedContainer, for an element's own box:
/// - a non-initial filter or backdrop-filter, except on the document
///   element (Filter Effects 1 5; Filter Effects 2 3);
/// - SVG's foreignObject (Blink: its descendants cannot escape it);
/// - on a transformable box (CSS Transforms 1 3, "transformable element";
///   Blink: IsBox()), a transform-related property - transform, translate,
///   rotate, scale, offset-path, perspective - or transform-style:
///   preserve-3d (Transforms 2), by its computed value as Blink reads it;
/// - on a box layout and paint containment apply to (CSS Contain 2 3.2,
///   3.3; Blink IsEligibleForPaintOrLayoutContainment), contain: layout or
///   paint (content, strict included) or a content-visibility other than
///   visible, which implies both (Blink EffectiveContainment);
/// - will-change naming any of those properties (CSS Will Change 1 3).
fn containsFixed(element: *Instance, style: *const ComputedStyle) bool {
    const data = element_data.of(element) orelse return false;
    if (data.name.namespace == .svg) {
        if (std.mem.eql(u8, data.name.local_name, "foreignObject")) return true;
        // Only the outermost <svg> is a CSS box; the rest of the fragment is
        // not, and neither transforms nor containment make it a container
        // here (Blink: LayoutSVGModelObject is no LayoutBox).
        if (svgContent(element)) return false;
    }
    const is_document_element = isDocumentElement(element);
    if (!is_document_element and (nonInitial(style, .filter) or nonInitial(style, .backdrop_filter))) return true;
    if (!is_document_element and willChangeNames(style, &.{ "filter", "backdrop-filter" })) return true;
    const display = style.display();
    if (transformable(element, display)) {
        if (nonInitial(style, .transform) or nonInitial(style, .translate) or nonInitial(style, .rotate) or
            nonInitial(style, .scale) or nonInitial(style, .offset_path) or nonInitial(style, .perspective) or
            style.keyword(.transform_style) == .preserve_3d) return true;
        if (willChangeNames(style, &.{ "transform", "translate", "rotate", "scale", "offset-path", "perspective", "transform-style" })) return true;
    }
    if (containable(element, display)) {
        const contain = style.get(.contain);
        if (contain == .containment and (contain.containment.layout or contain.containment.paint)) return true;
        if (style.keyword(.content_visibility) != .visible) return true;
        if (willChangeNames(style, &.{ "contain", "content-visibility" })) return true;
    }
    return false;
}

/// CSS Transforms 1 3: a box whose layout is governed by the CSS box model
/// and which is block-level or atomic inline-level, or whose display is
/// table-row, table-row-group, table-header-group, table-footer-group,
/// table-cell or table-caption.
fn transformable(element: *Instance, display: Display) bool {
    return switch (display.box) {
        .none, .contents => false,
        .internal => switch (display.internal) {
            .table_row, .table_row_group, .table_header_group, .table_footer_group, .table_cell, .table_caption => true,
            else => false,
        },
        .normal => !nonAtomicInline(element, display),
    };
}

/// CSS Contain 2 3.2/3.3: layout and paint containment have no effect on
/// an internal table box other than table-cell, an internal ruby box or a
/// non-atomic inline-level box.
fn containable(element: *Instance, display: Display) bool {
    return switch (display.box) {
        .none, .contents => false,
        .internal => display.internal == .table_cell,
        .normal => !nonAtomicInline(element, display),
    };
}

/// An inline-level box that is not atomic: display inline (or inline ruby)
/// on an element that is not replaced. Replaced elements and form controls
/// are atomic inlines (HTML 15.4 replaced elements, 15.5 widgets; Blink
/// lays each out as a LayoutReplaced or LayoutBlockFlow, never a
/// LayoutInline).
fn nonAtomicInline(element: *Instance, display: Display) bool {
    if (display.outer != .inline_) return false;
    if (display.inner != .flow and display.inner != .ruby) return false;
    return !replaced(element);
}

fn replaced(element: *Instance) bool {
    const data = element_data.of(element) orelse return false;
    if (data.name.namespace == .svg) return std.mem.eql(u8, data.name.local_name, "svg");
    if (!data.name.isHtml()) return false;
    const atomic = [_][]const u8{ "img", "video", "audio", "canvas", "iframe", "embed", "object", "input", "button", "select", "textarea", "meter", "progress" };
    for (atomic) |name| if (std.mem.eql(u8, data.name.local_name, name)) return true;
    return false;
}

/// An SVG element inside an SVG fragment: any SVG element but an outermost
/// <svg> (one whose flat-tree parent is not an SVG element) - the content
/// SVG lays out itself, not CSS boxes. A foreignObject's children are CSS
/// boxes again (they are not SVG elements).
fn svgContent(element: *Instance) bool {
    const data = element_data.of(element) orelse return false;
    if (data.name.namespace != .svg) return false;
    if (!std.mem.eql(u8, data.name.local_name, "svg")) return true;
    const parent = style_engine.flatTreeParentElement(element) orelse return false;
    const parent_data = element_data.of(parent) orelse return false;
    return parent_data.name.namespace == .svg;
}

fn isDocumentElement(element: *Instance) bool {
    return style_engine.flatTreeParentElement(element) == null and documentElementOf(element) == element;
}

fn documentElementOf(element: *Instance) ?*Instance {
    const interfaces = @import("interfaces");
    const document = (interfaces.Node.get_ownerDocument(element) catch null) orelse return null;
    return interfaces.Document.get_documentElement(document) catch null;
}

fn nonInitial(style: *const ComputedStyle, longhand: css.properties.Longhand) bool {
    return !css.computed_style.identical(style.get(longhand), css.computed_style.initialComputed(longhand));
}

/// Whether the computed will-change list (its text, "a, b") names one of
/// `names`.
fn willChangeNames(style: *const ComputedStyle, names: []const []const u8) bool {
    const value = style.get(.will_change);
    if (value != .text) return false;
    var items = std.mem.splitSequence(u8, value.text.bytes, ", ");
    while (items.next()) |item| {
        for (names) |name| if (std.ascii.eqlIgnoreCase(item, name)) return true;
    }
    return false;
}
