//! Auto-generated mixin: SVGAnimatedPoints
//! Its members' delegates to the mixin's impl, which every interface that
//! includes it inherits by alias.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const SVGAnimatedPointsImpl = @import("impls").SVGAnimatedPoints;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const SVGPointList = @import("interfaces").SVGPointList;

const impl = @import("impls").SVGAnimatedPoints;

/// The impl's process-wide hooks, installed once at process start
/// (crane.Process, through the root's process_hooks).
pub fn installHooks() void {
    const impls = @import("impls");
    if (comptime @hasDecl(impls, "SVGAnimatedPoints")) {
        if (comptime @hasDecl(impls.SVGAnimatedPoints, "installHooks")) impls.SVGAnimatedPoints.installHooks();
    }
}

/// Extended attributes: [SameObject]
pub fn get_points(instance: *runtime.Instance) anyerror!*runtime.Instance {
    if (comptime !implemented.get_points) @compileError("SVGAnimatedPointsImpl declares no get_points: SVGAnimatedPoints.points is not implemented");
    return try SVGAnimatedPointsImpl.get_points(instance);
}

/// Extended attributes: [SameObject]
pub fn get_animatedPoints(instance: *runtime.Instance) anyerror!*runtime.Instance {
    if (comptime !implemented.get_animatedPoints) @compileError("SVGAnimatedPointsImpl declares no get_animatedPoints: SVGAnimatedPoints.animatedPoints is not implemented");
    return try SVGAnimatedPointsImpl.get_animatedPoints(instance);
}

/// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
/// each member function has steps - the impl's function, or steps this file
/// writes itself. A member is exposed if and only if it does: the Meta
/// tables keep only these rows (webidl.exposure).
pub const implemented = .{
    .get_points = @hasDecl(SVGAnimatedPointsImpl, "get_points"),
    .get_animatedPoints = @hasDecl(SVGAnimatedPointsImpl, "get_animatedPoints"),
};
