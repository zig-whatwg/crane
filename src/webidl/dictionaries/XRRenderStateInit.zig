//! WebIDL dictionary: XRRenderStateInit
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const runtime = @import("runtime");
const webidl = @import("webidl");

pub const XRRenderStateInit = struct {
    /// A WebIDL dictionary (the binding's dictionary rules read this marker).
    pub const webidl_dictionary = true;
    depthNear: ?f64 = null,
    depthFar: ?f64 = null,
    passthroughFullyObscured: ?bool = null,
    inlineVerticalFieldOfView: ?f64 = null,
    baseLayer: webidl.Opt(?*runtime.Instance) = .notPassed(),
    layers: webidl.Opt(?[]const *runtime.Instance) = .notPassed(),

    /// WebIDL `double` and `float` members (not `unrestricted`): NaN and the
    /// infinities throw a TypeError when the dictionary is converted.
    pub const restricted_members = .{ "depthNear", "depthFar", "inlineVerticalFieldOfView" };

    /// Optional members whose IDL type is nullable: a present null is the
    /// value null. Any other member's present null converts by its type.
    pub const nullable_members = .{ "baseLayer", "layers" };

    /// WebIDL interface types: the interface each interface-typed member
    /// converts to - a TypeError unless the value implements it.
    pub const interface_members = .{
        .{ "baseLayer", "XRWebGLLayer" },
        .{ "layers", "XRLayer" },
    };
};
