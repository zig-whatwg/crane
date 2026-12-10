//! Implementation for SVGAElement interface

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const webidl = @import("webidl");
const SVGAElement = interfaces.SVGAElement;

pub const State = SVGAElement.State;

pub const ImplError = error{
    NotImplemented,
};

/// Internal state for implementation-specific data
/// Implementations can replace this with a real struct containing:
/// - Private data not exposed via WebIDL attributes
/// - Cached computations, buffers, etc.
pub const InternalState = struct {};

/// The hooks this type owns (src/dom), installed once, at process start,
/// by crane.Process through the generated interface (docs/instances.md).
pub fn installHooks() void {
    @import("dom").extract_origin.install(.svg_anchor, .{ .owns = &ownsOriginExtraction, .extract = &extractOrigin });
    // HTML "set the url" for the url the extraction steps read: href, or
    // xlink:href in its absence - a change of either changes it.
    @import("dom").attribute_change_steps.installForAttribute(svg_namespace, "href", .{ .change = &hrefChanged });
    // Its activation behaviour: following its hyperlink (dom.activation).
    @import("dom").activation.install(.{ .has = &hasActivationBehavior, .run = &runActivationBehavior });
}

fn ownsOriginExtraction(instance: *runtime.Instance) bool {
    return instance.stateAs(State) != null;
}

/// SVG includes HTMLHyperlinkElementUtils (SVG.idl:674), whose extraction
/// steps return null for a null URL and the URL's origin otherwise (HTML
/// "API for a and area elements"). Chrome 154 rejects SVG extraction;
/// Safari 27 supports it (aligned stable WPT, 2026-10-06: 1/51 vs 51/51).
/// Firefox does not ship Origin, so the shipping-browser tie follows SVG.
fn extractOrigin(instance: *runtime.Instance) !?*@import("dom").origin_record.OriginRecord {
    // Share SVGAnimatedString's scalar reflection steps without acquiring a
    // cached animated object that a native caller never wraps or owns.
    const href = try @import("dom").reflected_with_fallback.value(instance, "href", xlink_namespace);
    return @import("dom").hyperlink_url_origin.extract(instance, href);
}

const svg_namespace = "http://www.w3.org/2000/svg";

/// HTML "set the url" for an SVG a: its href or xlink:href changed, so the
/// url is the one they give now (dom.hyperlink_url_origin keeps its blob URL
/// entry's origin). Another namespace's href is no URL of the element's.
fn hrefChanged(instance: *runtime.Instance, _: []const u8, _: ?[]const u8, _: ?[]const u8, namespace: ?[]const u8) void {
    if (namespace) |ns| if (!std.mem.eql(u8, ns, xlink_namespace)) return;
    if (instance.stateAs(State) == null) return;
    // An xlink:href beside an href changes nothing: the url is href's.
    if (namespace != null) if (@import("dom").reflected_with_fallback.value(instance, "href", null) catch null) |_| return;
    const href = @import("dom").reflected_with_fallback.value(instance, "href", xlink_namespace) catch null;
    @import("dom").hyperlink_url_origin.setTheUrl(instance, href);
}

/// Initialize instance (creates the instance)
pub fn init(
    allocator: std.mem.Allocator,
    comptime StateType: type,
    vtable: *const runtime.VTable,
    ctx: runtime.Context,
) !*runtime.Instance {
    // Through its ancestors: SVGElement's init chains to Element, Node and
    // EventTarget, whose state an a element in a tree needs. (SVGGraphicsElement,
    // between them, keeps no state.)
    return interfaces.SVGElement.initWithState(allocator, StateType, vtable, ctx);
}

/// dom.activation: every SVG a element has activation behaviour.
fn hasActivationBehavior(target: *runtime.Instance) bool {
    return target.stateAs(State) != null;
}

/// The XLink namespace, where SVG's legacy `xlink:href` lives.
const xlink_namespace = "http://www.w3.org/1999/xlink";

/// dom.activation: the SVG a element's activation behaviour - SVG 2's a
/// element follows its hyperlink as HTML's a does (HTML 4.6.4): with no URL
/// to follow, neither an href nor an xlink:href attribute, nothing;
/// otherwise follow the hyperlink (dom.navigables).
fn runActivationBehavior(target: *runtime.Instance, event: *runtime.Instance) void {
    const has_href = interfaces.Element.call_hasAttribute(target, runtime.DOMString.initInterned("href")) catch false;
    const has_xlink_href = interfaces.Element.call_hasAttributeNS(target, runtime.DOMString.initInterned(xlink_namespace), runtime.DOMString.initInterned("href")) catch false;
    if (!has_href and !has_xlink_href) return;
    const navigables = @import("dom").navigables;
    // "With userInvolvement set to event's user navigation involvement."
    navigables.followHyperlink(target, @import("html").user_activation.userNavigationInvolvement(event));
}

/// Deinitialize instance, through its ancestors: SVGElement's deinit frees
/// what Element, Node and EventTarget keep.
pub fn deinit(instance: *runtime.Instance) void {
    interfaces.SVGElement.deinit(instance);
}

/// SVG 2 linking.html (SVGAElement): target reflects the target attribute
/// through a [SameObject] animated string, as className reflects class.
pub fn get_target(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedString.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
        .reflected_attribute = "target",
    });
}

/// Getter for download
pub fn get_download(instance: *runtime.Instance) anyerror!runtime.DOMString {
    _ = instance;
    return error.NotImplemented;
}

/// Getter for ping
pub fn get_ping(instance: *runtime.Instance) anyerror!runtime.USVString {
    _ = instance;
    return error.NotImplemented;
}

// SVG 2 16.4.1: rel and relList reflect the rel content attribute.
// The generated interface supplies HTML's reflection steps, SameObject,
// and PutForwards=value; no own accessor overrides those algorithms.

/// Getter for referrerPolicy: SVG 2 16.4.1 "Interface SVGAElement", "The referrerPolicy IDL
/// attribute reflects the 'referrerpolicy' content attribute, limited to
/// only known values" - HTML 2.6.1's enumerated reflection over the
/// referrer policies (Referrer Policy 3), the empty string for a missing or
/// invalid value, as HTMLImageElement's and HTMLScriptElement's.
pub fn get_referrerPolicy(instance: *runtime.Instance) anyerror!runtime.DOMString {
    return @import("dom").reflection.getEnumerated(runtime.DOMString, instance, .{
        .name = "referrerpolicy",
        .keywords = @import("dom").reflection.referrer_policy_keywords,
    });
}

/// Setter for download
pub fn set_download(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
    _ = instance;
    _ = value;
    return error.NotImplemented;
}

/// Setter for ping
pub fn set_ping(instance: *runtime.Instance, value: runtime.USVString) anyerror!void {
    _ = instance;
    _ = value;
    return error.NotImplemented;
}

/// Setter for referrerPolicy: sets the content attribute to the value as
/// given (HTML 2.6.1, the DOMString setter steps).
pub fn set_referrerPolicy(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
    try @import("dom").reflection.set(runtime.DOMString, instance, .{ .name = "referrerpolicy" }, value);
}
