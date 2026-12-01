//! WebIDL dictionary: WriteParams
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const runtime = @import("runtime");
const webidl = @import("webidl");
const typedefs = @import("typedefs");
const enums = @import("enums");

pub const WriteParams = struct {
    /// A WebIDL dictionary (the binding's dictionary rules read this marker).
    pub const webidl_dictionary = true;
    type: enums.WriteCommandType,
    size: webidl.Opt(?u64) = .notPassed(),
    position: webidl.Opt(?u64) = .notPassed(),
    data: webidl.Opt(?typedefs.BufferSourceOrBlobOrUSVString) = .notPassed(),

    /// Optional members whose IDL type is nullable: a present null is the
    /// value null. Any other member's present null converts by its type.
    pub const nullable_members = .{ "size", "position", "data" };
};
