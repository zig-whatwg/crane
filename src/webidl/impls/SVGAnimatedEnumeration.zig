//! SVG 2 4.6.2: a live reflection of an attribute that takes a keyword
//! value, through that attribute's keyword table (dom.svg_enumerations).
//! The owner's getter supplies the element, the attribute and the table at
//! construction; the owner's [SameObject] cache keeps the one object.
//!
//! No value is stored here: each read parses the attribute again, so the
//! "synchronize" steps of 4.3.5 hold by construction, as Gecko's
//! SVGAnimatedEnumeration reads its owner's attribute value.
//!
//! The MemberHold keeps the reflected element alive for this object's
//! lifetime, including when script holds only the animated enumeration -
//! SVGAnimatedString's shape (Blink's SVGAnimatedPropertyBase traces its
//! context_element_).
//! https://w3c.github.io/svgwg/svg2-draft/types.html#InterfaceSVGAnimatedEnumeration

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const dom = @import("dom");
const engine = @import("engine");

const tables = dom.svg_enumerations;

pub const State = interfaces.SVGAnimatedEnumeration.State;

/// Facts supplied by the reflecting getter through the construction chain:
/// the element, the attribute's local name (a static string) and its keyword
/// table (static: dom.svg_enumerations).
pub const construction_args = .{ "reflected_element", "reflected_attribute", "keywords" };

pub const InternalState = struct {
    allocator: std.mem.Allocator,
    element: dom.node_holds.MemberHold = .{},
    /// Borrowed: a string literal of the owner's impl.
    attribute: []const u8,
    /// Borrowed: one of dom.svg_enumerations' static tables.
    table: *const tables.Table,

    /// runtime.VTable.trace_held_nodes: the reflected element, in the
    /// collector's atomic pause (Blink: an SVG animated property keeps its
    /// context element).
    pub fn traceHeldNodes(instance: *runtime.Instance, tracer: *engine.Tracer) void {
        const state = instance.stateAs(State) orelse return;
        const self = state.own._internal orelse return;
        self.element.trace(tracer);
    }
};

const element_slot: engine.TracedSlot = .{ .name = "svg-animated-enumeration:element" };

/// Initialize only this interface's state; the generated chain owns storage.
pub fn initOwn(instance: *runtime.Instance, allocator: std.mem.Allocator, comptime StateType: type, args: anytype) !void {
    const internal = try allocator.create(InternalState);
    internal.* = .{
        .allocator = allocator,
        .attribute = args.reflected_attribute,
        .table = args.keywords,
    };
    instance.getState(StateType).own._internal = internal;
    internal.element.take(instance, args.reflected_element, element_slot);
}

/// Release the association, including for an object never wrapped.
pub fn deinitOwn(instance: *runtime.Instance) void {
    const state = instance.getState(State);
    if (state.own._internal) |internal| {
        internal.element.release(instance, element_slot);
        internal.allocator.destroy(internal);
        state.own._internal = null;
    }
}

fn internalOf(instance: *runtime.Instance) !*InternalState {
    const state = instance.stateAs(State) orelse return error.TypeError;
    return state.own._internal orelse error.InvalidStateError;
}

/// Getter steps 1-2 for baseVal: "Let value be the value of the reflected
/// attribute (using the attribute's initial value if it is not present or
/// invalid)", then "Return the numeric type value for value".
///
/// An invalid value reads as the initial value (the spec, Chrome and
/// Firefox: SVGAnimatedEnumeration-invalid-values.html 50/52 in both - the
/// two misses are feGaussianBlur edgeMode, which they do not ship; Safari
/// keeps the previous value, 1/52).
pub fn get_baseVal(instance: *runtime.Instance) anyerror!u16 {
    const internal = try internalOf(instance);
    const element = internal.element.get() orelse return error.InvalidStateError;
    const data = dom.element_data.of(element) orelse return error.InvalidStateError;
    const attribute = dom.element_data.getAttributeByNamespaceAndLocalName(data, null, internal.attribute);
    return tables.valueOf(internal.table, if (attribute) |a| a.value else null);
}

/// animVal: the reflected attribute's current animated value - what a
/// running SVG animation sets it to (SVG Animations 2 2.6,
/// dom.smil.document_animations), mapped through the same table - else
/// baseVal's value.
///
/// Golden rule 2 (ruling svgenum1-3): SVG 2 4.6 says "animVal no longer
/// represents the current animated value and is instead an alias of
/// baseVal", but Chrome, Firefox and Safari all report the animated value:
/// svg/animations/svgenum-animation-1.html through -13.html are 1/1 in each
/// (wpt.fyi stable, 2026-11-30, fe0710b861). Blink's
/// SVGAnimatedEnumeration::animVal reads CurrentValue(), Gecko's
/// SVGAnimatedEnumeration::GetAnimValue mAnimVal. SVGAnimatedString's
/// animVal makes the same choice.
pub fn get_animVal(instance: *runtime.Instance) anyerror!u16 {
    const internal = try internalOf(instance);
    const element = internal.element.get() orelse return error.InvalidStateError;
    if (dom.smil.document_animations.animatedAttributeValue(element, null, internal.attribute)) |animated| {
        return tables.valueOf(internal.table, animated);
    }
    return get_baseVal(instance);
}

/// Setter steps 1-4.
pub fn set_baseVal(instance: *runtime.Instance, value: u16) anyerror!void {
    const internal = try internalOf(instance);
    const element = internal.element.get() orelse return error.InvalidStateError;
    // Step 2: "If value is 0 or is not the numeric type value for any value
    // of the reflected attribute, then throw a TypeError." Steps 3-4: the
    // keyword (orientType's SVG_MARKER_ORIENT_ANGLE: "0").
    const keyword = tables.keywordOf(internal.table, value) orelse return error.TypeError;
    try dom.element_attributes.set(element, internal.attribute, keyword, .{});
}
