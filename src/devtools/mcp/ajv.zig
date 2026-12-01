//! ajv 6's validation error text (lane mcp4, [ruling mcp4-4]).

const std = @import("std");
const Allocator = std.mem.Allocator;

/// ajv 6.15.0's `errorsText(validate.errors)` for `data` against `schema`
/// (`new ajv()`'s defaults), or null when the data is valid.
pub fn errorsText(arena: Allocator, schema: std.json.Value, data: std.json.Value) Allocator.Error!?[]const u8 {
    _ = .{ arena, schema, data };
    // TODO(mcp4): red stub - the translation lands next.
    return null;
}
