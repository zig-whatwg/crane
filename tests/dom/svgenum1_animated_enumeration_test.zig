//! SVG 2 4.6.2 SVGAnimatedEnumeration: baseVal/animVal reflect a keyword
//! attribute through its keyword table (types.html#InterfaceSVGAnimatedEnumeration),
//! for the tables WPT's svg/types/scripted/SVGAnimatedEnumeration-keywords.html
//! does not cover: textPath side, marker orientType (painting.html
//! #__svg__SVGMarkerElement__orientType), feComposite's "lighter" (Firefox +
//! Safari, ruling svgenum1-4) and the eight SVGUnitTypes owners. Lane svgenum1, #88.
const std = @import("std");
const testing = std.testing;
const runtime = @import("runtime");
const interfaces = @import("interfaces");

const allocator = testing.allocator;
const Enumeration = interfaces.SVGAnimatedEnumeration;

const Realm = struct {
    ctx: runtime.ContextData,

    fn init(self: *Realm) !void {
        interfaces.process_hooks.startHooksForTest();
        runtime.initializeRuntime(allocator);
        self.ctx = try runtime.ContextData.init(allocator, .{});
    }

    fn deinit(self: *Realm) void {
        self.ctx.deinit();
        runtime.deinitializeRuntime();
    }
};

fn setAttr(element: *runtime.Instance, name: []const u8, value: []const u8) !void {
    try interfaces.Element.call_setAttribute(element, runtime.DOMString.initInterned(name), .{ .domstring = runtime.DOMString.initInterned(value) });
}

fn removeAttr(element: *runtime.Instance, name: []const u8) !void {
    try interfaces.Element.call_removeAttribute(element, runtime.DOMString.initInterned(name));
}

fn expectAttr(element: *runtime.Instance, name: []const u8, expected: []const u8) !void {
    var value = (try interfaces.Element.call_getAttribute(element, runtime.DOMString.initInterned(name))) orelse return error.TestExpectedAttribute;
    defer value.deinit(allocator);
    try testing.expectEqualStrings(expected, value.asSlice());
}

/// baseVal and animVal both read `expected` (no animation runs here).
fn expectValue(animated: *runtime.Instance, expected: u16) !void {
    try testing.expectEqual(expected, try Enumeration.get_baseVal(animated));
    try testing.expectEqual(expected, try Enumeration.get_animVal(animated));
}

test "textPath side: initial left, keywords match case-sensitively, baseVal writes the keyword" {
    var realm: Realm = undefined;
    try realm.init();
    defer realm.deinit();
    const text_path = try interfaces.SVGTextPathElement.init(allocator, &realm.ctx);
    defer interfaces.SVGTextPathElement.deinit(text_path);
    const side = try interfaces.SVGTextPathElement.get_side(text_path);
    defer runtime.Instance.deinit(side);
    try testing.expectEqual(side, try interfaces.SVGTextPathElement.get_side(text_path));

    try expectValue(side, 1); // TEXTPATH_SIDETYPE_LEFT, the initial value
    try setAttr(text_path, "side", "right");
    try expectValue(side, 2);
    try setAttr(text_path, "side", "Right"); // invalid: the initial value
    try expectValue(side, 1);
    try setAttr(text_path, "side", "right");
    try removeAttr(text_path, "side");
    try expectValue(side, 1);

    try Enumeration.set_baseVal(side, 2);
    try expectAttr(text_path, "side", "right");
    try expectValue(side, 2);
    // Setter step 2: 0 and a value with no keyword throw, the attribute kept.
    try testing.expectError(error.TypeError, Enumeration.set_baseVal(side, 0));
    try testing.expectError(error.TypeError, Enumeration.set_baseVal(side, 3));
    try testing.expectError(error.TypeError, Enumeration.set_baseVal(side, 65535));
    try expectAttr(text_path, "side", "right");
}

test "textPath method and spacing keep their own tables and initial values" {
    var realm: Realm = undefined;
    try realm.init();
    defer realm.deinit();
    const text_path = try interfaces.SVGTextPathElement.init(allocator, &realm.ctx);
    defer interfaces.SVGTextPathElement.deinit(text_path);
    const method = try interfaces.SVGTextPathElement.get_method(text_path);
    defer runtime.Instance.deinit(method);
    const spacing = try interfaces.SVGTextPathElement.get_spacing(text_path);
    defer runtime.Instance.deinit(spacing);
    try expectValue(method, 1); // TEXTPATH_METHODTYPE_ALIGN
    try expectValue(spacing, 2); // TEXTPATH_SPACINGTYPE_EXACT
    try Enumeration.set_baseVal(method, 2);
    try expectAttr(text_path, "method", "stretch");
    try Enumeration.set_baseVal(spacing, 1);
    try expectAttr(text_path, "spacing", "auto");
    try expectValue(method, 2);
    try expectValue(spacing, 1);
}

test "marker orientType: auto and auto-start-reverse by keyword, anything else an angle" {
    var realm: Realm = undefined;
    try realm.init();
    defer realm.deinit();
    const marker = try interfaces.SVGMarkerElement.init(allocator, &realm.ctx);
    defer interfaces.SVGMarkerElement.deinit(marker);
    const orient_type = try interfaces.SVGMarkerElement.get_orientType(marker);
    defer runtime.Instance.deinit(orient_type);

    try expectValue(orient_type, 2); // SVG_MARKER_ORIENT_ANGLE: the initial "0"
    try setAttr(marker, "orient", "auto");
    try expectValue(orient_type, 1);
    try setAttr(marker, "orient", "auto-start-reverse");
    try expectValue(orient_type, 3);
    try setAttr(marker, "orient", "45deg");
    try expectValue(orient_type, 2);
    try setAttr(marker, "orient", "Auto"); // invalid: the initial value, an angle
    try expectValue(orient_type, 2);

    try Enumeration.set_baseVal(orient_type, 1);
    try expectAttr(marker, "orient", "auto");
    try Enumeration.set_baseVal(orient_type, 3);
    try expectAttr(marker, "orient", "auto-start-reverse");
    // Setter step 3: SVG_MARKER_ORIENT_ANGLE sets the attribute to "0".
    try Enumeration.set_baseVal(orient_type, 2);
    try expectAttr(marker, "orient", "0");
    try testing.expectError(error.TypeError, Enumeration.set_baseVal(orient_type, 0));
    try testing.expectError(error.TypeError, Enumeration.set_baseVal(orient_type, 4));
    try expectAttr(marker, "orient", "0");

    const units = try interfaces.SVGMarkerElement.get_markerUnits(marker);
    defer runtime.Instance.deinit(units);
    try expectValue(units, 2); // SVG_MARKERUNITS_STROKEWIDTH
    try Enumeration.set_baseVal(units, 1);
    try expectAttr(marker, "markerUnits", "userSpaceOnUse");
}

test "feComposite operator: lighter is 7, as Firefox and WebKit number it" {
    var realm: Realm = undefined;
    try realm.init();
    defer realm.deinit();
    const composite = try interfaces.SVGFECompositeElement.init(allocator, &realm.ctx);
    defer interfaces.SVGFECompositeElement.deinit(composite);
    const operator = try interfaces.SVGFECompositeElement.get_operator(composite);
    defer runtime.Instance.deinit(operator);
    try expectValue(operator, 1); // OVER
    try setAttr(composite, "operator", "lighter");
    try expectValue(operator, 7);
    try Enumeration.set_baseVal(operator, 6);
    try expectAttr(composite, "operator", "arithmetic");
    try Enumeration.set_baseVal(operator, 7);
    try expectAttr(composite, "operator", "lighter");
    try testing.expectError(error.TypeError, Enumeration.set_baseVal(operator, 8));
}

/// One SVGUnitTypes owner: its initial value, both keywords, the write.
/// `Iface` makes the element; `Owner` is the interface that defines the
/// getter (an inherited attribute's generated getter is its definer's).
fn expectUnits(comptime Iface: type, comptime Owner: type, comptime getter: []const u8, attribute: []const u8, initial: u16) !void {
    var realm: Realm = undefined;
    try realm.init();
    defer realm.deinit();
    const element = try Iface.init(allocator, &realm.ctx);
    defer Iface.deinit(element);
    const units = try @field(Owner, getter)(element);
    defer runtime.Instance.deinit(units);
    try expectValue(units, initial);
    try setAttr(element, attribute, "userSpaceOnUse");
    try expectValue(units, 1); // SVG_UNIT_TYPE_USERSPACEONUSE
    try setAttr(element, attribute, "objectBoundingBox");
    try expectValue(units, 2); // SVG_UNIT_TYPE_OBJECTBOUNDINGBOX
    try setAttr(element, attribute, "userspaceonuse");
    try expectValue(units, initial);
    try Enumeration.set_baseVal(units, 2);
    try expectAttr(element, attribute, "objectBoundingBox");
    try Enumeration.set_baseVal(units, 1);
    try expectAttr(element, attribute, "userSpaceOnUse");
    try testing.expectError(error.TypeError, Enumeration.set_baseVal(units, 3));
}

test "the SVGUnitTypes owners each start from their own initial value" {
    try expectUnits(interfaces.SVGClipPathElement, interfaces.SVGClipPathElement, "get_clipPathUnits", "clipPathUnits", 1);
    try expectUnits(interfaces.SVGMaskElement, interfaces.SVGMaskElement, "get_maskUnits", "maskUnits", 2);
    try expectUnits(interfaces.SVGMaskElement, interfaces.SVGMaskElement, "get_maskContentUnits", "maskContentUnits", 1);
    try expectUnits(interfaces.SVGFilterElement, interfaces.SVGFilterElement, "get_filterUnits", "filterUnits", 2);
    try expectUnits(interfaces.SVGFilterElement, interfaces.SVGFilterElement, "get_primitiveUnits", "primitiveUnits", 1);
    try expectUnits(interfaces.SVGLinearGradientElement, interfaces.SVGGradientElement, "get_gradientUnits", "gradientUnits", 2);
    try expectUnits(interfaces.SVGPatternElement, interfaces.SVGPatternElement, "get_patternUnits", "patternUnits", 2);
    try expectUnits(interfaces.SVGPatternElement, interfaces.SVGPatternElement, "get_patternContentUnits", "patternContentUnits", 1);
}

test "an animated enumeration whose element was torn down reports an invalid state" {
    var realm: Realm = undefined;
    try realm.init();
    defer realm.deinit();
    const text = try interfaces.SVGTextElement.init(allocator, &realm.ctx);
    const length_adjust = interfaces.SVGTextContentElement.get_lengthAdjust(text) catch |err| {
        interfaces.SVGTextElement.deinit(text);
        return err;
    };
    defer runtime.Instance.deinit(length_adjust);
    try expectValue(length_adjust, 1); // LENGTHADJUST_SPACING
    interfaces.SVGTextElement.deinit(text);
    try testing.expectError(error.InvalidStateError, Enumeration.get_baseVal(length_adjust));
    try testing.expectError(error.InvalidStateError, Enumeration.get_animVal(length_adjust));
    try testing.expectError(error.InvalidStateError, Enumeration.set_baseVal(length_adjust, 2));
}
