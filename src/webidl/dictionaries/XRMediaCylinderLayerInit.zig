//! WebIDL dictionary: XRMediaCylinderLayerInit
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const runtime = @import("runtime");
const webidl = @import("webidl");
const XRMediaLayerInit = @import("XRMediaLayerInit.zig").XRMediaLayerInit;

pub const XRMediaCylinderLayerInit = struct {
    /// A WebIDL dictionary (the binding's dictionary rules read this marker).
    pub const webidl_dictionary = true;
    // Inherited from XRMediaLayerInit
    base: XRMediaLayerInit,

    transform: webidl.Opt(?*runtime.Instance) = .notPassed(),
    radius: ?f32 = null,
    centralAngle: ?f32 = null,
    aspectRatio: webidl.Opt(?f32) = .notPassed(),

    /// WebIDL `double` and `float` members (not `unrestricted`): NaN and the
    /// infinities throw a TypeError when the dictionary is converted.
    pub const restricted_members = .{ "radius", "centralAngle", "aspectRatio" };

    /// Optional members' IDL default values: a member the value leaves
    /// unset is written with its default when converted to script.
    pub const member_defaults = .{
        .{ "radius", .{ .number = 2 } },
        .{ "centralAngle", .{ .number = 0.78539 } },
    };

    /// Optional members whose IDL type is nullable: a present null is the
    /// value null. Any other member's present null converts by its type.
    pub const nullable_members = .{ "transform", "aspectRatio" };

    /// WebIDL interface types: the interface each interface-typed member
    /// converts to - a TypeError unless the value implements it.
    pub const interface_members = .{
        .{ "transform", "XRRigidTransform" },
    };
};
