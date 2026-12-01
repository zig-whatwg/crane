//! WebIDL dictionary: PaymentHandlerResponse
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const runtime = @import("runtime");
const webidl = @import("webidl");
const AddressInit = @import("AddressInit.zig").AddressInit;

pub const PaymentHandlerResponse = struct {
    /// A WebIDL dictionary (the binding's dictionary rules read this marker).
    pub const webidl_dictionary = true;
    methodName: ?runtime.DOMString = null,
    details: ?runtime.JSValue = null,
    payerName: webidl.Opt(?runtime.DOMString) = .notPassed(),
    payerEmail: webidl.Opt(?runtime.DOMString) = .notPassed(),
    payerPhone: webidl.Opt(?runtime.DOMString) = .notPassed(),
    shippingAddress: ?AddressInit = null,
    shippingOption: webidl.Opt(?runtime.DOMString) = .notPassed(),

    /// WebIDL `object` members (or sequences of `object`): a value that is
    /// not an Object throws a TypeError when the dictionary is converted.
    pub const object_members = .{"details"};

    /// Optional members whose IDL type is nullable: a present null is the
    /// value null. Any other member's present null converts by its type.
    pub const nullable_members = .{ "payerName", "payerEmail", "payerPhone", "shippingOption" };
};
