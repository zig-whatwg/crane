//! Implementation for SVGTextPathElement interface

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const SVGTextPathElement = interfaces.SVGTextPathElement;

pub const State = SVGTextPathElement.State;

pub const ImplError = error{
    NotImplemented,
};

/// Internal state for implementation-specific data
/// Implementations can replace this with a real struct containing:
/// - Private data not exposed via WebIDL attributes
/// - Cached computations, buffers, etc.
pub const InternalState = struct {};

/// Getter for startOffset
pub fn get_startOffset(instance: *runtime.Instance) anyerror!*runtime.Instance {
    _ = instance;
    return error.NotImplemented;
}

/// Getter for method
pub fn get_method(instance: *runtime.Instance) anyerror!*runtime.Instance {
    _ = instance;
    return error.NotImplemented;
}

/// Getter for spacing
pub fn get_spacing(instance: *runtime.Instance) anyerror!*runtime.Instance {
    _ = instance;
    return error.NotImplemented;
}

/// Getter for side.
/// TODO(SVG animated enumerations): SVG 2 11.13.5 "Interface
/// SVGTextPathElement" (https://w3c.github.io/svgwg/svg2-draft/text.html#InterfaceSVGTextPathElement):
/// "The side IDL attribute reflects the 'side' content attribute", an
/// SVGAnimatedEnumeration with the numeric side type constants (the generated
/// TEXTPATH_SIDETYPE_*). Crane has no SVGAnimatedEnumeration yet - method and
/// spacing above wait for it too - so this reports error.NotImplemented until
/// that follow-up (lane webref1, ruling webref1-5).
pub fn get_side(instance: *runtime.Instance) anyerror!*runtime.Instance {
    _ = instance;
    return error.NotImplemented;
}
