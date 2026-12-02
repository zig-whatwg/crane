//! WebIDL typedef: LanguageModelToolResponse
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const runtime = @import("runtime");
const webidl = @import("webidl");

pub const LanguageModelToolResponse = union(enum) {
    language_model_tool_success: *runtime.Instance,
    language_model_tool_error: *runtime.Instance,

    /// What each field's member type is, for the binding's union conversion
    /// (WebIDL 3.2.25; webidl.union_arms).
    pub const arms = [_]webidl.UnionArm{
        .{ .field = "language_model_tool_success", .kind = .{ .interface = "LanguageModelToolSuccess" } },
        .{ .field = "language_model_tool_error", .kind = .{ .interface = "LanguageModelToolError" } },
    };
};
