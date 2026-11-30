//! Callback functions whose return value an impl still converts by hand.
//!
//! WebIDL "invoke a callback function" (3.12) ends by converting the value
//! the function returned to the callback's declared return type - steps
//! 13-14: "Return the result of converting callResult.[[Value]] to an IDL
//! value of the same type as callable's return type", and when that type is
//! a promise type an abrupt completion becomes "a promise rejected with" its
//! value. Codegen emits that invocation: every generated callback function
//! has `callbacks.call.<Name>.invoke` (and `construct`; a promise type
//! `invoke` and `invokePromiseResolve`), every callback interface operation
//! `interfaces.<Interface>.invoke_<op>`, and the engine converts the
//! arguments and the return value from the IDL (lane bind1 batch B6; the
//! arguments at every site since lane bindfix2, which
//! tools/lint_callback_invocations.zig keeps).
//!
//! The lists below name what an impl would still convert by hand. They are
//! empty and only stay so: tests/codegen/bind1_callback_returns_test.zig pins
//! them against the generated callbacks, so a return a new IDL adds is either
//! generated or listed here, with where it is converted.

/// (callback, its IDL return type): callback functions whose return type is
/// neither `undefined` nor `any` and whose value an impl converts by hand.
pub const callback_returns_converted_by_impl = [_]struct { []const u8, []const u8 }{};

/// (interface, operation, Zig return type): callback interface operations
/// whose return value is not `undefined`/`any` and that an impl converts by
/// hand (WebIDL 3.11 step 14).
pub const callback_interface_returns_converted_by_impl = [_]struct { []const u8, []const u8, []const u8 }{};

/// (dictionary, location): WebIDL dictionary conversions called from spec
/// prose (not a binding argument or callback return) that an impl reads by
/// hand instead of `engine.convertFromJS`.
pub const prose_dictionary_conversions_by_impl = [_]struct { []const u8, []const u8 }{};
