//! WebIDL dictionary: RTCPeerConnectionIceErrorEventInit
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const runtime = @import("runtime");
const webidl = @import("webidl");
const EventInit = @import("EventInit.zig").EventInit;

pub const RTCPeerConnectionIceErrorEventInit = struct {
    /// A WebIDL dictionary (the binding's dictionary rules read this marker).
    pub const webidl_dictionary = true;
    // Inherited from EventInit
    base: EventInit,

    address: webidl.Opt(?runtime.DOMString) = .notPassed(),
    port: webidl.Opt(?u16) = .notPassed(),
    url: ?runtime.USVString = null,
    errorCode: u16,
    errorText: ?runtime.USVString = null,

    /// Optional members whose IDL type is nullable: a present null is the
    /// value null. Any other member's present null converts by its type.
    pub const nullable_members = .{ "address", "port" };
};
