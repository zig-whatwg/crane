//! Implementation for SVGMarkerElement interface

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const dom = @import("dom");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const SVGMarkerElement = interfaces.SVGMarkerElement;

pub const State = SVGMarkerElement.State;

pub const ImplError = error{
    NotImplemented,
};

/// Internal state for implementation-specific data
/// Implementations can replace this with a real struct containing:
/// - Private data not exposed via WebIDL attributes
/// - Cached computations, buffers, etc.
pub const InternalState = struct {};

/// SVG 2 painting.html 13.12.1: refX reflects the refX attribute, an SVGAnimatedLength (SVG 2 types.html
/// 4.6; dom.svg_reflection.lengths_of.ref_x), one object per element kept by the generated [SameObject]
/// cache.
pub fn get_refX(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedLength.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected = &dom.svg_reflection.lengths_of.ref_x,
    });
}

/// SVG 2 painting.html 13.12.1: refY reflects the refY attribute, an SVGAnimatedLength (SVG 2 types.html
/// 4.6; dom.svg_reflection.lengths_of.ref_y), one object per element kept by the generated [SameObject]
/// cache.
pub fn get_refY(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedLength.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected = &dom.svg_reflection.lengths_of.ref_y,
    });
}

/// SVG 2 painting.html (SVGMarkerElement): markerUnits reflects markerUnits;
/// an SVGAnimatedEnumeration over its keyword table (SVG 2 4.6.2,
/// dom.svg_enumerations.marker_units).
pub fn get_markerUnits(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedEnumeration.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected_attribute = "markerUnits",
        .keywords = &dom.svg_enumerations.marker_units,
    });
}

/// SVG 2 painting.html 13.12.1: markerWidth reflects the markerWidth attribute, an SVGAnimatedLength (SVG 2 types.html
/// 4.6; dom.svg_reflection.lengths_of.marker_width), one object per element kept by the generated [SameObject]
/// cache.
pub fn get_markerWidth(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedLength.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected = &dom.svg_reflection.lengths_of.marker_width,
    });
}

/// SVG 2 painting.html 13.12.1: markerHeight reflects the markerHeight attribute, an SVGAnimatedLength (SVG 2 types.html
/// 4.6; dom.svg_reflection.lengths_of.marker_height), one object per element kept by the generated [SameObject]
/// cache.
pub fn get_markerHeight(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedLength.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected = &dom.svg_reflection.lengths_of.marker_height,
    });
}

/// SVG 2 painting.html (SVGMarkerElement): orientType reflects the type of orient's value;
/// an SVGAnimatedEnumeration over its keyword table (SVG 2 4.6.2,
/// dom.svg_enumerations.orient_type).
pub fn get_orientType(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedEnumeration.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected_attribute = "orient",
        .keywords = &dom.svg_enumerations.orient_type,
    });
}

/// SVG 2 painting.html 13.12.1: orientAngle reflects orient's angle, an
/// SVGAnimatedAngle (types.html 4.6.6) made per call and kept by the
/// generated [SameObject] cache.
pub fn get_orientAngle(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedAngle.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
    });
}

/// SVG 2 painting.html 13.12.1: orient "reflect[s] the orient content
/// attribute" - a DOMString reflection (HTML's rules, types.html 4.3.4): the
/// attribute as written, "" when absent; setting it sets the attribute,
/// which orientType and orientAngle then read. Golden rule 2 (ruling
/// svgtyped1-10): SVG 2 added the member and WebKit ships it
/// (Source/WebCore/svg/SVGMarkerElement.idl: `attribute [AtomString]
/// DOMString orient;`); Blink's svg_marker_element.idl has the line commented
/// out and Gecko's dom/webidl/SVGMarkerElement.webidl has no orient, neither
/// with a stated objection.
pub fn get_orient(instance: *runtime.Instance) anyerror!runtime.DOMString {
    const value = dom.svg_reflection.baseText(instance, dom.svg_reflection.orient_attribute) orelse return runtime.DOMString.initEmpty();
    return runtime.DOMString.initDupe(instance.ctx.allocator, value);
}

/// Setter: set the orient content attribute to the value.
pub fn set_orient(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
    try dom.svg_reflection.write(instance, dom.svg_reflection.orient_attribute, value.asSlice());
}

/// painting.html 13.12.1 setOrientToAngle(angle): "the orient attribute is
/// reserialized using angle as the value" - angle's valueAsString
/// (types.html 4.3.5, SVGAngle).
pub fn call_setOrientToAngle(instance: *runtime.Instance, angle: *runtime.Instance) anyerror!void {
    var text = try interfaces.SVGAngle.get_valueAsString(angle);
    defer text.deinit(angle.ctx.allocator);
    try dom.svg_reflection.write(instance, dom.svg_reflection.orient_attribute, text.asSlice());
}

/// painting.html 13.12.1 setOrientToAuto(): "the orient attribute is simply
/// set to 'auto'".
pub fn call_setOrientToAuto(instance: *runtime.Instance) anyerror!void {
    try dom.svg_reflection.write(instance, dom.svg_reflection.orient_attribute, "auto");
}
