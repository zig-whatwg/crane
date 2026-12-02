//! WebIDL dictionary: LanguageModelToolSuccessInit
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const runtime = @import("runtime");
const LanguageModelToolResultContent = @import("LanguageModelToolResultContent.zig").LanguageModelToolResultContent;

pub const LanguageModelToolSuccessInit = struct {
    /// A WebIDL dictionary (the binding's dictionary rules read this marker).
    pub const webidl_dictionary = true;
    callId: runtime.DOMString,
    name: runtime.DOMString,
    result: []const LanguageModelToolResultContent,
};
