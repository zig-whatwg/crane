//! CSS Mixins 1 §7.2: a run of declarations in an @function body.
//!
//! Spec: https://drafts.csswg.org/css-mixins-1/#the-cssfunctiondeclarations-interface
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const dom = @import("dom");

pub const State = interfaces.CSSFunctionDeclarations.State;
pub const InternalState = struct {};
pub const ImplError = error{InvalidStateError};

/// style ([SameObject, PutForwards=cssText]): "a CSSFunctionDescriptors
/// object for the rule" - computed flag and readonly flag unset, the rule's
/// declarations, parent CSS rule this, owner node null. The generated
/// [SameObject] edge keeps it from this rule; the CSSOM parent slot keeps
/// the rule from it, as for CSSPositionTryRule.style.
pub fn get_style(instance: *runtime.Instance) anyerror!*runtime.Instance {
    const rule = dom.style.hooks.cssRuleOf(instance) orelse return error.InvalidStateError;
    if (rule.kind() != .function_declarations) return error.InvalidStateError;
    const descriptors = try interfaces.CSSFunctionDescriptors.initWith(instance.ctx.allocator, instance.ctx, .{ .rule_block_of = rule });
    dom.style.objects.keepFrom(descriptors, instance, dom.style.objects.slots.parent_rule);
    return descriptors;
}
