//! WebIDL dictionary: Report
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const runtime = @import("runtime");
const webidl = @import("webidl");
const ReportBody = @import("ReportBody.zig").ReportBody;

pub const Report = struct {
    /// A WebIDL dictionary (the binding's dictionary rules read this marker).
    pub const webidl_dictionary = true;
    type: ?runtime.DOMString = null,
    url: ?runtime.DOMString = null,
    body: webidl.Opt(?ReportBody) = .notPassed(),

    /// Optional members whose IDL type is nullable: a present null is the
    /// value null. Any other member's present null converts by its type.
    pub const nullable_members = .{"body"};
};
