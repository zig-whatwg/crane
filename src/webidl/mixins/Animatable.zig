//! Auto-generated mixin: Animatable
//! Its members' delegates to the mixin's impl, which every interface that
//! includes it inherits by alias.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const AnimatableImpl = @import("impls").Animatable;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const UnrestrictedDoubleOrKeyframeAnimationOptions = @import("typedefs").UnrestrictedDoubleOrKeyframeAnimationOptions;
const Animation = @import("interfaces").Animation;
const GetAnimationsOptions = @import("dictionaries").GetAnimationsOptions;

const impl = @import("impls").Animatable;

/// The impl's process-wide hooks, installed once at process start
/// (crane.Process, through the root's process_hooks).
pub fn installHooks() void {
    const impls = @import("impls");
    if (comptime @hasDecl(impls, "Animatable")) {
        if (comptime @hasDecl(impls.Animatable, "installHooks")) impls.Animatable.installHooks();
    }
}

pub fn call_getAnimations(instance: *runtime.Instance, options: webidl.Opt(GetAnimationsOptions)) anyerror!runtime.JSValue {
    if (comptime !implemented.call_getAnimations) @compileError("AnimatableImpl declares no call_getAnimations: Animatable.getAnimations is not implemented");

    return try AnimatableImpl.call_getAnimations(instance, options);
}

pub fn call_animate(instance: *runtime.Instance, keyframes: ?runtime.JSValue, options: webidl.Opt(UnrestrictedDoubleOrKeyframeAnimationOptions)) anyerror!*runtime.Instance {
    if (comptime !implemented.call_animate) @compileError("AnimatableImpl declares no call_animate: Animatable.animate is not implemented");

    return try AnimatableImpl.call_animate(instance, keyframes, options);
}

/// WebIDL `object` arguments (or sequences of `object`): a value that is
/// not an Object throws a TypeError (bit i = argument i).
pub const object_arguments = .{
    .{ "call_animate", 0b1 },
};

/// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
/// each member function has steps - the impl's function, or steps this file
/// writes itself. A member is exposed if and only if it does: the Meta
/// tables keep only these rows (webidl.exposure).
pub const implemented = .{
    .call_getAnimations = @hasDecl(AnimatableImpl, "call_getAnimations"),
    .call_animate = @hasDecl(AnimatableImpl, "call_animate"),
};
