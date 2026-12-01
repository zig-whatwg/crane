//! WebIDL dictionary: SnapEventInit
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const runtime = @import("runtime");
const webidl = @import("webidl");
const EventInit = @import("EventInit.zig").EventInit;

pub const SnapEventInit = struct {
    /// A WebIDL dictionary (the binding's dictionary rules read this marker).
    pub const webidl_dictionary = true;
    // Inherited from EventInit
    base: EventInit,

    snapTargetBlock: webidl.Opt(?*runtime.Instance) = .notPassed(),
    snapTargetInline: webidl.Opt(?*runtime.Instance) = .notPassed(),

    /// Optional members whose IDL type is nullable: a present null is the
    /// value null. Any other member's present null converts by its type.
    pub const nullable_members = .{ "snapTargetBlock", "snapTargetInline" };

    /// WebIDL interface types: the interface each interface-typed member
    /// converts to - a TypeError unless the value implements it.
    pub const interface_members = .{
        .{ "snapTargetBlock", "Node" },
        .{ "snapTargetInline", "Node" },
    };
};
