//! A DOMRectList's rects, as the hook its makers set them through.
//!
//! A DOMRectList is read-only to script; what is in it is set natively, by
//! the member that makes the list: Element's getClientRects() (CSSOM View 6
//! steps 2-3: a DOMRect per box fragment). That step has no IDL member, and
//! Element may not reach into DOMRectList's impl, so DOMRectList installs it
//! here - the shape of `file_lists.zig`.
//!
//! - `append` adds a DOMRect at the end and keeps it alive: Blink's
//!   DOMRectList holds its rects traced (`HeapVector<Member<DOMRect>>`).
//!
//! lint-impls: hook for DOMRectList

const runtime = @import("runtime");
const Hook = @import("hook.zig").Hook;

/// What the DOMRectList impl supplies.
pub const Implementation = struct {
    append: *const fn (list: *runtime.Instance, rect: *runtime.Instance) error{ OutOfMemory, InvalidState }!void,
};

// process-wide: hook table written once at process start by DOMRectList.installHooks; the lists themselves are per-object state
var implementation: Hook(?Implementation) = .init(null);

/// Called by DOMRectList's installHooks, once, at process start (process_start.zig).
pub fn install(impl: Implementation) void {
    implementation.install(impl);
}

/// Add `rect` (a DOMRect) at the end of `list` (a DOMRectList); the list
/// keeps it alive from then on.
pub fn append(list: *runtime.Instance, rect: *runtime.Instance) error{ NotSupported, OutOfMemory, InvalidState }!void {
    const impl = implementation.get() orelse return error.NotSupported;
    return impl.append(list, rect);
}

test "with no DOMRectList installed, append reports NotSupported" {
    const std = @import("std");
    const override = implementation.overrideForTest(null);
    defer override.restore();
    // Never dereferenced: with no implementation the call does not reach it.
    var object: runtime.Instance = undefined;
    try std.testing.expectError(error.NotSupported, append(&object, &object));
}
