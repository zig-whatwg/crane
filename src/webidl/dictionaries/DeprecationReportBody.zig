//! WebIDL dictionary: DeprecationReportBody
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const runtime = @import("runtime");
const webidl = @import("webidl");
const ReportBody = @import("ReportBody.zig").ReportBody;

pub const DeprecationReportBody = struct {
    /// A WebIDL dictionary (the binding's dictionary rules read this marker).
    pub const webidl_dictionary = true;
    // Inherited from ReportBody
    base: ReportBody,

    id: ?runtime.DOMString = null,
    anticipatedRemoval: webidl.Opt(?runtime.JSValue) = .notPassed(),
    message: ?runtime.DOMString = null,
    sourceFile: webidl.Opt(?runtime.DOMString) = .notPassed(),
    lineNumber: webidl.Opt(?u32) = .notPassed(),
    columnNumber: webidl.Opt(?u32) = .notPassed(),

    /// WebIDL `object` members (or sequences of `object`): a value that is
    /// not an Object throws a TypeError when the dictionary is converted.
    pub const object_members = .{"anticipatedRemoval"};

    /// Optional members whose IDL type is nullable: a present null is the
    /// value null. Any other member's present null converts by its type.
    pub const nullable_members = .{ "anticipatedRemoval", "sourceFile", "lineNumber", "columnNumber" };
};
