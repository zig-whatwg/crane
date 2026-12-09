//! Implementation for the PopoverTargetAttributes mixin (HTML §6.12):
//! popoverTargetElement and popoverTargetAction, shared by HTMLButtonElement
//! and HTMLInputElement.

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const dom = @import("dom");
const rare_data = dom.node_rare_data;
const PopoverTargetAttributes = interfaces.PopoverTargetAttributes;

pub const State = PopoverTargetAttributes.State;

pub const ImplError = error{
    NotImplemented,
};

pub const InternalState = struct {};

/// Getter for popoverTargetElement (HTML 6.12): popovertarget reflected as
/// an Element? (HTML 2.6.1) - "return the result of running this's get the
/// attr-associated element": the explicitly set element while it is a
/// descendant of one of this element's shadow-including ancestors, else the
/// element in this tree whose ID is popovertarget's value
/// (dom.element_references, as ARIAMixin's ariaActiveDescendantElement).
pub fn get_popoverTargetElement(instance: *runtime.Instance) anyerror!?*runtime.Instance {
    const references = rare_data.get(rare_data.of(instance), .references);
    return dom.element_references.attrAssociated(instance, if (references) |r| r.popover_target else null, "popovertarget");
}

/// Setter for popoverTargetElement (HTML 2.6.1's Element? reflection): null
/// forgets the explicit element and removes popovertarget; an element sets
/// popovertarget to the empty string - whose attribute change steps forget
/// any earlier explicit element - and then becomes the explicitly set
/// attr-element, held weakly.
pub fn set_popoverTargetElement(instance: *runtime.Instance, value: ?*runtime.Instance) anyerror!void {
    const access = rare_data.access(instance) orelse return error.InvalidStateError;
    const target = value orelse {
        if (rare_data.get(access.holder.*, .references)) |references| references.popover_target = null;
        dom.element_attributes.remove(instance, null, "popovertarget");
        return;
    };
    if (target.stateAs(interfaces.Element.State) == null) return error.TypeError;
    const references = try rare_data.ensureOwn(rare_data.contextOf(instance), access.holder, .references);
    try dom.element_attributes.set(instance, "popovertarget", "", .{});
    references.popover_target = dom.custom_elements.KeptInstance.of(target);
}

/// Getter for popoverTargetAction (HTML §6.12): enumerated attribute limited
/// to "toggle" (missing/invalid default), "show", and "hide".
pub fn get_popoverTargetAction(instance: *runtime.Instance) anyerror!runtime.DOMString {
    var attr = (try interfaces.Element.call_getAttribute(instance, runtime.DOMString.initInterned("popovertargetaction"))) orelse
        return runtime.DOMString.initInterned("toggle");
    defer attr.deinit(instance.ctx.allocator);
    const value = attr.asSlice();
    inline for (.{ "toggle", "show", "hide" }) |keyword| {
        if (std.ascii.eqlIgnoreCase(value, keyword)) return runtime.DOMString.initInterned(keyword);
    }
    return runtime.DOMString.initInterned("toggle");
}

/// Setter for popoverTargetAction (HTML §6.12).
pub fn set_popoverTargetAction(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
    try interfaces.Element.call_setAttribute(instance, runtime.DOMString.initInterned("popovertargetaction"), .{ .domstring = value });
}
