//! Implementation for SVGTextContentElement interface

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const dom = @import("dom");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const webidl = @import("webidl");
const SVGTextContentElement = interfaces.SVGTextContentElement;

pub const State = SVGTextContentElement.State;

pub const ImplError = error{
    NotImplemented,
};

/// Internal state for implementation-specific data
/// Implementations can replace this with a real struct containing:
/// - Private data not exposed via WebIDL attributes
/// - Cached computations, buffers, etc.
pub const InternalState = struct {};

/// SVG 2 text.html 11.13.1: textLength reflects the textLength attribute, an SVGAnimatedLength (SVG 2 types.html
/// 4.6; dom.svg_reflection.lengths_of.text_length), one object per element kept by the generated [SameObject]
/// cache.
pub fn get_textLength(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedLength.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected = &dom.svg_reflection.lengths_of.text_length,
    });
}

/// SVG 2 text.html (SVGTextContentElement): lengthAdjust reflects lengthAdjust;
/// an SVGAnimatedEnumeration over its keyword table (SVG 2 4.6.2,
/// dom.svg_enumerations.length_adjust).
pub fn get_lengthAdjust(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedEnumeration.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected_attribute = "lengthAdjust",
        .keywords = &dom.svg_enumerations.length_adjust,
    });
}

/// Operation: selectSubString
pub fn call_selectSubString(instance: *runtime.Instance, charnum: u32, nchars: u32) anyerror!void {
    _ = instance;
    _ = charnum;
    _ = nchars;
    return error.NotImplemented;
}

/// Operation: getExtentOfChar
pub fn call_getExtentOfChar(instance: *runtime.Instance, charnum: u32) anyerror!*runtime.Instance {
    _ = instance;
    _ = charnum;
    return error.NotImplemented;
}

/// Operation: getNumberOfChars
pub fn call_getNumberOfChars(instance: *runtime.Instance) anyerror!i32 {
    _ = instance;
    return error.NotImplemented;
}

/// Operation: getStartPositionOfChar
pub fn call_getStartPositionOfChar(instance: *runtime.Instance, charnum: u32) anyerror!*runtime.Instance {
    _ = instance;
    _ = charnum;
    return error.NotImplemented;
}

/// Operation: getEndPositionOfChar
pub fn call_getEndPositionOfChar(instance: *runtime.Instance, charnum: u32) anyerror!*runtime.Instance {
    _ = instance;
    _ = charnum;
    return error.NotImplemented;
}

/// Operation: getRotationOfChar
pub fn call_getRotationOfChar(instance: *runtime.Instance, charnum: u32) anyerror!f32 {
    _ = instance;
    _ = charnum;
    return error.NotImplemented;
}

/// Operation: getComputedTextLength
pub fn call_getComputedTextLength(instance: *runtime.Instance) anyerror!f32 {
    _ = instance;
    return error.NotImplemented;
}

/// Operation: getCharNumAtPosition
pub fn call_getCharNumAtPosition(instance: *runtime.Instance, point: webidl.Opt(dictionaries.DOMPointInit)) anyerror!i32 {
    _ = instance;
    _ = point;
    return error.NotImplemented;
}

/// Operation: getSubStringLength
pub fn call_getSubStringLength(instance: *runtime.Instance, charnum: u32, nchars: u32) anyerror!f32 {
    _ = instance;
    _ = charnum;
    _ = nchars;
    return error.NotImplemented;
}
