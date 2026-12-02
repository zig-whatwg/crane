//! Attributes whose getter returns a NEW platform object on every read - a
//! fresh result - which the binding frees itself when it cannot wrap it
//! (lane leak2, queue 107; [ruling leak2-5]).
//!
//! An operation says so in its IDL: [NewObject] (WebIDL 3.3.13, "a reference
//! to a newly created object must always be returned"), which codegen reads
//! into the interface's `new_object_operations`. IDL cannot say it of an
//! attribute - [NewObject] applies to operations only - so an attribute is
//! fresh only by an entry here, each with the spec sentence that makes it
//! so. The default is NOT fresh: a getter's result the owner keeps (a
//! [SameObject] child, a cached list) is as unwrapped on its first read as a
//! fresh one, and freeing it would free it under its owner
//! (binding_plumbing.releaseFailedFreshResult, gc.releaseFreshResult).
//!
//! Codegen writes the entries of each interface into its
//! `Meta.fresh_result_attributes` and refuses an entry that is not one of
//! the interface's own regular attributes, that is [SameObject], or whose
//! getter returns anything but a platform object (`check`).

const std = @import("std");
const types = @import("types.zig");

pub const Entry = struct {
    /// The interface whose prototype has the attribute: its includer, for a
    /// mixin's.
    interface: []const u8,
    attribute: []const u8,
    /// The spec text that makes every read a new object.
    spec: []const u8,
};

/// tests/v8/leak2_fresh_result_wrap_failure_test.zig's sweep reads every
/// accessor of its fixtures with their wraps failing, and names any getter
/// that left an object owned by nobody - an entry here, or a getter that
/// should keep what it returns. Its <video> fixture (lane keptchild1,
/// [ruling keptchild1-10]) found the media element's three; HTML has no other
/// attribute getter that returns a new platform object (audioTracks and
/// videoTracks are [SameObject] live lists; getStartDate() is an operation
/// returning a JavaScript Date).
pub const entries = [_]Entry{
    .{ .interface = "HTMLMediaElement", .attribute = "buffered", .spec = "HTML 4.8.11.5: \"The buffered getter steps are to return a new normalized TimeRanges object that represents the ranges of this's media resource\" (impls/HTMLMediaElement.zig get_buffered: interfaces.TimeRanges.init per call)" },
    .{ .interface = "HTMLMediaElement", .attribute = "played", .spec = "HTML 4.8.11.8: \"The played getter steps are to return a new normalized TimeRanges object that represents the ranges of points on the media timeline\" (get_played: interfaces.TimeRanges.init per call)" },
    .{ .interface = "HTMLMediaElement", .attribute = "seekable", .spec = "HTML 4.8.11.9: \"The seekable getter steps are to return a new normalized TimeRanges object that represents the ranges of the media resource\" (get_seekable: interfaces.TimeRanges.init per call)" },
};

pub const CheckError = error{FreshResultAttribute};

/// Why `attr` cannot be a fresh-results attribute, or null when it can:
/// a regular (not static) attribute, not [SameObject], whose getter returns
/// a platform object (`return_type`, writer.getterReturnType's answer).
pub fn refusal(attr: types.Attribute, return_type: []const u8) ?[]const u8 {
    if (attr.static) return "it is static";
    for (attr.extAttrs) |ext| {
        if (std.mem.eql(u8, ext.name, "SameObject")) return "it is [SameObject]: its owner keeps the object";
    }
    if (!std.mem.eql(u8, return_type, "*runtime.Instance")) return "its getter does not return a platform object";
    return null;
}

/// The entries for `interface_name`, checked against its own attributes:
/// each must name one of them, and be one `refusal` allows. `types_of`
/// answers an attribute's getter return type (`returnType(attr)`: the
/// writer's getterReturnType over its type registry).
pub fn check(
    interface_name: []const u8,
    own_attributes: []const types.Attribute,
    list: []const Entry,
    types_of: anytype,
) CheckError!void {
    for (list) |entry| {
        if (!std.mem.eql(u8, entry.interface, interface_name)) continue;
        const attr = for (own_attributes) |a| {
            if (std.mem.eql(u8, a.name, entry.attribute)) break a;
        } else {
            std.debug.print("codegen: fresh_results.zig: {s}.{s} is not an attribute of {s}\n", .{ entry.interface, entry.attribute, interface_name });
            return error.FreshResultAttribute;
        };
        if (refusal(attr, types_of.returnType(attr))) |why| {
            std.debug.print("codegen: fresh_results.zig: {s}.{s} cannot be a fresh result: {s}\n", .{ entry.interface, entry.attribute, why });
            return error.FreshResultAttribute;
        }
    }
}

const testing = std.testing;

/// Every getter returns `answer`, for the tests.
const AllTyped = struct {
    answer: []const u8,

    fn returnType(self: AllTyped, attr: types.Attribute) []const u8 {
        _ = attr;
        return self.answer;
    }
};

const interfaceTyped: AllTyped = .{ .answer = "*runtime.Instance" };
const stringTyped: AllTyped = .{ .answer = "runtime.DOMString" };

test "an entry names a regular attribute that returns a platform object, never a [SameObject] or static one" {
    var same_object = [_]types.ExtendedAttribute{.{ .name = "SameObject" }};
    const attributes = [_]types.Attribute{
        .{ .name = "fresh", .idlType = .{ .type = "DOMRect" }, .readonly = true },
        .{ .name = "kept", .idlType = .{ .type = "DOMRect" }, .readonly = true, .extAttrs = &same_object },
        .{ .name = "shared", .idlType = .{ .type = "DOMRect" }, .readonly = true, .static = true },
    };
    try check("Box", &attributes, &.{.{ .interface = "Box", .attribute = "fresh", .spec = "returns a new DOMRect" }}, interfaceTyped);
    // Another interface's entries are not this one's.
    try check("Box", &attributes, &.{.{ .interface = "Other", .attribute = "missing", .spec = "" }}, interfaceTyped);
    try testing.expectError(error.FreshResultAttribute, check("Box", &attributes, &.{.{ .interface = "Box", .attribute = "missing", .spec = "" }}, interfaceTyped));
    try testing.expectError(error.FreshResultAttribute, check("Box", &attributes, &.{.{ .interface = "Box", .attribute = "kept", .spec = "" }}, interfaceTyped));
    try testing.expectError(error.FreshResultAttribute, check("Box", &attributes, &.{.{ .interface = "Box", .attribute = "shared", .spec = "" }}, interfaceTyped));
    try testing.expectError(error.FreshResultAttribute, check("Box", &attributes, &.{.{ .interface = "Box", .attribute = "fresh", .spec = "" }}, stringTyped));
}

test "every entry names its interface and attribute and quotes its spec text" {
    for (entries) |entry| {
        try testing.expect(entry.interface.len > 0);
        try testing.expect(entry.attribute.len > 0);
        try testing.expect(entry.spec.len > 0);
    }
}
