//! WebIDL dictionary: XRLayerInit
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const runtime = @import("runtime");
const webidl = @import("webidl");
const typedefs = @import("typedefs");
const enums = @import("enums");

pub const XRLayerInit = struct {
    /// A WebIDL dictionary (the binding's dictionary rules read this marker).
    pub const webidl_dictionary = true;
    space: *runtime.Instance,
    textureType: ?enums.XRTextureType = null,
    colorFormat: ?typedefs.GLenum = null,
    depthFormat: webidl.Opt(?typedefs.GLenum) = .notPassed(),
    mipLevels: ?u32 = null,
    viewPixelWidth: u32,
    viewPixelHeight: u32,
    layout: ?enums.XRLayerLayout = null,
    isStatic: ?bool = null,
    clearOnAccess: ?bool = null,

    /// Optional members' IDL default values: a member the value leaves
    /// unset is written with its default when converted to script.
    pub const member_defaults = .{
        .{ "textureType", .{ .string = "texture" } },
        .{ "colorFormat", .{ .number = 6408 } },
        .{ "mipLevels", .{ .number = 1 } },
        .{ "layout", .{ .string = "mono" } },
        .{ "isStatic", .{ .boolean = false } },
        .{ "clearOnAccess", .{ .boolean = true } },
    };

    /// Optional members whose IDL type is nullable: a present null is the
    /// value null. Any other member's present null converts by its type.
    pub const nullable_members = .{"depthFormat"};

    /// WebIDL interface types: the interface each interface-typed member
    /// converts to - a TypeError unless the value implements it.
    pub const interface_members = .{
        .{ "space", "XRSpace" },
    };
};
