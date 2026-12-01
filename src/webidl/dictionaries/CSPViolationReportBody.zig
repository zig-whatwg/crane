//! WebIDL dictionary: CSPViolationReportBody
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const runtime = @import("runtime");
const webidl = @import("webidl");
const enums = @import("enums");
const ReportBody = @import("ReportBody.zig").ReportBody;

pub const CSPViolationReportBody = struct {
    /// A WebIDL dictionary (the binding's dictionary rules read this marker).
    pub const webidl_dictionary = true;
    // Inherited from ReportBody
    base: ReportBody,

    documentURL: ?runtime.USVString = null,
    referrer: webidl.Opt(?runtime.USVString) = .notPassed(),
    blockedURL: webidl.Opt(?runtime.USVString) = .notPassed(),
    effectiveDirective: ?runtime.DOMString = null,
    originalPolicy: ?runtime.DOMString = null,
    sourceFile: webidl.Opt(?runtime.USVString) = .notPassed(),
    sample: webidl.Opt(?runtime.DOMString) = .notPassed(),
    disposition: ?enums.SecurityPolicyViolationEventDisposition = null,
    statusCode: ?u16 = null,
    lineNumber: webidl.Opt(?u32) = .notPassed(),
    columnNumber: webidl.Opt(?u32) = .notPassed(),

    /// Optional members whose IDL type is nullable: a present null is the
    /// value null. Any other member's present null converts by its type.
    pub const nullable_members = .{ "referrer", "blockedURL", "sourceFile", "sample", "lineNumber", "columnNumber" };
};
