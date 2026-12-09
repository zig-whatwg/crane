//! Auto-generated mixin: XRViewGeometry
//! Its members' delegates to the mixin's impl, which every interface that
//! includes it inherits by alias.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const XRViewGeometryImpl = @import("impls").XRViewGeometry;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const XRRigidTransform = @import("interfaces").XRRigidTransform;

const impl = @import("impls").XRViewGeometry;

/// The impl's process-wide hooks, installed once at process start
/// (crane.Process, through the root's process_hooks).
pub fn installHooks() void {
    const impls = @import("impls");
    if (comptime @hasDecl(impls, "XRViewGeometry")) {
        if (comptime @hasDecl(impls.XRViewGeometry, "installHooks")) impls.XRViewGeometry.installHooks();
    }
}

pub fn get_projectionMatrix(instance: *runtime.Instance) anyerror!runtime.JSValue {
    if (comptime !implemented.get_projectionMatrix) @compileError("XRViewGeometryImpl declares no get_projectionMatrix: XRViewGeometry.projectionMatrix is not implemented");
    return try XRViewGeometryImpl.get_projectionMatrix(instance);
}

/// Extended attributes: [SameObject]
pub fn get_transform(instance: *runtime.Instance) anyerror!*runtime.Instance {
    if (comptime !implemented.get_transform) @compileError("XRViewGeometryImpl declares no get_transform: XRViewGeometry.transform is not implemented");
    return try XRViewGeometryImpl.get_transform(instance);
}

/// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
/// each member function has steps - the impl's function, or steps this file
/// writes itself. A member is exposed if and only if it does: the Meta
/// tables keep only these rows (webidl.exposure).
pub const implemented = .{
    .get_projectionMatrix = false, // XRViewGeometryImpl.get_projectionMatrix is a NotImplemented stub
    .get_transform = false, // XRViewGeometryImpl.get_transform is a NotImplemented stub
};
