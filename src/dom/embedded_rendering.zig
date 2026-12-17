//! Whether an object element is a replaced box, as the hook its impl sets
//! it through (HTML 15.4.1: "An object element that represents an image,
//! plugin, or its content navigable is expected to be treated as a replaced
//! element. Other object elements are expected to be treated as ordinary
//! elements in the rendering model" - its fallback content laid out as its
//! children). What it represents is the object's processing state
//! (html.embedded_content), which only HTMLObjectElement's impl reaches; the
//! layout source asks here. An embed element is a replaced element whatever
//! it represents (the same section), so it needs no answer.
//!
//! lint-impls: hook for HTMLObjectElement

const runtime = @import("runtime");
const Hook = @import("hook.zig").Hook;

/// What HTMLObjectElement's impl supplies.
pub const Implementation = struct {
    /// Whether `object` (an HTML object element) represents its nested
    /// content - not an image, a plugin or its content navigable.
    represents_nested_content: *const fn (object: *runtime.Instance) bool,
};

// process-wide: hook table written once at process start by HTMLObjectElement.installHooks; what each object represents is its own state
var implementation: Hook(?Implementation) = .init(null);

/// Called by HTMLObjectElement's installHooks, once, at process start.
pub fn install(impl: Implementation) void {
    implementation.install(impl);
}

/// Whether `object` lays out as an ordinary element - its children, the
/// fallback content - rather than as a replaced box. False with no
/// implementation installed (a replaced box, as before the object decides).
pub fn representsNestedContent(object: *runtime.Instance) bool {
    const impl = implementation.get() orelse return false;
    return impl.represents_nested_content(object);
}

test "with no HTMLObjectElement installed, an object is a replaced box" {
    const std = @import("std");
    const override = implementation.overrideForTest(null);
    defer override.restore();
    // Never dereferenced: with no implementation the call does not reach it.
    var object: runtime.Instance = undefined;
    try std.testing.expect(!representsNestedContent(&object));
}
