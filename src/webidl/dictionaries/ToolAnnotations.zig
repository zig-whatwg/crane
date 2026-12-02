//! WebIDL dictionary: ToolAnnotations
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const runtime = @import("runtime");

pub const ToolAnnotations = struct {
    /// A WebIDL dictionary (the binding's dictionary rules read this marker).
    pub const webidl_dictionary = true;
    readOnlyHint: ?bool = null,
    untrustedContentHint: ?bool = null,
    consequentialHint: ?bool = null,
    debugging: ?bool = null,

    /// Optional members' IDL default values: a member the value leaves
    /// unset is written with its default when converted to script.
    pub const member_defaults = .{
        .{ "readOnlyHint", .{ .boolean = false } },
        .{ "untrustedContentHint", .{ .boolean = false } },
        .{ "consequentialHint", .{ .boolean = false } },
        .{ "debugging", .{ .boolean = false } },
    };
};
