//! V8 Type Conversion Layer
//!
//! This module provides bidirectional type conversions between Zig WebIDL runtime types
//! and V8 JavaScript values. All conversions follow WebIDL specification semantics.
//!
//! ## Conversion Flow
//!
//! JavaScript (V8) ←→ Zig (WebIDL Runtime)
//!
//! Examples:
//! - v8::String → runtime.DOMString
//! - v8::Number → runtime.Double / runtime.Long
//! - v8::Array → runtime.sequence(T)
//! - v8::Object → runtime.record(K, V)
//! - v8::Value (any) → runtime.Any (opaque pointer)
//!
//! ## Error Handling
//!
//! Conversions can fail due to type mismatches or out-of-range values.
//! All conversion functions return error unions for proper error propagation.

const std = @import("std");
const invariant = @import("invariant");
const log = std.log.scoped(.v8_conv);
const debug = @import("debug.zig");
const v8 = @import("ffi.zig");
const runtime = @import("runtime");
const interface_mod = @import("interface.zig");
const typedefs = @import("typedefs");
const js_value_mod = @import("js_value.zig");
const pointer_tag = @import("pointer_tag.zig");
const DebugAssertions = pointer_tag.DebugAssertions;
const global_handles = @import("global_handles.zig");
const value_operations = @import("value_operations.zig");
const protocol_engine = @import("engine");
const protocol_support = @import("protocol_support.zig");
const protocol_conversions = @import("protocol_conversions.zig");
const dom_algorithm = @import("dom_algorithm.zig");

/// Whether a converted value of type `T` can be a platform object - itself,
/// or through a nullable, an optional or a union arm - whose wrapper the
/// binding call then keeps (dom_algorithm.keepForCall). A dictionary or a
/// sequence is not: its members and elements are kept as each converts.
pub fn mayHoldPlatformObject(comptime T: type) bool {
    return comptime blk: {
        if (T == *runtime.Instance) break :blk true;
        const info = @typeInfo(T);
        if (info == .optional) break :blk mayHoldPlatformObject(info.optional.child);
        if (info == .@"struct" and @hasField(T, "value") and @hasField(T, "was_passed")) break :blk mayHoldPlatformObject(@FieldType(T, "value"));
        if (info == .@"union" and info.@"union".tag_type != null) {
            for (info.@"union".field_types) |field_type| {
                if (mayHoldPlatformObject(field_type)) break :blk true;
            }
        }
        break :blk false;
    };
}

/// Whether converted `value` is a platform object, as `mayHoldPlatformObject`
/// reads its type: the instance itself, a nullable or optional one that is
/// there, a union whose arm is one.
pub fn holdsPlatformObject(comptime T: type, value: T) bool {
    if (comptime !mayHoldPlatformObject(T)) return false;
    if (comptime T == *runtime.Instance) return true;
    switch (comptime @typeInfo(T)) {
        .optional => |optional| return if (value) |inner| holdsPlatformObject(optional.child, inner) else false,
        .@"union" => switch (value) {
            inline else => |payload| return holdsPlatformObject(@TypeOf(payload), payload),
        },
        // A webidl.Opt (`mayHoldPlatformObject` takes no other struct).
        .@"struct" => return value.was_passed and holdsPlatformObject(@FieldType(T, "value"), value.value),
        else => return false,
    }
}

/// A value read through a property or an iteration - a dictionary member, a
/// sequence element, a record value - has converted, and nothing of `value`
/// refers to `handle`, the Global its Get made (the copy rule,
/// `interface.argHandleIsCopied`, or the value itself,
/// `interface.conversionLeavesInputHandle`, says so). When it converted to a
/// platform object, `handle` stays alive until the binding call returns, its
/// call roots' (dom_algorithm.keepForCall: no later conversion of the call
/// can leave the wrapper to a collection that would finalize the instance or
/// take what it keeps on traced edges); otherwise it goes now. TAKES `handle`.
fn releaseOrKeepForCall(comptime T: type, value: T, isolate: *v8.Isolate, handle: *v8.Value) error{OutOfMemory}!void {
    if (comptime mayHoldPlatformObject(T)) {
        if (holdsPlatformObject(T, value)) return dom_algorithm.keepForCall(isolate, handle);
    }
    v8.v8_Value_Dispose(handle);
}

/// Type-safe JavaScript value representation
pub const JSValue = js_value_mod.JSValue;

/// Optional JSValue for WebIDL optional parameters
pub const OptionalJSValue = js_value_mod.OptionalJSValue;

/// Conversion errors that can occur during type conversion
pub const ConversionError = error{
    /// V8 value is not the expected type
    TypeError,

    /// Numeric value is out of range for target type
    RangeError,

    /// String contains invalid UTF-8 or violates constraints
    StringError,

    /// Memory allocation failed during conversion
    OutOfMemory,

    /// Context is required but was null
    NullContext,

    /// Failed to create a V8 Global handle for persistent storage
    GlobalHandleCreationFailed,

    /// A JavaScript exception is already pending in V8 (rethrown from conversion)
    /// When this error is returned, the caller should NOT throw another exception
    ExceptionPending,
};

// ============================================================================
// Helper Functions
// ============================================================================

/// The IDL string of a generated enum's `value`: codegen's `idl_values`
/// table, variant i's exact value at index i (generator.writeEnum). The
/// variant NAME cannot be turned back into it - `_back_forward_` is
/// "back_forward" and `_same_origin_` is "same-origin" - so an enum without
/// the table (one written by hand) falls back to the old rule: the name
/// without its wrapping underscores, the rest turned into hyphens.
pub fn idlEnumValue(comptime T: type, value: T) []const u8 {
    if (comptime @hasDecl(T, "idl_values")) {
        comptime std.debug.assert(T.idl_values.len == std.meta.fieldNames(T).len);
        return T.idl_values[@backingInt(value)];
    }
    return switch (value) {
        inline else => |tag| comptime blk: {
            const name = @tagName(tag);
            var start: usize = 0;
            var end: usize = name.len;
            if (name.len > 0 and name[0] == '_') start = 1;
            if (end > start and name[end - 1] == '_') end -= 1;
            var out: [end - start]u8 = undefined;
            for (name[start..end], 0..) |c, i| out[i] = if (c == '_') '-' else c;
            const final = out;
            break :blk &final;
        },
    };
}

/// WebIDL 3.2.23 step 2: the variant of a generated enum whose value is
/// exactly `string` - `idl_values` again, compared code unit for code unit -
/// or null when it is none of them (the conversion's TypeError). An enum
/// without the table matches as before (`enumNameMatches`).
pub fn enumFromIdlValue(comptime T: type, string: []const u8) ?T {
    if (comptime @hasDecl(T, "idl_values")) {
        inline for (T.idl_values, 0..) |idl_value, i| {
            if (std.mem.eql(u8, idl_value, string)) return @fromBackingInt(@intCast(zig017FieldsOfType(T)[i].value));
        }
        return null;
    }
    inline for (comptime std.meta.fieldNames(T), @typeInfo(T).@"enum".field_values) |field_name, field_value| {
        if (enumNameMatches(field_name, string)) return @fromBackingInt(@intCast(field_value));
    }
    return null;
}

/// Check if a runtime enum name matches a comptime Zig enum field name.
/// Handles the transformation from WebIDL format ("same-origin", "text/html") to Zig format ("_same_origin_", "_text_html_"):
/// - Hyphens in the runtime name match underscores in the field name
/// - Slashes in the runtime name match underscores in the field name (e.g., "text/html" -> "text_html")
/// - Leading/trailing underscores in field name are ignored
fn enumNameMatches(comptime field_name: []const u8, runtime_name: []const u8) bool {
    // Get the normalized field name bounds (strip leading/trailing underscores)
    comptime var start: usize = 0;
    comptime var end: usize = field_name.len;
    if (field_name.len > 0 and field_name[0] == '_') start = 1;
    if (end > start and field_name[end - 1] == '_') end -= 1;
    const normalized_field = field_name[start..end];

    // Length must match
    if (normalized_field.len != runtime_name.len) return false;

    // Compare character by character, treating hyphens and slashes as underscores
    inline for (normalized_field, 0..) |fc, i| {
        const rc = runtime_name[i];
        // Field char is underscore, runtime char can be underscore, hyphen, or slash
        if (fc == '_') {
            if (rc != '_' and rc != '-' and rc != '/') return false;
        } else {
            if (fc != rc) return false;
        }
    }
    return true;
}

// ============================================================================
// JavaScript to Zig (V8 → Runtime)
// ============================================================================

/// WebIDL 3.2.11 USVString: convert to DOMString, then replace every lone
/// surrogate with U+FFFD - Infra's "convert a string into a scalar value
/// string" over the WTF-8 bytes V8 writes. ByteString shares the `[]const u8`
/// type and so passes through here too; WebIDL gives it a TypeError for any
/// code unit above 0xFF instead, which needs the two types told apart in
/// codegen.
pub const replaceLoneSurrogates = @import("infra").string.replaceLoneSurrogatesWtf8;

/// Convert V8 String to Zig DOMString
///
/// Allocates memory for the string contents using the provided allocator.
/// Caller must call DOMString.deinit() when done.
pub fn fromV8String(
    allocator: std.mem.Allocator,
    isolate: *v8.Isolate,
    context: *v8.Context,
    value: *v8.String,
) ConversionError!runtime.DOMString {
    _ = isolate;
    _ = context;

    // Get UTF-8 length (excludes null terminator)
    const length = v8.v8_String_Utf8Length(value);
    if (length < 0) {
        return ConversionError.StringError;
    }

    // Handle empty strings efficiently
    if (length == 0) {
        return runtime.DOMString.empty;
    }

    // Allocate buffer for UTF-8 data
    const buffer = try allocator.alloc(u8, @intCast(length));
    errdefer allocator.free(buffer);

    // Write UTF-8 to buffer
    const written = v8.v8_String_WriteUtf8(value, buffer.ptr, @intCast(length));
    if (written != length) {
        return ConversionError.StringError;
    }

    // Create DOMString from owned slice
    return runtime.DOMString.initOwned(buffer);
}

/// Convert V8 Value to Zig boolean
pub fn fromV8Boolean(
    isolate: *v8.Isolate,
    value: *v8.Value,
) runtime.Boolean {
    return v8.v8_Value_BooleanValue(value, isolate);
}

/// WebIDL ToNumber, the first step of converting to every numeric type: a
/// string, an object or a boolean is a number, not a TypeError. ToNumber
/// throws a TypeError for a Symbol or a BigInt. An object's valueOf can
/// throw too; NumberValue then answers NaN and V8 rethrows the pending
/// exception when the binding returns, so the call runs with that first - a
/// known gap.
fn toNumber(context: *v8.Context, value: *v8.Value) ConversionError!f64 {
    // A Number is its own ToNumber - by far the common case, and the one each
    // test below would only slow down: one FFI call to ask, one to read. (The
    // object test below was one more call per numeric conversion, and priced
    // at +3.4% cycles on 1M CSSNumberish conversions in lane bindfix1's timed
    // series; asking IsNumber first makes a Number cheaper than before.)
    if (v8.v8_Value_IsNumber(value)) return v8.v8_Value_NumberValue(value, context);
    if (v8.v8_Value_IsSymbol(value) or v8.v8_Value_IsBigInt(value)) {
        return ConversionError.TypeError;
    }
    // Any other primitive's ToNumber runs no script and cannot throw (a Symbol
    // and a BigInt were refused above): no TryCatch for it.
    if (!v8.v8_Value_IsObject(value)) return v8.v8_Value_NumberValue(value, context);
    // An object's runs its @@toPrimitive, valueOf or toString, and what they
    // throw is the abrupt completion of "? ToNumber(V)" (WebIDL 3.2.4
    // ConvertToInt step 1, 3.2.5-3.2.8 step 1): v8_Value_ToNumber leaves the
    // exception pending with its original throw site intact (no inner TryCatch),
    // so an enclosing FunctionCallback or v8_RunCatchingWithSite sees both the
    // thrown value and where it was thrown.
    var out: f64 = 0;
    if (!v8.v8_Value_ToNumber(value, context, &out)) return ConversionError.ExceptionPending;
    return out;
}

/// WebIDL `long`: ToNumber, then ConvertToInt. These helpers used to reject
/// anything that was not already a number, which made `el.colSpan = "3"` a
/// TypeError on the attribute-setter path.
pub fn fromV8Long(
    context: *v8.Context,
    value: *v8.Value,
) ConversionError!runtime.Long {
    return convertToInt(runtime.Long, try toNumber(context, value));
}

/// WebIDL `unsigned long`: ToNumber, then ConvertToInt.
pub fn fromV8UnsignedLong(
    context: *v8.Context,
    value: *v8.Value,
) ConversionError!runtime.UnsignedLong {
    return convertToInt(runtime.UnsignedLong, try toNumber(context, value));
}

/// WebIDL § 3.2.4 ConvertToInt, steps 6-10, for a number `x` already
/// produced by ToNumber: NaN, +-0 and +-Infinity give 0; anything else is
/// truncated and wrapped modulo 2^bitLength, into the signed range for a
/// signed type. Never throws - that is [EnforceRange]'s job, not the default.
pub fn convertToInt(comptime T: type, x: f64) T {
    const info = @typeInfo(T).int;
    // Step 6
    if (std.math.isNan(x) or std.math.isInf(x) or x == 0) return 0;
    // Step 7: IntegerPart(x)
    const truncated = @trunc(x);
    // Steps 8-9: x modulo 2^bitLength, in [0, 2^bitLength), on exact
    // integers - a double modulo loses bits once the result needs more than
    // 53. A double of magnitude 2^116 or more is a multiple of 2^64, so it
    // wraps to 0; anything smaller fits an i128 exactly.
    if (@abs(truncated) >= 0x1p116) return 0;
    const whole: i128 = @intFromFloat(truncated);
    const wrapped: i128 = @mod(whole, @as(i128, 1) << info.bits);
    const Unsigned = @Int(.unsigned, info.bits);
    const bits: Unsigned = @intCast(wrapped);
    // Step 10: a value at or past 2^(bitLength-1) is negative - which is
    // exactly the two's-complement reading of the same bits.
    return @bitCast(bits);
}

/// Which of WebIDL 3.2.4 ConvertToInt's branches an integer conversion takes:
/// the default (`modulo`, steps 8-12), [EnforceRange] (step 6) or [Clamp]
/// (step 7). Codegen lists the arguments, attribute values and dictionary
/// members that carry either extended attribute (`enforce_range`, `clamp`,
/// `enforce_range_members`, `clamp_members`).
pub const IntegerConversion = enum { modulo, enforce_range, clamp };

/// WebIDL 3.2.4 ConvertToInt for `T`, given x = ToNumber(V) (step 4).
///
/// 1-3. bitLength, lowerBound and upperBound: for a 64-bit type the bounds
///      are those of a safe integer, [0, 2^53 - 1] unsigned and
///      [-(2^53 - 1), 2^53 - 1] signed; otherwise the type's own range.
/// 5.   -0 is +0 (no integer type holds a -0).
/// 6.   [EnforceRange]: NaN or an infinity is a TypeError; x = IntegerPart(x);
///      outside [lowerBound, upperBound] is a TypeError.
/// 7.   [Clamp], x not NaN: clamped to [lowerBound, upperBound], then rounded
///      to the nearest integer, ties to even.
/// 8-12. Otherwise `convertToInt` (NaN, +-0, +-Infinity give 0; modulo).
pub fn convertToIntAs(comptime T: type, comptime conversion: IntegerConversion, x: f64) ConversionError!T {
    const info = @typeInfo(T).int;
    // Steps 1-3.
    const safe: f64 = 0x1p53 - 1;
    const lower: f64 = if (info.signedness == .unsigned) 0 else if (info.bits == 64) -safe else @floatFromInt(std.math.minInt(T));
    const upper: f64 = if (info.bits == 64) safe else @floatFromInt(std.math.maxInt(T));
    switch (conversion) {
        .modulo => return convertToInt(T, x),
        .enforce_range => {
            // Step 6.1.
            if (std.math.isNan(x) or std.math.isInf(x)) return ConversionError.TypeError;
            // Step 6.2 (step 5's -0 truncates to 0 either way).
            const whole = @trunc(x);
            // Step 6.3.
            if (whole < lower or whole > upper) return ConversionError.TypeError;
            // Step 6.4.
            return @intFromFloat(whole);
        },
        .clamp => {
            // Step 7 applies only to a number; NaN goes to step 8 (0).
            if (std.math.isNan(x)) return 0;
            // Step 7.1.
            const clamped = @min(@max(x, lower), upper);
            // Step 7.2: round half to even, +0 rather than -0.
            const floor = @floor(clamped);
            const fraction = clamped - floor;
            const rounded = if (fraction < 0.5) floor else if (fraction > 0.5) floor + 1 else if (@mod(floor, 2) == 0) floor else floor + 1;
            // Step 7.3.
            return @intFromFloat(rounded);
        },
    }
}

/// An argument, attribute value or dictionary member of integer type `T` - or
/// a nullable form of one, or an optional argument (`webidl.Opt`) of either -
/// converted with `conversion`'s branch of ConvertToInt. A nullable's null and
/// undefined are null; an optional argument's undefined is "not passed", and
/// its null converts (0). Any other type converts as `fromV8Value` does.
pub fn fromV8ValueInteger(
    comptime T: type,
    comptime conversion: IntegerConversion,
    allocator: std.mem.Allocator,
    isolate: *v8.Isolate,
    context: *v8.Context,
    value: *v8.Value,
) ConversionError!T {
    if (comptime conversion == .modulo) return fromV8Value(T, allocator, isolate, context, value);
    const info = @typeInfo(T);
    if (info == .int) {
        // Step 4: x = ? ToNumber(V) (a Symbol or a BigInt is a TypeError).
        return convertToIntAs(T, conversion, try toNumber(context, value));
    }
    if (info == .optional) {
        if (v8.v8_Value_IsNullOrUndefined(value)) return null;
        return try fromV8ValueInteger(info.optional.child, conversion, allocator, isolate, context, value);
    }
    if (info == .@"struct" and @hasDecl(T, "notPassed") and @hasDecl(T, "wasPassed")) {
        // Only undefined is a missing optional argument; null converts
        // (ToNumber(null) is 0), as in fromV8Value's optional path.
        if (v8.v8_Value_IsUndefined(value)) return T.notPassed();
        return T.passed(try fromV8ValueInteger(@FieldType(T, "value"), conversion, allocator, isolate, context, value));
    }
    return fromV8Value(T, allocator, isolate, context, value);
}

/// The ConvertToInt branch dictionary `T`'s member `name` takes: codegen lists
/// [EnforceRange] and [Clamp] members in `enforce_range_members` and
/// `clamp_members`.
fn memberIntegerConversion(comptime T: type, comptime name: []const u8) IntegerConversion {
    comptime {
        if (@hasDecl(T, "enforce_range_members")) {
            for (T.enforce_range_members) |member| if (std.mem.eql(u8, member, name)) return .enforce_range;
        }
        if (@hasDecl(T, "clamp_members")) {
            for (T.clamp_members) |member| if (std.mem.eql(u8, member, name)) return .clamp;
        }
        return .modulo;
    }
}

/// WebIDL `long long`: ToNumber, then ConvertToInt (modulo 2^64).
pub fn fromV8LongLong(
    context: *v8.Context,
    value: *v8.Value,
) ConversionError!runtime.LongLong {
    return convertToInt(runtime.LongLong, try toNumber(context, value));
}

/// WebIDL `unsigned long long`: ToNumber, then ConvertToInt - a negative
/// number wraps, it does not throw.
pub fn fromV8UnsignedLongLong(
    context: *v8.Context,
    value: *v8.Value,
) ConversionError!runtime.UnsignedLongLong {
    return convertToInt(runtime.UnsignedLongLong, try toNumber(context, value));
}

/// WebIDL `double` and `unrestricted double`: ToNumber. Codegen maps both to
/// f64, so a restricted double's TypeError for NaN and the infinities is not
/// raised - it was not before either, since NaN is a number.
pub fn fromV8Double(
    context: *v8.Context,
    value: *v8.Value,
) ConversionError!runtime.Double {
    return toNumber(context, value);
}

/// WebIDL 3.2.7 `float` and 3.2.9 `double` - the restricted types - after the
/// conversion `fromV8Float`/`fromV8Double` share with their `unrestricted`
/// forms: "If x is NaN, +Infinity, or -Infinity, then throw a TypeError", and
/// for `float` also a value that rounds to +/-2^128 (float step 5), which is
/// what an f32 that came out infinite from a finite number is. `value` is the
/// converted value: an f64 or f32, its nullable form, an optional argument
/// (`webidl.Opt`), or a sequence of them. The binding calls this where codegen
/// marked a value restricted (`restricted_floats`, `restricted_members`).
pub fn requireFinite(comptime T: type, value: T) ConversionError!void {
    switch (@typeInfo(T)) {
        .float => if (!std.math.isFinite(value)) return ConversionError.TypeError,
        .optional => |o| if (value) |v| try requireFinite(o.child, v),
        .pointer => |ptr| if (comptime ptr.size == .slice) {
            for (value) |v| try requireFinite(ptr.child, v);
        },
        .@"struct" => if (comptime @hasField(T, "was_passed") and @hasField(T, "value")) {
            if (value.was_passed) try requireFinite(@FieldType(T, "value"), value.value);
        },
        else => {},
    }
}

/// WebIDL 3.2.11 step 2 for a value already converted as a string: "If the
/// value of any element of x is greater than 255, then throw a TypeError." The
/// string conversion ByteString shares with USVString (both `[]const u8`)
/// keeps every code unit above 0xFF as such in its WTF-8 - a lone surrogate
/// becomes U+FFFD, above 0xFF too - so the check reads the converted bytes
/// (`codeUnitsFitInByte`). `value` is a string, its nullable form, an
/// optional argument (`webidl.Opt`), or a sequence of them. The binding calls
/// this where codegen marked a value a ByteString (`byte_string_arguments`,
/// `byte_string_members`).
pub fn requireByteString(comptime T: type, value: T) ConversionError!void {
    switch (@typeInfo(T)) {
        .optional => |o| if (value) |v| try requireByteString(o.child, v),
        .pointer => |ptr| if (comptime ptr.size == .slice) {
            if (comptime ptr.child == u8) {
                if (!codeUnitsFitInByte(value)) return ConversionError.TypeError;
            } else {
                for (value) |v| try requireByteString(ptr.child, v);
            }
        },
        .@"struct" => if (comptime @hasField(T, "was_passed") and @hasField(T, "value")) {
            if (value.was_passed) try requireByteString(@FieldType(T, "value"), value.value);
        },
        else => {},
    }
}

/// WebIDL 3.2.11 steps 2-3, after the ordinary owned string conversion.
/// ByteString's elements are octets; USVString's identical Zig type remains
/// UTF-8. Validate the whole value first so a TypeError leaves it unchanged.
/// On allocation failure each part still has exactly one owned allocation,
/// and the caller's ordinary converted-value cleanup remains valid.
pub fn encodeByteStringOwned(comptime T: type, allocator: std.mem.Allocator, value: *T) ConversionError!void {
    try requireByteString(T, value.*);
    try encodeValidatedByteString(T, allocator, value);
}

fn encodeValidatedByteString(comptime T: type, allocator: std.mem.Allocator, value: *T) ConversionError!void {
    switch (@typeInfo(T)) {
        .optional => |optional| if (value.*) |*item| try encodeValidatedByteString(optional.child, allocator, item),
        .pointer => |pointer| if (comptime pointer.size == .slice) {
            if (comptime pointer.child == u8) {
                // ASCII already has one byte per code unit: keep the owned
                // conversion instead of allocating a second copy.
                for (value.*) |byte| {
                    if (byte >= 0x80) break;
                } else return;
                const encoded = @import("infra").bytes.isomorphicEncodeUtf8(allocator, value.*) catch |err| return switch (err) {
                    error.OutOfMemory => ConversionError.OutOfMemory,
                    else => ConversionError.TypeError,
                };
                allocator.free(value.*);
                value.* = encoded;
            } else {
                for (@constCast(value.*)) |*item| try encodeValidatedByteString(pointer.child, allocator, item);
            }
        },
        .@"struct" => if (comptime @hasField(T, "was_passed") and @hasField(T, "value")) {
            if (value.was_passed) try encodeValidatedByteString(@FieldType(T, "value"), allocator, &value.value);
        },
        else => {},
    }
}

/// WebIDL 3.2.14, object: "If V is not an Object, throw a TypeError" - for
/// a value already converted as `any` (both are runtime.JSValue, so codegen
/// marks the `object` positions: `object_arguments`, `object_members`). A
/// `.handle` refers to an object, a function or a Symbol - not an Object; an
/// `.instance` is a platform object; every other arm is a primitive. `value`
/// is a JSValue, its nullable form (null passes: `object?`), an optional
/// argument (`webidl.Opt`), or a sequence of them (each element: a
/// `sequence<object>`'s are converted first and checked after, so a later
/// element's iteration runs before an earlier one's TypeError).
pub fn requireObject(comptime T: type, value: T) ConversionError!void {
    if (comptime T == runtime.JSValue) {
        switch (value) {
            .handle => |h| if (!v8.v8_Value_IsObject(@ptrCast(@alignCast(h.ptr)))) return ConversionError.TypeError,
            .instance => {},
            else => return ConversionError.TypeError,
        }
        return;
    }
    switch (@typeInfo(T)) {
        .optional => |o| if (value) |v| try requireObject(o.child, v),
        .pointer => |ptr| if (comptime ptr.size == .slice) {
            for (value) |v| try requireObject(ptr.child, v);
        },
        .@"struct" => if (comptime @hasField(T, "was_passed") and @hasField(T, "value")) {
            if (value.was_passed) try requireObject(@FieldType(T, "value"), value.value);
        },
        else => {},
    }
}

/// Whether dictionary `T` lists member `name` in `object_members`.
fn isObjectMember(comptime T: type, comptime name: []const u8) bool {
    comptime {
        if (!@hasDecl(T, "object_members")) return false;
        for (T.object_members) |member| {
            if (std.mem.eql(u8, member, name)) return true;
        }
        return false;
    }
}

/// Whether dictionary `T` lists member `name` in `byte_string_members`.
fn isByteStringMember(comptime T: type, comptime name: []const u8) bool {
    comptime {
        if (!@hasDecl(T, "byte_string_members")) return false;
        for (T.byte_string_members) |member| {
            if (std.mem.eql(u8, member, name)) return true;
        }
        return false;
    }
}

/// The interface member `name` of struct `T` converts to. A dictionary's
/// members name their own (`memberInterface`). A struct converted with an
/// interface is a record's entry - codegen writes record<K, V> as a slice of
/// `struct { key: K, value: V }`, and lists the record by its values'
/// interface (`interface_arguments`) - so its `value` converts to that
/// interface. (A record is bound as such a slice and converted as one: a
/// record-typed argument is taken for a variadic argument of key/value
/// dictionaries - MLContext.dispatch's MLNamedTensors - a defect of its own,
/// left as it was; this keeps its values from being any platform object.)
fn structMemberInterface(comptime T: type, comptime Interface: ?type, comptime name: []const u8) ?type {
    comptime {
        if (Interface) |I| {
            if (!@hasField(T, "value")) @compileError(@typeName(T) ++ " converts with an interface but is no record entry");
            return if (std.mem.eql(u8, name, "value")) I else null;
        }
        return memberInterface(T, name);
    }
}

/// The interface dictionary `T`'s member `name` converts to - the one
/// `interface_members` names for it - or null for a member of no interface
/// type.
pub fn memberInterface(comptime T: type, comptime name: []const u8) ?type {
    comptime {
        @setEvalBranchQuota(100_000);
        if (!@hasDecl(T, "interface_members")) return null;
        for (T.interface_members) |member| {
            if (std.mem.eql(u8, member[0], name)) return interfaceNamed(member[1]);
        }
        return null;
    }
}

/// Whether dictionary `T` lists member `name` in `any_members`: a present
/// null is `.null`, a value for the impl (WebIDL 3.2.18: only undefined is
/// not present). Until lane bind1's batch B ended, codegen also listed here
/// the inline unions it typed runtime.JSValue (`jsvalue_union_members`);
/// every union is named and converted by the binding now (3.2.25 converts a
/// union's null by its arms - SetHTMLOptions `{sanitizer: null}` is an empty
/// SanitizerConfig).
fn isAnyMember(comptime T: type, comptime name: []const u8) bool {
    comptime {
        if (!@hasDecl(T, "any_members")) return false;
        for (T.any_members) |member| {
            if (std.mem.eql(u8, member, name)) return true;
        }
        return false;
    }
}

/// Whether dictionary `T`'s member `field`, present with the value null,
/// converts null by its type (WebIDL 3.2.18 step 4.1.4.3: only undefined is
/// "not present"; a present member's value converts by the member's type) -
/// true for an optional member the IDL does not type as nullable (codegen
/// lists the nullable ones in `nullable_members`) whose type converts null
/// here by its own rule: a string (ToString: "null"), a boolean (false), a
/// number (ToNumber: 0), an enumeration value ("null": a TypeError unless the
/// enumeration has it), an interface (a TypeError), or a sequence, frozen
/// array or record (a TypeError: WebIDL 3.2.21 step 1 and 3.2.23 step 1, null
/// is not an Object). `{mode: null}` for a LockOptions read as "no mode"
/// (web-locks/acquire.https.any.js); `{transfer: null}` for a
/// StructuredSerializeOptions posted with no transfer list
/// (webmessaging/with-options/null-transfer.html), and MessageEventInit's
/// `{ports: null}` made an event with no ports.
///
/// A member whose type is a union codegen describes converts null by the
/// union (WebIDL 3.2.25: step 4 a dictionary member, 15 "null", 17 the
/// number 0, 18 false, else a TypeError), as Chrome, Firefox and Safari do:
/// `{headers: null}` for a RequestInit or ResponseInit is a TypeError,
/// `performance.measure("m", {start: null})` names the mark "null", and an
/// IntersectionObserverInit's `{threshold: null}` is [0] in all three
/// (probe tmp/probes/bind1-nullmember, 2026-11-23). Such members read null
/// as not present once lane bind1's B2 typed them (187de50e1); while they
/// were runtime.JSValue the impl saw the null.
///
/// False by default: a required member (it converts null by its type
/// already), a nullable member, `any`, a `webidl.Opt` member (its presence
/// is its own), and an unknown type with no conversion rule here.
pub fn presentNullConvertsByType(comptime T: type, comptime field: Zig017Field) bool {
    comptime {
        const info = @typeInfo(field.type);
        if (info != .optional) return false;
        if (isAnyMember(T, field.name)) return false;
        if (@hasDecl(T, "nullable_members")) {
            for (T.nullable_members) |member| {
                if (std.mem.eql(u8, member, field.name)) return false;
            }
        }
        const Payload = info.optional.child;
        if (Payload == runtime.DOMString or Payload == runtime.USVString or Payload == runtime.ByteString) return true;
        if (Payload == *runtime.Instance) return true;
        // Buffer sources (WebIDL 3.2.26): null is not a buffer source -> TypeError.
        if (Payload == typedefs.BufferSource or Payload == typedefs.AllowSharedBufferSource or Payload == typedefs.ArrayBufferView) return true;
        // Callbacks (WebIDL 3.2.16 / 3.2.19): null is neither callable nor an object -> TypeError.
        if (Payload == runtime.BorrowedCallbackFunction or Payload == runtime.BorrowedCallbackInterface) return true;
        // Nested dictionary (WebIDL 3.2.18 step 1): null converts to an empty
        // dictionary (or throws TypeError if it has a required member).
        if (interface_mod.isDictionaryType(Payload)) return true;
        // Non-nullable `object` member (listed in `object_members`, not `any`):
        // null is not an Object -> requireObject throws TypeError.
        if (Payload == runtime.JSValue and isObjectMember(T, field.name)) return true;
        // A union codegen describes (one with an arms table): null converts
        // by WebIDL 3.2.25 - step 4 to its dictionary member, 15 to its
        // string member ("null"), 17 to its numeric member (0), 18 to
        // boolean (false), else step 20's TypeError (`unionFromValue`;
        // HeadersInit's own converter throws it for a non-Object).
        // hasdecl: every union codegen emits declares `pub const arms`
        // (union_arms.writeArms).
        if (@typeInfo(Payload) == .@"union" and @hasDecl(Payload, "arms")) return true;
        return switch (@typeInfo(Payload)) {
            .bool, .int, .float, .@"enum" => true,
            // A sequence<T>, FrozenArray<T> or record<K, V> (a slice of
            // entries): the slice branch of fromV8ValueAs throws for a value
            // that is not an Object. ([]const u8 is a string type, above.)
            // A boxed dictionary (a member whose type is its own
            // dictionary): null converts to the dictionary with no member,
            // as it does for any dictionary (3.2.18 step 1).
            .pointer => |pointer| pointer.size == .slice or (pointer.size == .one and interface_mod.isDictionaryType(pointer.child)),
            else => false,
        };
    }
}

/// Whether dictionary `T` lists member `name` in `restricted_members`.
fn isRestrictedMember(comptime T: type, comptime name: []const u8) bool {
    comptime {
        if (!@hasDecl(T, "restricted_members")) return false;
        for (T.restricted_members) |member| {
            if (std.mem.eql(u8, member, name)) return true;
        }
        return false;
    }
}

/// Convert V8 Value to Zig f32 (float)
pub fn fromV8Float(
    context: *v8.Context,
    value: *v8.Value,
) ConversionError!runtime.Float {
    const double = try fromV8Double(context, value);
    return @floatCast(double);
}

/// Convert V8 Value to runtime.Any (opaque pointer)
///
/// The V8 value is type-erased and stored as an opaque pointer.
/// This is used for WebIDL 'any' type parameters.
pub fn fromV8Any(value: *v8.Value) runtime.Any {
    return @ptrCast(value);
}

/// Convert V8 Object to runtime.Object (opaque pointer)
pub fn fromV8Object(value: *v8.Object) runtime.Object {
    return @ptrCast(value);
}

/// Convert V8 Value to JSValue (type-safe)
///
/// This is the preferred way to convert V8 values for WebIDL 'any' type.
/// Unlike fromV8Any, this preserves type information and eliminates the need
/// for unsafe pointer tagging or sentinel values.
///
/// ## Return Values
/// - Primitives (undefined, null, boolean, number) are stored directly
/// - Wrapped Zig instances return `.instance` variant
/// - Functions and objects needing persistence return `.global` variant
/// - Other values return `.local` variant (temporary, scope-bound)
///
/// ## Example
/// ```zig
/// const js_value = try fromV8ValueTyped(v8_value, isolate, context);
/// defer js_value.deinit(allocator); // Clean up if needed
///
/// switch (js_value) {
///     .undefined_value => // handle undefined,
///     .instance => |inst| // use Zig instance,
///     .global => |g| // use V8 object/function,
///     // ...
/// }
/// ```
pub fn fromV8ValueTyped(
    value: *v8.Value,
    isolate: *v8.Isolate,
    context: *v8.Context,
) ConversionError!JSValue {
    // Check for undefined
    if (v8.v8_Value_IsUndefined(value)) {
        return JSValue.jsUndefined;
    }

    // Check for null
    if (v8.v8_Value_IsNull(value)) {
        return JSValue.jsNull;
    }

    // Check for boolean (optimize: no allocation needed)
    if (v8.v8_Value_IsBoolean(value)) {
        return JSValue.fromBoolean(v8.v8_Value_BooleanValue(value, isolate));
    }

    // Check for number (optimize: no allocation needed)
    if (v8.v8_Value_IsNumber(value)) {
        return JSValue.fromNumber(v8.v8_Value_NumberValue(value, context));
    }

    // Check for object/function - look for wrapped Zig instance first
    if (v8.v8_Value_IsObject(value)) {
        const obj: *v8.Object = @ptrCast(value);

        // Check if this V8 object wraps a Zig instance: the binding's one
        // read of a platform object's instance - its wrapper's anchor's
        // (platform_anchor.zig) - null for anything else.
        if (v8.v8_Object_Instance(obj)) |internal_ptr| {
            // This is a wrapped Zig instance - return it directly
            const instance: *runtime.Instance = @ptrCast(@alignCast(internal_ptr));
            return JSValue.fromInstance(instance);
        }

        // Not a wrapped instance - the value IS already a Global handle
        // (from v8_FunctionCallbackInfo_GetArgument which creates and tracks a Global)
        // Just use it directly - no need to call v8_Value_ToGlobal
        return JSValue.fromGlobal(@ptrCast(value));
    }

    // For other values (strings, etc.) - return as local handle
    // NOTE: Local handles are only valid within the current HandleScope!
    return JSValue.fromLocal(value);
}

/// Convert V8 Array to Zig sequence
///
/// Allocates memory for the sequence and converts each element.
/// Caller must free the returned slice when done.
pub fn fromV8Sequence(
    comptime T: type,
    /// The interface each element converts to, for an interface type's
    /// elements (`fromV8ValueAs`); null for any other element type.
    comptime Interface: ?type,
    allocator: std.mem.Allocator,
    isolate: *v8.Isolate,
    context: *v8.Context,
    array: *v8.Array,
) ConversionError![]T {
    const length = v8.v8_Array_Length(array);
    const slice = try allocator.alloc(T, length);
    errdefer allocator.free(slice);
    // An element that fails ends the conversion with the ones before it
    // converted - their strings copied, a buffer source's reference kept -
    // and they are freed here, before the slice (errdefers run last first).
    // Kept, every sequence argument that failed part-way leaked them
    // (docs/lessons/architecture-a-conversion-that-fails-part-way-converted-the-rest.md).
    var converted: usize = 0;
    errdefer for (slice[0..converted]) |element| interface_mod.freeSequenceElement(T, allocator, element);

    for (0..length) |i| {
        // Use v8_Object_Get with integer key instead of v8_Array_Get to properly
        // walk the prototype chain for holey arrays. Per WebIDL spec, sequence
        // conversion must use [[Get]] which includes prototype lookup.
        //
        // Both handles are this loop's: the key goes once Get has read it,
        // and the element once its conversion is done with it - by the rule
        // the binding applies to an argument (`releaseElementHandle`). Kept,
        // they were two Globals per element of every sequence argument.
        const index_key = v8.v8_Integer_New(isolate, @intCast(i));
        defer v8.v8_Value_Dispose(@ptrCast(index_key));
        // Get fails only when it threw ("? Get"): the exception is pending.
        const v8_value = v8.v8_Object_Get(@ptrCast(array), context, @ptrCast(index_key)) orelse return ConversionError.ExceptionPending;
        const element = fromV8ValueAs(T, Interface, allocator, isolate, context, v8_value) catch |err| {
            if (comptime interface_mod.argHandleIsCopied(T) or interface_mod.argumentHandleIsKeptInValue(T)) v8.v8_Value_Dispose(v8_value);
            return err;
        };
        releaseElementHandle(T, element, isolate, v8_value) catch |err| {
            interface_mod.freeSequenceElement(T, allocator, element);
            return err;
        };
        slice[i] = element;
        converted += 1;
    }

    return slice;
}

/// Release the handle `element` was converted from, when nothing refers to it
/// any more: always for a conversion that copies (`argHandleIsCopied`), and
/// for any other type when the value proves it (`conversionLeavesHandle`: an
/// `any`, an `object` arm or a buffer source that does not refer to it, a
/// null optional, a union's copying arm). An element that converted to a
/// platform object keeps it instead until the binding call returns
/// (`releaseOrKeepForCall`: a later element's conversion runs script that
/// can drop the element's last reference). An element that refers to it
/// keeps it until the sequence is freed (`interface.freeSequenceElement`).
/// Any other value keeps it - the conservative answer, as for an argument.
/// Out of memory for the call's roots: the handle is released and the
/// conversion fails.
fn releaseElementHandle(comptime T: type, element: T, isolate: *v8.Isolate, handle: *v8.Value) error{OutOfMemory}!void {
    if (interface_mod.argHandleIsCopied(T) or interface_mod.conversionLeavesInputHandle(T, element, handle)) {
        try releaseOrKeepForCall(T, element, isolate, handle);
    }
}

/// Convert V8 Object to WebIDL record<K,V>
///
/// Iterates over object properties and creates key-value pairs.
/// Caller must call record.deinit() when done.
pub fn fromV8Record(
    comptime K: type,
    comptime V: type,
    allocator: std.mem.Allocator,
    isolate: *v8.Isolate,
    context: *v8.Context,
    object: *v8.Object,
) ConversionError!runtime.record(K, V) {
    // Get own property names (excludes inherited properties)
    const names = v8.v8_Object_GetOwnPropertyNames(context, object) orelse {
        // If property enumeration fails, return empty record
        return runtime.record(K, V).init(allocator);
    };
    defer v8.v8_Array_Dispose(names);

    const length = v8.v8_Array_Length(names);
    var rec = try runtime.record(K, V).init(allocator);
    errdefer rec.deinit();

    for (0..length) |i| {
        // Get property name as V8 value
        const key_value = v8.v8_Array_Get(names, context, @intCast(i)) orelse continue;
        defer v8.v8_Value_Dispose(key_value);

        // Convert key from V8 to K type
        const key = try fromV8Value(K, allocator, isolate, context, key_value);
        errdefer if (K == runtime.DOMString or K == runtime.USVString or K == runtime.ByteString) {
            // Free string keys on error
            if (@TypeOf(key) == runtime.DOMString) key.deinit();
        };

        // Get property value from object
        const val_v8 = v8.v8_Object_Get(object, context, key_value) orelse {
            // Property disappeared between enumeration and access - skip it
            continue;
        };
        defer v8.v8_Value_Dispose(val_v8);

        // Convert value from V8 to V type
        const value = try fromV8Value(V, allocator, isolate, context, val_v8);
        errdefer if (V == runtime.DOMString or V == runtime.USVString or V == runtime.ByteString) {
            // Free string values on error
            if (@TypeOf(value) == runtime.DOMString) value.deinit();
        };

        // Add key-value pair to record
        try rec.put(key, value);
    }

    return rec;
}

/// Where the binding's conversions run, for the iteration steps the protocol
/// shares (`protocol_conversions.createSequence`): the caller's isolate and
/// context, nothing entered here.
const ConversionSite = struct {
    isolate: *v8.Isolate,
    ctx: *v8.Context,

    pub fn context(self: ConversionSite) *v8.Context {
        return self.ctx;
    }
};

/// A protocol error from the iteration steps as a conversion's: what script
/// threw stays pending, "throw a TypeError" is TypeError, and anything else
/// (the engine failing with nothing thrown) is a TypeError for the binding to
/// throw.
fn conversionErrorOf(err: anyerror) ConversionError {
    return switch (err) {
        error.ExceptionPending => ConversionError.ExceptionPending,
        error.OutOfMemory => ConversionError.OutOfMemory,
        else => ConversionError.TypeError,
    };
}

/// ToString(V)'s code units as WTF-8 (an unpaired surrogate keeps its
/// three-byte form): what V8's WriteUtf8 writes. OWNED; "" is the static
/// empty slice. A Symbol is ToString's TypeError; what a toString() throws
/// is left pending.
fn toStringBytes(allocator: std.mem.Allocator, isolate: *v8.Isolate, context: *v8.Context, value: *v8.Value) ConversionError![]u8 {
    _ = isolate;
    if (v8.v8_Value_IsSymbol(value)) return ConversionError.TypeError;
    const string = v8.v8_Value_ToString(value, context) orelse return ConversionError.ExceptionPending;
    defer v8.v8_String_Dispose(string);
    const length = v8.v8_String_Utf8Length(string);
    if (length < 0) return ConversionError.StringError;
    if (length == 0) return @constCast(&[_]u8{});
    const buffer = try allocator.alloc(u8, @intCast(length));
    errdefer allocator.free(buffer);
    if (v8.v8_String_WriteUtf8(string, buffer.ptr, @intCast(length)) != length) return ConversionError.StringError;
    return buffer;
}

/// Whether every code unit WTF-8 `bytes` encodes is at most 0xFF: no byte is
/// a lead byte of a longer form. U+0080..U+00FF are C2 or C3 and one
/// continuation byte; U+0100 and above, a surrogate included, start at C4.
pub fn codeUnitsFitInByte(bytes: []const u8) bool {
    for (bytes) |byte| {
        if (byte >= 0xC4) return false;
    }
    return true;
}

/// WebIDL 3.2.11, converting V to ByteString:
///
/// 1. Let x be ? ToString(V).
/// 2. If the value of any element of x is greater than 255, then throw a
///    TypeError.
/// 3. Return an IDL ByteString value whose length is the length of x, and
///    where the value of each element is the value of the corresponding
///    element of x.
///
/// Step 3's code units are held as raw bytes, one byte each. OWNED, as the
/// ordinary string conversion's result is (`interface.freeConvertedArg`).
pub fn fromV8ByteString(allocator: std.mem.Allocator, isolate: *v8.Isolate, context: *v8.Context, value: *v8.Value) ConversionError![]const u8 {
    // 1.
    var x: []const u8 = try toStringBytes(allocator, isolate, context, value);
    errdefer if (x.len > 0) allocator.free(x);
    // 2-3.
    try encodeByteStringOwned([]const u8, allocator, &x);
    return x;
}

/// ECMAScript GetMethod(V, %Symbol.iterator%) for an Object V: the method
/// (OWNED), or null when it is undefined or null. Not callable is a
/// TypeError; a getter's throw is left pending.
fn iteratorMethodOf(isolate: *v8.Isolate, context: *v8.Context, object: *v8.Value) ConversionError!?*v8.Value {
    const at: ConversionSite = .{ .isolate = isolate, .ctx = context };
    return protocol_support.getSymbolMethod(at, object, .iterator) catch |err| conversionErrorOf(err);
}

/// WebIDL 3.2.21.1 "create a sequence from an iterable" - `object` and its
/// @@iterator `method` (BORROWED) - each item converted by `convertItem`, in
/// turn: the item's conversion runs before the next IteratorStepValue, so
/// what it observes interleaves with the iterator as the spec says.
///
/// Each item's handle is released by the rule fromV8Sequence applies to an
/// element (`releaseElementHandle`). On failure the items converted so far
/// are freed (`interface.freeConvertedArg`), and the iterator is not closed:
/// the spec's conversion does not close it. The result is allocated at its
/// exact length, as `interface.freeConvertedArg` frees a sequence.
fn sequenceFromIterable(
    comptime T: type,
    allocator: std.mem.Allocator,
    isolate: *v8.Isolate,
    context: *v8.Context,
    object: *v8.Value,
    method: *v8.Value,
    comptime convertItem: fn (std.mem.Allocator, *v8.Isolate, *v8.Context, *v8.Value) ConversionError!T,
) ConversionError![]T {
    var items: std.ArrayListUnmanaged(T) = .empty;
    errdefer {
        for (items.items) |item| interface_mod.freeSequenceElement(T, allocator, item);
        items.deinit(allocator);
    }
    var failure: ?ConversionError = null;

    const Collect = struct {
        items: *std.ArrayListUnmanaged(T),
        failure: *?ConversionError,
        allocator: std.mem.Allocator,
        isolate: *v8.Isolate,
        context: *v8.Context,

        fn item(self: @This(), next: *v8.Value) protocol_engine.Error!void {
            // 3. Initialize S_i to the result of converting next to an IDL
            //    value of type T.
            const converted = convertItem(self.allocator, self.isolate, self.context, next) catch |err| {
                if (comptime interface_mod.argHandleIsCopied(T) or interface_mod.argumentHandleIsKeptInValue(T)) v8.v8_Value_Dispose(next);
                self.failure.* = err;
                return error.OperationFailed;
            };
            releaseElementHandle(T, converted, self.isolate, next) catch {
                interface_mod.freeSequenceElement(T, self.allocator, converted);
                self.failure.* = ConversionError.OutOfMemory;
                return error.OutOfMemory;
            };
            self.items.append(self.allocator, converted) catch {
                interface_mod.freeSequenceElement(T, self.allocator, converted);
                self.failure.* = ConversionError.OutOfMemory;
                return error.OutOfMemory;
            };
        }
    };

    const at: ConversionSite = .{ .isolate = isolate, .ctx = context };
    protocol_conversions.createSequence(at, object, method, allocator, Collect{
        .items = &items,
        .failure = &failure,
        .allocator = allocator,
        .isolate = isolate,
        .context = context,
    }, Collect.item) catch |err| return failure orelse conversionErrorOf(err);
    return items.toOwnedSlice(allocator);
}

/// `fromV8ValueAs` as a conversion `sequenceFromIterable` can call per item.
fn ItemConversion(comptime T: type, comptime Interface: ?type) type {
    return struct {
        fn convert(allocator: std.mem.Allocator, isolate: *v8.Isolate, context: *v8.Context, value: *v8.Value) ConversionError!T {
            return fromV8ValueAs(T, Interface, allocator, isolate, context, value);
        }
    };
}

/// WebIDL 3.2.21 step 4 for a sequence type `S` (a slice): "create a
/// sequence from V and method", `method` V's @@iterator (BORROWED). An Array
/// is read index by index (`fromV8Sequence`), as before: what its own
/// iterator yields, unless script replaced Array.prototype[@@iterator]. Blink
/// takes the same fast path for anything IsArray()
/// (NativeValueTraits<IDLSequence<T>>::NativeValue,
/// bindings/core/v8/native_value_traits_impl.h, crbug.com/715122). Any other
/// iterable - a Map, a Set, a generator, a platform object's iterator - is
/// iterated.
///
/// `Interface` is the interface each element converts to, for a sequence of
/// an interface type (`fromV8ValueAs`); null for any other element type.
fn sequenceFromMethod(comptime S: type, comptime Interface: ?type, allocator: std.mem.Allocator, isolate: *v8.Isolate, context: *v8.Context, value: *v8.Value, method: *v8.Value) ConversionError!S {
    const Elem = @typeInfo(S).pointer.child;
    if (v8.v8_Value_IsArray(value)) return fromV8Sequence(Elem, Interface, allocator, isolate, context, @ptrCast(value));
    return sequenceFromIterable(Elem, allocator, isolate, context, value, method, ItemConversion(Elem, Interface).convert);
}

/// WebIDL 3.2.21, converting V to sequence<ByteString> - HeadersInit's
/// inner sequence: an Object (1) whose @@iterator (2) is not undefined (3),
/// created from it (4). OWNED.
fn byteStringSequenceFrom(allocator: std.mem.Allocator, isolate: *v8.Isolate, context: *v8.Context, value: *v8.Value) ConversionError![]const runtime.ByteString {
    // 1. If V is not an Object, throw a TypeError.
    if (!v8.v8_Value_IsObject(value)) return ConversionError.TypeError;
    // 2. Let method be ? GetMethod(V, %Symbol.iterator%).
    // 3. If method is undefined, throw a TypeError.
    const method = (try iteratorMethodOf(isolate, context, value)) orelse return ConversionError.TypeError;
    defer v8.v8_Value_Dispose(method);
    // 4. Return the result of creating a sequence from V and method.
    return sequenceFromIterable(runtime.ByteString, allocator, isolate, context, value, method, fromV8ByteString);
}

/// The record arm's entry type, as codegen emits HeadersInit.
const HeadersRecordEntry = std.meta.Elem(@FieldType(typedefs.HeadersInit, "byte_string_byte_string_record"));

/// WebIDL 3.2.23, converting the Object O to record<ByteString, ByteString>
/// - HeadersInit's record arm. Every key and value is converted as it is
/// reached, so a key that is no ByteString throws before its Get, and a
/// value that is none before the next key's [[GetOwnProperty]]
/// (fetch/api/headers/headers-record.any.js). OWNED: an exact-length slice
/// of entries whose strings are the conversion's.
fn byteStringRecordFrom(allocator: std.mem.Allocator, isolate: *v8.Isolate, context: *v8.Context, object: *v8.Value) ConversionError![]const HeadersRecordEntry {
    // 1. If O is not an Object, throw a TypeError (the union took only an
    //    Object here).
    // 2. Let result be a new empty instance of record<ByteString, ByteString>.
    var result: std.ArrayListUnmanaged(HeadersRecordEntry) = .empty;
    errdefer {
        for (result.items) |entry| interface_mod.freeConvertedArg(HeadersRecordEntry, allocator, entry);
        result.deinit(allocator);
    }

    // 3. Let keys be ? O.[[OwnPropertyKeys]]().
    var threw = false;
    const own_keys = v8.v8_Object_OwnPropertyKeysCatching(context, object, &threw);
    if (threw) return rethrowCaught(isolate, own_keys);
    const keys: *v8.Array = @ptrCast(own_keys orelse return ConversionError.TypeError);
    defer v8.v8_Global_Dispose(@ptrCast(keys));

    // 4. For each key of keys:
    const count = v8.v8_Array_Length(keys);
    var i: u32 = 0;
    while (i < count) : (i += 1) {
        const key = v8.v8_Array_Get(context, keys, i) orelse return ConversionError.TypeError;
        defer v8.v8_Value_Dispose(key);
        // 1. Let desc be ? O.[[GetOwnProperty]](key).
        var enumerable = false;
        const thrown = v8.v8_Object_IsOwnEnumerableCatching(context, object, key, &enumerable, &threw);
        if (threw) return rethrowCaught(isolate, thrown);
        // 2. If desc is not undefined and desc.[[Enumerable]] is true:
        if (!enumerable) continue;
        //    1. Let typedKey be key converted to an IDL value of type K - a
        //       Symbol is ToString's TypeError.
        const typed_key = try fromV8ByteString(allocator, isolate, context, key);
        errdefer interface_mod.freeConvertedArg(runtime.ByteString, allocator, typed_key);
        //    2. Let value be ? Get(O, key).
        const item = v8.v8_Object_GetByKeyCatching(context, object, key, &threw);
        if (threw) return rethrowCaught(isolate, item);
        const item_value = item orelse return ConversionError.TypeError;
        defer v8.v8_Value_Dispose(item_value);
        //    3. Let typedValue be value converted to an IDL value of type V.
        const typed_value = try fromV8ByteString(allocator, isolate, context, item_value);
        errdefer interface_mod.freeConvertedArg(runtime.ByteString, allocator, typed_value);
        //    4. Set result[typedKey] to typedValue. Two keys of O never give
        //       one ByteString: a ByteString is the key's own code units.
        try result.append(allocator, .{ .key = typed_key, .value = typed_value });
    }
    // 5. Return result.
    return result.toOwnedSlice(allocator);
}

/// WebIDL 3.2.23, converting the Object O to record<K, V> - a record as codegen
/// types one, `[]const Entry` with `Entry = struct { key: K, value: V }`
/// (marked `webidl_record_entry`): a dictionary member, an argument. Each key
/// and value is converted as it is reached, as byteStringRecordFrom's are.
/// OWNED: an exact-length slice of entries freed with the value
/// (interface.freeConvertedArg walks a record entry as a dictionary). A value
/// kept as its Get handle (an `any` or `object` V) is that handle, released
/// with it. `Interface` is the interface a value of interface type converts
/// to - codegen's table for the record's position names it (MLNamedOperands'
/// MLOperand), as it names a sequence's elements'.
fn recordFrom(comptime Entry: type, comptime Interface: ?type, allocator: std.mem.Allocator, isolate: *v8.Isolate, context: *v8.Context, object: *v8.Value) ConversionError![]const Entry {
    const K = @FieldType(Entry, "key");
    const V = @FieldType(Entry, "value");
    // 1. If O is not an Object, throw a TypeError (the caller checked).
    // 2. Let result be a new empty instance of record<K, V>.
    var result: std.ArrayListUnmanaged(Entry) = .empty;
    errdefer {
        for (result.items) |entry| interface_mod.freeArgument(Entry, allocator, entry);
        result.deinit(allocator);
    }

    // 3. Let keys be ? O.[[OwnPropertyKeys]]().
    var threw = false;
    const own_keys = v8.v8_Object_OwnPropertyKeysCatching(context, object, &threw);
    if (threw) return rethrowCaught(isolate, own_keys);
    const keys: *v8.Array = @ptrCast(own_keys orelse return ConversionError.TypeError);
    defer v8.v8_Global_Dispose(@ptrCast(keys));

    // 4. For each key of keys:
    const count = v8.v8_Array_Length(keys);
    var i: u32 = 0;
    while (i < count) : (i += 1) {
        const key = v8.v8_Array_Get(context, keys, i) orelse return ConversionError.TypeError;
        defer v8.v8_Value_Dispose(key);
        // 1. Let desc be ? O.[[GetOwnProperty]](key).
        var enumerable = false;
        const thrown = v8.v8_Object_IsOwnEnumerableCatching(context, object, key, &enumerable, &threw);
        if (threw) return rethrowCaught(isolate, thrown);
        // 2. If desc is not undefined and desc.[[Enumerable]] is true:
        if (!enumerable) continue;
        //    1. Let typedKey be key converted to an IDL value of type K - a
        //       Symbol is the string conversion's TypeError.
        const typed_key = try fromV8Value(K, allocator, isolate, context, key);
        errdefer interface_mod.freeConvertedArg(K, allocator, typed_key);
        //    2. Let value be ? Get(O, key).
        const item = v8.v8_Object_GetByKeyCatching(context, object, key, &threw);
        if (threw) return rethrowCaught(isolate, item);
        const item_value = item orelse return ConversionError.TypeError;
        //    3. Let typedValue be value converted to an IDL value of type V.
        //       A copying conversion leaves Get's handle to go now - unless
        //       the value is a platform object, whose handle the call keeps
        //       (`releaseOrKeepForCall`); one that keeps it (an `any`) holds
        //       it until the entry is freed.
        const typed_value: V = converted: {
            if (comptime interface_mod.argHandleIsCopied(V)) {
                const copied = fromV8ValueAs(V, Interface, allocator, isolate, context, item_value) catch |err| {
                    v8.v8_Value_Dispose(item_value);
                    return err;
                };
                releaseOrKeepForCall(V, copied, isolate, item_value) catch |err| {
                    interface_mod.freeArgument(V, allocator, copied);
                    return err;
                };
                break :converted copied;
            }
            const converted_value = fromV8ValueAs(V, Interface, allocator, isolate, context, item_value) catch |err| {
                v8.v8_Value_Dispose(item_value);
                return err;
            };
            if (interface_mod.conversionLeavesInputHandle(V, converted_value, item_value)) {
                releaseOrKeepForCall(V, converted_value, isolate, item_value) catch |err| {
                    interface_mod.freeArgument(V, allocator, converted_value);
                    return err;
                };
            }
            break :converted converted_value;
        };
        //    4. Set result[typedKey] to typedValue. Two keys give one typedKey
        //       only through a USVString's lone surrogates (each becomes
        //       U+FFFD): the later value replaces the earlier, in its place.
        if (comptime K == []const u8) {
            if (for (result.items) |*entry| {
                if (std.mem.eql(u8, entry.key, typed_key)) break entry;
            } else null) |existing| {
                interface_mod.freeConvertedArg(K, allocator, typed_key);
                interface_mod.freeArgument(V, allocator, existing.value);
                existing.value = typed_value;
                continue;
            }
        }
        try result.append(allocator, .{ .key = typed_key, .value = typed_value });
    }
    // 5. Return result.
    return result.toOwnedSlice(allocator);
}

/// Make pending a value a Catching call caught (OWNED, taken); a null one -
/// a terminating isolate - leaves nothing to throw.
fn rethrowCaught(isolate: *v8.Isolate, thrown: ?*v8.Value) ConversionError {
    if (thrown) |value| {
        defer v8.v8_Value_Dispose(value);
        v8.v8_Isolate_ThrowException(isolate, value);
    }
    return ConversionError.ExceptionPending;
}

/// WebIDL 3.2.25, converting V to HeadersInit = (sequence<sequence<ByteString>>
/// or record<ByteString, ByteString>). Neither member is nullable,
/// undefined, a dictionary, an interface, a buffer source, a callback or
/// `object`, so steps 1-10 take nothing, and the union has no string,
/// numeric or boolean member for a primitive (steps 12-18):
///
/// - Step 11.2: an Object whose @@iterator is not undefined is the sequence
///   member, created from that method - an Array, a Map, a generator, and a
///   Headers object (its pair iterator yields [name, value] arrays).
/// - Step 11.5: any other Object is the record member.
/// - Step 19: anything else - null, a string, a number - is a TypeError.
///
/// (This tested IsArray instead of @@iterator, so `new Headers(headers)`,
/// `new Request(url, {headers})` and `fetch(url, {headers})` given a Headers
/// object read it as a record of its own enumerable properties - none - and
/// dropped every header; and it read every string as UTF-8 text, with no
/// TypeError for a code unit above 0xFF.)
///
/// Ownership: both arms are exact-length slices of strings this conversion
/// allocated, freed with the argument (`interface.freeConvertedArg`).
fn convertHeadersInit(
    allocator: std.mem.Allocator,
    isolate: *v8.Isolate,
    context: *v8.Context,
    value: *v8.Value,
) ConversionError!typedefs.HeadersInit {
    // Steps 11 and 19: only an Object can be either member.
    if (!v8.v8_Value_IsObject(value)) return ConversionError.TypeError;
    // 11.2. If types includes a sequence type, then
    //    1. Let method be ? GetMethod(V, %Symbol.iterator%).
    //    2. If method is not undefined, return the result of creating a
    //       sequence of that type from V and method.
    if (try iteratorMethodOf(isolate, context, value)) |method| {
        defer v8.v8_Value_Dispose(method);
        return .{ .sequence_byte_string_sequence = try sequenceFromIterable([]const runtime.ByteString, allocator, isolate, context, value, method, byteStringSequenceFrom) };
    }
    // 11.5. If types includes a record type, then return the result of
    //       converting V to that record type.
    return .{ .byte_string_byte_string_record = try byteStringRecordFrom(allocator, isolate, context, value) };
}

const buffer_sources = @import("webidl").buffer_sources;

/// WebIDL 3.2.25 for AllowSharedBufferSource = (ArrayBuffer or
/// SharedArrayBuffer or [AllowShared] ArrayBufferView) - TextDecoder.decode's
/// input among others - whose flattened member types are ArrayBuffer,
/// SharedArrayBuffer, DataView and the typed arrays:
///
/// - Step 6: an ArrayBuffer (3.2.26 "the result of converting V to
///   ArrayBuffer": a reference to the same object).
/// - Step 7: a SharedArrayBuffer (likewise, to SharedArrayBuffer).
/// - Steps 8-9: a DataView or a typed array, over either kind of buffer
///   ([AllowShared]) - `ArrayBufferView.fromEngine`, as
///   `convertArrayBufferView` makes one, without its step 3.
/// - Step 20: anything else is a TypeError.
///
/// The IDL value is a REFERENCE (`value` itself, BORROWED: see
/// `convertArrayBufferView`), never a slice into the backing store. This was
/// a `.byte_slice` over the store, read here: a later argument's conversion
/// can run script that transfers the buffer and frees that store, and the
/// impl read it afterwards - TextDecoder.decode(input, options), whose
/// options' `stream` getter transfers the input's buffer
/// (encoding/textdecoder-arguments.any.js), read 10,000 freed bytes. The impl
/// copies at its spec's step through
/// `engine.getCopyOfAllowSharedBufferSourceBytes` (a detached buffer reads
/// as empty), after every argument has converted. Blink's bindings hand the
/// impl a DOMArrayBuffer/DOMArrayBufferView the same way, read at use.
///
/// `.array_buffer` and `.shared_array_buffer` point at a struct allocated
/// here (`js` the buffer, no bytes), freed with the argument
/// (`interface.freeConvertedArg`), which also releases the handle.
///
/// null and undefined throw TypeError per WebIDL 3.2.25/3.2.26 (omitted
/// optional arguments are handled by `webidl.Opt` before reaching here, and
/// nullable types by the optional branch).
fn convertAllowSharedBufferSource(
    allocator: std.mem.Allocator,
    value: *v8.Value,
) ConversionError!typedefs.AllowSharedBufferSource {
    // Steps 8-9: a view over either kind of buffer - first, as the common
    // case (TextDecoder.decode's input), one FFI call.
    var info: v8.ViewInfo = undefined;
    if (v8.v8_ArrayBufferView_Describe(value, &info)) {
        // 3.2.26 ArrayBufferView step 4: not [AllowResizable] (only the
        // WebAssembly namespace's arguments are, and V8 converts those).
        if (info.buffer_resizable) return ConversionError.TypeError;
        const view = typedefs.ArrayBufferView.fromEngine(@intCast(@backingInt(info.kind)), info.byte_offset, info.length, @ptrCast(value)) orelse
            return ConversionError.TypeError;
        return .{ .array_buffer_view = view };
    }
    // Step 6 (V8's IsArrayBuffer is false for a SharedArrayBuffer).
    if (v8.v8_Value_IsArrayBuffer(value)) {
        // 3.2.26 ArrayBuffer step 3: a resizable one, with no [AllowResizable].
        if (v8.v8_Value_IsResizableBuffer(value)) return ConversionError.TypeError;
        const buffer = try allocator.create(buffer_sources.ArrayBuffer);
        buffer.* = .{ .data = &[_]u8{}, .detached = false, .js = @ptrCast(value) };
        return .{ .array_buffer = buffer };
    }
    // Step 7.
    if (v8.v8_Value_IsSharedArrayBuffer(value)) {
        // 3.2.26 SharedArrayBuffer step 3: a growable one, likewise.
        if (v8.v8_Value_IsResizableBuffer(value)) return ConversionError.TypeError;
        const buffer = try allocator.create(buffer_sources.SharedArrayBuffer);
        buffer.* = .{ .data = &[_]u8{}, .allocator = allocator, .js = @ptrCast(value) };
        return .{ .shared_array_buffer = buffer };
    }
    // Step 20.
    return ConversionError.TypeError;
}

/// WebIDL 3.2.26, converting V to an ArrayBufferView - (Int8Array or ... or
/// Float64Array or DataView), not [AllowShared] nor [AllowResizable]:
///
/// 1-2. V must be an Object with a [[TypedArrayName]] or [[DataView]] internal
///      slot: anything else is a TypeError.
/// 3.   IsSharedArrayBuffer(V.[[ViewedArrayBuffer]]) is a TypeError.
/// 4.   IsFixedLengthArrayBuffer(V.[[ViewedArrayBuffer]]) false - a view over
///      a resizable ArrayBuffer - is a TypeError: no Crane-bound IDL type
///      carries [AllowResizable] (webidl/ecmascript-binding/allow-resizable.html:
///      Chrome 157, Firefox 160 and Safari 27.2 reject a view over a resizable
///      buffer passed to Response).
/// 5.   "Return the IDL value of type T that is a reference to the same
///      object as V."
///
/// The reference is `value` ITSELF - the handle converted from, no clone. For
/// an argument that is the binding's `info.get(i)` Global, BORROWED for the
/// call and released by the binding once the call returns
/// (`interface.freeConvertedArg`); a dictionary member's or a sequence
/// element's is the Get handle the conversion made for it, released the same
/// way with the dictionary or sequence. Nothing about the object is read but
/// its kind, offset and length: no context, no script.
fn convertArrayBufferView(value: *v8.Value) ConversionError!typedefs.ArrayBufferView {
    var info: v8.ViewInfo = undefined;
    // Steps 1-2: a typed array or a DataView (Describe answers false for
    // anything else).
    if (!v8.v8_ArrayBufferView_Describe(value, &info)) return ConversionError.TypeError;
    // Step 3: not [AllowShared].
    if (info.buffer_shared) return ConversionError.TypeError;
    // Step 4: not [AllowResizable].
    if (info.buffer_resizable) return ConversionError.TypeError;
    // Step 5.
    return typedefs.ArrayBufferView.fromEngine(@intCast(@backingInt(info.kind)), info.byte_offset, info.length, @ptrCast(value)) orelse
        ConversionError.TypeError;
}

/// WebIDL 3.2.25 for BufferSource = (ArrayBufferView or ArrayBuffer), whose
/// flattened member types are ArrayBuffer, DataView and the typed arrays:
///
/// - Step 6: V has an [[ArrayBufferData]] slot and IsSharedArrayBuffer(V) is
///   false - "the result of converting V to ArrayBuffer" (3.2.26: steps 1-2
///   checked here, step 3 a resizable buffer is a TypeError (no
///   [AllowResizable]); step 4 a reference to the same object).
/// - Steps 8-9: a DataView or a typed array - `convertArrayBufferView`.
/// - Step 7: a SharedArrayBuffer matches no member type, and like every other
///   value (step 20) is a TypeError.
///
/// The IDL value is a REFERENCE (`value` itself, BORROWED: see
/// `convertArrayBufferView`), never a copy and never a slice into the backing
/// store. WebCrypto's encrypt, sign and digest normalize the algorithm -
/// running script getters - BEFORE they "get a copy of the bytes held by"
/// the data (41 WPT sites alter or transfer the buffer in such a getter), so a
/// copy taken here would read the bytes too early, and a slice could be freed
/// by the transfer. The impl copies at its spec's step through
/// `engine.getCopyOfBufferSourceBytes` (a detached buffer reads as empty).
///
/// `.array_buffer` points at an ArrayBuffer struct allocated here (`js` the
/// buffer, no bytes), freed with the argument (`interface.freeConvertedArg`).
fn convertBufferSource(allocator: std.mem.Allocator, value: *v8.Value) ConversionError!typedefs.BufferSource {
    // Step 6 (V8's IsArrayBuffer is false for a SharedArrayBuffer).
    if (v8.v8_Value_IsArrayBuffer(value)) {
        // 3.2.26 ArrayBuffer step 3: not [AllowResizable].
        if (v8.v8_Value_IsResizableBuffer(value)) return ConversionError.TypeError;
        const buffer = try allocator.create(buffer_sources.ArrayBuffer);
        buffer.* = .{ .data = &[_]u8{}, .detached = false, .js = @ptrCast(value) };
        return .{ .array_buffer = buffer };
    }
    // Steps 8-9.
    if (v8.v8_Value_IsArrayBufferView(value)) return .{ .array_buffer_view = try convertArrayBufferView(value) };
    // Steps 7 and 20.
    return ConversionError.TypeError;
}

/// WebIDL §3.2.24, converting to BodyInit - flattened, (ReadableStream or
/// Blob or BufferSource or FormData or URLSearchParams or USVString).
///
/// Step 4: a platform object goes to the member interface it implements
/// (File implements Blob). Steps 6-9: an ArrayBuffer, DataView or typed
/// array goes to BufferSource. Anything else - a plain object, a URL, a
/// platform object of another interface - is a USVString, by ToString.
///
/// Ownership, which the argument-cleanup rules in interface.zig depend on
/// (`freeBodyInitArg`): the interface arms are the Instances the wrappers
/// hold, owned by nobody here; the USVString arm is an owned buffer, or a
/// literal "" never freed; the BufferSource arm is always `.array_buffer`,
/// an ArrayBuffer struct AND its bytes, both allocated here - a copy of the
/// bytes the value held, which is what Fetch's "extract a body" takes
/// (BufferSource: "a copy of the bytes held by object"). Copying at
/// conversion rather than holding a view means a getter in a later argument
/// that detaches or resizes the buffer cannot leave the impl reading freed
/// memory.
fn convertBodyInit(
    allocator: std.mem.Allocator,
    context: *v8.Context,
    value: *v8.Value,
) ConversionError!typedefs.BodyInit {
    // Step 4: a platform object implementing a member interface.
    if (platformObjectOf(value)) |instance| {
        if (bodyInitArmOf(instance)) |arm| return arm;
    }

    // Steps 6-9: ArrayBuffer, and the ArrayBufferViews (DataView and the
    // typed arrays). Not [AllowShared]: a SharedArrayBuffer is no
    // BufferSource, and a view over one is a TypeError.
    if (v8.v8_Value_IsArrayBuffer(value)) {
        // 3.2.26 ArrayBuffer step 3: BodyInit's BufferSource has no
        // [AllowResizable] - a resizable buffer is a TypeError.
        if (v8.v8_Value_IsResizableBuffer(value)) return ConversionError.TypeError;
        var data: ?*anyopaque = null;
        var len: usize = 0;
        const bytes: []const u8 = if (v8.v8_ArrayBuffer_Bytes(value, &data, &len) and len > 0 and data != null)
            @as([*]const u8, @ptrCast(data.?))[0..len]
        else
            &.{};
        return bodyInitCopy(allocator, bytes);
    }
    if (v8.v8_Value_IsArrayBufferView(value)) {
        var info: v8.ViewInfo = undefined;
        if (!v8.v8_ArrayBufferView_Describe(value, &info)) return ConversionError.TypeError;
        if (info.buffer_shared) return ConversionError.TypeError;
        // 3.2.26 ArrayBufferView step 4: a view over a resizable buffer
        // (webidl/ecmascript-binding/allow-resizable.html: new Response(new
        // Uint8Array(rab)) throws in Chrome 157, Firefox 160 and Safari 27.2).
        if (info.buffer_resizable) return ConversionError.TypeError;
        if (info.buffer_detached or info.byte_length == 0) return bodyInitCopy(allocator, &.{});
        const buffer = v8.v8_ArrayBufferView_Buffer(value) orelse return ConversionError.TypeError;
        defer v8.v8_Global_Dispose(buffer);
        var data: ?*anyopaque = null;
        var len: usize = 0;
        if (!v8.v8_ArrayBuffer_Bytes(buffer, &data, &len) or data == null) return bodyInitCopy(allocator, &.{});
        if (info.byte_offset + info.byte_length > len) return ConversionError.TypeError;
        const all: [*]const u8 = @ptrCast(data.?);
        return bodyInitCopy(allocator, all[info.byte_offset..][0..info.byte_length]);
    }

    // Step 6 for a SharedArrayBuffer: converting it to ArrayBuffer (no
    // [AllowShared]) is a TypeError (3.2.26 step 2) - not a string for step
    // 15 to make "[object SharedArrayBuffer]" of.
    if (v8.v8_Value_IsSharedArrayBuffer(value)) return ConversionError.TypeError;

    // Step 15: USVString - ToString, so null is "null" and a URL its href.
    const string = v8.v8_Value_ToString(value, context) orelse return ConversionError.ExceptionPending;
    defer v8.v8_String_Dispose(string);
    const length = v8.v8_String_Utf8Length(string);
    if (length < 0) return ConversionError.StringError;
    if (length == 0) {
        return .{ .xmlhttp_request_body_init = .{ .usvstring = "" } };
    }
    const buffer = try allocator.alloc(u8, @intCast(length));
    errdefer allocator.free(buffer);
    const written = v8.v8_String_WriteUtf8(string, buffer.ptr, @intCast(length));
    if (written != length) return ConversionError.StringError;
    return .{ .xmlhttp_request_body_init = .{ .usvstring = buffer } };
}

/// The BodyInit arm a platform object goes to: the member interface it
/// implements. Null for any other interface.
fn bodyInitArmOf(instance: *runtime.Instance) ?typedefs.BodyInit {
    const interfaces = @import("interfaces");
    if (instance.stateAs(interfaces.ReadableStream.State) != null) return .{ .readable_stream = instance };
    if (instance.stateAs(interfaces.Blob.State) != null) return .{ .xmlhttp_request_body_init = .{ .blob = instance } };
    if (instance.stateAs(interfaces.FormData.State) != null) return .{ .xmlhttp_request_body_init = .{ .form_data = instance } };
    if (instance.stateAs(interfaces.URLSearchParams.State) != null) return .{ .xmlhttp_request_body_init = .{ .urlsearch_params = instance } };
    return null;
}

/// BodyInit's BufferSource arm over a copy of `bytes`: an ArrayBuffer struct
/// and its data, both owned by the argument (see `convertBodyInit`).
fn bodyInitCopy(allocator: std.mem.Allocator, bytes: []const u8) ConversionError!typedefs.BodyInit {
    const copy = try allocator.create(buffer_sources.ArrayBuffer);
    errdefer allocator.destroy(copy);
    copy.* = try buffer_sources.ArrayBuffer.init(allocator, bytes.len);
    @memcpy(copy.data, bytes);
    return .{ .xmlhttp_request_body_init = .{ .buffer_source = .{ .array_buffer = copy } } };
}

// =============================================================================
// Interface types (WebIDL 3.2.15)
// =============================================================================

/// The generated interface `name` names - an interface type's name as
/// codegen's tables give it (`interface_arguments`,
/// `constructor_interface_arguments`, `interface_members`), a typedef already
/// resolved to its interface. Codegen names only interfaces it generates, so
/// any other name is a compile error.
pub fn interfaceNamed(comptime name: []const u8) type {
    comptime {
        const interfaces = @import("interfaces");
        if (!@hasDecl(interfaces, name)) @compileError("codegen named '" ++ name ++ "' as an interface type, and no generated interface has that name");
        const I = @field(interfaces, name);
        if (@TypeOf(I) != type or !@hasDecl(I, "State")) @compileError("'" ++ name ++ "' is no generated interface with a State");
        return I;
    }
}

/// The platform object `value` is - the Instance its wrapper holds - or null
/// for any other value: a primitive, a function, an object no binding
/// wrapped. It says nothing about WHICH interface the object implements;
/// converting to an interface type is `convertToInterface`.
///
/// A wrapper reaches its Instance through its anchor (platform_anchor.zig:
/// v8::Object::Wrap, under a tag only the adapter's anchors carry), a realm's
/// global through internal field 0, which nothing else ever sets: every
/// `v8_Object_SetAlignedPointerInInternalField(_, 0, _)` in the adapter
/// stores an Instance or null.
// ============================================================================
// An argument read with no handle (perf3 phase 1b)
// ============================================================================

const ArgumentRead = @import("call_frame.zig").ArgumentRead;

/// Bytes a string argument is read into before it is copied: on the binding's
/// stack. A longer one is read straight into an allocation of its length.
pub const argument_buffer_len = 128;

/// Whether an argument (or a setter's value) of type `T` - with `Interface`
/// for an interface type - may convert from what
/// `v8_FunctionCallbackInfo_ReadArgument` reads, with no handle: a type whose
/// conversion copies out of its value (`interface.argHandleIsCopied`) and
/// whose WebIDL conversion runs no script for the values `fromArgumentRead`
/// takes. An allowlist; every other type converts as before.
pub fn argReadConverts(comptime T: type, comptime Interface: ?type) bool {
    return comptime blk: {
        const info = @typeInfo(T);
        if (info == .optional) break :blk argReadConverts(info.optional.child, Interface);
        if (info == .@"struct" and @hasDecl(T, "notPassed") and @hasDecl(T, "wasPassed") and @hasField(T, "value")) {
            break :blk argReadConverts(@FieldType(T, "value"), Interface);
        }
        if (T == bool) break :blk true;
        if (info == .int and info.int.bits <= 64) break :blk true;
        if (T == f32 or T == f64) break :blk true;
        if (T == runtime.DOMString or T == []const u8) break :blk true;
        if (info == .@"enum") break :blk true;
        if (T == *runtime.Instance) break :blk Interface != null;
        // The buffer source unions convert by their own rules, never a
        // String's (convertBufferSource and the rest).
        if (T == typedefs.BufferSource or T == typedefs.ArrayBufferView or T == typedefs.AllowSharedBufferSource) break :blk false;
        // A generated union, for a String value: its string arm
        // (unionStringArm).
        if (info == .@"union" and info.@"union".tag_type != null) {
            const arm = unionStringArm(T) orelse break :blk false;
            break :blk argReadConverts(@FieldType(T, arm), null);
        }
        break :blk false;
    };
}

/// The field of union `T` a String value converts to: WebIDL 3.2.25 step
/// 15, "If types includes a string type, then return the result of
/// converting V to that type" - a String reaches no earlier step. A string
/// type is DOMString, USVString or ByteString, or an enumeration (WebIDL 2.13
/// counts every enumeration among the string types); a valid union has at
/// most one, and a string arm is preferred to an enumeration one, as the
/// union conversion prefers it (`unionFromValue`). Only `T`'s own arms: a
/// string type inside a nested union takes the general conversion. Null when
/// `T` has neither.
fn unionStringArm(comptime T: type) ?[]const u8 {
    comptime {
        for (unionArmsOf(T)) |arm| {
            if (arm.kind == .string) return arm.field;
        }
        for (unionArmsOf(T)) |arm| {
            if (arm.kind == .enumeration) return arm.field;
        }
        return null;
    }
}

/// An argument of type `T` (`argReadConverts`) converted from `read` - what
/// `v8_FunctionCallbackInfo_ReadArgument` read of argument `index`, its
/// string bytes in `buffer` - when the value is one whose conversion runs no
/// script, with the result the general conversion gives:
///
/// - boolean: ToBoolean of anything (WebIDL 3.2.3; it runs no script);
/// - an integer or float type: a Number, a Boolean, null or undefined -
///   ToNumber of each is its number, 1/0, +0, NaN - then ConvertToInt by
///   `integer`'s branch (3.2.4), a float's value (3.2.5-3.2.9);
/// - DOMString, USVString, ByteString: a String - ToString(V) is V (3.2.10
///   step 2) - copied to an `.owned` DOMString or an allocated slice, the
///   ownership the general conversion gives; a USVString's lone surrogates
///   become U+FFFD (3.2.12), as there; a null under [LegacyNullToEmptyString]
///   (`null_to_empty`) is "";
/// - an enumeration: a String, then the value match (3.2.24);
/// - an interface type: "V implements I" or a TypeError (3.2.15), from the
///   wrapper's instance (`implements`), as `convertToInterface` decides;
/// - a nullable type: undefined and null are null (3.2.20); an optional
///   argument (`webidl.Opt`): undefined is not passed, as in `convertValueAs`.
///
/// Null when the value needs the general conversion (an object to
/// ToPrimitive, a string to ToNumber, a Symbol, a BigInt): the caller takes
/// the argument's handle and converts it as before, so the exceptions and the
/// order of script those raise are unchanged.
pub fn fromArgumentRead(
    comptime T: type,
    comptime Interface: ?type,
    comptime integer: IntegerConversion,
    comptime null_to_empty: bool,
    allocator: std.mem.Allocator,
    info: *const v8.FunctionCallbackInfo,
    index: c_int,
    read: *const ArgumentRead,
    buffer: []const u8,
) ConversionError!?T {
    const type_info = @typeInfo(T);
    // [LegacyNullToEmptyString]: null is "" before anything else, as the
    // binding's ArgView makes it (interface.nullToEmptyString).
    if (null_to_empty and read.kind == .null) {
        const S = comptime if (type_info == .optional) type_info.optional.child else T;
        if (comptime S == runtime.DOMString) return @as(T, runtime.DOMString.empty);
        if (comptime S == []const u8) return @as(T, &[_]u8{});
        // A non-string type under the attribute: the general conversion
        // converts the "" nullToEmptyString makes.
        return null;
    }
    if (comptime type_info == .optional) {
        if (read.kind == .undefined or read.kind == .null) return @as(T, null);
        const child = (try fromArgumentRead(type_info.optional.child, Interface, integer, false, allocator, info, index, read, buffer)) orelse return null;
        return @as(T, child);
    }
    if (comptime type_info == .@"struct") {
        // webidl.Opt (argReadConverts admitted nothing else).
        if (read.kind == .undefined) return T.notPassed();
        const inner = (try fromArgumentRead(@FieldType(T, "value"), Interface, integer, false, allocator, info, index, read, buffer)) orelse return null;
        return T.passed(inner);
    }
    if (comptime T == bool) return read.boolean;
    if (comptime type_info == .int or T == f32 or T == f64) {
        const number: f64 = switch (read.kind) {
            .number => read.number,
            .boolean => if (read.boolean) 1 else 0,
            .null => 0,
            .undefined => std.math.nan(f64),
            else => return null,
        };
        if (comptime type_info == .int) return try convertToIntAs(T, integer, number);
        return @as(T, @floatCast(number));
    }
    if (comptime T == runtime.DOMString or T == []const u8) {
        if (read.kind != .string) return null;
        const bytes = try argumentStringBytes(allocator, info, index, read, buffer);
        if (comptime T == runtime.DOMString) {
            if (bytes.len == 0) return runtime.DOMString.empty;
            return runtime.DOMString.initOwned(bytes);
        }
        if (bytes.len == 0) return &[_]u8{};
        // USVString (and ByteString, which shares the Zig type): lone
        // surrogates become U+FFFD.
        replaceLoneSurrogates(bytes);
        return bytes;
    }
    if (comptime type_info == .@"enum") {
        if (read.kind != .string or !read.fits) return null;
        return enumFromIdlValue(T, buffer[0..@intCast(read.length)]) orelse ConversionError.TypeError;
    }
    if (comptime type_info == .@"union") {
        // A String reaches the union's string step (3.2.24 step 14) - no
        // object, Boolean, Number or BigInt step applies to it - and converts
        // as that arm, as convertValueAs's dispatch converts it; any other
        // value goes through the general conversion and its earlier steps.
        if (read.kind != .string) return null;
        const arm = comptime unionStringArm(T).?;
        const converted = (try fromArgumentRead(@FieldType(T, arm), null, .modulo, false, allocator, info, index, read, buffer)) orelse return null;
        return @unionInit(T, arm, converted);
    }
    if (comptime T == *runtime.Instance) {
        const I = comptime Interface.?;
        if (read.kind != .object) return ConversionError.TypeError;
        const raw = read.instance orelse return ConversionError.TypeError;
        if (isPoisonedInstance(@intFromPtr(raw))) return ConversionError.TypeError;
        const instance: *runtime.Instance = @ptrCast(@alignCast(raw));
        if (!implements(instance, I)) return ConversionError.TypeError;
        return instance;
    }
    @compileError("fromArgumentRead: not an argReadConverts type: " ++ @typeName(T));
}

/// Whether an operation argument of type `T` - a DOMString, a nullable or
/// optional one, or a union whose String arm is a DOMString - may BORROW its
/// string from the binding's frame (`borrowedArgument`). The binding frees
/// every owned argument when the operation returns
/// (interface.freeConvertedArg), so no impl keeps an argument's bytes past
/// the call: one that keeps the string copies it, which
/// tests/html/qperf1_binding_string_args_test.zig holds every storing
/// operation it calls to. A USVString or ByteString (`[]const u8`) is not
/// borrowed: its lone surrogates are rewritten in place and the binding
/// frees its slice.
pub fn argReadBorrows(comptime T: type) bool {
    return comptime blk: {
        const info = @typeInfo(T);
        if (info == .optional) break :blk argReadBorrows(info.optional.child);
        // A struct is webidl.Opt here: argReadBorrows is asked only of a type
        // argReadConverts admitted (interface.argBorrows), which probes it.
        if (info == .@"struct") break :blk argReadBorrows(@FieldType(T, "value"));
        if (T == runtime.DOMString) break :blk true;
        if (T == typedefs.BufferSource or T == typedefs.ArrayBufferView or T == typedefs.AllowSharedBufferSource) break :blk false;
        if (info == .@"union" and info.@"union".tag_type != null) {
            const arm = unionStringArm(T) orelse break :blk false;
            break :blk @FieldType(T, arm) == runtime.DOMString;
        }
        break :blk false;
    };
}

/// An argument of type `T` (`argReadBorrows`) that is a String which fit
/// `buffer`, as a DOMString that BORROWS `buffer`'s bytes (`.interned`: the
/// binding frees nothing of it) - Gecko's binding_detail::FakeString
/// (dom/bindings/FakeString.h), a string argument on the binding's stack
/// with no heap copy. `buffer` must live until the operation's result is
/// converted: the caller's frame owns it (interface.callMethodWithArgs).
/// Null for any other value (not a String, too long, a null or undefined):
/// `fromArgumentRead` converts it as before.
pub fn borrowedArgument(comptime T: type, read: *const ArgumentRead, buffer: []const u8) ?T {
    if (read.kind != .string or !read.fits) return null;
    const info = @typeInfo(T);
    if (comptime info == .optional) {
        const child = borrowedArgument(info.optional.child, read, buffer) orelse return null;
        return @as(T, child);
    }
    if (comptime info == .@"struct") {
        const inner = borrowedArgument(@FieldType(T, "value"), read, buffer) orelse return null;
        return T.passed(inner);
    }
    if (comptime T == runtime.DOMString) {
        if (read.length <= 0) return runtime.DOMString.empty;
        return runtime.DOMString.initInterned(buffer[0..@intCast(read.length)]);
    }
    if (comptime info == .@"union") {
        const arm = comptime unionStringArm(T).?;
        const converted = borrowedArgument(@FieldType(T, arm), read, buffer) orelse return null;
        return @unionInit(T, arm, converted);
    }
    @compileError("borrowedArgument: not an argReadBorrows type: " ++ @typeName(T));
}

/// A String argument's WTF-8, copied into an allocation the caller owns: from
/// `buffer` when it fit, else read again straight into one of its length.
fn argumentStringBytes(allocator: std.mem.Allocator, info: *const v8.FunctionCallbackInfo, index: c_int, read: *const ArgumentRead, buffer: []const u8) ConversionError![]u8 {
    if (read.length <= 0) return @constCast(&[_]u8{});
    const length: usize = @intCast(read.length);
    if (read.fits) return try allocator.dupe(u8, buffer[0..length]);
    const bytes = try allocator.alloc(u8, length);
    errdefer allocator.free(bytes);
    const written = v8.FunctionCallbackInfo.v8_FunctionCallbackInfo_ReadArgumentString(info, index, bytes.ptr, @intCast(length));
    if (written != read.length) return ConversionError.StringError;
    return bytes;
}

/// An allocator's poison fill read as an instance pointer: a freed instance
/// (`interface.getInstance`'s check).
fn isPoisonedInstance(address: usize) bool {
    return address == 0xaaaaaaaaaaaaaaaa or address == 0xdeaddeaddeaddead or
        (address & 0xFFFF000000000000) == 0xaaaa000000000000;
}

pub fn platformObjectOf(value: *v8.Value) ?*runtime.Instance {
    if (!v8.v8_Value_IsObject(value)) return null;
    // A function is no wrapper: no platform object here is
    // callable (a callback interface's function is converted as a callback,
    // never as an interface).
    if (v8.v8_Value_IsFunction(value)) return null;
    return interface_mod.getInstance(runtime.Instance, @ptrCast(value));
}

/// Whether `instance` implements interface `I`: `I`'s State is in its state
/// ancestry, so a File implements Blob and an HTMLDivElement Node. An
/// instance whose vtable has no ancestry implements nothing: every generated
/// vtable has one (`runtime.buildVTable`), and only a hand-made test vtable
/// lacks it - it was accepted as everything, which is how a mock reached an
/// impl as any interface.
pub inline fn implements(instance: *const runtime.Instance, comptime I: type) bool {
    // The ancestry is the brand, not the State's bytes: a node implements
    // EventTarget and nests no EventTarget State (runtime.Instance.implements).
    return instance.implements(I.State);
}

/// Whether converting to `T` is an interface type conversion, or includes one
/// as a nullable's payload, an optional argument's value or a sequence's
/// elements: the positions `fromV8ValueAs` must be told an interface for
/// (without one, a compile error). A union's arms and a dictionary's members
/// name their own interfaces, so neither is one; nor is anything else.
pub fn needsInterface(comptime T: type) bool {
    if (T == *runtime.Instance) return true;
    const info = @typeInfo(T);
    if (info == .optional) return needsInterface(info.optional.child);
    if (info == .pointer and info.pointer.size == .slice and info.pointer.child != u8) return needsInterface(info.pointer.child);
    if (info == .@"struct" and @hasDecl(T, "notPassed") and @hasDecl(T, "wasPassed")) return needsInterface(@FieldType(T, "value"));
    return false;
}

/// WebIDL 3.2.15, converting V to the interface type I:
///
/// 1. If V implements I, then return the IDL interface type value that
///    represents a reference to that platform object.
/// 2. Throw a TypeError.
///
/// Blink's NativeValueTraits for an interface type asks the same question of
/// the wrapper (V8PerIsolateData::HasInstance(T's WrapperTypeInfo, value),
/// bindings/core/v8/native_value_traits_impl.h) and throws "parameter N is
/// not of type 'T'"; WebKit's JST::toWrapped answers null for any other
/// wrapper and its converter throws (JSDOMConvertInterface.h).
pub fn convertToInterface(comptime I: type, value: *v8.Value) ConversionError!*runtime.Instance {
    const instance = platformObjectOf(value) orelse return ConversionError.TypeError;
    if (!implements(instance, I)) return ConversionError.TypeError;
    return instance;
}

// =============================================================================
// Union types (WebIDL 3.2.25), from codegen's arms tables
// =============================================================================

const union_arms = @import("webidl").union_arms;
const ArmTag = std.meta.Tag(union_arms.Kind);

/// Union `T`'s arms table: what each field's member type is (codegen's
/// `pub const arms`, webidl.union_arms). The binding converts only a union
/// codegen describes: one with no table is a compile error, never a guess
/// from its Zig type's shape or its fields' names.
pub fn unionArmsOf(comptime T: type) []const union_arms.Arm {
    comptime {
        // hasdecl: every union codegen emits declares `pub const arms`
        // (generator.generateTypedef, union_arms.writeArms); a hand-written
        // one that reaches the binding declares it pub too.
        if (!@hasDecl(T, "arms")) @compileError("union " ++ @typeName(T) ++ " has no `pub const arms` table: the binding converts only unions codegen describes (webidl.union_arms)");
        return &T.arms;
    }
}

/// Whether union `T`'s flattened member types (WebIDL 2.13.32) include one
/// of kind `tag`: its own arms, and a nested union's.
pub fn unionIncludes(comptime T: type, comptime tag: ArmTag) bool {
    comptime {
        for (unionArmsOf(T)) |arm| {
            if (std.meta.activeTag(arm.kind) == tag) return true;
            if (arm.kind == .@"union" and unionIncludes(@FieldType(T, arm.field), tag)) return true;
        }
        return false;
    }
}

/// The kind of member type field `name` of union `T` holds.
pub fn unionArmKind(comptime T: type, comptime name: []const u8) union_arms.Kind {
    comptime {
        for (unionArmsOf(T)) |arm| {
            if (std.mem.eql(u8, arm.field, name)) return arm.kind;
        }
        @compileError("union " ++ @typeName(T) ++ " has no arm '" ++ name ++ "' in its arms table");
    }
}

/// The kind of member type field `name` of union `T` holds, or null when
/// `T` has no arms table: for the ownership predicates (interface.isObjectArm),
/// whose default for a union codegen did not describe is the safe answer.
/// The conversion itself refuses such a union (`unionArmsOf`), so only a
/// value the binding never converted is asked about without one.
pub fn describedUnionArmKind(comptime T: type, comptime name: []const u8) ?union_arms.Kind {
    comptime {
        // hasdecl: every union codegen emits declares `pub const arms`
        // (union_arms.writeArms); a union without one is answered null.
        if (!@hasDecl(T, "arms")) return null;
        return unionArmKind(T, name);
    }
}

/// Whether union `T`'s flattened member types include ArrayBuffer (step 6):
/// an ArrayBuffer member, or BufferSource or AllowSharedBufferSource, whose
/// own flattened member types hold it.
fn unionIncludesArrayBuffer(comptime T: type) bool {
    return unionIncludes(T, .array_buffer) or unionIncludes(T, .buffer_source) or unionIncludes(T, .allow_shared_buffer_source);
}

/// Whether union `T`'s flattened member types include a DataView or a
/// typed array type of every name (steps 8 and 9): ArrayBufferView, or
/// BufferSource or AllowSharedBufferSource, which hold it.
fn unionIncludesViews(comptime T: type) bool {
    return unionIncludes(T, .array_buffer_view) or unionIncludes(T, .buffer_source) or unionIncludes(T, .allow_shared_buffer_source);
}

/// Whether union `T`'s flattened member types include the typed array type
/// named `name` as a member of its own (step 9.1), not through a buffer
/// source family.
fn unionIncludesTypedArray(comptime T: type, comptime name: []const u8) bool {
    comptime {
        for (unionArmsOf(T)) |arm| {
            switch (arm.kind) {
                .typed_array => |typed_array| if (std.mem.eql(u8, typed_array, name)) return true,
                .@"union" => if (unionIncludesTypedArray(@FieldType(T, arm.field), name)) return true,
                else => {},
            }
        }
        return false;
    }
}

/// "Return the result of converting V to that type": `value` converted to
/// the first of union `T`'s flattened member types of kind `tag` - a nested
/// union's through its own field (`@unionInit(T, outer, nested)`). The
/// caller has asked `unionIncludes(T, tag)`.
fn convertToUnionMember(
    comptime T: type,
    comptime tag: ArmTag,
    allocator: std.mem.Allocator,
    isolate: *v8.Isolate,
    context: *v8.Context,
    value: *v8.Value,
) ConversionError!T {
    inline for (comptime unionArmsOf(T)) |arm| {
        const Field = @FieldType(T, arm.field);
        if (comptime std.meta.activeTag(arm.kind) == tag) {
            return @unionInit(T, arm.field, try convertUnionMemberValue(Field, arm.kind, allocator, isolate, context, value));
        }
        if (comptime arm.kind == .@"union" and unionIncludes(Field, tag)) {
            return @unionInit(T, arm.field, try convertToUnionMember(Field, tag, allocator, isolate, context, value));
        }
    }
    invariant.fail(@src(), "the union has an arm for the value's type");
}

/// Step 9.1's member: the typed array type named `name` - a member of `T`'s
/// own or of a nested union - holding `value`.
fn convertToTypedArrayMember(comptime T: type, comptime name: []const u8, value: *v8.Value) T {
    inline for (comptime unionArmsOf(T)) |arm| {
        const Field = @FieldType(T, arm.field);
        switch (comptime arm.kind) {
            .typed_array => |typed_array| if (comptime std.mem.eql(u8, typed_array, name)) {
                return @unionInit(T, arm.field, referenceTo(Field, value));
            },
            .@"union" => if (comptime unionIncludesTypedArray(Field, name)) {
                return @unionInit(T, arm.field, convertToTypedArrayMember(Field, name, value));
            },
            else => {},
        }
    }
    invariant.fail(@src(), "the union has an arm for the typed array");
}

/// "The IDL value that is a reference to the object V" (steps 5.2, 6.2-9.2,
/// 10.2, 11.7; 3.2.26 for a typed array; step 14's BigInt): `value` ITSELF
/// - the handle converted from, no clone - BORROWED for the call and
/// released by whoever made it once the call returns
/// (`interface.releaseAnyArgument`; a dictionary member's or a sequence
/// element's with its dictionary or sequence). Codegen types such a member
/// runtime.JSValue (interface.isObjectArm says which ones do).
fn referenceTo(comptime Field: type, value: *v8.Value) Field {
    comptime std.debug.assert(Field == runtime.JSValue);
    return runtime.JSValue{ .handle = .{ .ptr = @ptrCast(value) } };
}

/// `value` converted to one union member type of kind `kind`, held in a
/// field of type `Field`.
fn convertUnionMemberValue(
    comptime Field: type,
    comptime kind: union_arms.Kind,
    allocator: std.mem.Allocator,
    isolate: *v8.Isolate,
    context: *v8.Context,
    value: *v8.Value,
) ConversionError!Field {
    switch (comptime kind) {
        // The steps that take these call their own conversions: step 5.1
        // (`platformObjectUnionMember`), 9.1 (`convertToTypedArrayMember`),
        // 11.2 and 11.3 (with the @@iterator method they read), 11.5
        // (`recordFrom`).
        .interface, .typed_array, .sequence, .frozen_array, .record, .@"union" => comptime unreachable,
        // No union codegen describes has one yet (codegen's parser reads no
        // async_sequence<T>).
        .async_sequence => @compileError("an async sequence union member: no conversion yet (WebIDL 3.2.25 step 11.1)"),
        // Step 1: "the unique undefined value".
        .undefined => return {},
        // Step 10.1, WebIDL 3.2.19: the callable's own handle, BORROWED for
        // the call and freed with the union (interface.freeConvertedArg).
        .callback_function => return borrowedCallbackFunction(value),
        // Steps 5.2-9.2, 10.2, 11.7 and 14: a reference to the object (or
        // the BigInt) V. An ArrayBuffer, SharedArrayBuffer or DataView member
        // of a type of its own converts by that type's rules.
        .object, .bigint => return referenceTo(Field, value),
        .array_buffer, .shared_array_buffer, .data_view => {
            if (comptime Field == runtime.JSValue) return referenceTo(Field, value);
            return fromV8Value(Field, allocator, isolate, context, value);
        },
        // Everything else by the member type's own conversion: a dictionary
        // (3.2.18), a callback interface (3.2.16), a buffer source family
        // (3.2.26), a string type or an enumeration (step 15), a numeric type
        // (steps 13 and 17), boolean (steps 12 and 18).
        .dictionary, .callback_interface, .buffer_source, .allow_shared_buffer_source, .array_buffer_view, .string, .enumeration, .numeric, .boolean => return fromV8Value(Field, allocator, isolate, context, value),
    }
}

/// Step 5.1: "If types includes an interface type that V implements, then
/// return the IDL value that is a reference to the object V" - the first
/// interface member, in member order (a nested union's in its place), whose
/// interface `instance` implements: File implements Blob. The interface is
/// the one codegen named (`interfaceNamed`), so an arm naming no generated
/// interface is a compile error. Null when it implements none.
fn platformObjectUnionMember(comptime T: type, instance: *runtime.Instance) ?T {
    inline for (comptime unionArmsOf(T)) |arm| {
        const Field = @FieldType(T, arm.field);
        switch (comptime arm.kind) {
            .interface => |name| {
                comptime std.debug.assert(Field == *runtime.Instance);
                if (implements(instance, interfaceNamed(name))) return @unionInit(T, arm.field, instance);
            },
            .@"union" => if (comptime unionIncludes(Field, .interface)) {
                if (platformObjectUnionMember(Field, instance)) |nested| return @unionInit(T, arm.field, nested);
            },
            else => {},
        }
    }
    return null;
}

/// Steps 11.2 and 11.3: `value` as the first sequence or frozen array member
/// (kind `tag`) of `T`, created from `method`, V's @@iterator (BORROWED).
fn sequenceUnionMember(
    comptime T: type,
    comptime tag: ArmTag,
    allocator: std.mem.Allocator,
    isolate: *v8.Isolate,
    context: *v8.Context,
    value: *v8.Value,
    method: *v8.Value,
) ConversionError!T {
    inline for (comptime unionArmsOf(T)) |arm| {
        const Field = @FieldType(T, arm.field);
        if (comptime std.meta.activeTag(arm.kind) == tag) {
            // A sequence of an interface type converts each element to the
            // interface the arms table names (3.2.15).
            const element_interface: ?[]const u8 = comptime switch (arm.kind) {
                .sequence, .frozen_array => |name| name,
                else => unreachable,
            };
            const Element = comptime if (element_interface) |name| interfaceNamed(name) else null;
            return @unionInit(T, arm.field, try sequenceFromMethod(Field, Element, allocator, isolate, context, value, method));
        }
        if (comptime arm.kind == .@"union" and unionIncludes(Field, tag)) {
            return @unionInit(T, arm.field, try sequenceUnionMember(Field, tag, allocator, isolate, context, value, method));
        }
    }
    invariant.fail(@src(), "the union has an arm for the value's type");
}

/// Step 11.5: `value` as `T`'s record member, by WebIDL 3.2.23.
fn recordUnionMember(comptime T: type, allocator: std.mem.Allocator, isolate: *v8.Isolate, context: *v8.Context, value: *v8.Value) ConversionError!T {
    inline for (comptime unionArmsOf(T)) |arm| {
        const Field = @FieldType(T, arm.field);
        if (comptime arm.kind == .record) {
            const Entry = @typeInfo(Field).pointer.child;
            return @unionInit(T, arm.field, try recordFrom(Entry, null, allocator, isolate, context, value));
        }
        if (comptime arm.kind == .@"union" and unionIncludes(Field, .record)) {
            return @unionInit(T, arm.field, try recordUnionMember(Field, allocator, isolate, context, value));
        }
    }
    invariant.fail(@src(), "the union has a record arm");
}

/// WebIDL 3.2.25, converting a JavaScript value V to an IDL union type `T`,
/// step by step, every "types includes" answered by `T`'s arms table
/// (`unionIncludes`). Replaces a dispatch on Zig type shapes and arm names
/// (lane bind1 batch B, B3), under which an interface arm codegen did not
/// name took any platform object, a callback value could match the
/// dictionary arm, and the object steps ran in an order of their own.
///
/// Ownership: each member converts by its own type's rules, so the value is
/// owned as its ACTIVE member is (interface.zig's predicates answer per arm).
fn unionFromValue(
    comptime T: type,
    allocator: std.mem.Allocator,
    isolate: *v8.Isolate,
    context: *v8.Context,
    value: *v8.Value,
) ConversionError!T {
    // 1. If the union type includes undefined and V is undefined, then
    //    return the unique undefined value.
    if (comptime unionIncludes(T, .undefined)) {
        if (v8.v8_Value_IsUndefined(value)) return convertToUnionMember(T, .undefined, allocator, isolate, context, value);
    }
    // 2. If the union type includes a nullable type and V is null or
    //    undefined, then return the IDL value null: a nullable union is `?T`,
    //    and the optional branch (3.2.20) answered null before this.
    // 3. Let types be the flattened member types of the union type: `T`'s
    //    arms, and a nested union's (`unionIncludes`).
    // 4. If V is null or undefined, then: if types includes a dictionary
    //    type, then return the result of converting V to that dictionary
    //    type.
    if (comptime unionIncludes(T, .dictionary)) {
        if (v8.v8_Value_IsNullOrUndefined(value)) return convertToUnionMember(T, .dictionary, allocator, isolate, context, value);
    }
    // 5. If V is a platform object, then:
    if (platformObjectOf(value)) |instance| {
        // 5.1. If types includes an interface type that V implements, then
        //      return the IDL value that is a reference to the object V.
        if (comptime unionIncludes(T, .interface)) {
            if (platformObjectUnionMember(T, instance)) |member| return member;
        }
        // 5.2. If types includes object, then return the IDL value that is
        //      a reference to the object V.
        if (comptime unionIncludes(T, .object)) return convertToUnionMember(T, .object, allocator, isolate, context, value);
    }
    // 6. If V is an Object, V has an [[ArrayBufferData]] internal slot, and
    //    IsSharedArrayBuffer(V) is false (V8's IsArrayBuffer is false for a
    //    SharedArrayBuffer), then:
    if (v8.v8_Value_IsArrayBuffer(value)) {
        // 6.1. If types includes ArrayBuffer, then return the result of
        //      converting V to ArrayBuffer - an ArrayBuffer member's, or
        //      BufferSource's or AllowSharedBufferSource's (3.2.26: a
        //      resizable one is their TypeError).
        if (comptime unionIncludes(T, .array_buffer)) return convertToUnionMember(T, .array_buffer, allocator, isolate, context, value);
        if (comptime unionIncludes(T, .buffer_source)) return convertToUnionMember(T, .buffer_source, allocator, isolate, context, value);
        if (comptime unionIncludes(T, .allow_shared_buffer_source)) return convertToUnionMember(T, .allow_shared_buffer_source, allocator, isolate, context, value);
        // 6.2. If types includes object, then return the IDL value that is
        //      a reference to the object V.
        if (comptime unionIncludes(T, .object)) return convertToUnionMember(T, .object, allocator, isolate, context, value);
    }
    // 7. If V is an Object, V has an [[ArrayBufferData]] internal slot, and
    //    IsSharedArrayBuffer(V) is true, then:
    if (v8.v8_Value_IsSharedArrayBuffer(value)) {
        // 7.1. If types includes SharedArrayBuffer, then return the result of
        //      converting V to SharedArrayBuffer.
        if (comptime unionIncludes(T, .shared_array_buffer)) return convertToUnionMember(T, .shared_array_buffer, allocator, isolate, context, value);
        if (comptime unionIncludes(T, .allow_shared_buffer_source)) return convertToUnionMember(T, .allow_shared_buffer_source, allocator, isolate, context, value);
        // 7.2. If types includes object, then return the IDL value that is
        //      a reference to the object V.
        if (comptime unionIncludes(T, .object)) return convertToUnionMember(T, .object, allocator, isolate, context, value);
        // Not the spec text, by golden rule 2 ("no newer spec": the browsers
        // decide; main, 2026-11-23 8:47 AM ET): a union that includes
        // ArrayBuffer and no SharedArrayBuffer throws a TypeError for a
        // SharedArrayBuffer. The spec text takes no step 7 member here, no
        // step 10 or 11 member either for such a union, and reaches step 15:
        // ToString, "[object SharedArrayBuffer]". Chrome, Firefox and Safari
        // all throw a TypeError instead - they convert it as step 6 once did,
        // to ArrayBuffer, which 3.2.26 refuses for a shared one - and so does
        // WPT: xhr/send-data-sharedarraybuffer.any.js ("sending a
        // SharedArrayBuffer", XMLHttpRequest.send's (Document or
        // XMLHttpRequestBodyInit); lane binding4, a42cac17d).
        if (comptime unionIncludesArrayBuffer(T)) return ConversionError.TypeError;
    }
    // 8. If V is an Object and V has a [[DataView]] internal slot, then:
    if (v8.v8_Value_IsDataView(value)) {
        // 8.1. If types includes DataView, then return the result of
        //      converting V to DataView - a DataView member's, or a buffer
        //      source family's (3.2.26: a view over a shared or resizable
        //      buffer is their TypeError).
        if (comptime unionIncludes(T, .data_view)) return convertToUnionMember(T, .data_view, allocator, isolate, context, value);
        if (comptime unionIncludesViews(T)) return convertViewToUnionMember(T, allocator, isolate, context, value);
        // 8.2. If types includes object, then return the IDL value that is
        //      a reference to the object V.
        if (comptime unionIncludes(T, .object)) return convertToUnionMember(T, .object, allocator, isolate, context, value);
    }
    // 9. If V is an Object and V has a [[TypedArrayName]] internal slot,
    //    then:
    if (typedArrayNameOf(value)) |name| {
        // 9.1. If types includes a typed array type whose name is the value
        //      of V's [[TypedArrayName]] internal slot, then return the
        //      result of converting V to that type: a member of its own (a
        //      reference to the object, 3.2.26), else a buffer source
        //      family's, which holds every typed array type.
        inline for (typed_array_names) |typed_array| {
            if (comptime unionIncludesTypedArray(T, typed_array)) {
                if (std.mem.eql(u8, name, typed_array)) return convertToTypedArrayMember(T, typed_array, value);
            }
        }
        if (comptime unionIncludesViews(T)) return convertViewToUnionMember(T, allocator, isolate, context, value);
        // 9.2. If types includes object, then return the IDL value that is
        //      a reference to the object V.
        if (comptime unionIncludes(T, .object)) return convertToUnionMember(T, .object, allocator, isolate, context, value);
    }
    // 10. If IsCallable(V) is true, then:
    if (v8.v8_Value_IsFunction(value)) {
        // 10.1. If types includes a callback function type, then return the
        //       result of converting V to that callback function type.
        if (comptime unionIncludes(T, .callback_function)) return convertToUnionMember(T, .callback_function, allocator, isolate, context, value);
        // 10.2. If types includes object, then return the IDL value that is
        //       a reference to the object V.
        if (comptime unionIncludes(T, .object)) return convertToUnionMember(T, .object, allocator, isolate, context, value);
    }
    // 11. If V is an Object, then:
    if (v8.v8_Value_IsObject(value)) {
        // 11.1. If types includes an async sequence type: no union codegen
        //       describes has one (convertUnionMemberValue refuses it).
        if (comptime unionIncludes(T, .async_sequence)) @compileError("an async sequence union member: no conversion yet (WebIDL 3.2.25 step 11.1)");
        // 11.2. If types includes a sequence type, then
        if (comptime unionIncludes(T, .sequence)) {
            // 11.2.1. Let method be ? GetMethod(V, %Symbol.iterator%).
            // 11.2.2. If method is not undefined, return the result of
            //         creating a sequence of that type from V and method.
            if (try iteratorMethodOf(isolate, context, value)) |method| {
                defer v8.v8_Value_Dispose(method);
                return sequenceUnionMember(T, .sequence, allocator, isolate, context, value, method);
            }
        }
        // 11.3. If types includes a frozen array type, then
        if (comptime unionIncludes(T, .frozen_array)) {
            // 11.3.1. Let method be ? GetMethod(V, %Symbol.iterator%).
            // 11.3.2. If method is not undefined, return the result of
            //         creating a frozen array of that type from V and method.
            if (try iteratorMethodOf(isolate, context, value)) |method| {
                defer v8.v8_Value_Dispose(method);
                return sequenceUnionMember(T, .frozen_array, allocator, isolate, context, value, method);
            }
        }
        // 11.4. If types includes a dictionary type, then return the result
        //       of converting V to that dictionary type.
        if (comptime unionIncludes(T, .dictionary)) return convertToUnionMember(T, .dictionary, allocator, isolate, context, value);
        // 11.5. If types includes a record type, then return the result of
        //       converting V to that record type.
        if (comptime unionIncludes(T, .record)) return recordUnionMember(T, allocator, isolate, context, value);
        // 11.6. If types includes a callback interface type, then return the
        //       result of converting V to that callback interface type.
        if (comptime unionIncludes(T, .callback_interface)) return convertToUnionMember(T, .callback_interface, allocator, isolate, context, value);
        // 11.7. If types includes object, then return the IDL value that is
        //       a reference to the object V.
        if (comptime unionIncludes(T, .object)) return convertToUnionMember(T, .object, allocator, isolate, context, value);
    }
    // 12. If V is a Boolean, then: if types includes boolean, then return
    //     the result of converting V to boolean.
    if (comptime unionIncludes(T, .boolean)) {
        if (v8.v8_Value_IsBoolean(value)) return convertToUnionMember(T, .boolean, allocator, isolate, context, value);
    }
    // 13. If V is a Number, then: if types includes a numeric type, then
    //     return the result of converting V to that numeric type.
    if (comptime unionIncludes(T, .numeric)) {
        if (v8.v8_Value_IsNumber(value)) return convertToUnionMember(T, .numeric, allocator, isolate, context, value);
    }
    // 14. If V is a BigInt, then: if types includes bigint, then return the
    //     result of converting V to bigint - V itself (codegen types a bigint
    //     member runtime.JSValue: a reference to the value).
    if (comptime unionIncludes(T, .bigint)) {
        if (v8.v8_Value_IsBigInt(value)) return convertToUnionMember(T, .bigint, allocator, isolate, context, value);
    }
    // 15. If types includes a string type, then return the result of
    //     converting V to that type - ToString, whose exception propagates
    //     (ExceptionPending). WebIDL 2.13 counts every enumeration among the
    //     string types; a valid union has at most one string type, and a
    //     string member is taken before an enumeration (unionStringArm).
    if (comptime unionIncludes(T, .string)) return convertToUnionMember(T, .string, allocator, isolate, context, value);
    if (comptime unionIncludes(T, .enumeration)) return convertToUnionMember(T, .enumeration, allocator, isolate, context, value);
    // 16. If types includes a numeric type and bigint, then return the
    //     result of converting V to either that numeric type or bigint
    //     (WebIDL 3.2.25 step 16):
    //     1. Let x be ? ToNumeric(V).
    //     2. If x is a BigInt, return the bigint member (owning x's handle;
    //        callers release V via conversionLeavesInputHandle since x != V,
    //        and release x via releaseAnyArgument).
    //     3. Otherwise, return the result of converting x (a Number) to the
    //        numeric member (valueOf ran once).
    if (comptime unionIncludes(T, .numeric) and unionIncludes(T, .bigint)) {
        const numeric = v8.v8_Value_ToNumeric(value, context) orelse return ConversionError.ExceptionPending;
        if (v8.v8_Value_IsBigInt(numeric)) {
            return convertToUnionMember(T, .bigint, allocator, isolate, context, numeric);
        }
        defer v8.v8_Value_Dispose(numeric);
        return convertToUnionMember(T, .numeric, allocator, isolate, context, numeric);
    }
    // 17. If types includes a numeric type, then return the result of
    //     converting V to that numeric type.
    if (comptime unionIncludes(T, .numeric)) return convertToUnionMember(T, .numeric, allocator, isolate, context, value);
    // 18. If types includes boolean, then return the result of converting V
    //     to boolean.
    if (comptime unionIncludes(T, .boolean)) return convertToUnionMember(T, .boolean, allocator, isolate, context, value);
    // 19. If types includes bigint, then return the result of converting V
    //     to bigint (WebIDL 3.2.10: ? ToBigInt(V)). Owns the returned BigInt
    //     handle (callers release V via conversionLeavesInputHandle and the
    //     BigInt via releaseAnyArgument).
    if (comptime unionIncludes(T, .bigint)) {
        const bigint_val = v8.v8_Value_ToBigInt(value, context) orelse return ConversionError.ExceptionPending;
        return convertToUnionMember(T, .bigint, allocator, isolate, context, bigint_val);
    }
    // 20. Throw a TypeError.
    return ConversionError.TypeError;
}

/// Steps 8.1 and 9.1 for a DataView or a typed array that no member of its
/// own type takes: the buffer source family's member that holds every view
/// type - ArrayBufferView, else BufferSource, else AllowSharedBufferSource.
fn convertViewToUnionMember(comptime T: type, allocator: std.mem.Allocator, isolate: *v8.Isolate, context: *v8.Context, value: *v8.Value) ConversionError!T {
    if (comptime unionIncludes(T, .array_buffer_view)) return convertToUnionMember(T, .array_buffer_view, allocator, isolate, context, value);
    if (comptime unionIncludes(T, .buffer_source)) return convertToUnionMember(T, .buffer_source, allocator, isolate, context, value);
    return convertToUnionMember(T, .allow_shared_buffer_source, allocator, isolate, context, value);
}

/// The generated typedefs, re-exported so `tests/v8` can walk every union's
/// interface arms.
pub const generated_typedefs = @import("typedefs");

/// The generated dictionaries, re-exported so `tests/v8` can walk every
/// interface-typed member.
pub const generated_dictionaries = @import("dictionaries");

/// The typed array types' names, as [[TypedArrayName]] holds them.
const typed_array_names = [_][]const u8{
    "Int8Array",      "Uint8Array",   "Uint8ClampedArray", "Int16Array",
    "Uint16Array",    "Int32Array",   "Uint32Array",       "BigInt64Array",
    "BigUint64Array", "Float16Array", "Float32Array",      "Float64Array",
};

/// V's [[TypedArrayName]], or null when V is no typed array.
pub fn typedArrayNameOf(value: *v8.Value) ?[]const u8 {
    if (!v8.v8_Value_IsTypedArray(value)) return null;
    if (v8.v8_Value_IsInt8Array(value)) return "Int8Array";
    if (v8.v8_Value_IsUint8Array(value)) return "Uint8Array";
    if (v8.v8_Value_IsUint8ClampedArray(value)) return "Uint8ClampedArray";
    if (v8.v8_Value_IsInt16Array(value)) return "Int16Array";
    if (v8.v8_Value_IsUint16Array(value)) return "Uint16Array";
    if (v8.v8_Value_IsInt32Array(value)) return "Int32Array";
    if (v8.v8_Value_IsUint32Array(value)) return "Uint32Array";
    if (v8.v8_Value_IsBigInt64Array(value)) return "BigInt64Array";
    if (v8.v8_Value_IsBigUint64Array(value)) return "BigUint64Array";
    if (v8.v8_Value_IsFloat16Array(value)) return "Float16Array";
    if (v8.v8_Value_IsFloat32Array(value)) return "Float32Array";
    if (v8.v8_Value_IsFloat64Array(value)) return "Float64Array";
    return null;
}

/// Whether dictionary member type `M` is a sequence (through optionals):
/// its converted value never refers to the handle Get made for the member -
/// the elements are read through handles of their own.
fn isSequenceMember(comptime M: type) bool {
    const info = @typeInfo(M);
    if (info == .optional) return isSequenceMember(info.optional.child);
    return info == .pointer and info.pointer.size == .slice and M != []const u8;
}

/// WebIDL 3.2.18 steps 4-5: a dictionary's members are read least-derived
/// dictionary first, and within one dictionary "in lexicographical order" of
/// their identifiers. Codegen emits a dictionary as its inherited dictionary
/// (`base`, converted by recursion) followed by its own members in IDL
/// declaration order, so the order is imposed here: `base`, then the rest by
/// code unit. Reading `view` before `detail` is observable to a getter.
fn dictionaryMemberOrder(comptime T: type) [std.meta.fieldNames(T).len]Zig017Field {
    comptime {
        @setEvalBranchQuota(20_000);
        var fields = zig017FieldsOfType(T)[0..std.meta.fieldNames(T).len].*;
        std.sort.insertion(Zig017Field, &fields, {}, struct {
            fn lessThan(_: void, a: Zig017Field, b: Zig017Field) bool {
                if (isInheritedDictionaryField(b)) return false;
                if (isInheritedDictionaryField(a)) return true;
                return std.mem.lessThan(u8, a.name, b.name);
            }
        }.lessThan);
        return fields;
    }
}

/// A required dictionary member, as codegen emits one: a field with no
/// default value (generator.generateDictionary writes every other member as
/// `?T = null`). `base` - the inherited dictionary - is converted from the
/// same object and is no member.
fn isRequiredMember(comptime field: Zig017Field) bool {
    return field.default_value_ptr == null and !std.mem.eql(u8, field.name, "base");
}

/// Generic V8 Value to Zig type conversion
///
/// Dispatches to the appropriate conversion function based on target type.
/// A type with an interface-typed position outside a union - `*runtime.Instance`
/// itself, its nullable or optional form, a sequence of it - converts only
/// through `fromV8ValueAs`, which names the interface: here it is a compile
/// error (`interfaceTypeNeedsName`).
pub fn fromV8Value(
    comptime T: type,
    allocator: std.mem.Allocator,
    isolate: *v8.Isolate,
    context: *v8.Context,
    value: *v8.Value,
) ConversionError!T {
    return fromV8ValueAs(T, null, allocator, isolate, context, value);
}

/// WebIDL 3.2.19, attribute assignment with [LegacyTreatNonObjectAsNull]:
/// a non-object becomes null; every object is preserved, callable or not.
/// The value is the same Global, which the binding keeps and frees once the
/// setter returns (a callback value is borrowed, interface.
/// setterValueIsBorrowed). This is never the generic callback conversion.
pub fn fromV8LegacyCallbackAttribute(comptime T: type, value: *v8.Value) ConversionError!T {
    const Child = @typeInfo(T).optional.child;
    if (!v8.v8_Value_IsObject(value)) return null;
    comptime std.debug.assert(Child == runtime.BorrowedCallbackFunction);
    return borrowedCallbackFunction(value);
}

/// A callback function type's value (WebIDL 3.2.19 step 2): the function the
/// binding's Global `value` holds, with that Global as its handle - BORROWED
/// for the call and freed with the value (interface.freeConvertedArg), which
/// is why the conversion adopts its input. Its callback context is recorded
/// when an impl keeps it (engine.keepCallbackFunction).
fn borrowedCallbackFunction(value: *v8.Value) runtime.BorrowedCallbackFunction {
    return .{ .function = .{ .handle = .{ .ptr = @ptrCast(value) } } };
}

/// `fromV8Value`, where `T`'s interface-typed positions convert to
/// `Interface` (a generated interface; WebIDL 3.2.15: a TypeError unless the
/// value implements it): `*runtime.Instance`, its nullable form, an optional
/// argument of either (`webidl.Opt`), and a sequence's elements. Codegen
/// says which interface each position names (`interface_arguments`,
/// `constructor_interface_arguments`, `interface_members`); the Zig type
/// cannot, since every interface type is `*runtime.Instance`. A union's arms
/// name their own interfaces (their arms tables, `unionArmsOf`), and a dictionary's
/// members theirs (`interface_members`), so neither takes `Interface`.
///
/// A union with restricted `double` or `float` arms (codegen's
/// `restricted_arms`) checks the arm its conversion took (`requireFiniteArm`),
/// wherever the union is converted: an argument, a nullable or variadic one,
/// a dictionary member, a sequence element, an attribute's value.
pub fn fromV8ValueAs(
    comptime T: type,
    comptime Interface: ?type,
    allocator: std.mem.Allocator,
    isolate: *v8.Isolate,
    context: *v8.Context,
    value: *v8.Value,
) ConversionError!T {
    if (comptime hasRestrictedArms(T)) {
        const converted = try convertValueAs(T, Interface, allocator, isolate, context, value);
        requireFiniteArm(T, converted) catch |err| {
            interface_mod.freeConvertedArg(T, allocator, converted);
            return err;
        };
        return converted;
    }
    return convertValueAs(T, Interface, allocator, isolate, context, value);
}

/// Whether `T` is a union codegen marked with restricted arms.
fn hasRestrictedArms(comptime T: type) bool {
    return @typeInfo(T) == .@"union" and @hasDecl(T, "restricted_arms");
}

/// Whether union `T` lists arm `name` in `restricted_arms`.
fn isRestrictedArm(comptime T: type, comptime name: []const u8) bool {
    comptime {
        if (!hasRestrictedArms(T)) return false;
        for (T.restricted_arms) |arm| {
            if (std.mem.eql(u8, arm, name)) return true;
        }
        return false;
    }
}

/// WebIDL 3.2.25 steps 13 and 17: a value a union's numeric arm takes is
/// "the result of converting V to that numeric type" - for a `double` or
/// `float` arm (not `unrestricted`), 3.2.7 or 3.2.5, whose step 2 is a
/// TypeError for NaN and the infinities. `double` and `unrestricted double`
/// are both f64 and both arms are named `double`, so codegen lists the
/// restricted ones on the union (`restricted_arms`: CSSNumberish's `double`,
/// GPUColor's `double_sequence`); an arm not listed is unrestricted or not a
/// number. Blink converts each arm with its own type's traits
/// (NativeValueTraits<IDLDouble> -> ToRestrictedDouble,
/// bindings/core/v8/native_value_traits_impl.h, chromium 23520b2ec9fc).
pub fn requireFiniteArm(comptime T: type, value: T) ConversionError!void {
    switch (value) {
        inline else => |payload, tag| {
            if (comptime isRestrictedArm(T, @tagName(tag))) try requireFinite(@TypeOf(payload), payload);
        },
    }
}

/// A dictionary conversion that failed part-way: the members of `result`
/// before the `converted`th, freed as `interface.freeConvertedArg` frees a
/// whole dictionary (what each allocated, and an `any` member's handle).
/// Kept, a RequestInit whose `duplex` was missing leaked its body's copy.
///
/// A function of its own, one per dictionary type: written as an `errdefer
/// inline for` in the conversion, the loop over every member was copied at
/// every error exit of every member's conversion - members times exits
/// times members - and MediaTrackConstraintSet's conversion alone was 878 KB
/// of machine code in a Debug test binary (lane compiletime1's code-size
/// report, 2026-11-04). The same frees run, in the same order, on the same
/// paths.
fn freeConvertedMembers(comptime T: type, allocator: std.mem.Allocator, result: *const T, converted: usize) void {
    const members = comptime dictionaryMemberOrder(T);
    inline for (members, 0..) |field, index| {
        if (index < converted) {
            interface_mod.freeConvertedArg(field.type, allocator, @field(result.*, field.name));
            interface_mod.releaseAnyArgument(field.type, @field(result.*, field.name));
        }
    }
}

fn convertValueAs(
    comptime T: type,
    comptime Interface: ?type,
    allocator: std.mem.Allocator,
    isolate: *v8.Isolate,
    context: *v8.Context,
    value: *v8.Value,
) ConversionError!T {
    // Validate the value pointer is properly aligned before any V8 API calls
    // V8 values must be 8-byte aligned on 64-bit systems
    const value_addr = @intFromPtr(value);
    if (value_addr == 0 or (value_addr & 0x7) != 0) {
        // Null or misaligned pointer - this is an internal error
        return ConversionError.TypeError;
    }

    // Handle optional types (nullable)
    const type_info = @typeInfo(T);
    if (type_info == .optional) {
        // Check for null/undefined
        if (v8.v8_Value_IsNullOrUndefined(value)) {
            return null;
        }

        const ChildType = type_info.optional.child;

        // WebIDL 3.2.20: a present value converts to the inner type. A
        // nullable callback is strict unless attribute metadata opts in to
        // fromV8LegacyCallbackAttribute above.
        return try fromV8ValueAs(ChildType, Interface, allocator, isolate, context, value);
    }

    // Handle slices (sequence<T> or ByteString)
    if (type_info == .pointer and type_info.pointer.size == .slice) {
        const ElemType = type_info.pointer.child;

        // Special case: []const u8 (ByteString/USVString) - convert using ToString
        // Per WebIDL spec, USVString and DOMString use ToString coercion on any value
        // except Symbol (which throws TypeError).
        // https://webidl.spec.whatwg.org/#idl-USVString
        if (ElemType == u8) {
            // Check for Symbol - throws TypeError per WebIDL spec
            if (v8.v8_Value_IsSymbol(value)) {
                return ConversionError.TypeError;
            }
            // Per WebIDL § 3.2.1, if ToString throws, leave the exception
            // pending with its original throw site intact.
            const string = v8.v8_Value_ToString(value, context) orelse return ConversionError.ExceptionPending;
            defer v8.v8_String_Dispose(string);
            const length = v8.v8_String_Utf8Length(string);
            if (length < 0) return ConversionError.StringError;
            if (length == 0) return &[_]u8{};

            const buffer = try allocator.alloc(u8, @intCast(length));
            const written = v8.v8_String_WriteUtf8(string, buffer.ptr, @intCast(length));
            if (written != length) {
                allocator.free(buffer);
                return ConversionError.StringError;
            }
            // USVString (and ByteString, which shares the Zig type): lone
            // surrogates become U+FFFD.
            replaceLoneSurrogates(buffer);
            return buffer;
        }

        // A record<K, V> (codegen's `[]const Entry`, the entry marked
        // `webidl_record_entry`), WebIDL 3.2.23: "1. If O is not an Object,
        // throw a TypeError", then its own enumerable keys (`recordFrom`). Never
        // read as a sequence of {key, value} objects, as it was.
        if (comptime interface_mod.isRecordEntryType(ElemType)) {
            if (!v8.v8_Value_IsObject(value)) return ConversionError.TypeError;
            return try recordFrom(ElemType, Interface, allocator, isolate, context, value);
        }

        // WebIDL 3.2.21, converting V to sequence<T>:
        // 1. If V is not an Object, throw a TypeError.
        if (!v8.v8_Value_IsObject(value)) return ConversionError.TypeError;
        // 2. Let method be ? GetMethod(V, %Symbol.iterator%).
        // 3. If method is undefined, throw a TypeError.
        const method = (try iteratorMethodOf(isolate, context, value)) orelse return ConversionError.TypeError;
        defer v8.v8_Value_Dispose(method);
        // 4. Return the result of creating a sequence from V and method.
        return try sequenceFromMethod(T, Interface, allocator, isolate, context, value, method);
    }

    // Handle DOMString specially (it's a union type but should be treated as a string)
    // Per WebIDL spec, DOMString uses ToString coercion on any value except Symbol
    // https://webidl.spec.whatwg.org/#idl-DOMString
    // This means null -> "null", undefined -> "undefined", 123 -> "123", etc.
    if (T == runtime.DOMString) {
        // Check for Symbol - throws TypeError per WebIDL spec
        if (v8.v8_Value_IsSymbol(value)) {
            return ConversionError.TypeError;
        }
        // Per WebIDL § 3.2.1, if ToString throws, leave the exception pending
        // with its original throw site intact.
        const string = v8.v8_Value_ToString(value, context) orelse return ConversionError.ExceptionPending;
        defer v8.v8_String_Dispose(string);
        return try fromV8String(allocator, isolate, context, string);
    }

    // HeadersInit and BodyInit keep converters of their own, which already
    // follow WebIDL 3.2.25 for their member types step by step (see each):
    // HeadersInit's sequence/record (steps 11.2, 11.5, 20), BodyInit's
    // interfaces, buffer sources and USVString (steps 5, 6-9, 15). They are
    // kept for what the generic union conversion does not do: BodyInit
    // COPIES its buffer at conversion (Fetch's "extract a body" takes a copy;
    // `interface.argHandleIsCopied`), and HeadersInit reads its ByteStrings
    // with their TypeError for a code unit above 0xFF.
    if (T == @import("typedefs").HeadersInit) {
        return try convertHeadersInit(allocator, isolate, context, value);
    }

    // Handle BodyInit specially - parse V8 value to appropriate variant
    if (T == @import("typedefs").BodyInit) {
        return try convertBodyInit(allocator, context, value);
    }

    // WebIDL 3.2.26: a buffer source IDL value "is a reference to the same
    // object as V" - the handle converted from, not a copy of its bytes and
    // not a slice into its backing store (see `convertBufferSource`).
    if (T == typedefs.ArrayBufferView) return convertArrayBufferView(value);
    if (T == typedefs.BufferSource) return convertBufferSource(allocator, value);

    if (T == typedefs.AllowSharedBufferSource) {
        return try convertAllowSharedBufferSource(allocator, value);
    }

    // Handle engine-agnostic runtime.JSValue BEFORE generic union handling
    // runtime.JSValue is a special type that wraps JS values for use in impl files
    // We must convert V8 values to the appropriate runtime.JSValue variant
    if (T == runtime.JSValue) {
        // Check for undefined
        if (v8.v8_Value_IsUndefined(value)) {
            return runtime.JSValue{ .undefined = {} };
        }

        // Check for null
        if (v8.v8_Value_IsNull(value)) {
            return runtime.JSValue{ .null = {} };
        }

        // Check for boolean
        if (v8.v8_Value_IsBoolean(value)) {
            return runtime.JSValue{ .boolean = v8.v8_Value_BooleanValue(value, isolate) };
        }

        // Check for number
        if (v8.v8_Value_IsNumber(value)) {
            return runtime.JSValue{ .number = v8.v8_Value_NumberValue(value, context) };
        }

        // Check for string - extract and allocate copy
        if (v8.v8_Value_IsString(value)) {
            const string = v8.v8_Value_ToString(value, context) orelse return ConversionError.TypeError;
            defer v8.v8_String_Dispose(string);
            const length = v8.v8_String_Utf8Length(string);
            if (length < 0) return ConversionError.StringError;
            if (length == 0) {
                return runtime.JSValue{ .string = .{ .data = "", .owned = false } };
            }

            const buffer = try allocator.alloc(u8, @intCast(length));
            const written = v8.v8_String_WriteUtf8(string, buffer.ptr, @intCast(length));
            if (written != length) {
                allocator.free(buffer);
                return ConversionError.StringError;
            }
            return runtime.JSValue{ .string = .{ .data = buffer, .owned = true } };
        }

        // An object, function or symbol: the argument's own handle - a
        // Global<Value>* (v8_FunctionCallbackInfo_GetArgument makes one), which
        // the impl borrows for the call.
        return runtime.JSValue{ .handle = .{ .ptr = @ptrCast(value) } };
    }

    // WebIDL 3.2.19, converting V to a callback function type:
    if (T == runtime.BorrowedCallbackFunction) {
        // 1. "If the result of calling IsCallable(V) is false" - and V is not
        //    being assigned to a nullable [LegacyTreatNonObjectAsNull]
        //    callback attribute, which converts through
        //    fromV8LegacyCallbackAttribute instead - "throw a TypeError."
        if (!v8.v8_Value_IsFunction(value)) return ConversionError.TypeError;
        // 2. "Return the IDL callback function type value that represents a
        //    reference to the same object that V represents, with the
        //    incumbent settings object as the callback context."
        return borrowedCallbackFunction(value);
    }

    // WebIDL 3.2.16, converting V to a callback interface type:
    if (T == runtime.BorrowedCallbackInterface) {
        // 1. "If V is not an Object, then throw a TypeError." A function is an
        //    object; the operation is looked up only when the callback is
        //    called ("call a user object's operation" step 10), so nothing is
        //    read here. Chrome, Firefox and Safari throw too for
        //    addEventListener(type, 5).
        if (!v8.v8_Value_IsObject(value)) return ConversionError.TypeError;
        // 2. "Return the IDL callback interface type value that represents a
        //    reference to V, with the incumbent settings object as the
        //    callback context": the binding's Global, BORROWED for the call
        //    (freed with the value; engine.keepCallbackInterface records the
        //    context when an impl keeps it).
        return .{ .object = .{ .handle = .{ .ptr = @ptrCast(value) } } };
    }

    // WebIDL 3.2.25: a union, by its arms table (`unionFromValue`).
    if (type_info == .@"union") return unionFromValue(T, allocator, isolate, context, value);

    // Handle integers: WebIDL § 3.2.4 ConvertToInt, for a type with neither
    // [EnforceRange] nor [Clamp].
    if (type_info == .int) {
        // Step 1: x = ToNumber(V). ToNumber throws a TypeError for a Symbol or
        // a BigInt. An object's valueOf can throw too: that is the
        // conversion's exception (`toNumber`), and the call does not run.
        return convertToInt(T, try toNumber(context, value));
    }

    // Handle enums: WebIDL §3.2.23 - S = ? ToString(V), then a TypeError
    // unless S is one of the enumeration's values. Every value is converted,
    // not only a string: `history.scrollRestoration = 5` is "5", which matches
    // nothing (and used to reach @enumFromInt(5) and panic).
    if (type_info == .@"enum") {
        // ToString throws for a Symbol, or when a toString() throws; the
        // exception is pending then, for the binding to rethrow.
        const string = v8.v8_Value_ToString(value, context) orelse return ConversionError.ExceptionPending;
        defer v8.v8_String_Dispose(string);
        var dom_string = try fromV8String(allocator, isolate, context, string);
        defer dom_string.deinit(allocator);

        const enum_name = switch (dom_string) {
            .empty => "",
            .interned => |s| s,
            .owned => |s| s,
        };

        // Step 2: "If S is not one of E's enumeration values, then throw a
        // TypeError" - the values exactly as the IDL spells them.
        return enumFromIdlValue(T, enum_name) orelse ConversionError.TypeError;
    }

    // WebIDL 3.2.15, an interface type: "1. If V implements I, then return
    // the IDL interface type value that represents a reference to that
    // platform object. 2. Throw a TypeError." It accepted ANY platform object
    // - every interface type is the one Zig type `*runtime.Instance` - so
    // `fd.append(name, new URLSearchParams(), filename)` handed FormData a
    // URLSearchParams as its Blob, and FormData read its state as a Blob's.
    if (T == *runtime.Instance) {
        const I = comptime Interface orelse @compileError(
            "an interface-typed value converts only to a named interface: " ++
                "convert it with fromV8ValueAs, the interface from codegen's tables " ++
                "(interface_arguments, constructor_interface_arguments, interface_members)",
        );
        return convertToInterface(I, value);
    }

    // Handle webidl.Opt (Optional wrapper type)
    // This must come before generic struct handling since Opt is a struct
    if (type_info == .@"struct" and @hasDecl(T, "notPassed") and @hasDecl(T, "wasPassed")) {
        // This is a webidl.Opt(InnerType) - convert the inner value and wrap it
        // Get the inner type from the 'value' field using comptime struct field access
        const InnerType = comptime blk: {
            const fields = zig017FieldsOfType(T);
            for (fields) |field| {
                if (std.mem.eql(u8, field.name, "value")) {
                    break :blk field.type;
                }
            }
            // Opt types always have a 'value' field
            @compileError("webidl.Opt type missing 'value' field");
        };

        // WebIDL 3.7.x, overload resolution step 4 / "converting arguments":
        // an optional argument whose value is undefined is not passed (its
        // default applies); EVERY other value, null included, is converted
        // to the argument's type. So null is null for a nullable type, 0 for
        // a number (ToNumber), false for a boolean, "null" for a string, the
        // defaults for a dictionary (3.2.18 steps 1-3), and a TypeError for
        // an interface, callback or sequence type. Null used to read as not
        // passed for every non-string type (idbfactory_open's null version).
        if (v8.v8_Value_IsUndefined(value)) {
            return T.notPassed();
        }
        const inner_value = try fromV8ValueAs(InnerType, Interface, allocator, isolate, context, value);
        return T.passed(inner_value);
    }

    // A dictionary (WebIDL 3.2.18): a struct that SAYS it is one
    // (interface.isDictionaryType). Any other struct reaching here is a type
    // the binding has no conversion for, and a compile error says which.
    if (type_info == .@"struct") {
        if (comptime !interface_mod.isDictionaryType(T)) @compileError("not a WebIDL dictionary (no `pub const webidl_dictionary`), and no other conversion takes it: " ++ @typeName(T));

        // WebIDL 3.2.18 steps 1-3: "If jsDict is not undefined, null or an
        // Object, throw a TypeError"; undefined and null are a dictionary
        // whose every member reads as undefined - its defaults, as `{}`
        // gives them. (Null for an optional dictionary argument now reaches
        // here instead of reading as not passed; a union's dictionary arm
        // takes null and undefined the same way, 3.2.25 step 4.)
        const object: ?*v8.Object = if (v8.v8_Value_IsObject(value))
            @as(*v8.Object, @ptrCast(value))
        else if (v8.v8_Value_IsNullOrUndefined(value))
            null
        else
            return ConversionError.TypeError;

        var result: T = undefined;
        const members = comptime dictionaryMemberOrder(T);
        // A member that fails to convert - its Get threw, its value is the
        // wrong type, a restricted float is NaN - ends the conversion with
        // the members before it converted: they are freed here, as
        // `interface.freeConvertedArg` frees a whole dictionary (what each
        // allocated, and an `any` member's handle). Kept, a RequestInit
        // whose `duplex` was missing leaked its body's copy.
        var converted: usize = 0;
        errdefer freeConvertedMembers(T, allocator, &result, converted);
        inline for (members) |field| {
            // Special handling for 'base' field in dictionary inheritance
            // In WebIDL, child dictionaries inherit parent fields directly on the object
            // e.g., { bubbles: true, oldVersion: 1 } not { base: { bubbles: true }, oldVersion: 1 }
            if (comptime std.mem.eql(u8, field.name, "base")) {
                const field_type_info = @typeInfo(field.type);
                if (field_type_info == .@"struct") {
                    // Recursively extract parent dictionary fields from the same object
                    @field(result, field.name) = try fromV8Value(
                        field.type,
                        allocator,
                        isolate,
                        context,
                        value, // Pass the same object, not a nested property
                    );
                    converted += 1;
                    continue;
                }
            }

            // Get property name
            const field_name_str = v8.v8_String_NewFromUtf8(
                isolate,
                field.name.ptr,
                @intCast(field.name.len),
            );
            defer if (field_name_str) |n| v8.v8_String_Dispose(n);

            // Get property value from object - or, for an undefined or null
            // dictionary, undefined (a Global of our own, as Get's is).
            const field_v8_opt = if (object) |o|
                v8.v8_Object_Get(o, context, @ptrCast(field_name_str))
            else
                v8.v8_Undefined(isolate);

            if (field_v8_opt) |field_v8| {
                // Get made this handle for the member, and it is released when
                // the member's conversion copied out of it - the rule the
                // binding applies to arguments. Kept, an object member (a
                // Headers, a signal) pinned its page. A sequence member never
                // refers to it either: its elements are read through handles
                // of their own (v8_Array_Get) - kept, StructuredSerializeOptions'
                // `transfer` leaked one per postMessage(message, options).
                const member_handle_released = comptime interface_mod.argHandleIsCopied(field.type) or isSequenceMember(field.type);
                // A member that converted to a platform object hands the
                // handle to the binding call's roots instead
                // (`releaseOrKeepForCall`): a later member's getter can
                // delete the member and collect, while the call holds it.
                var member_handle_kept = false;
                _ = &member_handle_kept;
                defer if (member_handle_released and !member_handle_kept) v8.v8_Value_Dispose(field_v8);
                // Step 4.1.4.4: "Otherwise, if jsMemberValue is undefined and
                // member is required, then throw a TypeError." Codegen emits a
                // required member as the one kind of field with no default
                // (every other member is `?T = null`). It converted undefined
                // instead - 0, "undefined".
                if (comptime isRequiredMember(field)) {
                    if (v8.v8_Value_IsUndefined(field_v8)) {
                        if (!member_handle_released) v8.v8_Value_Dispose(field_v8);
                        return ConversionError.TypeError;
                    }
                }
                // WebIDL 3.2.18: a member is present unless it is undefined.
                // An `any` member present as null is the value null
                // (`any_members`); converted as an optional, it would read as
                // not present.
                const is_any_member = comptime isAnyMember(T, field.name);
                const null_converts_by_type = comptime presentNullConvertsByType(T, field);
                if (is_any_member and v8.v8_Value_IsNull(field_v8)) {
                    // Nothing keeps the handle Get made (the defer above
                    // releases it only for a copying conversion).
                    if (!member_handle_released) v8.v8_Value_Dispose(field_v8);
                    @field(result, field.name) = runtime.JSValue.jsNull;
                } else if (null_converts_by_type and v8.v8_Value_IsNull(field_v8)) {
                    // A present null of a member whose type is not nullable:
                    // the value null, converted by that type (WebIDL 3.2.18
                    // step 4.1.4.3). Null is a primitive: nothing keeps the
                    // handle. An [EnforceRange] or [Clamp] member's null is
                    // ToNumber's 0 - in range, and clamped to itself.
                    const Payload = @typeInfo(field.type).optional.child;
                    const converted_null = fromV8ValueAs(Payload, comptime structMemberInterface(T, Interface, field.name), allocator, isolate, context, field_v8);
                    if (!member_handle_released) v8.v8_Value_Dispose(field_v8);
                    @field(result, field.name) = try converted_null;
                } else if (comptime interface_mod.argumentHandleIsKeptInValue(field.type)) {
                    // An `any` member, an `object` arm or a buffer source:
                    // kept only when the value still refers to it (a `.handle`
                    // JSValue, a buffer source's reference); a primitive was
                    // copied out, and its handle goes now - the rule the
                    // binding applies to such an argument. A buffer source's
                    // goes when the dictionary is freed (`freeConvertedArg`).
                    const member = fromV8Value(field.type, allocator, isolate, context, field_v8) catch |err| {
                        v8.v8_Value_Dispose(field_v8);
                        return err;
                    };
                    @field(result, field.name) = member;
                    // A union's platform object arm keeps it for the call.
                    if (interface_mod.keptArgumentHandle(field.type, member) != @as(?*anyopaque, @ptrCast(field_v8))) try releaseOrKeepForCall(field.type, member, isolate, field_v8);
                } else if (comptime memberIntegerConversion(T, field.name) != .modulo) {
                    // An [EnforceRange] or [Clamp] member: its branch of
                    // ConvertToInt, on the number before it wraps.
                    @field(result, field.name) = try fromV8ValueInteger(
                        field.type,
                        comptime memberIntegerConversion(T, field.name),
                        allocator,
                        isolate,
                        context,
                        field_v8,
                    );
                } else {
                    // Convert field value - an interface-typed member to the
                    // interface `interface_members` names.
                    const member = fromV8ValueAs(
                        field.type,
                        comptime structMemberInterface(T, Interface, field.name),
                        allocator,
                        isolate,
                        context,
                        field_v8,
                    ) catch |err| {
                        // A strict callback conversion adopts its input only
                        // on success. Ordinary copying members already have
                        // the defer above; unknown types keep the safe default.
                        if (comptime callbackConversionAdoptsInput(field.type) and !member_handle_released)
                            v8.v8_Value_Dispose(field_v8);
                        return err;
                    };
                    @field(result, field.name) = member;
                    if (member_handle_released) {
                        // The copied rule's handle, released at the scope's
                        // end - unless the member is a platform object, whose
                        // wrapper stays alive until the binding call returns
                        // (dom_algorithm.keepForCall, which takes the handle
                        // whether or not it can keep it).
                        if (comptime mayHoldPlatformObject(field.type)) {
                            if (holdsPlatformObject(field.type, member)) {
                                member_handle_kept = true;
                                try dom_algorithm.keepForCall(isolate, field_v8);
                            }
                        }
                    } else if (interface_mod.conversionLeavesInputHandle(field.type, member, field_v8)) {
                        // A member that converted to nothing - absent or null,
                        // a callback member's included - leaves Get's handle
                        // referred to by nothing (`conversionLeavesHandle`):
                        // QueuingStrategy's absent `size` kept one per
                        // strategy. A union's platform object arm keeps it
                        // for the call.
                        try releaseOrKeepForCall(field.type, member, isolate, field_v8);
                    }
                }
                converted += 1;
                // A restricted `double` or `float` member: NaN and the
                // infinities are a TypeError, as part of this member's
                // conversion - before the next member is read.
                if (comptime isRestrictedMember(T, field.name)) try requireFinite(field.type, @field(result, field.name));
                // A ByteString member (`byte_string_members`, RequestInit's
                // method): a code unit above 0xFF is a TypeError, likewise.
                if (comptime isByteStringMember(T, field.name)) try encodeByteStringOwned(field.type, allocator, &@field(result, field.name));
                // An `object` member (`object_members`, StructuredSerializeOptions'
                // `transfer`): a value that is not an Object is a TypeError.
                if (comptime isObjectMember(T, field.name)) try requireObject(field.type, @field(result, field.name));
            } else {
                // Get returns an empty handle only when it THREW (an absent
                // member reads as undefined, handled above): WebIDL § 3.2.18
                // "Let jsMemberValue be ? Get(jsDict, key)" - the conversion
                // is abrupt and the exception is already pending.
                return ConversionError.ExceptionPending;
            }
        }
        return result;
    }

    // Handle void (used for no-argument constructors)
    if (T == void) {
        // Void doesn't need conversion from V8
        return {};
    }

    // Handle primitive and special types using if-chain to avoid compile errors
    if (T == runtime.Boolean) return fromV8Boolean(isolate, value);
    if (T == runtime.Long) return try fromV8Long(context, value);
    if (T == runtime.UnsignedLong) return try fromV8UnsignedLong(context, value);
    if (T == runtime.LongLong) return try fromV8LongLong(context, value);
    if (T == runtime.UnsignedLongLong) return try fromV8UnsignedLongLong(context, value);
    if (T == u64) return try fromV8UnsignedLongLong(context, value);
    if (T == runtime.Double) return try fromV8Double(context, value);
    if (T == runtime.Float) return try fromV8Float(context, value);
    if (T == runtime.DOMString) {
        // Use ToString coercion for all values except Symbol (WebIDL standard behavior)
        if (v8.v8_Value_IsSymbol_Local(@ptrCast(value))) {
            return ConversionError.TypeError;
        }
        const string = v8.v8_Value_ToString(value, context) orelse return ConversionError.TypeError;
        // OWNED; fromV8String copies its characters and keeps nothing of it.
        defer v8.v8_String_Dispose(string);
        return try fromV8String(allocator, isolate, context, string);
    }
    if (T == runtime.Any) return fromV8Any(value);

    // Handle V8-specific JSValue (type-safe JavaScript value wrapper)
    // Note: This is the V8-specific JSValue from engines/v8/js_value.zig
    if (T == JSValue) {
        return try fromV8ValueTyped(value, isolate, context);
    }

    // Handle V8-specific OptionalJSValue (for optional 'any' parameters)
    if (T == OptionalJSValue) {
        if (v8.v8_Value_IsNullOrUndefined(value)) {
            return OptionalJSValue.notPassed;
        }
        return OptionalJSValue.fromValue(try fromV8ValueTyped(value, isolate, context));
    }

    // Handle engine-agnostic runtime.OptionalJSValue
    if (T == runtime.OptionalJSValue) {
        if (v8.v8_Value_IsNullOrUndefined(value)) {
            return runtime.OptionalJSValue.notPassed;
        }
        return runtime.OptionalJSValue.fromValue(try fromV8Value(runtime.JSValue, allocator, isolate, context, value));
    }

    if (T == *const anyopaque) {
        // ============================================================================
        // POINTER TAGGING DOCUMENTATION
        // ============================================================================
        //
        // ## Overview
        //
        // This is the PRODUCER side of the pointer tagging contract. When converting
        // V8 values to `*const anyopaque`, we tag the returned pointer so consumers
        // can safely determine what type of pointer they received.
        //
        // ## Why Tagging is Necessary
        //
        // Dictionary fields and WebIDL 'any' type parameters are declared as
        // `*const anyopaque` in Zig. Without tagging, consumers cannot distinguish:
        // - A V8 Local<Value> handle (temporary, for primitives/strings)
        // - A V8 Global<Value> handle (persisted, for functions/objects)
        // - A Zig *runtime.Instance (wrapped interface, not a V8 pointer at all!)
        //
        // CRITICAL: If a V8 object wraps a Zig instance, we MUST return the Instance
        // pointer, NOT the V8 pointer. Otherwise, callers casting to *runtime.Instance
        // will crash by interpreting V8 memory as Zig structs.
        //
        // ## Tagging Contract
        //
        // **PRODUCER (here in fromV8Value):**
        // - Tags ALL `*const anyopaque` return values using TaggedPointer.init()
        // - Detection logic:
        //   1. If V8 object with internal fields → extract Instance, tag as .runtime_instance
        //   2. If function/object needing persistence → create Global, tag as .global_handle
        //   3. Otherwise → tag Local handle as .local_value
        //
        // **CONSUMERS (engine.zig, binding.zig, impl code):**
        // - MUST use TaggedPointer.fromRaw() or untagPointer() before using the pointer
        // - Check the tag to determine how to handle:
        //   - .runtime_instance: Cast to *runtime.Instance, use directly
        //   - .global_handle/.local_value: Cast to V8 FFI type, call V8 APIs
        //   - .untagged: Legacy compatibility (assume V8 Local handle)
        //
        // ## V8 Handle Lifetimes
        //
        // - Local<Value>: Stack-bound to current HandleScope, becomes invalid when scope ends
        // - Global<Value>: Persists until explicitly disposed, safe across scopes
        // - Functions/objects stored for later callback MUST use Global handles
        // - Primitives are safe as Local (V8 copies values internally)
        //
        // ## Example Consumer Code
        //
        // ```zig
        // fn processAnyValue(tagged_ptr: *const anyopaque) void {
        //     const tagged = TaggedPointer.fromRaw(@intFromPtr(tagged_ptr));
        //     switch (untagged.tag) {
        //         .runtime_instance => {
        //             const instance: *runtime.Instance = @ptrCast(@alignCast(untagged.ptr));
        //             // Use as Zig instance...
        //         },
        //         .global_handle, .local_value, .untagged => {
        //             const v8_value: *ffi.Value = @ptrCast(untagged.ptr);
        //             // Call V8 FFI functions...
        //         },
        //     }
        // }
        // ```
        //
        // ============================================================================

        const TaggedPointer = pointer_tag.TaggedPointer;

        // Step 1: Check if V8 object wraps a Zig instance
        // Detection: a wrapper reaches its Zig instance through its anchor
        if (v8.v8_Value_IsObject(value)) {
            const obj: *v8.Object = @ptrCast(value);
            // The binding's one read of a platform object's instance (its
            // wrapper's anchor's: platform_anchor.zig).
            if (v8.v8_Object_Instance(obj)) |internal_ptr| {
                // TAGGING: .runtime_instance - this is a Zig object, NOT a V8 handle
                // Consumer MUST NOT pass this to V8 FFI functions!
                DebugAssertions.logTaggedPointerCreation(@ptrCast(internal_ptr), .runtime_instance);
                return TaggedPointer.init(internal_ptr, .runtime_instance).toConstPtr();
            }
            // No instance (no platform object, or a severed wrapper) - fall
            // through
        }

        // Step 2: Create WEAK Global handle for functions/objects needing persistence
        // NOTE: Local handles become invalid when HandleScope ends
        //
        // MEMORY MANAGEMENT: We use weak Global handles (not strong) because:
        // - Strong handles require manual disposal → causes memory leaks if forgotten
        // - Weak handles let V8 GC clean them up when JS no longer references them
        // - This matches JavaScript semantics: object is kept alive by JS references
        //
        // The weak handle with null callback means:
        // - Handle survives HandleScope (essential for callbacks stored in dictionaries)
        // - V8 can GC the value when no JS references remain
        // - No Zig-side cleanup callback needed (we don't track these handles)
        if (v8.v8_Value_IsFunction(value) or v8.v8_Value_IsObject(value)) {
            if (v8.v8_Value_ToWeakGlobal(isolate, @ptrCast(value), null, null)) |global| {
                // TAGGING: .global_handle - V8 Global<Value>* (weak), survives HandleScope
                // Consumer: untag before V8 FFI, V8 GC handles disposal
                DebugAssertions.logTaggedPointerCreation(@ptrCast(global), .global_handle);
                return TaggedPointer.init(global, .global_handle).toConstPtr();
            }
            // Global creation failed (OOM), fall through to Local
        }

        // Step 3: Return Local handle for primitives
        // TAGGING: .local_value - V8 Local<Value>*, temporary handle
        // Consumer: untag before V8 FFI, only valid within current HandleScope
        DebugAssertions.logTaggedPointerCreation(@ptrCast(@constCast(value)), .local_value);
        return TaggedPointer.init(@ptrCast(@constCast(value)), .local_value).toConstPtr();
    }

    // Handle pointer types that might be generated by codegen for buffer sources
    // This catches things like *ArrayBuffer, *TypedArray, etc.
    if (type_info == .pointer and type_info.pointer.size == .one) {
        const ChildType = type_info.pointer.child;
        const child_info = @typeInfo(ChildType);

        // A BOXED dictionary member: codegen types a member whose type is
        // its own dictionary as a pointer (a struct cannot contain itself;
        // the dictionary's `boxed_members` - RouterCondition's `not`). It
        // converts as its dictionary, into a box made with the argument's
        // allocator; `interface.freeConvertedArg` frees the pointee's
        // members and then the box, with the dictionary. A failure inside
        // frees what the pointee's conversion made (its own errdefer) and
        // the box here.
        if (comptime interface_mod.isDictionaryType(ChildType)) {
            const boxed = allocator.create(ChildType) catch return ConversionError.OutOfMemory;
            errdefer allocator.destroy(boxed);
            boxed.* = try fromV8Value(ChildType, allocator, isolate, context, value);
            return boxed;
        }

        // Check if child type is a struct (like ArrayBuffer)
        if (child_info == .@"struct") {
            // For now, return TypeError - buffer source conversion requires
            // special V8 API calls that aren't yet implemented
            // TODO: Implement V8 ArrayBuffer/TypedArray extraction
            return ConversionError.TypeError;
        }
    }

    // If we get here, it's an unsupported type
    @compileError("Unsupported type for V8 conversion: " ++ @typeName(T));
}

// ============================================================================
// Zig to JavaScript (Runtime → V8)
// ============================================================================

/// A new V8 string of the code units `bytes` encodes. A Zig string from
/// script is WTF-8: fromV8Value writes a JavaScript string with WriteUtf8
/// and no REPLACE_INVALID_UTF8, so an unpaired surrogate arrives as its
/// three-byte form (ED A0..BF xx), and a DOMString keeps it. V8's UTF-8
/// decoder would make each of those bytes a U+FFFD, so a string holding a
/// surrogate code point is made from its UTF-16 instead - the decode
/// value_operations.ownHandle does for the protocol's own copies. Every other
/// string (ASCII, well-formed UTF-8) keeps String::NewFromUtf8. A new Global
/// the caller owns; null when V8 refuses it (longer than String::kMaxLength).
pub fn newStringFromWtf8(isolate: *v8.Isolate, bytes: []const u8) ?*v8.Value {
    if (bytes.len == 0) return @ptrCast(v8.v8_String_Empty(isolate));
    if (value_operations.hasSurrogateCodePoint(bytes)) return value_operations.stringFromWtf8(isolate, bytes) catch null;
    return @ptrCast(v8.v8_String_NewFromUtf8(isolate, bytes.ptr, @intCast(bytes.len)));
}

/// WebIDL 3.2.11, ByteString to ECMAScript: byte n becomes code unit n.
/// The IDL metadata selects this, never the Zig type (USVString is also a
/// byte slice). The returned Global<Value> is the caller's, including null.
pub fn byteStringToV8(comptime T: type, isolate: *v8.Isolate, value: T) ConversionError!*v8.Value {
    if (@typeInfo(T) == .optional) {
        if (value) |bytes| return byteStringToV8(@typeInfo(T).optional.child, isolate, bytes);
        return v8.v8_Null(isolate) orelse ConversionError.OutOfMemory;
    }
    if (T != []const u8 and T != []u8) @compileError("ByteString result must be a byte slice");
    if (value.len > std.math.maxInt(c_int)) return ConversionError.StringError;
    var small: [256]u16 = undefined;
    // A longer one's code units on libc's heap: no allocator is in reach of
    // a return conversion, and std.heap.page_allocator mapped a page per call.
    const alloc = @import("protocol_agents.zig").allocatorOf(isolate);
    const units = if (value.len <= small.len) small[0..value.len] else try alloc.alloc(u16, value.len);
    defer if (value.len > small.len) alloc.free(units);
    for (value, units) |byte, *unit| unit.* = byte;
    return v8.v8_Value_StringFromTwoByte(isolate, units.ptr, @intCast(units.len)) orelse ConversionError.StringError;
}

/// Convert Zig DOMString to V8 String (its code units kept: newStringFromWtf8).
pub fn toV8String(
    isolate: *v8.Isolate,
    value: runtime.DOMString,
) *v8.String {
    // Get string slice from DOMString
    const slice = switch (value) {
        .empty => "",
        .interned => |s| s,
        .owned => |s| s,
    };

    const string = newStringFromWtf8(isolate, slice) orelse {
        // Fallback to empty string if creation fails
        return v8.v8_String_Empty(isolate).?;
    };
    return @ptrCast(string);
}

/// Convert Zig boolean to V8 Boolean
pub fn toV8Boolean(
    isolate: *v8.Isolate,
    value: runtime.Boolean,
) *v8.Boolean {
    // Use v8_Boolean_New to create a proper V8 Boolean
    const v8_bool = v8.v8_Boolean_New(isolate, value) orelse invariant.fail(@src(), "an isolate always has true and false");
    return @ptrCast(v8_bool);
}

/// Convert Zig i32 (long) to V8 Number
pub fn toV8Long(
    isolate: *v8.Isolate,
    value: runtime.Long,
) *v8.Number {
    return v8.v8_Number_New(isolate, @floatFromInt(value));
}

/// Convert Zig u32 (unsigned long) to V8 Number
pub fn toV8UnsignedLong(
    isolate: *v8.Isolate,
    value: runtime.UnsignedLong,
) *v8.Number {
    return v8.v8_Number_New(isolate, @floatFromInt(value));
}

/// Convert Zig i64 (long long) to V8 Number
pub fn toV8LongLong(
    isolate: *v8.Isolate,
    value: runtime.LongLong,
) *v8.Number {
    return v8.v8_Number_New(isolate, @floatFromInt(value));
}

/// Convert Zig u64 (unsigned long long) to V8 Number
pub fn toV8UnsignedLongLong(
    isolate: *v8.Isolate,
    value: runtime.UnsignedLongLong,
) *v8.Number {
    return v8.v8_Number_New(isolate, @floatFromInt(value));
}

/// Convert Zig f64 (double) to V8 Number
pub fn toV8Double(
    isolate: *v8.Isolate,
    value: runtime.Double,
) *v8.Number {
    return v8.v8_Number_New(isolate, value);
}

/// Convert Zig f32 (float) to V8 Number
pub fn toV8Float(
    isolate: *v8.Isolate,
    value: runtime.Float,
) *v8.Number {
    return v8.v8_Number_New(isolate, @floatCast(value));
}

/// Convert runtime.Any (opaque pointer) to V8 Value
pub fn toV8Any(value: runtime.Any) *v8.Value {
    return @ptrCast(@alignCast(value));
}

/// Convert runtime.Object (opaque pointer) to V8 Object
pub fn toV8Object(value: runtime.Object) *v8.Object {
    return @ptrCast(@alignCast(value));
}

/// Convert Zig undefined to V8 Undefined
pub fn toV8Undefined(isolate: *v8.Isolate) *v8.Value {
    return v8.v8_Undefined(isolate) orelse invariant.fail(@src(), "an isolate always has undefined"); // Undefined always succeeds
}

/// Convert Zig null to V8 Null
pub fn toV8Null(isolate: *v8.Isolate) *v8.Value {
    return v8.v8_Null(isolate) orelse invariant.fail(@src(), "an isolate always has null"); // Null always succeeds
}

/// Convert Zig enum to V8 String (for WebIDL enums): WebIDL 3.2.24, "the
/// result of converting an IDL enumeration type value to an ECMAScript value
/// is the String value that represents the same sequence of code units as
/// the enumeration value" - `idlEnumValue`.
pub fn enumToV8String(comptime T: type, isolate: *v8.Isolate, value: T) *v8.Value {
    const string = idlEnumValue(T, value);
    if (v8.v8_String_NewFromUtf8(isolate, string.ptr, @intCast(string.len))) |str| {
        return @ptrCast(str);
    }
    return v8.v8_Undefined(isolate) orelse invariant.fail(@src(), "an isolate always has undefined");
}

/// Convert Zig sequence to V8 Array
pub fn toV8Sequence(
    comptime T: type,
    isolate: *v8.Isolate,
    context: *v8.Context,
    slice: []const T,
) ConversionError!*v8.Array {
    const array = v8.v8_Array_New(isolate, @intCast(slice.len));
    errdefer v8.v8_Array_Dispose(array);

    for (slice, 0..) |item, i| {
        const v8_value = try toV8Value(T, isolate, context, item);
        // Released once the array has it, when it was made here
        // (`memberValueIsOwned`, the rule every value put into an object
        // follows: a string, a number, a nested dictionary or sequence; a
        // union element by its active member - URLPattern exec()'s inputs, a
        // sequence<URLPatternInput>, leaked its String every call; an `any`
        // element by its arm); kept - a wrapper, an impl's handle - otherwise.
        // Asked of the type alone, runtime.JSValue read as a union of its arms
        // and released a sequence<any> element's handle, the impl's.
        defer if (memberValueIsOwned(T, item)) v8.v8_Value_Dispose(v8_value);
        // Another world's object as this world's (`memberAcrossWorlds`).
        const across = try memberAcrossWorlds(T, item, isolate, context, v8_value);
        defer if (across) |made| v8.v8_Value_Dispose(made);
        _ = v8.v8_Array_Set(array, context, @intCast(i), across orelse v8_value);
    }

    return array;
}

/// Convert WebIDL record<K,V> to V8 Object
pub fn toV8Record(
    comptime K: type,
    comptime V: type,
    isolate: *v8.Isolate,
    context: *v8.Context,
    rec: runtime.record(K, V),
) ConversionError!*v8.Object {
    // CROSS-REALM SUPPORT: Create object in specified context for correct prototype chain
    const object = v8.v8_Object_NewInContext(context) orelse return ConversionError.OutOfMemory;
    errdefer v8.v8_Object_Dispose(object);

    for (rec.entries) |entry| {
        const key_str = if (K == runtime.DOMString)
            toV8String(isolate, entry.key)
        else
            // For ByteString/USVString, convert to string.
            //
            // `interned`, not `owned`: entry.key is borrowed from rec.entries and
            // outlives nothing here. Claiming ownership of it made this DOMString
            // responsible for freeing the record's own key - the exact confusion
            // that `owned: []const u8` used to permit silently.
            // TODO: Proper conversion for different string types
            toV8String(isolate, runtime.DOMString.initInterned(entry.key));

        const value_v8 = try toV8Value(V, isolate, context, entry.value);
        // Another world's object as this world's (`memberAcrossWorlds`).
        const across = try memberAcrossWorlds(V, entry.value, isolate, context, value_v8);
        defer if (across) |made| v8.v8_Value_Dispose(made);
        _ = v8.v8_Object_Set(object, context, @ptrCast(key_str), across orelse value_v8);
    }

    return object;
}

/// ALLOWLIST: a callback value's conversion (runtime.BorrowedCallbackFunction,
/// BorrowedCallbackInterface) IS its input Global on success (freed with the
/// value, interface.freeConvertedArg), and holds nothing when it fails.
/// Unknown pointer and aggregate types remain false; nullable callbacks have
/// the same rule.
pub fn callbackConversionAdoptsInput(comptime T: type) bool {
    if (T == runtime.BorrowedCallbackFunction or T == runtime.BorrowedCallbackInterface) return true;
    const info = @typeInfo(T);
    if (info == .optional) return callbackConversionAdoptsInput(info.optional.child);
    return false;
}

/// Whether `T` is a dictionary as toV8Value converts one: a struct that is
/// none of the special struct types (an interface, an optional argument, an
/// ArrayBufferView) - its conversion is an object made for the call.
fn isDictionaryValue(comptime T: type) bool {
    @setEvalBranchQuota(100_000);
    return interface_mod.isDictionaryType(T);
}

/// Whether toV8Value(T, ...) of EVERY value of type `T` is a Global made for
/// the call: what `interface.getterValueIsOwned` allows (numbers, booleans,
/// strings, enums, their nullable forms), a nested dictionary (an object made
/// here) and a sequence or record (an array or object made here). The type
/// half of `memberValueIsOwned`, which the converters ask: a type whose
/// values convert differently - a union, a webidl.Opt, an `any` - answers
/// false here and is decided there, by its value.
fn dictionaryMemberValueIsOwned(comptime T: type) bool {
    @setEvalBranchQuota(100_000);
    if (interface_mod.getterValueIsOwned(T)) return true;
    if (isDictionaryValue(T)) return true;
    const info = @typeInfo(T);
    if (info == .pointer and info.pointer.size == .slice) return true;
    if (info == .optional) return dictionaryMemberValueIsOwned(info.optional.child);
    return false;
}

/// Whether toV8Value(runtime.JSValue, ...) of `value` makes a Global for the
/// call, which the converter releases once the object it is put in has it:
/// an ALLOWLIST of the arms converted by making one - undefined, null, a
/// boolean, a number, a string (toV8Undefined, toV8Null, toV8Boolean,
/// v8_Number_New and newStringFromWtf8 each make a Global). A `.handle` is
/// the impl's own handle and an `.instance` converts to its wrapper, the
/// wrapper cache's: releasing either is a use-after-free, so they are kept,
/// and so is any arm not named here (tests/v8/record_value_ownership_test.zig
/// pins the default). A JSValue's TYPE cannot answer this, which is why
/// `dictionaryMemberValueIsOwned(runtime.JSValue)` keeps them all: a record
/// of them - URLPattern exec()'s groups - leaked one Global per entry.
pub fn jsValueConversionIsFresh(value: runtime.JSValue) bool {
    return switch (value) {
        .undefined, .null, .boolean, .number, .string => true,
        .handle, .instance => false,
    };
}

/// Whether toV8Value treats `T` as a webidl.Opt - the test its Opt branch
/// makes, so that this answers for exactly the values that branch converts.
fn isOptValue(comptime T: type) bool {
    return @typeInfo(T) == .@"struct" and @hasDecl(T, "notPassed") and
        @hasDecl(T, "wasPassed") and @hasDecl(T, "getValue");
}

/// Whether toV8Value converts a `T` by its generic union branch - the active
/// member as a value of its own type. The unions it converts by a branch of
/// their own (both JSValues and OptionalJSValues, a DOMString, an
/// ArrayBufferView) are not: their arms are representations, and read as
/// members, runtime.JSValue's `.handle` (a plain struct) looked like a
/// dictionary made for the call. A BufferSource has its own branch too: its
/// `.array_buffer` arm is a pointer, which the generic branch made undefined.
fn convertsByActiveMember(comptime T: type) bool {
    if (@typeInfo(T) != .@"union") return false;
    inline for (.{ JSValue, OptionalJSValue, runtime.JSValue, runtime.OptionalJSValue, runtime.DOMString, typedefs.ArrayBufferView, typedefs.BufferSource }) |Own| {
        if (T == Own) return false;
    }
    return true;
}

/// Whether toV8Value(T, ..., value) of a value it puts INTO an object or array
/// it is building - a dictionary member, a sequence element, a record's key or
/// value - is a Global made for this conversion, which the converter releases
/// once CreateDataProperty (v8_Object_CreateDataProperty, v8_Array_Set) has
/// defined the property: V8 copies the value into the object, so the Global
/// made only to pass it is the converter's, and kept it is one per member per
/// call for the agent's life.
///
/// An ALLOWLIST read off the VALUE, because a type cannot answer for a union,
/// a webidl.Opt or an `any` (docs/lessons/architecture-a-jsvalue-s-type-
/// cannot-say-whether-its-conversion-is-fresh.md). Each arm is toV8Value's
/// own branch for the value:
///
/// - a runtime.JSValue: its arm (`jsValueConversionIsFresh`): undefined, null,
///   a boolean, number or string are made here; a `.handle` is the impl's and
///   an `.instance` the wrapper cache's wrapper - kept. A
///   runtime.OptionalJSValue not passed is a fresh undefined (toV8Undefined),
///   passed it is its JSValue. The V8 adapter's own JSValue types stay kept.
/// - a type every value of which is made here (`dictionaryMemberValueIsOwned`:
///   a number, boolean, string or enum, a dictionary, a sequence or record).
/// - a webidl.Opt: not passed, the undefined toV8Undefined makes; passed, its
///   inner value's answer. (A dictionary member not passed is no property at
///   all, so nothing is made for it there.)
/// - an optional: null is the Null toV8Null makes; otherwise its child's
///   answer - a ?(DOMString or object) member by its active member.
/// - a union toV8Value converts by its active member (`unionValueIsOwned`).
/// - a BufferSource (`bufferSourceConversionIsFresh`): an ArrayBuffer made in
///   Zig is a new ArrayBuffer; one converted from a JavaScript object, and an
///   ArrayBufferView, is that object - kept.
/// - `void`, a union's `undefined` member (`(Event or undefined)`): the
///   Undefined toV8Undefined makes.
///
/// Anything else - a platform object's wrapper, an `*anyopaque`, a member type
/// not named - answers false: the handle is kept, the safe default
/// (tests/v8/dictionary_member_ownership_test.zig pins it). Codex row 41 Q21:
/// by type alone every union, Opt and `any` member was kept, and
/// Sanitizer.get() leaked 5,687 Globals on sanitizer-config.html.
pub fn memberValueIsOwned(comptime T: type, value: T) bool {
    @setEvalBranchQuota(100_000);
    if (comptime T == JSValue or T == OptionalJSValue) return false;
    // A union's `undefined` member (codegen's `void` field): toV8Value's
    // void branch makes an Undefined for it (toV8Undefined: a Global).
    if (comptime T == void) return true;
    if (comptime T == runtime.JSValue) return jsValueConversionIsFresh(value);
    if (comptime T == runtime.OptionalJSValue) return switch (value) {
        .not_passed => true,
        .passed => |passed| jsValueConversionIsFresh(passed),
    };
    if (comptime T == typedefs.BufferSource) return bufferSourceConversionIsFresh(value);
    if (comptime dictionaryMemberValueIsOwned(T)) return true;
    if (comptime isOptValue(T)) {
        if (!value.wasPassed()) return true;
        return memberValueIsOwned(@TypeOf(value.getValue()), value.getValue());
    }
    const info = @typeInfo(T);
    if (comptime info == .optional) {
        const child = value orelse return true;
        return memberValueIsOwned(info.optional.child, child);
    }
    if (comptime convertsByActiveMember(T)) return unionValueIsOwned(T, value);
    return false;
}

/// Whether toV8Value's result for a `T` returned by an operation is the
/// binding's to release: a dictionary's object is made for the call.
pub fn dictionaryValueIsOwned(comptime T: type) bool {
    return isDictionaryValue(T);
}

/// Release what a dictionary an operation RETURNED hands over with its
/// JavaScript values: each runtime.JSValue member's `.handle` (a member of
/// its inherited dictionary included), once toV8Value has built the object
/// from it - or failed to.
///
/// The rule: a JSValue member of a returned dictionary is handed to the
/// binding with engine.Owned.take(), exactly as a JSValue result is
/// (convertReturnValue's runtime.JSValue case), so the binding owns it.
/// toV8Value cannot know that - a `.handle` member of a dictionary it
/// converts anywhere else is the impl's own (`memberValueIsOwned`) - so it
/// keeps it, and V8 has copied the value into the object by the time this
/// runs. Kept, NavigationResult's committed and finished promises leaked two
/// Globals per navigation API call: 1,154 of the 1,170 leaks under leaks
/// --atExit over navigation-api/ (lane leaks5).
///
/// Every other arm is not a hold: undefined, null, a boolean, a number and
/// a string are values, and an `.instance` converts to the wrapper cache's
/// wrapper. A member not set (null, an Opt not passed) holds nothing.
///
/// A nested dictionary's members follow the same rule, at any depth and
/// through an optional (`releaseReturnedMember`): its object is made inside
/// the outer one, and what the impl handed over in it is the binding's too.
///
/// Audited 2026-10-18, again 2026-11-28 (lane webauthn1): NavigationResult
/// hands a `.handle`
/// over, and PublicKeyCredential.getClientExtensionResults()'s
/// AuthenticationExtensionsClientOutputs does, nested: largeBlob's `blob`
/// and getCredBlob are handed over (engine.Owned.take()); its prf results are
/// BufferSources made in Zig, new ArrayBuffers the member conversion
/// releases (`bufferSourceConversionIsFresh`), not handles. The other
/// returned dictionaries with a runtime.JSValue member (EffectTiming,
/// ComputedEffectTiming, MediaTrackCapabilities, MediaTrackSettings) are
/// NotImplemented. (A [Default] toJSON returns no record since lane
/// codegen1: the binding reads each attribute through its getter path,
/// interface.zig `defaultToJson`.) An impl must never put a handle it keeps into one: hand over a hold
/// (engine.retainValue(...).take()).
/// tests/v8/returned_dictionary_handles_test.zig pins it.
pub fn releaseReturnedDictionaryHandles(comptime T: type, value: T) void {
    @setEvalBranchQuota(100_000);
    if (comptime !isDictionaryValue(T)) return;
    inline for (zig017FieldsOfType(T)) |field| {
        const field_value = @field(value, field.name);
        if (comptime isInheritedDictionaryField(field)) {
            releaseReturnedDictionaryHandles(field.type, field_value);
        } else {
            releaseReturnedMember(field.type, field_value);
        }
    }
}

/// One member of a returned dictionary (`releaseReturnedDictionaryHandles`):
/// a runtime.JSValue's `.handle`, through an optional or a webidl.Opt, and
/// a nested dictionary's members, by the same rule (its object is made
/// inside the outer one: AuthenticationExtensionsClientOutputs' largeBlob
/// hands its `blob` over one dictionary down).
fn releaseReturnedMember(comptime M: type, value: M) void {
    if (comptime M == runtime.JSValue) {
        switch (value) {
            .handle => |h| v8.v8_Global_Dispose(@ptrCast(@alignCast(h.ptr))),
            else => {},
        }
    } else if (comptime isDictionaryValue(M)) {
        releaseReturnedDictionaryHandles(M, value);
    } else if (comptime @typeInfo(M) == .optional) {
        if (value) |child| releaseReturnedMember(@typeInfo(M).optional.child, child);
    } else if (comptime isOptValue(M)) {
        if (value.wasPassed()) releaseReturnedMember(@TypeOf(value.getValue()), value.getValue());
    }
}

/// Whether toV8Value(T, ..., value) of a union `T` is a Global made for the
/// call: toV8Value converts the ACTIVE member as a value of its own type, so
/// the member decides, by the rule any value put into an object follows
/// (`memberValueIsOwned`: a string, number, boolean or enum, a dictionary, a
/// sequence; an `object` member by its JSValue arm; a nested union by its own
/// active member). Anything else - an interface member's wrapper (the wrapper
/// cache's), an `object` member's handle, an `*anyopaque` member (converted to
/// its instance's wrapper) - stays kept, the conservative answer. A union
/// toV8Value converts by a branch of its own (a JSValue, a DOMString, an
/// ArrayBufferView) is answered as that value, never as a union of its arms.
pub fn unionValueIsOwned(comptime T: type, value: T) bool {
    if (comptime !convertsByActiveMember(T)) return memberValueIsOwned(T, value);
    if (comptime @typeInfo(T).@"union".tag_type == null) {
        return false;
    } else {
        switch (value) {
            inline else => |payload| {
                const Member = @TypeOf(payload);
                if (comptime Member == *const anyopaque or Member == *anyopaque) return false;
                return memberValueIsOwned(Member, payload);
            },
        }
    }
}

/// Whether the value toV8Value made of a union `T` an operation or a getter
/// RETURNED is the binding's to release once it is set as the call's result:
/// its active member, by the rule that member's type follows returned on its
/// own (lane bind1 batch B, B2 - every union is typed in every position now):
///
/// - a runtime.JSValue member: what the impl returns is the binding's
///   (engine.Owned.take), as a JSValue result is - a handle it hands over, a
///   string, number or boolean made here - except an instance's wrapper, the
///   wrapper cache's (binding_plumbing.convertReturnValue's JSValue branch);
/// - a callback function member: the holder's own handle, BORROWED (an
///   EventHandler getter's rule, binding_plumbing.isOptionalCallbackType);
/// - a nested union: its own active member, by this rule;
/// - anything else as `unionValueIsOwned` answers (a String made for a
///   string member is released, a wrapper is the cache's).
///
/// Before every union was typed, a union's JSValue member was answered
/// "kept" here, and the one impl returning one (ImageData.data) handed back
/// its own hold; it now hands over a hold of its own, as a JSValue getter
/// does.
pub fn unionReturnIsOwned(comptime T: type, value: T) bool {
    // A BufferSource by its own branch (`bufferSourceConversionIsFresh`).
    if (comptime T == typedefs.BufferSource) return bufferSourceConversionIsFresh(value);
    switch (value) {
        inline else => |payload| {
            const Member = @TypeOf(payload);
            if (comptime Member == runtime.JSValue) return payload != .instance;
            if (comptime Member == runtime.BorrowedCallbackFunction or Member == runtime.BorrowedCallbackInterface) return false;
            if (comptime @typeInfo(Member) == .@"union" and convertsByActiveMember(Member)) return unionReturnIsOwned(Member, payload);
            return memberValueIsOwned(Member, payload);
        },
    }
}

/// Free what a union `T` an impl RETURNED owns once its value has been made
/// (`unionReturnIsOwned` released the handle): an owned string member - a
/// DOMString's `.owned` arm (interned and empty strings are not freed). The
/// strings a union returns are the impl's to hand over, as a DOMString
/// result's are (binding_plumbing.finishOperation, finishGetter).
pub fn freeReturnedUnion(comptime T: type, allocator: std.mem.Allocator, value: T) void {
    switch (value) {
        inline else => |payload| {
            const Member = @TypeOf(payload);
            if (comptime Member == runtime.DOMString) {
                var text = payload;
                text.deinit(allocator);
            } else if (comptime Member == runtime.JSValue) {
                if (payload == .string) {
                    var text = payload.string;
                    text.deinit(allocator);
                }
            } else if (comptime @typeInfo(Member) == .@"union" and convertsByActiveMember(Member)) {
                freeReturnedUnion(Member, allocator, payload);
            }
        },
    }
}

/// Whether `field` is a dictionary's inherited dictionary: codegen keeps it
/// in a field named `base` whose type is the inherited dictionary's struct.
/// Only that: JsonLdOptions has a MEMBER named `base` (`USVString? base`).
fn isInheritedDictionaryField(comptime field: Zig017Field) bool {
    return comptime std.mem.eql(u8, field.name, "base") and isDictionaryValue(field.type);
}

/// The String for member `key`, OWNED (v8_String_Dispose) - made BEFORE the
/// member's value is converted. A member that is a platform object converts
/// to its wrapper BORROWED from a droppable reference (a node's slot, a
/// wrapper cache record) that may be all that reaches it, and a key made
/// after it could start the young-generation collection that reclaims the
/// wrapper and empties that handle before CreateDataProperty reads it (lane
/// crashfx1's audit; docs/lessons/architecture-a-borrowed-wrapper-is-
/// droppable-read-it-before-the-next-allocation.md). toV8Record and the map
/// branch make their keys first for the same reason.
pub fn memberKey(isolate: *v8.Isolate, comptime key: []const u8) ConversionError!*v8.String {
    return v8.v8_String_NewFromUtf8(isolate, key.ptr, @intCast(key.len)) orelse ConversionError.OutOfMemory;
}

/// Defines `key` (`memberKey`'s) on `obj` (CreateDataPropertyOrThrow:
/// defined, never assigned, so no setter on Object.prototype runs) as
/// `value`, which the caller keeps. It allocates nothing before reading
/// `value`.
pub fn defineMember(context: *v8.Context, obj: *v8.Object, key: *v8.String, value: *v8.Value) void {
    _ = v8.v8_Object_CreateDataProperty(obj, context, key, value);
}

/// The index of member `name` in dictionary `T`'s `member_defaults` (codegen
/// lists each optional member that has an IDL default), or null.
fn memberDefaultIndex(comptime T: type, comptime name: []const u8) ?usize {
    comptime {
        @setEvalBranchQuota(100_000);
        if (!@hasDecl(T, "member_defaults")) return null;
        for (T.member_defaults, 0..) |entry, index| {
            if (std.mem.eql(u8, entry[0], name)) return index;
        }
        return null;
    }
}

/// Member type `M`'s value type: through a webidl.Opt and an optional.
fn MemberPayload(comptime M: type) type {
    if (isOptValue(M)) return MemberPayload(@FieldType(M, "value"));
    if (@typeInfo(M) == .optional) return MemberPayload(@typeInfo(M).optional.child);
    return M;
}

/// Whether every field of struct `T` has a default, so that `.{}` is a value
/// of it - a dictionary with no required member (WebIDL lets only such a
/// dictionary member default to `{}`).
fn defaultsToEmpty(comptime T: type) bool {
    comptime {
        for (zig017FieldsOfType(T)) |f| {
            if (f.default_value_ptr == null and !isInheritedDictionaryField(f)) return false;
            if (isInheritedDictionaryField(f) and !defaultsToEmpty(f.type)) return false;
        }
        return true;
    }
}

/// The empty value of dictionary `T` (`{}`): every member unset, the
/// inherited dictionary's too.
fn emptyDictionary(comptime T: type) T {
    var result: T = undefined;
    inline for (zig017FieldsOfType(T)) |f| {
        if (comptime isInheritedDictionaryField(f)) {
            @field(result, f.name) = emptyDictionary(f.type);
        } else {
            @field(result, f.name) = f.defaultValue().?;
        }
    }
    return result;
}

/// Member type `M`'s IDL default `default` (a `member_defaults` tag literal)
/// as an ECMAScript value, made for the call (OWNED): WebIDL 2.7 interprets
/// a dictionary member's default as an optional argument's - null, a
/// boolean, a number (the infinities, NaN), a string (an enumeration's value
/// is its string), [] an empty sequence, {} the member dictionary with its
/// own defaults.
fn memberDefaultToV8(comptime M: type, comptime default: anytype, isolate: *v8.Isolate, context: *v8.Context) ConversionError!*v8.Value {
    const D = @TypeOf(default);
    if (comptime @typeInfo(D) == .enum_literal) {
        const tag = comptime @tagName(default);
        if (comptime std.mem.eql(u8, tag, "null")) return toV8Null(isolate);
        if (comptime std.mem.eql(u8, tag, "positive_infinity")) return @ptrCast(v8.v8_Number_New(isolate, std.math.inf(f64)));
        if (comptime std.mem.eql(u8, tag, "negative_infinity")) return @ptrCast(v8.v8_Number_New(isolate, -std.math.inf(f64)));
        if (comptime std.mem.eql(u8, tag, "nan")) return @ptrCast(v8.v8_Number_New(isolate, std.math.nan(f64)));
        if (comptime std.mem.eql(u8, tag, "empty_sequence")) {
            return @ptrCast(v8.v8_Array_NewInContext(context, 0) orelse return ConversionError.OutOfMemory);
        }
        if (comptime std.mem.eql(u8, tag, "empty_dictionary")) {
            const Payload = MemberPayload(M);
            if (comptime isDictionaryValue(Payload) and defaultsToEmpty(Payload)) {
                return toV8Value(Payload, isolate, context, emptyDictionary(Payload));
            }
            // A union member typed JSValue whose default is its dictionary
            // arm's `{}`: an object with no member.
            return @ptrCast(v8.v8_Object_NewInContext(context) orelse return ConversionError.OutOfMemory);
        }
        @compileError("unknown dictionary member default ." ++ tag);
    }
    if (comptime @hasField(D, "boolean")) return @ptrCast(toV8Boolean(isolate, default.boolean));
    if (comptime @hasField(D, "number")) return @ptrCast(v8.v8_Number_New(isolate, @as(f64, default.number)));
    if (comptime @hasField(D, "string")) return newStringFromWtf8(isolate, default.string) orelse ConversionError.StringError;
    @compileError("unknown dictionary member default " ++ @typeName(D));
}

/// A held value - an `any` or `object` member of a dictionary, an element
/// of a sequence, a record's value - about to be put into an object of `context`'s realm: another
/// isolated world's object as this world's (protocol_worlds.acrossWorlds;
/// engine section 4.2a), as a `.handle` result is at the binding
/// (binding_plumbing). Only a member typed a runtime.JSValue - through an
/// optional or a webidl.Opt - asks at all, decided at compile time; of
/// those, only a `.handle` value of an agent that made a world realm
/// (protocol_worlds.agentHasWorlds: one call, no lock). THE FAST PATH: every
/// other member pays nothing, and a held value of an agent with no world
/// one predictable branch. OWNED by the caller when not null - released once
/// the object holds it; null: `converted` itself goes in. OutOfMemory as
/// protocol_worlds.acrossWorlds's: the conversion fails (lane traceerr1).
pub fn memberAcrossWorlds(comptime M: type, value: M, isolate: *v8.Isolate, context: *v8.Context, converted: *v8.Value) error{OutOfMemory}!?*v8.Value {
    if (comptime !holdsEngineValue(M)) return null;
    if (!isHeldHandle(M, value)) return null;
    const protocol_worlds = @import("protocol_worlds.zig");
    if (!protocol_worlds.agentHasWorlds(isolate)) return null;
    return protocol_worlds.acrossWorlds(isolate, converted, context);
}

/// Whether a member typed `M` can hold an engine value (`memberAcrossWorlds`).
fn holdsEngineValue(comptime M: type) bool {
    comptime {
        if (M == runtime.JSValue or M == runtime.OptionalJSValue) return true;
        const info = @typeInfo(M);
        if (info == .optional) return holdsEngineValue(info.optional.child);
        if (isOptValue(M) and @hasField(M, "value")) return holdsEngineValue(@FieldType(M, "value"));
        return false;
    }
}

/// Whether `value` is a held engine value (a `.handle`), through an optional
/// or a webidl.Opt - the shape `releaseReturnedMember` reads.
fn isHeldHandle(comptime M: type, value: M) bool {
    if (comptime M == runtime.JSValue) return value == .handle;
    if (comptime M == runtime.OptionalJSValue) return switch (value) {
        .passed => |passed| passed == .handle,
        .not_passed => false,
    };
    if (comptime @typeInfo(M) == .optional) {
        const child = value orelse return false;
        return isHeldHandle(@typeInfo(M).optional.child, child);
    }
    if (comptime isOptValue(M)) {
        if (!value.wasPassed()) return false;
        return isHeldHandle(@TypeOf(value.getValue()), value.getValue());
    }
    return false;
}

/// WebIDL 3.2.18, an IDL dictionary value to an ECMAScript value, steps 2-3:
/// the members of D and of every dictionary it inherits, "in order from least
/// to most derived", each dictionary's "in lexicographical order" - written
/// to the one object `obj`. Codegen keeps the inherited dictionary in a
/// `base` field, so its members are written first, onto `obj` itself: kept
/// as a property, Sanitizer.get()'s elements were `{base: {name, namespace},
/// removeAttributes}` (Codex row 41 Q9). Declaration order is not the order
/// either (`dictionaryMemberOrder`, the same order the members are read in).
///
/// Step 3.1.2, "If dictionary[key] exists": a required member, an optional
/// one that is not null, a webidl.Opt that was passed - and, when the value
/// leaves it unset, a member with an IDL default (`member_defaults`), which
/// always exists (WebIDL 2.7; Blink and Gecko initialise every defaulted
/// member, so their ToV8 always writes it). A nullable member whose default
/// is null is so written as null (Sanitizer.get()'s `namespace: null`).
/// Anything else is no property at all.
fn writeDictionaryMembers(comptime T: type, isolate: *v8.Isolate, context: *v8.Context, obj: *v8.Object, value: T) ConversionError!void {
    @setEvalBranchQuota(100_000);
    const members = comptime dictionaryMemberOrder(T);
    inline for (members) |field| {
        const field_value = @field(value, field.name);
        if (comptime isInheritedDictionaryField(field)) {
            try writeDictionaryMembers(field.type, isolate, context, obj, field_value);
        } else {
            const present = if (comptime isOptValue(field.type))
                field_value.wasPassed()
            else if (comptime @typeInfo(field.type) == .optional)
                field_value != null
            else
                true;
            const default_index = comptime memberDefaultIndex(T, field.name);
            if (present) {
                // The key before the value (`memberKey`): nothing between the
                // conversion and CreateDataProperty allocates on the V8 heap
                // (`memberAcrossWorlds` makes a value only for a held handle,
                // which is strong).
                const key_v8 = try memberKey(isolate, field.name);
                defer v8.v8_String_Dispose(key_v8);
                const field_v8 = try toV8Value(field.type, isolate, context, field_value);
                // Released once defined when it was made here
                // (`memberValueIsOwned`: a union member by its active member,
                // an Opt by its inner value, an `any` by its arm).
                defer if (memberValueIsOwned(field.type, field_value)) v8.v8_Value_Dispose(field_v8);
                // Another world's object as this world's (`memberAcrossWorlds`).
                const across = try memberAcrossWorlds(field.type, field_value, isolate, context, field_v8);
                defer if (across) |made| v8.v8_Value_Dispose(made);
                defineMember(context, obj, key_v8, across orelse field_v8);
            } else if (comptime default_index != null) {
                // Every default is made for this member: released once defined.
                const key_v8 = try memberKey(isolate, field.name);
                defer v8.v8_String_Dispose(key_v8);
                const default_v8 = try memberDefaultToV8(field.type, T.member_defaults[default_index.?][1], isolate, context);
                defer v8.v8_Value_Dispose(default_v8);
                defineMember(context, obj, key_v8, default_v8);
            }
        }
    }
}

/// webidl.ArrayBuffer, the IDL ArrayBuffer value a BufferSource's
/// `.array_buffer` arm points at.
const IdlArrayBuffer = @typeInfo(@FieldType(typedefs.BufferSource, "array_buffer")).pointer.child;

/// The JavaScript value of an IDL ArrayBuffer (`toV8Value`'s BufferSource
/// branch): the object it refers to when it was converted from one
/// (BORROWED), else a new ArrayBuffer with a copy of its bytes - empty when
/// it is detached - a Global the caller releases.
fn zigArrayBufferToV8(isolate: *v8.Isolate, buffer: *const IdlArrayBuffer) ConversionError!*v8.Value {
    if (buffer.js) |js| return @ptrCast(@alignCast(js));
    const bytes: []const u8 = if (buffer.detached) &.{} else buffer.data;
    const made = v8.v8_ArrayBuffer_New(isolate, bytes.len) orelse return ConversionError.OutOfMemory;
    if (bytes.len > 0) {
        const data = v8.v8_ArrayBuffer_Data(made) orelse {
            v8.v8_ArrayBuffer_Dispose(made);
            return ConversionError.OutOfMemory;
        };
        const dest: [*]u8 = @ptrCast(data);
        @memcpy(dest[0..bytes.len], bytes);
    }
    return @ptrCast(made);
}

/// Whether toV8Value of BufferSource `value` is a Global made for the call:
/// an ArrayBuffer made in Zig (no JavaScript object behind it) is a new
/// ArrayBuffer (`zigArrayBufferToV8`); one that refers to a JavaScript
/// object, and every ArrayBufferView, converts to that object, borrowed.
pub fn bufferSourceConversionIsFresh(value: typedefs.BufferSource) bool {
    return switch (value) {
        .array_buffer => |buffer| buffer.js == null,
        .array_buffer_view => false,
    };
}

pub fn toV8Value(
    comptime T: type,
    isolate: *v8.Isolate,
    context: *v8.Context,
    value: T,
) ConversionError!*v8.Value {
    // CRITICAL: Handle JSValue types first - they're special union types that need
    // custom conversion, not generic union handling (which would convert
    // the StringValue inner struct to an object with "data" and "owned" fields)

    // Handle V8-specific JSValue (from engines/v8/js_value.zig)
    if (T == JSValue) {
        return value.toV8(isolate);
    }
    if (T == OptionalJSValue) {
        return switch (value) {
            .not_passed => toV8Undefined(isolate),
            .passed => |v| v.toV8(isolate),
        };
    }

    // An ArrayBufferView that refers to a JavaScript object converts back to
    // that object (borrowed: the IDL value keeps its handle).
    if (T == typedefs.ArrayBufferView) {
        const js = value.jsHandle() orelse return toV8Undefined(isolate);
        return @ptrCast(@alignCast(js));
    }

    // A BufferSource (WebIDL 3.2.26, 3.2.25 for (ArrayBufferView or
    // ArrayBuffer)): one that refers to a JavaScript object converts back to
    // that object, BORROWED (the IDL value keeps its handle); an ArrayBuffer
    // made in Zig - a buffer the platform creates, as WebAuthn's prf results
    // are - is a NEW ArrayBuffer holding a copy of its bytes, a Global made
    // for the call (`bufferSourceConversionIsFresh`). Blink's ToV8 for a
    // DOMArrayBuffer makes its JavaScript ArrayBuffer the same way (the
    // wrapper of a buffer Blink allocated: third_party/blink/renderer/core/
    // typed_arrays/dom_array_buffer.cc, DOMArrayBuffer::Wrap).
    if (T == typedefs.BufferSource) {
        return switch (value) {
            .array_buffer => |buffer| zigArrayBufferToV8(isolate, buffer),
            .array_buffer_view => |view| toV8Value(typedefs.ArrayBufferView, isolate, context, view),
        };
    }

    // A callback function or interface value converts to "a reference to the
    // same object" (WebIDL 3.2.19, 3.2.16): BORROWED, its holder's handle.
    if (T == runtime.BorrowedCallbackFunction or T == runtime.BorrowedCallbackInterface) {
        const held = if (T == runtime.BorrowedCallbackFunction) value.function else value.object;
        return switch (held) {
            .handle => |h| @ptrCast(@alignCast(h.ptr)),
            else => toV8Undefined(isolate),
        };
    }

    // Handle engine-agnostic JSValue (from runtime/js_value.zig)
    // This is used by WebIDL impls that want to remain engine-agnostic
    if (T == runtime.JSValue) {
        return switch (value) {
            .undefined => toV8Undefined(isolate),
            .null => toV8Null(isolate),
            .boolean => |b| @ptrCast(toV8Boolean(isolate, b)),
            .number => |n| @ptrCast(v8.v8_Number_New(isolate, n)),
            // WTF-8: its lone surrogates kept (newStringFromWtf8).
            .string => |s| newStringFromWtf8(isolate, s.data) orelse return ConversionError.StringError,
            .handle => |h| blk: {
                // SAFETY CHECK: V8 Global handles must be 8-byte aligned.
                // If the pointer is not aligned, it's likely a Zig pointer that was
                // incorrectly stored via fromAnyopaque() - return undefined instead of crashing.
                const ptr_addr = @intFromPtr(h.ptr);
                if (ptr_addr % 8 != 0) {
                    // Not a valid V8 handle - this is a bug in the calling code
                    // but we handle it gracefully instead of crashing
                    debug.print("WARNING: Misaligned handle in runtime.JSValue: 0x{x}\n", .{ptr_addr});
                    break :blk toV8Undefined(isolate);
                }

                // For both Global and Local handles, return the pointer directly.
                // The caller (setReturnValue) will use SetReturnValueGlobal which
                // handles Global<Value>* pointers correctly by calling Get() internally.
                // For Local handles, this also works because SetReturnValueGlobal
                // can handle both Global and Local pointers - it checks if the
                // pointer is valid and handles conversion appropriately.
                break :blk @ptrCast(h.ptr);
            },
            // A wrap its cache could not record is the conversion's
            // OutOfMemory, never undefined (lane traceerr1, ruling
            // traceerr1-4).
            .instance => |i| try instanceToV8Checked(isolate, @ptrCast(@alignCast(i))),
        };
    }
    if (T == runtime.OptionalJSValue) {
        return switch (value) {
            .not_passed => toV8Undefined(isolate),
            .passed => |v| try toV8Value(runtime.JSValue, isolate, context, v),
        };
    }

    // A DOMString is a tagged union (empty, interned, owned) with a meaning
    // of its own: a string. Before the generic union branch below, which
    // converts the active field - and the empty variant's field is `void`,
    // which made an empty DOMString reach script as undefined
    // (DOMStringList[0] while item(0) was "").
    if (T == runtime.DOMString) return @ptrCast(toV8String(isolate, value));

    // Handle webidl.Opt types (WebIDL optional parameters)
    // These are structs with was_passed and value fields, used for optional parameters
    // that need to distinguish between "not passed" and "passed with value"
    if (@typeInfo(T) == .@"struct") {
        if (@hasDecl(T, "notPassed") and @hasDecl(T, "wasPassed") and @hasDecl(T, "getValue")) {
            // This is a webidl.Opt type
            if (!value.wasPassed()) {
                // Not passed -> undefined
                return toV8Undefined(isolate);
            } else {
                // Passed -> convert inner value
                const InnerType = @TypeOf(value.getValue());
                return try toV8Value(InnerType, isolate, context, value.getValue());
            }
        }
    }

    // Handle optional types (nullable)
    const type_info = @typeInfo(T);
    if (type_info == .optional) {
        if (value) |v| {
            // Recursively convert the child value
            const ChildType = type_info.optional.child;
            return try toV8Value(ChildType, isolate, context, v);
        } else {
            // null becomes V8 Null
            return toV8Null(isolate);
        }
    }

    // Handle error unions
    if (type_info == .error_union) {
        const unwrapped = value catch |err| {
            // Convert error to V8 exception. The message is read into the
            // Error (v8_Exception_Error makes a Local of it) and released:
            // kept, it was a Global per failed call.
            const err_name = @errorName(err);
            const err_msg = v8.v8_String_NewFromUtf8(isolate, err_name.ptr, @intCast(err_name.len)) orelse {
                // Fallback to generic error if string creation fails
                const fallback = v8.v8_String_NewFromUtf8(isolate, "Error".ptr, 5).?;
                defer v8.v8_String_Dispose(fallback);
                return @ptrCast(v8.v8_Exception_Error(fallback));
            };
            defer v8.v8_String_Dispose(err_msg);
            return @ptrCast(v8.v8_Exception_Error(err_msg));
        };
        const PayloadType = type_info.error_union.payload;
        return try toV8Value(PayloadType, isolate, context, unwrapped);
    }

    // Handle slices (sequence<T>)
    if (type_info == .pointer and type_info.pointer.size == .slice) {
        const ElemType = type_info.pointer.child;
        // Special case: []const u8 and []u8 are strings, not arrays
        if (ElemType == u8) {
            // WTF-8: its lone surrogates kept (newStringFromWtf8).
            return newStringFromWtf8(isolate, value) orelse ConversionError.StringError;
        }

        // Special case: Slice of structs with "key" and "value" fields => WebIDL record type
        // Convert to JavaScript object where key becomes property name
        const elem_type_info = @typeInfo(ElemType);
        if (elem_type_info == .@"struct") {
            // A record's entry SAYS it is one (`webidl_record_entry`).
            if (comptime interface_mod.isRecordEntryType(ElemType)) {
                // This is a record-like type - convert to object. WebIDL
                // 3.2.20: "Let result be OrdinaryObjectCreate(%Object.prototype%)"
                // (of `context`'s realm) and for each entry "Perform
                // ! CreateDataPropertyOrThrow(result, jsKey, jsValue)" -
                // defined, never assigned. Every key and value made here is
                // released once the object has it, as the dictionary branch
                // does: kept, they were two Globals per entry.
                const obj = v8.v8_Object_NewInContext(context) orelse return ConversionError.OutOfMemory;
                errdefer v8.v8_Object_Dispose(obj);
                const KeyType = std.meta.fieldInfo(ElemType, .key).type;
                const ValueType = std.meta.fieldInfo(ElemType, .value).type;
                for (value) |entry| {
                    const key_v8 = try toV8Value(KeyType, isolate, context, entry.key);
                    defer if (memberValueIsOwned(KeyType, entry.key)) v8.v8_Value_Dispose(key_v8);
                    // Get value - handle anyopaque as string pointer
                    const is_string_pointer = comptime (ValueType == *const anyopaque or ValueType == *anyopaque);
                    const val_v8 = blk: {
                        if (comptime is_string_pointer) {
                            // The value is a pointer to a string slice
                            const str_ptr: *const []const u8 = @ptrCast(@alignCast(entry.value));
                            break :blk newStringFromWtf8(isolate, str_ptr.*) orelse return ConversionError.StringError;
                        } else {
                            break :blk try toV8Value(ValueType, isolate, context, entry.value);
                        }
                    };
                    // The string made from a string pointer, and a value
                    // `memberValueIsOwned` says was made for this entry (a
                    // JSValue by its arm - jsValueConversionIsFresh - a union
                    // by its active member), go once CreateDataProperty has
                    // copied them into the object.
                    defer if (is_string_pointer or memberValueIsOwned(ValueType, entry.value)) v8.v8_Value_Dispose(val_v8);
                    // Another world's object as this world's (`memberAcrossWorlds`).
                    const across = try memberAcrossWorlds(ValueType, entry.value, isolate, context, val_v8);
                    defer if (across) |made| v8.v8_Value_Dispose(made);
                    _ = v8.v8_Object_CreateDataProperty(obj, context, @ptrCast(key_v8), across orelse val_v8);
                }
                return @ptrCast(obj);
            }
        }

        return @ptrCast(try toV8Sequence(ElemType, isolate, context, value));
    }

    // Handle integers (all sizes, signed and unsigned)
    if (type_info == .int) {
        const num = v8.v8_Number_New(isolate, @floatFromInt(value));
        return @ptrCast(num);
    }

    // Handle floats (f32, f64, etc.)
    if (type_info == .float) {
        const num = v8.v8_Number_New(isolate, @floatCast(value));
        return @ptrCast(num);
    }

    // Handle booleans
    if (type_info == .bool or T == bool) {
        return @ptrCast(toV8Boolean(isolate, value));
    }

    // Handle enums: WebIDL 3.2.24, the String of the enumeration value's
    // code units (`idlEnumValue`).
    if (type_info == .@"enum") {
        return enumToV8String(T, isolate, value);
    }

    // Structs: a dictionary (WebIDL 3.2.18), a struct that says so
    // (`isDictionaryValue`).
    if (type_info == .@"struct") {
        if (comptime !isDictionaryValue(T)) @compileError("not a WebIDL dictionary, and no other conversion takes it: " ++ @typeName(T));
        // "Let O be OrdinaryObjectCreate(%Object.prototype%)" - of `context`'s
        // realm (default-toJSON-cross-realm.html). The object is the caller's
        // (`dictionaryValueIsOwned`); every key and member value made for it
        // is released once the object has it. Kept, a dictionary an
        // operation returned leaked a Global per member (Navigation.navigate's
        // result, URLPattern.exec's).
        const obj = v8.v8_Object_NewInContext(context) orelse return ConversionError.OutOfMemory;
        errdefer v8.v8_Object_Dispose(obj);
        try writeDictionaryMembers(T, isolate, context, obj, value);
        return @ptrCast(obj);
    }

    // Handle unions (convert active field to V8)
    if (type_info == .@"union") {
        const union_info = type_info.@"union";
        const fields = zig017FieldsOf(union_info);

        // Use inline switch to dispatch on active field at runtime
        inline for (fields) |field| {
            if (std.mem.eql(u8, @tagName(value), field.name)) {
                const field_value = @field(value, field.name);

                // Special case: *const anyopaque and *anyopaque are wrapped interface instances
                // These need to be converted back to V8 objects using instanceToV8
                if (field.type == *const anyopaque or field.type == *anyopaque) {
                    // The anyopaque pointer is actually a *runtime.Instance
                    const instance: *runtime.Instance = @ptrCast(@alignCast(@constCast(field_value)));
                    return instanceToV8Checked(isolate, instance);
                }

                // For other types, recursively convert
                return try toV8Value(field.type, isolate, context, field_value);
            }
        }

        // No active field found (shouldn't happen with valid union)
        return toV8Undefined(isolate);
    }

    // Handle void (return undefined)
    if (T == void) {
        return toV8Undefined(isolate);
    }

    // Handle *runtime.Instance pointers - these need to be wrapped as V8 objects
    // This enables toV8Sequence to work with []const *runtime.Instance
    // Use comptime type check to handle both direct type and type aliases (like WindowProxy)
    //
    // A wrap its cache could not record is the conversion's OutOfMemory - the
    // operation's or attribute's exception - never undefined handed to
    // script (lane traceerr1, ruling traceerr1-4).
    if (T == *runtime.Instance) {
        return instanceToV8Checked(isolate, value);
    }
    if (T == *const runtime.Instance) {
        return instanceToV8Checked(isolate, @constCast(value));
    }

    // Handle pointers - Check if pointer child is runtime.Instance to handle type aliases
    if (type_info == .pointer) {
        const child_type = type_info.pointer.child;
        // Check if this is a pointer to runtime.Instance (handles type aliases like WindowProxy)
        if (child_type == runtime.Instance) {
            const instance: *runtime.Instance = @ptrCast(@alignCast(@constCast(value)));
            return instanceToV8Checked(isolate, instance);
        }
        // Return undefined for unknown pointer types to prevent crashes
        return toV8Undefined(isolate);
    }

    // Handle WebIDL primitive types with explicit conversion functions
    // Note: Most types should be handled by the checks above (int, float, bool, enum, struct, pointer, etc.)
    // This switch only catches specific runtime types that need special handling
    if (T == runtime.Boolean) return @ptrCast(toV8Boolean(isolate, value));
    if (T == runtime.Long) return @ptrCast(toV8Long(isolate, value));
    if (T == runtime.UnsignedLong) return @ptrCast(toV8UnsignedLong(isolate, value));
    if (T == runtime.LongLong) return @ptrCast(toV8LongLong(isolate, value));
    if (T == runtime.UnsignedLongLong) return @ptrCast(toV8UnsignedLongLong(isolate, value));
    if (T == u64) return @ptrCast(toV8UnsignedLongLong(isolate, value));
    if (T == runtime.Double) return @ptrCast(toV8Double(isolate, value));
    if (T == runtime.Float) return @ptrCast(toV8Float(isolate, value));
    // runtime.DOMString: at the top, before the generic union branch.
    // SAFETY: runtime.Any is *anyopaque which might not be a valid V8 Value pointer
    // Return undefined instead of blindly casting to prevent crashes
    if (T == runtime.Any) return toV8Undefined(isolate);

    // NOTE: JSValue and OptionalJSValue are handled at the top of this function
    // to ensure they're converted correctly before generic union handling runs

    // If we get here, it's an unsupported type that wasn't handled by any of the above cases
    // This should be rare - most types are covered by generic handlers (int, float, struct, pointer, etc.)
    @compileError("Unsupported type for V8 conversion: " ++ @typeName(T) ++
        ". If this is a struct, make sure it's being handled by the struct case above.");
}

// ============================================================================
// Argument Extraction Helpers
// ============================================================================

/// Extract and convert function arguments from V8 callback info
///
/// This is a convenience function for extracting multiple arguments at once.
/// Returns a tuple of converted arguments matching the parameter types.
///
/// Example:
/// ```zig
/// const args = try extractArgs(
///     .{ runtime.DOMString, runtime.Long, runtime.Boolean },
///     allocator,
///     info,
/// );
/// defer allocator.free(args[0]); // Free DOMString if owned
///
/// const label = args[0];
/// const count = args[1];
/// const enabled = args[2];
/// ```
pub fn extractArgs(
    comptime Types: anytype,
    allocator: std.mem.Allocator,
    info: *const v8.FunctionCallbackInfo,
) ConversionError!Types {
    const isolate = info.getIsolate();
    const context = v8.v8_Isolate_GetCurrentContext(isolate);
    const length = info.length();

    const type_info = @typeInfo(@TypeOf(Types));
    if (type_info != .Struct or !type_info.Struct.is_tuple) {
        @compileError("Types must be a tuple of types");
    }

    const fields = type_info.Struct.fields;
    var result: Types = undefined;

    inline for (fields, 0..) |field, i| {
        if (i >= length) {
            // Not enough arguments provided
            return ConversionError.TypeError;
        }

        const v8_value = info.get(@intCast(i));
        result[i] = try fromV8Value(
            field.type,
            allocator,
            isolate,
            context,
            v8_value,
        );
    }

    return result;
}

/// Check if V8 argument at index exists and is not undefined
pub fn hasArgument(info: *const v8.FunctionCallbackInfo, index: c_int) bool {
    if (index >= info.length()) {
        return false;
    }
    const value = info.get(index);
    return !v8.v8_Value_IsUndefined(value);
}

/// Get optional argument with default value
pub fn getOptionalArg(
    comptime T: type,
    allocator: std.mem.Allocator,
    info: *const v8.FunctionCallbackInfo,
    index: c_int,
    default: T,
) ConversionError!T {
    if (!hasArgument(info, index)) {
        return default;
    }

    const isolate = info.getIsolate();
    const context = v8.v8_Isolate_GetCurrentContext(isolate);
    const v8_value = info.get(index);

    return try fromV8Value(T, allocator, isolate, context, v8_value);
}

// ============================================================================
// Return Value Helpers
// ============================================================================

/// Set return value for V8 callback
///
/// Converts Zig value to V8 and sets it as the return value of the callback.
pub fn setReturnValue(
    comptime T: type,
    info: *const v8.FunctionCallbackInfo,
    value: T,
) ConversionError!void {
    const isolate = info.getIsolate();
    const context = v8.v8_Isolate_GetCurrentContext(isolate).?;
    defer v8.v8_Context_Dispose(context);
    const v8_value = try toV8Value(T, isolate, context, value);
    info.setReturnValue(v8_value);
}

/// Set undefined as return value. No handle is made for it: the setter's
/// null case is V8's ReturnValue::SetUndefined. Made through toV8Undefined,
/// the Global was never released - one per void namespace call.
pub fn setReturnUndefined(info: *const v8.FunctionCallbackInfo) void {
    v8.FunctionCallbackInfo.v8_FunctionCallbackInfo_SetReturnValueGlobal(info, null);
}

/// Set null as return value. setReturnValue copies the handle into the
/// call's return slot, so the one made here is released after it.
pub fn setReturnNull(info: *const v8.FunctionCallbackInfo) void {
    const isolate = info.getIsolate();
    const v8_value = toV8Null(isolate);
    info.setReturnValue(v8_value);
    v8.v8_Value_Dispose(v8_value);
}

// ============================================================================
// Exception Helpers
// ============================================================================
//
// Every handle a helper makes is owned (a `v8_*` call that returns a pointer
// allocates a Global), and each one is released here - the message string,
// the keys, the constructor it looked up, and the exception itself, once it
// is thrown: `v8_Isolate_ThrowException` hands V8 a Local of it, and V8 keeps
// the value it is throwing. An exception handle left behind is a Global into
// the realm that made it, and keeps that realm - every object in it - alive
// for the life of the process; one per binding "Illegal invocation" kept
// every frame realm a WPT sweep made
// (docs/lessons/architecture-engine-code-defines-a-realm-s-properties-it-never-assigns-them.md).

/// Throw a TypeError in V8
pub fn throwTypeError(
    isolate: *v8.Isolate,
    message: []const u8,
) void {
    const context = v8.v8_Isolate_GetCurrentContext(isolate) orelse return;
    defer v8.v8_Context_Dispose(context);

    const msg_str = v8.v8_String_NewFromUtf8(
        isolate,
        message.ptr,
        @intCast(message.len),
    ) orelse return; // Failed to create string, can't throw
    defer v8.v8_String_Dispose(msg_str);
    const exception = v8.v8_Exception_TypeErrorInContext(context, msg_str) orelse return; // Failed to create exception
    defer v8.v8_Value_Dispose(exception);
    v8.v8_Isolate_ThrowException(isolate, exception);
}

/// Throw a TypeError from a specific context's realm (for cross-realm support).
///
/// Per WebIDL spec, when a method throws TypeError for invalid `this`,
/// the error must come from the method's realm (callee's realm), not the caller's realm.
/// This is essential for cross-realm scenarios like:
///
/// ```javascript
/// const other = iframe.contentWindow;
/// const notElement = Object.create(other.HTMLElement.prototype);
/// // This must throw other.TypeError (iframe's TypeError), NOT main window's TypeError
/// Object.getOwnPropertyDescriptor(other.HTMLElement.prototype, "title").get.call(notElement);
/// ```
///
/// @param isolate - The V8 isolate
/// @param context - The context/realm where the TypeError should originate (callee's realm)
/// @param message - The error message
pub fn throwTypeErrorFromContext(
    isolate: *v8.Isolate,
    context: *v8.Context,
    message: []const u8,
) void {
    // CRITICAL: Enter the context before creating and throwing the exception.

    // This ensures that:
    // 1. The TypeError object is an instance of context.TypeError
    // 2. The stack trace and other details are correctly associated with this realm
    // 3. The exception is thrown within this context
    v8.v8_Context_Enter(context);
    defer v8.v8_Context_Exit(context);

    const msg_str = v8.v8_String_NewFromUtf8(
        isolate,
        message.ptr,
        @intCast(message.len),
    ) orelse return; // Failed to create string, can't throw
    defer v8.v8_String_Dispose(msg_str);

    const exception = v8.v8_Exception_TypeErrorInContext(context, msg_str) orelse {
        // Fallback to regular TypeError if context-specific creation fails
        const fallback = v8.v8_Exception_TypeError(msg_str) orelse return;
        defer v8.v8_Value_Dispose(fallback);
        v8.v8_Isolate_ThrowException(isolate, fallback);
        return;
    };
    defer v8.v8_Value_Dispose(exception);
    v8.v8_Isolate_ThrowException(isolate, exception);
}

/// Throw a RangeError in V8
pub fn throwRangeError(
    isolate: *v8.Isolate,
    message: []const u8,
) void {
    const msg_str = v8.v8_String_NewFromUtf8(
        isolate,
        message.ptr,
        @intCast(message.len),
    ) orelse return; // Failed to create string, can't throw
    defer v8.v8_String_Dispose(msg_str);
    const exception = v8.v8_Exception_RangeError(msg_str) orelse return;
    defer v8.v8_Value_Dispose(exception);
    v8.v8_Isolate_ThrowException(isolate, exception);
}

/// Throw a generic Error in V8
pub fn throwError(
    isolate: *v8.Isolate,
    message: []const u8,
) void {
    const msg_str = v8.v8_String_NewFromUtf8(
        isolate,
        message.ptr,
        @intCast(message.len),
    ) orelse return; // Failed to create string, can't throw
    defer v8.v8_String_Dispose(msg_str);
    const exception = v8.v8_Exception_Error(msg_str) orelse return;
    defer v8.v8_Value_Dispose(exception);
    v8.v8_Isolate_ThrowException(isolate, exception);
}

/// Throw an Error with a specific name property set (DOMException fallback)
///
/// This is used when we can't create a proper DOMException instance but need
/// to throw an error with the correct `.name` property for WPT tests.
/// Per WebIDL spec, tests check `e.name === "SyntaxError"` etc.
fn throwDOMExceptionFallback(
    isolate: *v8.Isolate,
    name: []const u8,
    message: []const u8,
) void {
    const context = v8.v8_Isolate_GetCurrentContext(isolate) orelse {
        throwError(isolate, message);
        return;
    };
    defer v8.v8_Context_Dispose(context);

    // Create the error message string
    const msg_str = v8.v8_String_NewFromUtf8(
        isolate,
        message.ptr,
        @intCast(message.len),
    ) orelse {
        throwError(isolate, message);
        return;
    };
    defer v8.v8_String_Dispose(msg_str);

    // Create a generic Error
    const exception = v8.v8_Exception_Error(msg_str) orelse {
        throwError(isolate, message);
        return;
    };
    defer v8.v8_Value_Dispose(exception);

    // Set the .name property to the DOMException name
    const name_key = v8.v8_String_NewFromUtf8(isolate, "name", 4) orelse {
        v8.v8_Isolate_ThrowException(isolate, exception);
        return;
    };
    defer v8.v8_String_Dispose(name_key);
    const name_value = v8.v8_String_NewFromUtf8(isolate, name.ptr, @intCast(name.len)) orelse {
        v8.v8_Isolate_ThrowException(isolate, exception);
        return;
    };
    defer v8.v8_String_Dispose(name_value);
    _ = v8.v8_Object_Set(@ptrCast(exception), context, @ptrCast(name_key), @ptrCast(name_value));

    // Set the .code property to the legacy error code
    const code_key = v8.v8_String_NewFromUtf8(isolate, "code", 4) orelse {
        v8.v8_Isolate_ThrowException(isolate, exception);
        return;
    };
    defer v8.v8_String_Dispose(code_key);
    const code = getLegacyCodeForDOMExceptionName(name);
    const code_value = v8.v8_Number_New(isolate, @floatFromInt(code));
    defer v8.v8_Value_Dispose(@ptrCast(code_value));
    _ = v8.v8_Object_Set(@ptrCast(exception), context, @ptrCast(code_key), @ptrCast(code_value));

    v8.v8_Isolate_ThrowException(isolate, exception);
}

/// Get legacy error code for a DOMException name
fn getLegacyCodeForDOMExceptionName(name: []const u8) u16 {
    const legacy_codes = std.StaticStringMap(u16).initComptime(.{
        .{ "IndexSizeError", 1 },
        .{ "HierarchyRequestError", 3 },
        .{ "WrongDocumentError", 4 },
        .{ "InvalidCharacterError", 5 },
        .{ "NoModificationAllowedError", 7 },
        .{ "NotFoundError", 8 },
        .{ "NotSupportedError", 9 },
        .{ "InUseAttributeError", 10 },
        .{ "InvalidStateError", 11 },
        .{ "SyntaxError", 12 },
        .{ "InvalidModificationError", 13 },
        .{ "NamespaceError", 14 },
        .{ "InvalidAccessError", 15 },
        .{ "TypeMismatchError", 17 },
        .{ "SecurityError", 18 },
        .{ "NetworkError", 19 },
        .{ "AbortError", 20 },
        .{ "URLMismatchError", 21 },
        .{ "QuotaExceededError", 22 },
        .{ "TimeoutError", 23 },
        .{ "InvalidNodeTypeError", 24 },
        .{ "DataCloneError", 25 },
    });
    return legacy_codes.get(name) orelse 0;
}

/// Throw a DOMException in V8, in the CURRENT realm (throwDOMExceptionFromContext),
/// or a plain Error named so when there is none.
///
/// Creates a proper DOMException instance with the correct name and message properties.
/// This is essential for WebIDL error handling where tests check:
/// - e instanceof DOMException === true
/// - e.name === "ErrorName"
/// - e.code === <legacy code>
pub fn throwDOMException(
    isolate: *v8.Isolate,
    name: []const u8,
    message: []const u8,
) void {
    const context = v8.v8_Isolate_GetCurrentContext(isolate) orelse {
        throwDOMExceptionFallback(isolate, name, message);
        return;
    };
    defer v8.v8_Context_Dispose(context);
    throwDOMExceptionFromContext(isolate, context, name, message);
}

/// Throw a new DOMException named `name` with `message`, made in `context`'s
/// realm (newDOMExceptionFromContext) - the realm WebIDL names, which for a
/// cross-origin error is the caller's: throwing there lets the caller's
/// try/catch catch it. A plain Error named so when V8 refused, or when
/// `context` is no realm the engine hosts (newDOMExceptionFromContext).
pub fn throwDOMExceptionFromContext(
    isolate: *v8.Isolate,
    context: *v8.Context,
    name: []const u8,
    message: []const u8,
) void {
    log.debug("[throwDOMExceptionFromContext] name={s}\n", .{name});
    const exception = newDOMExceptionFromContext(isolate, context, name, message) orelse {
        log.debug("[throwDOMExceptionFromContext] fallback - no DOMException made\n", .{});
        throwDOMExceptionFallback(isolate, name, message);
        return;
    };
    defer v8.v8_Value_Dispose(exception);
    v8.v8_Isolate_ThrowException(isolate, exception);
}

/// WebIDL 2.8.3 "Predefined DOMException derived interfaces": a
/// QuotaExceededError is an instance of the QuotaExceededError interface
/// (with `quota` and `requested`, here both null) - not a DOMException that is
/// merely named so. A new one in `context`'s realm, made by its constructor
/// (interfaces.QuotaExceededError.call_constructor, whose steps 1-2 initialize
/// the DOMException base through the DOMException-owned hook,
/// src/dom/dom_exceptions.zig), as its wrapper: an OWNED Global. Null when the
/// realm is not one the engine hosts or the constructor fails.
fn newQuotaExceededError(isolate: *v8.Isolate, context: *v8.Context, message: []const u8) ?*v8.Value {
    const interfaces = @import("interfaces");
    const QuotaExceededError = interfaces.QuotaExceededError;
    const realm = @import("context_manager.zig").get(context) orelse return null;
    const params = zig017ParamsOf(@typeInfo(@TypeOf(QuotaExceededError.call_constructor)).@"fn");
    const Message = params[1].type.?;
    const Options = params[2].type.?;
    const instance = QuotaExceededError.call_constructor(realm, Message.passed(runtime.DOMString.initInterned(message)), Options.notPassed()) catch return null;
    v8.v8_Context_Enter(context);
    defer v8.v8_Context_Exit(context);
    // A wrap its cache could not record left the exception unwrapped: it is
    // ours to free, as a failed construction is (lane traceerr1) - left, it
    // was owned by nothing.
    const wrapper = instanceToV8Checked(isolate, instance) catch {
        runtime.gc.releaseFailedConstruction(instance);
        return null;
    };
    if (v8.v8_Value_IsUndefined(wrapper)) return null;
    return v8.v8_Global_Clone(wrapper);
}

/// WebIDL (whatwg/webidl#1421, 2024): a DOMException has an [[ErrorData]]
/// internal slot - every instance whose state ancestry holds DOMException's,
/// a QuotaExceededError included - so Error.isError answers true for it.
/// V8 asks the embedder for an API wrapper's (IsJSApiWrapperNativeErrorCallback,
/// installed per agent by protocol_agents through
/// v8_Isolate_SetNativeErrorInstancePredicate); `instance` is the platform
/// object behind the wrapper.
pub fn isDOMExceptionInstance(instance: *anyopaque) callconv(.c) bool {
    const interfaces = @import("interfaces");
    const object: *runtime.Instance = @ptrCast(@alignCast(instance));
    return object.stateAs(interfaces.DOMException.State) != null;
}

fn isQuotaExceededError(name: []const u8) bool {
    return std.mem.eql(u8, name, "QuotaExceededError");
}

/// A new DOMException named `name` with `message`, made by `context`'s
/// DOMException constructor - the value an algorithm rejects a promise with,
/// or stores as an abort reason, where throwDOMExceptionFromContext throws it.
/// Owned; null if `context` is no realm the engine hosts (below) or V8
/// refused (the constructor threw).
///
/// WebIDL "create a DOMException" in a realm uses that realm's interface
/// object, never a property of its global: script may have replaced or
/// deleted `DOMException` (and `Reflect`) there, and the global a navigated-
/// away realm's context names is the reused WindowProxy - the NEW Window's
/// (Context::Global() after DetachGlobal; lesson architecture-after-
/// detachglobal-the-old-context-s-global-is-the-new-window-s-proxy.md), so an
/// error thrown in the old realm was the new Window's DOMException (lane v8up
/// b3e; probe tmp/probes/v8up-oldwin3/: Chrome 157, Firefox 159 and Safari
/// 27 all throw the old realm's). Blink makes it from the realm's own
/// constructor, V8PerContextData::ConstructorForType; here the realm's
/// instance of the DOMException template (materializeInterfaceObject, which
/// every path that makes the interface object takes).
///
/// Only in a realm the engine hosts - a context with its record in the
/// context manager, as newQuotaExceededError requires - and null in any
/// other context: Blink's V8ThrowDOMException::CreateOrEmpty wraps in
/// ScriptState::ForCurrentRealm, which exists only for a context Blink made
/// (its V8PerContextData). A bare context has no WebIDL realm, so no
/// DOMException interface object; constructing the template's instance
/// there ran the binding's constructor, whose
/// context_manager.getOrCreateWithIsolate MADE a record for the context -
/// a strong Global<Context> and an event loop, kept until the agent ends -
/// so one DOMException thrown in a context kept it alive (lane v8up b3i;
/// tests/v8/page_realm_operations_test.zig "an exception thrown in a realm
/// does not keep that realm alive"). A navigated-away realm keeps its record
/// while script reaches it (protocol_realms.detach), so its errors stay its
/// own DOMExceptions.
pub fn newDOMExceptionFromContext(
    isolate: *v8.Isolate,
    context: *v8.Context,
    name: []const u8,
    message: []const u8,
) ?*v8.Value {
    if (@import("context_manager.zig").get(context) == null) return null;
    // The derived interface (WebIDL 2.8.3), not a DOMException named so.
    if (isQuotaExceededError(name)) {
        if (newQuotaExceededError(isolate, context, message)) |exception| return exception;
    }
    const ctor = interface_mod.V8Interface(@import("interfaces").DOMException).materializeInterfaceObject(isolate, context, "DOMException") orelse return null;
    defer v8.v8_Function_Dispose(ctor);

    const v8_message = v8.v8_String_NewFromUtf8(isolate, message.ptr, @intCast(message.len)) orelse return null;
    defer v8.v8_String_Dispose(v8_message);
    const v8_name = v8.v8_String_NewFromUtf8(isolate, name.ptr, @intCast(name.len)) orelse return null;
    defer v8.v8_String_Dispose(v8_name);
    var args = [_]*v8.Value{ @ptrCast(v8_message), @ptrCast(v8_name) };
    const exception = v8.v8_Function_NewInstance(ctor, context, 2, &args) orelse return null;
    return @ptrCast(exception);
}

/// List of DOMException names as defined by WebIDL spec
/// Used to determine if an error name is a DOMException or a simple exception
pub const dom_exception_names = [_][]const u8{
    "IndexSizeError",
    "HierarchyRequestError",
    "WrongDocumentError",
    "InvalidCharacterError",
    "NoModificationAllowedError",
    "NotFoundError",
    "NotSupportedError",
    "InUseAttributeError",
    "InvalidStateError",
    "SyntaxError",
    "InvalidModificationError",
    "NamespaceError",
    "InvalidAccessError",
    "SecurityError",
    "NetworkError",
    "AbortError",
    "URLMismatchError",
    "QuotaExceededError",
    "TimeoutError",
    "InvalidNodeTypeError",
    "DataCloneError",
    "EncodingError",
    "NotReadableError",
    "UnknownError",
    "ConstraintError",
    "DataError",
    "TransactionInactiveError",
    "ReadOnlyError",
    "VersionError",
    "OperationError",
    "NotAllowedError",
};

/// Check if an error name is a DOMException name
pub fn isDOMExceptionName(name: []const u8) bool {
    for (dom_exception_names) |dom_name| {
        if (std.mem.eql(u8, name, dom_name)) {
            return true;
        }
    }
    return false;
}

/// Throw an appropriate exception based on the error name
pub fn throwWebIDLError(
    isolate: *v8.Isolate,
    error_name: []const u8,
) void {
    const context = v8.v8_Isolate_GetCurrentContext(isolate);
    defer if (context) |c| v8.v8_Context_Dispose(c);
    throwWebIDLErrorFromContext(isolate, context.?, error_name);
}

/// Throw an appropriate exception from a specific context's realm
pub fn throwWebIDLErrorFromContext(
    isolate: *v8.Isolate,
    context: *v8.Context,
    error_name: []const u8,
) void {
    throwWebIDLErrorFromContextFor(isolate, context, error_name, null);
}

/// `throwWebIDLErrorFromContext` for the error of the binding member
/// `member`: a DOMException's message is the text the impl recorded with the
/// error (runtime.exception_text: taken here, and the record cleared whatever
/// the error), in Chrome's shape for the member ("Failed to execute 'op' on
/// 'Interface': <text>"; exception_text.message says why Chrome's), or the
/// text alone with no member; with no text, the error's name, as before.
pub fn throwWebIDLErrorFromContextFor(
    isolate: *v8.Isolate,
    context: *v8.Context,
    error_name: []const u8,
    member: ?runtime.exception_text.Member,
) void {
    const text = runtime.exception_text.take(error_name);
    if (isDOMExceptionName(error_name)) {
        var buf: [512]u8 = undefined;
        const message = if (text) |t| (if (member) |m| runtime.exception_text.message(&buf, m, t) else t) else error_name;
        // Use the specified context's DOMException constructor
        // This is critical for cross-origin errors: throwing in the caller's
        // context allows the caller's try/catch to catch the exception.
        throwDOMExceptionFromContext(isolate, context, error_name, message);
    } else if (std.mem.eql(u8, error_name, "TypeError")) {
        throwTypeErrorFromContext(isolate, context, "TypeError");
    } else if (std.mem.eql(u8, error_name, "NotEnoughArguments")) {
        // WebIDL overload resolution: fewer arguments than any overload
        // requires is a TypeError (step "if S is empty, throw a TypeError").
        throwTypeErrorFromContext(isolate, context, "Not enough arguments");
    } else if (std.mem.eql(u8, error_name, "RangeError")) {
        // TODO: implement throwRangeErrorFromContext
        throwRangeError(isolate, "RangeError");
    } else if (std.mem.eql(u8, error_name, "InvalidEncoding")) {
        throwRangeError(isolate, "The encoding label provided is invalid.");
    } else if (std.mem.eql(u8, error_name, "ReplacementEncoding")) {
        throwRangeError(isolate, "The encoding label provided is a replacement encoding.");
    } else if (std.mem.eql(u8, error_name, "DecodingError")) {
        throwTypeErrorFromContext(isolate, context, "The encoded data was not valid.");
    } else if (std.mem.eql(u8, error_name, "NotImplemented")) {
        throwDOMException(isolate, "NotSupportedError", "This feature is not yet implemented");
    } else {
        throwError(isolate, error_name);
    }
}

// ============================================================================
// Console Value Conversion
// ============================================================================

/// Convert V8 Value to ConsoleValue for console logging
///
/// This function inspects the V8 value type and creates an appropriate
/// ConsoleValue representation. Strings and BigInts allocate memory that
/// must be freed by calling ConsoleValue.deinit().
pub fn toConsoleValue(
    allocator: std.mem.Allocator,
    isolate: *v8.Isolate,
    context: *v8.Context,
    value: *v8.Value,
) ConversionError!runtime.ConsoleValue {
    // Check type and convert accordingly

    // Undefined
    if (v8.v8_Value_IsUndefined(value)) {
        return runtime.ConsoleValue{ .undefined = {} };
    }

    // Null
    if (v8.v8_Value_IsNull(value)) {
        return runtime.ConsoleValue{ .null = {} };
    }

    // Boolean
    if (v8.v8_Value_IsBoolean(value)) {
        const bool_val = v8.v8_Value_BooleanValue(value, isolate);
        return runtime.ConsoleValue{ .boolean = bool_val };
    }

    // Number
    if (v8.v8_Value_IsNumber(value)) {
        const num_val = v8.v8_Value_NumberValue(value, context);
        return runtime.ConsoleValue{ .number = num_val };
    }

    // String
    if (v8.v8_Value_IsString(value)) {
        const string = v8.v8_Value_ToString(value, context) orelse return ConversionError.TypeError;
        // OWNED; its characters are copied below and nothing keeps it.
        defer v8.v8_String_Dispose(string);

        // Get string length
        const length = v8.v8_String_Utf8Length(string);

        // Allocate buffer
        const buffer = try allocator.alloc(u8, @intCast(length));
        errdefer allocator.free(buffer);

        // Write UTF-8 to buffer
        _ = v8.v8_String_WriteUtf8(string, buffer.ptr, @intCast(length));

        return runtime.ConsoleValue{ .string = buffer };
    }

    // Symbol
    if (v8.v8_Value_IsSymbol_Local(@ptrCast(value))) {
        return runtime.ConsoleValue{ .symbol = @ptrCast(value) };
    }

    // BigInt (convert to string representation)
    if (v8.v8_Value_IsBigInt(value)) {
        // For now, return placeholder
        // TODO: Implement BigInt to string conversion
        const bigint_str = try allocator.dupe(u8, "0");
        return runtime.ConsoleValue{ .bigint = bigint_str };
    }

    // Everything else is an Object
    return runtime.ConsoleValue{ .object = @ptrCast(value) };
}

// ============================================================================
// Instance to V8 Object Conversion (Phase 5: Streams Integration)
// ============================================================================

/// Convert runtime.Instance to V8 Object
///
/// This creates or retrieves a V8 wrapper object for a Zig runtime instance.
/// Used when passing controller instances to JavaScript callbacks.
///
/// Currently simplified: creates a plain V8 Object.
/// TODO: Use full V8Interface infrastructure for proper prototype chain.
///
/// Example:
/// ```zig
/// const controller_v8 = try instanceToV8Object(
///     controller_instance,
///     isolate,
///     context,
/// );
/// defer v8.v8_Object_Dispose(controller_v8);
/// ```
pub fn instanceToV8Object(
    instance: *runtime.Instance,
    isolate: *v8.Isolate,
    context: *v8.Context,
) ConversionError!*v8.Object {
    _ = instance; // TODO: Use instance state to populate V8 object

    // For now, create a plain V8 Object
    // In a full implementation, this would:
    // 1. Check if instance already has a V8 wrapper (stored in internal field)
    // 2. If not, create V8 Object with correct prototype
    // 3. Store instance pointer in V8 Object internal field
    // 4. Store V8 Object reference in instance for future lookups

    const obj = v8.v8_Object_New(isolate) orelse return ConversionError.OutOfMemory;
    _ = context; // Will be needed for property setup

    // TODO: Set up properties and methods using V8Interface infrastructure
    // For now, return plain object (sufficient for callbacks that don't access controller)

    return obj;
}

/// Ruling traceerr1-4's scope (lane traceerr1): of the errors a binding step
/// meets while it makes a value for script - a getter's steps, the
/// conversion of their result, a value crossing isolated worlds - only
/// OutOfMemory, a value it could not make (a wrapper its cache could not
/// record), newly throws. Every other error keeps the answer it had before
/// the lane: a property read as absent, an undefined, the step's own
/// TypeError (ruling traceerr1-5's note: a weak named element a garbage
/// tree no longer reaches answers NotFoundError, and reads as absent).
/// Pinned by tests/v8/traceerr1_unchecked_wrap_test.zig.
pub fn isValueNotMade(err: anyerror) bool {
    return err == error.OutOfMemory;
}

/// Convert runtime.Instance to V8 Value with correct prototype chain
///
/// A wrap its cache could not record answers UNDEFINED here: the binding
/// never calls this form, only tests that wrap with memory do. Every
/// conversion that hands script a platform object uses
/// `instanceToV8Checked`, whose OutOfMemory is the step's exception (lane
/// traceerr1, ruling traceerr1-4) - an undefined in its place was a wrong
/// value script could not tell from a real one.
///
/// It uses the template registry to wrap the instance with the correct V8
/// prototype chain.
///
/// Unlike instanceToV8Object (which creates a plain object), this function:
/// 1. Looks up the interface name from the instance's vtable
/// 2. Wraps the instance with the correct FunctionTemplate
/// 3. Returns a cached wrapper if one exists (preserving object identity)
///
/// Example:
/// ```zig
/// // In a property getter returning *runtime.Instance:
/// const v8_value = conv.instanceToV8(isolate, instance);
/// info.setReturnValue(v8_value);
/// ```
pub fn instanceToV8(isolate: *v8.Isolate, instance: *runtime.Instance) *v8.Value {
    return instanceToV8Checked(isolate, instance) catch v8.v8_Undefined(isolate) orelse invariant.fail(@src(), "an isolate always has undefined");
}

/// `instanceToV8`, except that a wrap that ran out of memory - its wrapper
/// cache could not take the instance - is that error rather than undefined:
/// the instance is not wrapped, owns no wrapper, and stays its caller's
/// (Codex row 15 Q22). Every other failure to wrap (no template for the
/// interface, no context) is still undefined.
pub fn instanceToV8Checked(isolate: *v8.Isolate, instance: *runtime.Instance) error{OutOfMemory}!*v8.Value {
    // The world of the realm converting it (protocol_worlds.zig): the main
    // world's - two loads - until the object's Browser made a world.
    const protocol_worlds = @import("protocol_worlds.zig");
    const world: u32 = if (@intFromPtr(instance) >= 0x1000 and protocol_worlds.mayConvertInWorld(instance))
        protocol_worlds.convertingWorld(isolate)
    else
        0;
    return instanceToV8InWorld(isolate, instance, world);
}

/// `instanceToV8Checked` in `world` (engine.WorldId; protocol_worlds.zig):
/// the object's wrapper in its relevant realm's world realm for `world` - the
/// relevant realm itself for the main world. An object with no realm in that
/// world (its realm was detached, or a world realm could not be made) is
/// undefined there: never another world's wrapper.
pub fn instanceToV8InWorld(isolate: *v8.Isolate, instance: *runtime.Instance, world: u32) error{OutOfMemory}!*v8.Value {
    const template_registry = @import("template_registry.zig");

    // Safety check: if instance pointer looks invalid, return undefined
    // This can happen with use-after-free or invalid pointers from DOM methods
    if (@intFromPtr(instance) < 0x1000) {
        // Pointer is in low memory region (likely null or invalid)
        return v8.v8_Undefined(isolate) orelse invariant.fail(@src(), "an isolate always has undefined");
    }

    // Get interface name from instance vtable
    const interface_name = template_registry.getInstanceInterfaceName(instance);

    // A Window's one wrapper is its realm's global - the WindowProxy it is
    // bound to (dom.window_globals): `iframe.contentWindow`, an event's
    // view or source, `frames[i]` all answer that object, with the realm's
    // interface objects on it.
    // The length first: the compare runs for every object wrapped - every
    // `list[i]` - and std.mem.eql is a call chain in the Debug build (5% of
    // an Array.prototype.indexOf over a NodeList, with the same test in
    // wrapInstanceAsV8Object). Same answer: only "Window" has both.
    if (interface_name.len == "Window".len and std.mem.eql(u8, interface_name, "Window")) {
        if (world != 0) return worldWindowProxyOrNull(isolate, instance, world);
        return windowProxyOrNull(isolate, instance);
    }

    // A platform object has one wrapper, made in its relevant realm - the
    // realm it was created in, `instance.ctx` - whichever realm is current
    // (engine-protocol.md, "Realms"; the protocol's own operations do the
    // same through protocol_support.relevantWrapper). Wrapping in the current
    // realm made a second wrapper, in another realm's wrapper cache, for a
    // node a frame's script had already seen: `frame.contentDocument.body`
    // read from the parent was not the frame's own `document.body`.
    //
    // The realm's context is BORROWED from its record: the wrapper cache is
    // looked up, and the object made, in it (V8 enters it for the call). The
    // current context stands in only when the relevant realm has no engine
    // realm of this agent behind it - it ended, or it is another agent's -
    // and that handle, from v8_Isolate_GetCurrentContext, is this call's.
    // (It used to be released on the other branch too, which disposed the
    // realm's own context handle.)
    const relevant = if (world != 0)
        (worldContext(isolate, instance, world) orelse return v8.v8_Undefined(isolate) orelse invariant.fail(@src(), "an isolate always has undefined"))
    else
        relevantContext(isolate, instance);
    const current: ?*v8.Context = if (relevant == null) v8.v8_Isolate_GetCurrentContext(isolate) else null;
    defer if (current) |c| v8.v8_Context_Dispose(c);
    const context: *v8.Context = relevant orelse current orelse return v8.v8_Undefined(isolate) orelse invariant.fail(@src(), "an isolate always has undefined");

    // Wrap with correct prototype using template registry
    const v8_obj = template_registry.wrapInstanceAsV8Object(
        instance,
        interface_name,
        isolate,
        context,
    ) catch |err| {
        if (err == error.OutOfMemory) return error.OutOfMemory;
        // Template not registered or other error, return undefined
        return v8.v8_Undefined(isolate) orelse invariant.fail(@src(), "an isolate always has undefined");
    };

    return @ptrCast(v8_obj);
}

/// A Window as script sees it: the global it is bound to (a `Global<Object>*`,
/// BORROWED from the realm's wrapper cache, which SetReturnValueGlobal reads),
/// or null when it has none to answer with:
/// - its teardown ran (a realm's end frees its state, the binding with it);
/// - its realm has no engine left: the collector took a detached realm's
///   context and its global with it, in the collection whose finalizers
///   disposed the cached handle the binding names, before the realm's end -
///   a queued task - has run (lane winslot1, E4;
///   tests/v8/window_collected_realm_conversion_test.zig). realmCollected
///   marks the realm first (engine_ctx null), and a global proxy cannot be
///   collected while its context lives, so a realm that still has an engine
///   never names a disposed handle.
/// Never an ordinary wrapper: a Window wrapped in another realm's cache was
/// freed by that cache's sweep - its destructor run a second time and its
/// slot returned - while every holder of it read on (lane winslot1, E3;
/// tests/v8/window_dead_conversion_test.zig). Blink's DOMWindow::Wrap
/// answers v8::Null for a window with no frame
/// (core/frame/dom_window.cc).
///
/// Either answer is BORROWED, as every wrapper instanceToV8Checked answers
/// is: its callers release only an undefined (owned = IsUndefined), so an
/// owned null here was cloned or kept by every one of them and released by
/// none - a posted message whose source window's realm ended before its
/// delivery leaked one through MessageEvent.holdSource -> traceValue ->
/// relevantWrapper (lane nav2 C2's leak hunt; lane leaks1,
/// tests/v8/window_realm_ended_null_ownership_test.zig).
fn windowProxyOrNull(isolate: *v8.Isolate, window: *runtime.Instance) *v8.Value {
    if (!window.ctx.hasEngine()) return borrowedNull(isolate);
    const bound_global = @import("dom").window_globals.boundGlobal(window) orelse
        return borrowedNull(isolate);
    return @ptrCast(bound_global);
}

/// The isolate's null, BORROWED (its adapter record keeps it until the
/// isolate is disposed): nothing to release.
///
/// Only the snapshot creator's isolate has no record, and only the snapshot
/// generator makes one: a Window with no realm converted while a snapshot is
/// made gets a new null, owned and never released, in a build-time process
/// that exits when the snapshot is written. A runtime isolate always has its
/// record (v8_Isolate_New, v8_Isolate_NewFromSnapshot), so a runtime
/// conversion never takes that branch.
fn borrowedNull(isolate: *v8.Isolate) *v8.Value {
    return v8.v8_Isolate_BorrowedNull(isolate) orelse v8.v8_Null(isolate) orelse invariant.fail(@src(), "an isolate always has null");
}

/// A Window as script of isolated world `world` sees it: the global of its
/// realm's world realm for `world` - made on first need (`frames[0]`,
/// `parent`, an event's `view` read in the world) - BORROWED from that realm's
/// cache, or null as `windowProxyOrNull` answers it.
fn worldWindowProxyOrNull(isolate: *v8.Isolate, window: *runtime.Instance, world: u32) *v8.Value {
    if (!window.ctx.hasEngine()) return borrowedNull(isolate);
    const realm = @import("protocol_worlds.zig").wrapperRealm(window.ctx, world) orelse return borrowedNull(isolate);
    const storage = realm.getV8WrapperCacheStorage() orelse return borrowedNull(isolate);
    const cache: *@import("wrapper_cache.zig").WrapperCache = @ptrCast(@alignCast(storage));
    const global = cache.get(window) orelse return borrowedNull(isolate);
    return @ptrCast(global);
}

/// The context of `instance`'s relevant realm's world realm for `world`,
/// BORROWED from its record - or null when it has none of `isolate`'s.
fn worldContext(isolate: *v8.Isolate, instance: *runtime.Instance, world: u32) ?*v8.Context {
    const relevant = instance.ctx;
    if (relevant.engine_ctx == null) return null;
    if (@import("realm_entry.zig").agentOf(relevant) != isolate) return null;
    return @import("protocol_worlds.zig").wrapperContext(relevant, world);
}

/// `instance`'s relevant realm's context, BORROWED from the realm record -
/// or null when that realm has no engine realm of `isolate` behind it (it
/// ended: context_manager nulls a retired realm's engine_ctx; or it belongs
/// to another agent).
fn relevantContext(isolate: *v8.Isolate, instance: *runtime.Instance) ?*v8.Context {
    const realm = instance.ctx;
    const engine_ctx = realm.engine_ctx orelse return null;
    if (@import("realm_entry.zig").agentOf(realm) != isolate) return null;
    return @ptrCast(@alignCast(engine_ctx));
}

/// Chunk type tag for type-safe chunk conversion
///
/// When passing chunks through Streams, we wrap them in this tagged union
/// to preserve type information. This avoids unsafe type punning.
pub const ChunkType = enum {
    v8_value, // Already a V8 Value
    instance, // runtime.Instance
    string, // []const u8
    number_f64, // f64
    number_i32, // i32
    boolean, // bool
    undefined_type, // Explicitly undefined
};

/// Type-safe chunk wrapper
///
/// Use this when passing chunks through Streams to preserve type information.
pub const Chunk = union(ChunkType) {
    v8_value: *v8.Value,
    instance: *runtime.Instance,
    string: []const u8,
    number_f64: f64,
    number_i32: i32,
    boolean: bool,
    undefined_type: void,
};

/// Convert a type-safe Chunk to V8 Value
///
/// This is the preferred way to convert chunks - type-safe and explicit.
///
/// Example:
/// ```zig
/// const chunk = Chunk{ .string = "hello" };
/// const chunk_v8 = try chunkToV8ValueSafe(chunk, isolate, context);
/// defer v8.v8_Value_Dispose(chunk_v8);
/// ```
pub fn chunkToV8ValueSafe(
    chunk: Chunk,
    isolate: *v8.Isolate,
    context: *v8.Context,
) ConversionError!*v8.Value {
    return switch (chunk) {
        .v8_value => |v| v,

        .instance => |inst| blk: {
            const obj = try instanceToV8Object(inst, isolate, context);
            break :blk @ptrCast(obj);
        },

        .string => |str| newStringFromWtf8(isolate, str) orelse return ConversionError.OutOfMemory,

        .number_f64 => |num| blk: {
            const v8_num = v8.v8_Number_New(isolate, num);
            break :blk @ptrCast(v8_num);
        },

        .number_i32 => |num| blk: {
            const v8_num = v8.v8_Number_New(isolate, @floatFromInt(num));
            break :blk @ptrCast(v8_num);
        },

        .boolean => |b| blk: {
            // TODO: Implement v8_Boolean_New in v8_wrapper.cpp
            // For now, use number conversion (0/1) cast to boolean
            const num_val: f64 = if (b) 1.0 else 0.0;
            const v8_num = v8.v8_Number_New(isolate, num_val);
            break :blk @ptrCast(v8_num);
        },

        .undefined_type => blk: {
            _ = chunk.undefined_type;
            const undef = v8.v8_Undefined(isolate) orelse
                return ConversionError.OutOfMemory;
            break :blk undef;
        },
    };
}

/// Convert an opaque chunk pointer to a V8 Value (legacy/unsafe)
///
/// **DEPRECATED**: Use chunkToV8ValueSafe() with Chunk union instead.
///
/// This function attempts to guess the chunk type from an opaque pointer,
/// which is inherently unsafe. It's kept for backward compatibility but
/// should be replaced with the type-safe Chunk approach.
///
/// Example:
/// ```zig
/// const chunk_v8 = try chunkToV8Value(
///     chunk_ptr,
///     isolate,
///     context,
/// );
/// defer v8.v8_Value_Dispose(chunk_v8);
/// ```
pub fn chunkToV8Value(
    chunk: *const anyopaque,
    isolate: *v8.Isolate,
    context: *v8.Context,
) ConversionError!*v8.Value {
    _ = chunk;
    _ = context;

    // Without type information, we can't safely convert
    // Return undefined as safe fallback
    //
    // TODO: Migrate call sites to use Chunk union + chunkToV8ValueSafe()

    const undef = v8.v8_Undefined(isolate) orelse return ConversionError.OutOfMemory;
    return undef;
}

// ============================================================================
// Generic Conversion Functions
// ============================================================================

/// Generic Zig to V8 value conversion
///
/// Handles conversion of common Zig types to V8 values.
/// Used by Promise.resolve() and other generic APIs.
///
/// Supported types:
/// - void: converts to undefined
/// - bool: converts to V8 Boolean
/// - integers: convert to V8 Number
/// - floats: convert to V8 Number
/// - []const u8 / DOMString: convert to V8 String
/// - *anyopaque: returns as-is (assumes already a V8 Value)
/// - structs with value/done fields: creates iterator result object
pub fn toV8(
    comptime T: type,
    isolate: *v8.Isolate,
    context: *v8.Context,
    value: T,
) ConversionError!*v8.Value {
    const info = @typeInfo(T);

    switch (info) {
        .void => {
            return v8.v8_Undefined(isolate) orelse return ConversionError.OutOfMemory;
        },
        .bool => {
            return toV8Boolean(isolate, value);
        },
        .int, .comptime_int => {
            const float_val: f64 = @floatFromInt(value);
            return @ptrCast(v8.v8_Number_New(isolate, float_val) orelse return ConversionError.OutOfMemory);
        },
        .float, .comptime_float => {
            return @ptrCast(v8.v8_Number_New(isolate, @floatCast(value)) orelse return ConversionError.OutOfMemory);
        },
        .pointer => |ptr_info| {
            if (ptr_info.size == .slice and ptr_info.child == u8) {
                // []const u8 - convert to string, its lone surrogates kept
                return newStringFromWtf8(isolate, value) orelse ConversionError.OutOfMemory;
            } else if (ptr_info.child == anyopaque) {
                // *anyopaque - assume it's already a V8 value pointer
                return @ptrCast(value);
            } else {
                // Unsupported pointer type
                return ConversionError.TypeError;
            }
        },
        .@"struct" => {
            // Check if it's an IteratorResult-like struct
            if (@hasField(T, "value") and @hasField(T, "done")) {
                // Create { value: X, done: Y } object
                // CROSS-REALM SUPPORT: Create object in specified context
                const obj = v8.v8_Object_NewInContext(context) orelse return ConversionError.OutOfMemory;

                // Set "done" property
                const done_key = v8.v8_String_NewFromUtf8(isolate, "done", 4) orelse
                    return ConversionError.OutOfMemory;
                const done_value: *v8.Value = @ptrCast(toV8Boolean(isolate, value.done));
                _ = v8.v8_Object_Set(obj, context, @ptrCast(done_key), done_value);

                // Set "value" property
                const value_key = v8.v8_String_NewFromUtf8(isolate, "value", 5) orelse
                    return ConversionError.OutOfMemory;

                // Value may be runtime.JSValue (tagged union) or *anyopaque
                // Handle both cases for compatibility
                const value_v8: *v8.Value = if (value.value) |v| blk: {
                    // Check if v is a runtime.JSValue by checking if it has asEngineHandle
                    const V = @TypeOf(v);
                    if (@typeInfo(V) == .@"union") {
                        // This is a runtime.JSValue - convert using toV8Value which handles
                        // Global/Local handle scopes correctly
                        break :blk toV8Value(V, isolate, context, v) catch {
                            break :blk v8.v8_Undefined(isolate) orelse return ConversionError.OutOfMemory;
                        };
                    } else if (@typeInfo(V) == .pointer) {
                        // Legacy *anyopaque case - assume it's already a Global handle
                        break :blk @ptrCast(v);
                    } else {
                        break :blk v8.v8_Undefined(isolate) orelse return ConversionError.OutOfMemory;
                    }
                } else v8.v8_Undefined(isolate) orelse return ConversionError.OutOfMemory;

                _ = v8.v8_Object_Set(obj, context, @ptrCast(value_key), value_v8);

                return @ptrCast(obj);
            }
            return ConversionError.TypeError;
        },
        .optional => |opt_info| {
            if (value) |v| {
                return toV8(opt_info.child, isolate, context, v);
            } else {
                return v8.v8_Null(isolate) orelse return ConversionError.OutOfMemory;
            }
        },
        else => {
            return ConversionError.TypeError;
        },
    }
}

// ============================================================================
// V8 Value Type Detection (for external JSValue conversion)
// ============================================================================

/// V8 value type tag (used by callers to build their own JSValue)
///
/// This allows modules with JSValue access to convert V8 values without
/// this module needing to import streams_common (avoiding circular deps).
pub const V8ValueType = enum {
    undefined,
    null_type,
    boolean,
    number,
    string,
    object,
    typed_array,
    other,
};

/// Detect the type of a V8 Value
///
/// Returns a type tag that callers can use to build JSValue or other types.
pub fn detectV8ValueType(value: *v8.Value) V8ValueType {
    if (v8.v8_Value_IsUndefined(value)) return .undefined;
    if (v8.v8_Value_IsNull(value)) return .null_type;
    if (v8.v8_Value_IsBoolean(value)) return .boolean;
    if (v8.v8_Value_IsNumber(value)) return .number;
    if (v8.v8_Value_IsString(value)) return .string;
    if (v8.v8_Value_IsTypedArray(value)) return .typed_array;
    if (v8.v8_Value_IsObject(value)) return .object;
    return .other;
}

/// Extract boolean value from V8 Value
pub fn extractV8Boolean(isolate: *v8.Isolate, value: *v8.Value) bool {
    return v8.v8_Value_BooleanValue(value, isolate);
}

/// Extract number value from V8 Value
pub fn extractV8Number(context: *v8.Context, value: *v8.Value) f64 {
    return v8.v8_Value_NumberValue(value, context);
}

/// Extract string from V8 Value (allocates)
pub fn extractV8StringAlloc(
    allocator: std.mem.Allocator,
    context: *v8.Context,
    value: *v8.Value,
) ConversionError![]u8 {
    const str = v8.v8_Value_ToString(value, context) orelse return ConversionError.StringError;
    defer v8.v8_String_Dispose(str);

    const length = v8.v8_String_Utf8Length(str);
    if (length < 0) return ConversionError.StringError;

    if (length == 0) {
        return &[_]u8{};
    }

    const buffer = try allocator.alloc(u8, @intCast(length));
    errdefer allocator.free(buffer);

    const written = v8.v8_String_WriteUtf8(str, buffer.ptr, @intCast(length));
    if (written != length) {
        return ConversionError.StringError;
    }

    return buffer;
}

/// Create V8 undefined value
pub fn createV8Undefined(isolate: *v8.Isolate) ConversionError!*v8.Value {
    return v8.v8_Undefined(isolate) orelse return ConversionError.OutOfMemory;
}

/// Create V8 null value
pub fn createV8Null(isolate: *v8.Isolate) ConversionError!*v8.Value {
    return v8.v8_Null(isolate) orelse return ConversionError.OutOfMemory;
}

/// Create V8 boolean value
pub fn createV8Boolean(isolate: *v8.Isolate, value: bool) ConversionError!*v8.Value {
    return v8.v8_Boolean_New(isolate, value) orelse return ConversionError.OutOfMemory;
}

/// Create V8 number value
pub fn createV8Number(isolate: *v8.Isolate, value: f64) ConversionError!*v8.Value {
    return @ptrCast(v8.v8_Number_New(isolate, value));
}

/// Create V8 string value from slice
pub fn createV8String(isolate: *v8.Isolate, value: []const u8) ConversionError!*v8.Value {
    return newStringFromWtf8(isolate, value) orelse ConversionError.OutOfMemory;
}

// ============================================================================
// Symbol.iterator Helpers (for WebIDL sequence conversion)
// ============================================================================

/// Entry from iterating a sequence<sequence<USVString>> (e.g., for URLSearchParams)
pub const SequencePair = struct {
    name: []const u8,
    value: []const u8,
};

/// Iterate a V8 object using Symbol.iterator and return name-value pairs.
/// This implements the WebIDL sequence<sequence<USVString>> conversion.
///
/// Per the URL Standard, URLSearchParams constructor accepts:
/// 1. A string (query string)
/// 2. A sequence<sequence<USVString>> where each inner sequence has exactly 2 items
/// 3. A record<USVString, USVString>
///
/// This function handles case 2 by:
/// - Getting Symbol.iterator from the object
/// - Calling the iterator to get an iterator object
/// - Iterating with next() until done
/// - Each yielded value must be iterable and produce exactly 2 string items
///
/// Returns null if the object is not iterable.
/// Returns error.TypeError if inner sequences don't have exactly 2 elements.
pub fn iterateAsSequencePairs(
    allocator: std.mem.Allocator,
    isolate: *v8.Isolate,
    context: *v8.Context,
    value: *v8.Value,
) ConversionError!?[]SequencePair {
    // Must be an object to be iterable
    if (!v8.v8_Value_IsObject(value)) {
        return null;
    }
    const obj: *v8.Object = @ptrCast(value);

    // Get Symbol.iterator
    const symbol_iterator = v8.v8_Symbol_GetIterator(isolate) orelse return null;

    // Get the @@iterator method from the object
    const iterator_method = v8.v8_Object_GetPropertyWithSymbol(context, obj, symbol_iterator) orelse return null;

    // Must be a function
    if (!v8.v8_Value_IsFunction(iterator_method)) {
        return null;
    }
    const iterator_fn: *v8.Function = @ptrCast(iterator_method);

    // Call the iterator function with the object as 'this'
    var dummy_args: [0]*v8.Value = undefined;
    const iterator_obj = v8.v8_Function_Call(iterator_fn, context, @ptrCast(obj), 0, &dummy_args) orelse return null;

    if (!v8.v8_Value_IsObject(iterator_obj)) {
        return null;
    }

    // Get the "next" method from the iterator
    const next_key = v8.v8_String_NewFromUtf8(isolate, "next", 4) orelse return ConversionError.OutOfMemory;
    const next_method = v8.v8_Object_Get(@ptrCast(iterator_obj), context, @ptrCast(next_key)) orelse return null;

    if (!v8.v8_Value_IsFunction(next_method)) {
        return null;
    }
    const next_fn: *v8.Function = @ptrCast(next_method);

    // Collect pairs by iterating
    var pairs: std.ArrayList(SequencePair) = .empty;
    errdefer {
        for (pairs.items) |pair| {
            if (pair.name.len > 0) allocator.free(pair.name);
            if (pair.value.len > 0) allocator.free(pair.value);
        }
        pairs.deinit(allocator);
    }

    const done_key = v8.v8_String_NewFromUtf8(isolate, "done", 4) orelse return ConversionError.OutOfMemory;
    const value_key = v8.v8_String_NewFromUtf8(isolate, "value", 5) orelse return ConversionError.OutOfMemory;

    // Iterate
    while (true) {
        // Call next()
        var next_args: [0]*v8.Value = undefined;
        const result = v8.v8_Function_Call(next_fn, context, iterator_obj, 0, &next_args) orelse break;

        if (!v8.v8_Value_IsObject(result)) break;

        // Check if done
        const done_val = v8.v8_Object_Get(@ptrCast(result), context, @ptrCast(done_key)) orelse break;
        if (v8.v8_Value_BooleanValue(done_val, isolate)) break;

        // Get the yielded value
        const yielded = v8.v8_Object_Get(@ptrCast(result), context, @ptrCast(value_key)) orelse continue;

        // The yielded value must be iterable (inner sequence) with exactly 2 elements
        // Iterate it to get name and value
        const pair_result = try iteratePairElements(allocator, isolate, context, yielded);
        if (pair_result == null) {
            // Not a valid pair - throw TypeError
            return ConversionError.TypeError;
        }
        try pairs.append(allocator, pair_result.?);
    }

    return try pairs.toOwnedSlice(allocator);
}

/// Iterate an inner sequence to extract exactly 2 string elements.
/// Returns null if the value is not iterable or doesn't have exactly 2 elements.
fn iteratePairElements(
    allocator: std.mem.Allocator,
    isolate: *v8.Isolate,
    context: *v8.Context,
    value: *v8.Value,
) ConversionError!?SequencePair {
    // Handle array case (most common)
    if (v8.v8_Value_IsArray(value)) {
        const arr: *v8.Array = @ptrCast(value);
        const len = v8.v8_Array_Length(arr);

        // Must have exactly 2 elements
        if (len != 2) {
            return null;
        }

        // Get elements
        const elem0 = v8.v8_Array_Get(context, arr, 0) orelse return null;
        const elem1 = v8.v8_Array_Get(context, arr, 1) orelse return null;

        // Convert to strings using ToString
        const name = try extractV8StringAlloc(allocator, context, elem0);
        errdefer allocator.free(name);
        const val = try extractV8StringAlloc(allocator, context, elem1);

        return SequencePair{
            .name = name,
            .value = val,
        };
    }

    // Handle general iterable case using Symbol.iterator
    if (!v8.v8_Value_IsObject(value)) {
        return null;
    }
    const obj: *v8.Object = @ptrCast(value);

    // Get Symbol.iterator
    const symbol_iterator = v8.v8_Symbol_GetIterator(isolate) orelse return null;
    const iterator_method = v8.v8_Object_GetPropertyWithSymbol(context, obj, symbol_iterator) orelse return null;

    if (!v8.v8_Value_IsFunction(iterator_method)) {
        return null;
    }
    const iterator_fn: *v8.Function = @ptrCast(iterator_method);

    // Call the iterator
    var dummy_args: [0]*v8.Value = undefined;
    const iterator_obj = v8.v8_Function_Call(iterator_fn, context, @ptrCast(obj), 0, &dummy_args) orelse return null;

    if (!v8.v8_Value_IsObject(iterator_obj)) {
        return null;
    }

    // Get next method
    const next_key = v8.v8_String_NewFromUtf8(isolate, "next", 4) orelse return ConversionError.OutOfMemory;
    const next_method = v8.v8_Object_Get(@ptrCast(iterator_obj), context, @ptrCast(next_key)) orelse return null;

    if (!v8.v8_Value_IsFunction(next_method)) {
        return null;
    }
    const next_fn: *v8.Function = @ptrCast(next_method);

    const done_key = v8.v8_String_NewFromUtf8(isolate, "done", 4) orelse return ConversionError.OutOfMemory;
    const value_key = v8.v8_String_NewFromUtf8(isolate, "value", 5) orelse return ConversionError.OutOfMemory;

    // Collect exactly 2 elements
    var elements: [2][]u8 = .{ &[_]u8{}, &[_]u8{} };
    var count: usize = 0;

    while (count < 3) { // Iterate up to 3 times to detect if there are more than 2 elements
        var next_args: [0]*v8.Value = undefined;
        const result = v8.v8_Function_Call(next_fn, context, iterator_obj, 0, &next_args) orelse break;

        if (!v8.v8_Value_IsObject(result)) break;

        const done_val = v8.v8_Object_Get(@ptrCast(result), context, @ptrCast(done_key)) orelse break;
        if (v8.v8_Value_BooleanValue(done_val, isolate)) break;

        const elem = v8.v8_Object_Get(@ptrCast(result), context, @ptrCast(value_key)) orelse continue;

        if (count < 2) {
            elements[count] = try extractV8StringAlloc(allocator, context, elem);
        }
        count += 1;
    }

    // Must have exactly 2 elements
    if (count != 2) {
        // Free any allocated strings
        if (elements[0].len > 0) allocator.free(elements[0]);
        if (elements[1].len > 0) allocator.free(elements[1]);
        return null;
    }

    return SequencePair{
        .name = elements[0],
        .value = elements[1],
    };
}

/// Check if a V8 value is iterable (has Symbol.iterator method).
pub fn isIterable(isolate: *v8.Isolate, context: *v8.Context, value: *v8.Value) bool {
    if (!v8.v8_Value_IsObject(value)) {
        // Strings are iterable but we handle them separately
        return v8.v8_Value_IsString(value);
    }
    const obj: *v8.Object = @ptrCast(value);

    // Get Symbol.iterator
    const symbol_iterator = v8.v8_Symbol_GetIterator(isolate) orelse return false;
    const iterator_method = v8.v8_Object_GetPropertyWithSymbol(context, obj, symbol_iterator) orelse return false;

    return v8.v8_Value_IsFunction(iterator_method);
}

/// Iterate a V8 object as record<USVString, USVString> for URLSearchParams.
/// Returns the object's own enumerable string-keyed properties as pairs.
pub fn iterateAsRecordPairs(
    allocator: std.mem.Allocator,
    context: *v8.Context,
    value: *v8.Value,
) ConversionError!?[]SequencePair {
    if (!v8.v8_Value_IsObject(value)) {
        return null;
    }
    const obj: *v8.Object = @ptrCast(value);

    // Get own property names
    const names = v8.v8_Object_GetOwnPropertyNames(context, obj) orelse return null;

    const length = v8.v8_Array_Length(names);
    if (length == 0) {
        return &[_]SequencePair{};
    }

    var pairs: std.ArrayList(SequencePair) = .empty;
    errdefer {
        for (pairs.items) |pair| {
            if (pair.name.len > 0) allocator.free(pair.name);
            if (pair.value.len > 0) allocator.free(pair.value);
        }
        pairs.deinit(allocator);
    }

    for (0..length) |i| {
        const key_val = v8.v8_Array_Get(context, names, @intCast(i)) orelse continue;
        const prop_val = v8.v8_Object_Get(obj, context, key_val) orelse continue;

        const key_str = try extractV8StringAlloc(allocator, context, key_val);
        errdefer allocator.free(key_str);
        const val_str = try extractV8StringAlloc(allocator, context, prop_val);

        try pairs.append(allocator, SequencePair{
            .name = key_str,
            .value = val_str,
        });
    }

    return try pairs.toOwnedSlice(allocator);
}

// ============================================================================
// Tests
// ============================================================================

// Zig 0.17 compat: Zig 0.17's @typeInfo is struct-of-arrays. These rebuild 0.16's lists
// (comptime-only element types, so every call is evaluated at comptime).
const Zig017Param = struct { type: ?type, is_generic: bool, is_noalias: bool };
fn zig017ParamsOf(comptime info: @import("std").builtin.Type.Fn) [info.param_types.len]Zig017Param {
    var out: [info.param_types.len]Zig017Param = undefined;
    for (info.param_types, info.param_attrs, 0..) |t, a, i| out[i] = .{ .type = t, .is_generic = t == null, .is_noalias = a.@"noalias" };
    return out;
}
const Zig017Decl = struct { name: [:0]const u8, comptime_only: type = void };
fn zig017DeclsOf(comptime names: []const [:0]const u8) [names.len]Zig017Decl {
    var out: [names.len]Zig017Decl = undefined;
    for (names, 0..) |n, i| out[i] = .{ .name = n };
    return out;
}

// Zig 0.17 compat: 0.16's StructField/UnionField/EnumField list, rebuilt at comptime from
// Zig 0.17's struct-of-arrays @typeInfo (a comptime-only element type: calls run at comptime).
pub const Zig017Field = struct {
    name: [:0]const u8,
    type: type = void,
    default_value_ptr: ?*const anyopaque = null,
    is_comptime: bool = false,
    alignment: ?usize = null,
    value: comptime_int = 0,

    pub fn defaultValue(comptime f: Zig017Field) ?f.type {
        const dp: *const f.type = @ptrCast(@alignCast(f.default_value_ptr orelse return null));
        return dp.*;
    }
};
fn zig017FieldsOf(comptime info: anytype) [info.field_names.len]Zig017Field {
    var out: [info.field_names.len]Zig017Field = undefined;
    if (@hasField(@TypeOf(info), "field_values")) {
        for (info.field_names, info.field_values, 0..) |n, v, i| out[i] = .{ .name = n, .value = v };
        return out;
    }
    for (info.field_names, info.field_types, info.field_attrs, 0..) |n, t, a, i| out[i] = .{
        .name = n,
        .type = t,
        .default_value_ptr = if (@hasField(@TypeOf(a), "default_value_ptr")) a.default_value_ptr else null,
        .is_comptime = if (@hasField(@TypeOf(a), "comptime")) a.@"comptime" else false,
        .alignment = a.@"align",
    };
    return out;
}
fn zig017FieldsOfType(comptime T: type) [@import("std").meta.fieldNames(T).len]Zig017Field {
    return switch (@typeInfo(T)) {
        .@"struct" => |s| zig017FieldsOf(s),
        .@"union" => |u| zig017FieldsOf(u),
        .@"enum" => |e| zig017FieldsOf(e),
        else => @compileError("zig017FieldsOfType: not a struct, union or enum"),
    };
}
