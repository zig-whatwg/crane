//! CSS Mixins 1 §7.2: a CSSFunctionDeclarations run's descriptors. State
//! and mutation are the generated CSSStyleDeclaration parent chain's; its
//! block (the function context, css.declarations) takes only `result` and
//! custom properties, at every entry point.
//!
//! Spec: https://drafts.csswg.org/css-mixins-1/#the-cssfunctiondeclarations-interface
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const typedefs = @import("typedefs");
const webidl = @import("webidl");

pub const State = interfaces.CSSFunctionDescriptors.State;
pub const InternalState = struct {};
pub const ImplError = error{InvalidStateError};

/// result: the `result` descriptor's value, as getPropertyValue("result").
pub fn get_result(instance: *runtime.Instance) anyerror!typedefs.CSSOMString {
    return interfaces.CSSStyleDeclaration.call_getPropertyValue(instance, runtime.DOMString.initInterned("result"));
}

/// result = value ([LegacyNullToEmptyString]): setProperty("result",
/// value), never important (Blink CSSFunctionDescriptors::setResult).
pub fn set_result(instance: *runtime.Instance, value: typedefs.CSSOMString) anyerror!void {
    return interfaces.CSSStyleDeclaration.call_setProperty(instance, runtime.DOMString.initInterned("result"), value, webidl.Opt(typedefs.CSSOMString).notPassed());
}
