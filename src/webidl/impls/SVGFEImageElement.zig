const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const interfaces = @import("interfaces");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const mixins = @import("mixins");
const SVGFEImageElement = interfaces.SVGFEImageElement;

pub const State = SVGFEImageElement.State;

pub const ImplError = error{
    NotImplemented,
};

/// Internal state for implementation-specific data
/// Implementations can replace this with a real struct containing:
/// - Private data not exposed via WebIDL attributes
/// - Cached computations, buffers, etc.
pub const InternalState = struct {};

/// Filter Effects 1 §15.13: an href (or xlink:href, which an href attribute
/// overrides - SVG 2 §16.1.2) or crossorigin change fetches the image the
/// href names, as Blink's SVGFEImageElement::SvgAttributeChanged rebuilds its
/// pending resource. The insertion half is the style resource insertion step
/// every element takes (dom.style.engine.resource_loading.insertionSteps);
/// the fetch itself, and its golden-rule-2 evidence, is
/// resource_loading.fetchReferencedImage.
pub fn installHooks() void {
    @import("dom").attribute_change_steps.installForSvgElement("feImage", &attributeChangeSteps);
}

fn attributeChangeSteps(instance: *runtime.Instance, local_name: []const u8, _: ?[]const u8, _: ?[]const u8, namespace: ?[]const u8) void {
    const dom = @import("dom");
    const svg_resources = dom.style.engine.resource_loading.svg_resources;
    if (namespace) |ns| {
        if (!std.mem.eql(u8, local_name, "href") or !std.mem.eql(u8, ns, svg_resources.xlink_namespace)) return;
        const data = dom.element_data.of(instance) orelse return;
        if (data.findAttribute(null, "href") != null) return;
    } else if (!std.mem.eql(u8, local_name, "href") and !std.mem.eql(u8, local_name, "crossorigin")) return;
    dom.style.engine.resource_loading.fetchFeImageReference(instance);
}

/// Filter Effects 1 9.16: preserveAspectRatio reflects the preserveAspectRatio attribute, an
/// SVGAnimatedPreserveAspectRatio (coords.html 8.15.5) made per call and
/// kept by the generated [SameObject] cache.
pub fn get_preserveAspectRatio(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedPreserveAspectRatio.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
    });
}

/// Getter for crossOrigin
pub fn get_crossOrigin(instance: *runtime.Instance) anyerror!*runtime.Instance {
    _ = instance;
    return error.NotImplemented;
}
