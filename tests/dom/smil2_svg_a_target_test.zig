//! SVG 2 linking.html, SVGAElement: target reflects the `target` attribute
//! through a [SameObject] SVGAnimatedString (baseVal and, with no animation
//! running, animVal). Lane smil2 (#89, ruling smil2-7): what
//! svg/animations/svgstring-animation-1.html animates.
const std = @import("std");
const testing = std.testing;
const runtime = @import("runtime");
const interfaces = @import("interfaces");

fn expectValue(value: *runtime.Instance, expected: []const u8) !void {
    var base = try interfaces.SVGAnimatedString.get_baseVal(value);
    defer base.deinit(testing.allocator);
    var animated = try interfaces.SVGAnimatedString.get_animVal(value);
    defer animated.deinit(testing.allocator);
    try testing.expectEqualStrings(expected, base.asSlice());
    try testing.expectEqualStrings(expected, animated.asSlice());
}

test "SVG a.target reflects the target attribute as an animated string" {
    const allocator = testing.allocator;
    interfaces.process_hooks.startHooksForTest();
    runtime.initializeRuntime(allocator);
    defer runtime.deinitializeRuntime();
    var ctx = try runtime.ContextData.init(allocator, .{});
    defer ctx.deinit();
    const element = try interfaces.SVGAElement.init(allocator, &ctx);
    defer interfaces.SVGAElement.deinit(element);
    const value = try interfaces.SVGAElement.get_target(element);
    defer interfaces.SVGAnimatedString.deinit(value);
    try testing.expectEqual(value, try interfaces.SVGAElement.get_target(element));
    try expectValue(value, "");

    const name = runtime.DOMString.initInterned("target");
    try interfaces.Element.call_setAttribute(element, name, .{ .domstring = runtime.DOMString.initInterned("base") });
    try expectValue(value, "base");
    try interfaces.SVGAnimatedString.set_baseVal(value, .{ .domstring = runtime.DOMString.initInterned("_blank") });
    var attribute = (try interfaces.Element.call_getAttribute(element, name)).?;
    defer attribute.deinit(allocator);
    try testing.expectEqualStrings("_blank", attribute.asSlice());
    try interfaces.Element.call_removeAttribute(element, name);
    try expectValue(value, "");
}
