//! WebIDL dictionary: PermissionsPolicyViolationReportBody
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const runtime = @import("runtime");
const webidl = @import("webidl");
const ReportBody = @import("ReportBody.zig").ReportBody;

pub const PermissionsPolicyViolationReportBody = struct {
    /// A WebIDL dictionary (the binding's dictionary rules read this marker).
    pub const webidl_dictionary = true;
    // Inherited from ReportBody
    base: ReportBody,

    featureId: ?runtime.DOMString = null,
    sourceFile: webidl.Opt(?runtime.DOMString) = .notPassed(),
    lineNumber: webidl.Opt(?i32) = .notPassed(),
    columnNumber: webidl.Opt(?i32) = .notPassed(),
    disposition: ?runtime.DOMString = null,
    allowAttribute: webidl.Opt(?runtime.DOMString) = .notPassed(),
    srcAttribute: webidl.Opt(?runtime.DOMString) = .notPassed(),

    /// Optional members whose IDL type is nullable: a present null is the
    /// value null. Any other member's present null converts by its type.
    pub const nullable_members = .{ "sourceFile", "lineNumber", "columnNumber", "allowAttribute", "srcAttribute" };
};
