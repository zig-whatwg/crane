//! V8 Array Creation Utilities
//!
//! High-level utilities for creating V8 Arrays from Zig data types.
//! These utilities are used by WebIDL impls that need to return sequences
//! (arrays) to JavaScript.
//!
//! ## Supported Array Types
//!
//! - Arrays of strings (DOMString, ByteString, USVString)
//!
//! An array of platform objects is the binding's sequence conversion
//! (conversions.toV8Value), whose failed wrap is its error; the helpers that
//! made one here, createInstanceArray and createPair, had no caller and
//! turned a failed wrap into an undefined element (removed, lane traceerr1).
//!
//! ## Usage
//!
//! ```zig
//! const array_utils = @import("array_utils.zig");
//!
//! // Create array of strings
//! const strings: []const []const u8 = &[_][]const u8{ "foo", "bar" };
//! const v8_string_array = try array_utils.createStringArray(isolate, context, strings);
//! ```

const std = @import("std");
const v8 = @import("ffi.zig");
const runtime = @import("runtime");

pub const ArrayCreationError = error{
    /// Failed to create the V8 Array
    ArrayCreationFailed,
    /// Failed to create a V8 String
    StringCreationFailed,
    /// Failed to convert an element to V8
    ElementConversionFailed,
    /// Failed to set an element in the array
    ArraySetFailed,
    /// No V8 isolate available
    NoIsolate,
    /// No V8 context available
    NoContext,
};

/// Create a V8 Array from a slice of strings.
///
/// Each string is converted to a V8 String value.
///
/// Example:
/// ```zig
/// const headers: []const []const u8 = &[_][]const u8{ "Set-Cookie: a=1", "Set-Cookie: b=2" };
/// const v8_array = try createStringArray(isolate, context, headers);
/// ```
pub fn createStringArray(
    isolate: *v8.Isolate,
    context: *v8.Context,
    strings: []const []const u8,
) ArrayCreationError!*v8.Array {
    const array = v8.v8_Array_New(isolate, @intCast(strings.len));

    for (strings, 0..) |str, i| {
        const v8_string = if (str.len == 0)
            v8.v8_String_Empty(isolate) orelse return ArrayCreationError.StringCreationFailed
        else
            v8.v8_String_NewFromUtf8(isolate, str.ptr, @intCast(str.len)) orelse
                return ArrayCreationError.StringCreationFailed;

        if (!v8.v8_Array_Set(array, context, @intCast(i), @ptrCast(v8_string))) {
            return ArrayCreationError.ArraySetFailed;
        }
    }

    return array;
}

/// Create a V8 Array from a slice of DOMString values.
///
/// Example:
/// ```zig
/// const names: []const runtime.DOMString = &[_]runtime.DOMString{
///     runtime.DOMString.initInterned("Alice"),
///     runtime.DOMString.initInterned("Bob"),
/// };
/// const v8_array = try createDOMStringArray(isolate, context, names);
/// ```
pub fn createDOMStringArray(
    isolate: *v8.Isolate,
    context: *v8.Context,
    strings: []const runtime.DOMString,
) ArrayCreationError!*v8.Array {
    const array = v8.v8_Array_New(isolate, @intCast(strings.len));

    for (strings, 0..) |dom_string, i| {
        const slice = dom_string.asSlice();
        const v8_string = if (slice.len == 0)
            v8.v8_String_Empty(isolate) orelse return ArrayCreationError.StringCreationFailed
        else
            v8.v8_String_NewFromUtf8(isolate, slice.ptr, @intCast(slice.len)) orelse
                return ArrayCreationError.StringCreationFailed;

        if (!v8.v8_Array_Set(array, context, @intCast(i), @ptrCast(v8_string))) {
            return ArrayCreationError.ArraySetFailed;
        }
    }

    return array;
}

/// Create an empty V8 Array.
///
/// Useful for methods that need to return an empty sequence.
pub fn createEmptyArray(isolate: *v8.Isolate) *v8.Array {
    return v8.v8_Array_New(isolate, 0);
}

/// Get the current V8 isolate, returning error if not available.
pub fn getCurrentIsolate() ArrayCreationError!*v8.Isolate {
    return v8.v8_Isolate_GetCurrent() orelse return ArrayCreationError.NoIsolate;
}

/// Get the current V8 context, returning error if not available.
pub fn getCurrentContext(isolate: *v8.Isolate) ArrayCreationError!*v8.Context {
    return v8.v8_Isolate_GetCurrentContext(isolate) orelse return ArrayCreationError.NoContext;
}
