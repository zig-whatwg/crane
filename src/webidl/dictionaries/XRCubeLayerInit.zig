//! WebIDL dictionary: XRCubeLayerInit
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const runtime = @import("runtime");
const webidl = @import("webidl");
const XRLayerInit = @import("XRLayerInit.zig").XRLayerInit;

pub const XRCubeLayerInit = struct {
    /// A WebIDL dictionary (the binding's dictionary rules read this marker).
    pub const webidl_dictionary = true;
    // Inherited from XRLayerInit
    base: XRLayerInit,

    orientation: webidl.Opt(?*runtime.Instance) = .notPassed(),

    /// Optional members whose IDL type is nullable: a present null is the
    /// value null. Any other member's present null converts by its type.
    pub const nullable_members = .{"orientation"};

    /// WebIDL interface types: the interface each interface-typed member
    /// converts to - a TypeError unless the value implements it.
    pub const interface_members = .{
        .{ "orientation", "DOMPointReadOnly" },
    };
};
