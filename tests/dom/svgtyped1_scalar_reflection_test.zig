//! SVG 2's scalar typed reflections (types.html 4.6.1 SVGAnimatedBoolean,
//! 4.6.3 SVGAnimatedInteger, 4.6.4 SVGAnimatedNumber, 4.6.6
//! SVGAnimatedAngle with SVGAngle 4.5.3, coords.html 8.15.4-5
//! SVGAnimatedPreserveAspectRatio), each reading its attribute through its
//! grammar - the initial value when the attribute is absent or invalid -
//! and writing it back serialized (4.3.5 "reserialize"). Lane svgtyped1,
//! batch A, #96.
const std = @import("std");
const testing = std.testing;
const runtime = @import("runtime");
const interfaces = @import("interfaces");

const allocator = testing.allocator;
const AnimatedNumber = interfaces.SVGAnimatedNumber;
const AnimatedInteger = interfaces.SVGAnimatedInteger;
const AnimatedBoolean = interfaces.SVGAnimatedBoolean;
const Angle = interfaces.SVGAngle;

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

fn expectNumber(animated: *runtime.Instance, expected: f32) !void {
    try testing.expectEqual(expected, try AnimatedNumber.get_baseVal(animated));
    try testing.expectEqual(expected, try AnimatedNumber.get_animVal(animated));
}

fn expectInteger(animated: *runtime.Instance, expected: i32) !void {
    try testing.expectEqual(expected, try AnimatedInteger.get_baseVal(animated));
    try testing.expectEqual(expected, try AnimatedInteger.get_animVal(animated));
}

fn expectAngle(angle: *runtime.Instance, value: f32, unit: u16, as_string: []const u8) !void {
    try testing.expectEqual(value, try Angle.get_value(angle));
    try testing.expectEqual(unit, try Angle.get_unitType(angle));
    var s = try Angle.get_valueAsString(angle);
    defer s.deinit(allocator);
    try testing.expectEqualStrings(as_string, s.asSlice());
}

test "SVGAnimatedNumber: the attribute through CSS <number> syntax, the initial value when absent or invalid" {
    var realm: Realm = undefined;
    try realm.init();
    defer realm.deinit();
    const func = try interfaces.SVGFEFuncAElement.init(allocator, &realm.ctx);
    defer interfaces.SVGFEFuncAElement.deinit(func);
    const slope = try interfaces.SVGComponentTransferFunctionElement.get_slope(func);
    defer AnimatedNumber.deinit(slope);

    try expectNumber(slope, 1); // Filter Effects 1 9.6.1: slope's initial value is 1
    try setAttr(func, "slope", " 2.5 ");
    try expectNumber(slope, 2.5);
    try setAttr(func, "slope", "+.5e1");
    try expectNumber(slope, 5);
    for ([_][]const u8{ "", "5px", "12abc", "5.", "--3", "-", "3 4", "foobar" }) |invalid| {
        try setAttr(func, "slope", "7");
        try setAttr(func, "slope", invalid);
        try expectNumber(slope, 1);
        try expectAttr(func, "slope", invalid); // the content attribute is not rewritten
    }
    try removeAttr(func, "slope");
    try expectNumber(slope, 1);

    // Setter: the number serialized as the shortest text that reads back.
    try AnimatedNumber.set_baseVal(slope, 0.1);
    try expectAttr(func, "slope", "0.1");
    try expectNumber(slope, 0.1);
    try AnimatedNumber.set_baseVal(slope, -0.0);
    try expectAttr(func, "slope", "0");
    try AnimatedNumber.set_baseVal(slope, 1.5e30);
    try expectNumber(slope, 1.5e30);
}

test "SVGAnimatedNumber pairs: one attribute, two numbers, the second defaulting to the first" {
    var realm: Realm = undefined;
    try realm.init();
    defer realm.deinit();
    const blur = try interfaces.SVGFEGaussianBlurElement.init(allocator, &realm.ctx);
    defer interfaces.SVGFEGaussianBlurElement.deinit(blur);
    const x = try interfaces.SVGFEGaussianBlurElement.get_stdDeviationX(blur);
    defer AnimatedNumber.deinit(x);
    const y = try interfaces.SVGFEGaussianBlurElement.get_stdDeviationY(blur);
    defer AnimatedNumber.deinit(y);

    try expectNumber(x, 0);
    try expectNumber(y, 0);
    try setAttr(blur, "stdDeviation", " 3 ");
    try expectNumber(x, 3);
    try expectNumber(y, 3);
    for ([_][]const u8{ " 3 4 ", "3,4", "3, 4" }) |pair| {
        try setAttr(blur, "stdDeviation", pair);
        try expectNumber(x, 3);
        try expectNumber(y, 4);
    }
    for ([_][]const u8{ "3 abc", "3px", "", "3,", "1 2 3" }) |invalid| {
        try setAttr(blur, "stdDeviation", "7");
        try setAttr(blur, "stdDeviation", invalid);
        try expectNumber(x, 0);
        try expectNumber(y, 0);
    }

    // Setting one half keeps the other's current value (4.6.4 setter step 3).
    try removeAttr(blur, "stdDeviation");
    try AnimatedNumber.set_baseVal(y, 5);
    try expectAttr(blur, "stdDeviation", "0 5");
    try AnimatedNumber.set_baseVal(x, 5);
    try expectAttr(blur, "stdDeviation", "5"); // equal halves written once (Blink, Gecko)
    try expectNumber(y, 5);

    // setStdDeviation sets both.
    try interfaces.SVGFEGaussianBlurElement.call_setStdDeviation(blur, 1.5, 2);
    try expectAttr(blur, "stdDeviation", "1.5 2");
    try expectNumber(x, 1.5);
    try expectNumber(y, 2);
}

test "SVGAnimatedNumber: feDropShadow's own initial values, stop offset's percentage, pathLength" {
    var realm: Realm = undefined;
    try realm.init();
    defer realm.deinit();
    const shadow = try interfaces.SVGFEDropShadowElement.init(allocator, &realm.ctx);
    defer interfaces.SVGFEDropShadowElement.deinit(shadow);
    const dx = try interfaces.SVGFEDropShadowElement.get_dx(shadow);
    defer AnimatedNumber.deinit(dx);
    const sy = try interfaces.SVGFEDropShadowElement.get_stdDeviationY(shadow);
    defer AnimatedNumber.deinit(sy);
    try expectNumber(dx, 2);
    try expectNumber(sy, 2);

    const stop = try interfaces.SVGStopElement.init(allocator, &realm.ctx);
    defer interfaces.SVGStopElement.deinit(stop);
    const offset = try interfaces.SVGStopElement.get_offset(stop);
    defer AnimatedNumber.deinit(offset);
    try expectNumber(offset, 0);
    try setAttr(stop, "offset", "50%");
    try expectNumber(offset, 0.5);
    try setAttr(stop, "offset", "0.25");
    try expectNumber(offset, 0.25);
    try setAttr(stop, "offset", "25px");
    try expectNumber(offset, 0);

    const rect = try interfaces.SVGRectElement.init(allocator, &realm.ctx);
    defer interfaces.SVGRectElement.deinit(rect);
    const path_length = try interfaces.SVGGeometryElement.get_pathLength(rect);
    defer AnimatedNumber.deinit(path_length);
    try expectNumber(path_length, 0);
    try setAttr(rect, "pathLength", "42");
    try expectNumber(path_length, 42);
}

test "SVGAnimatedInteger: <integer> syntax, order's pair defaulting its second to its first" {
    var realm: Realm = undefined;
    try realm.init();
    defer realm.deinit();
    const convolve = try interfaces.SVGFEConvolveMatrixElement.init(allocator, &realm.ctx);
    defer interfaces.SVGFEConvolveMatrixElement.deinit(convolve);
    const order_x = try interfaces.SVGFEConvolveMatrixElement.get_orderX(convolve);
    defer AnimatedInteger.deinit(order_x);
    const order_y = try interfaces.SVGFEConvolveMatrixElement.get_orderY(convolve);
    defer AnimatedInteger.deinit(order_y);
    const target_x = try interfaces.SVGFEConvolveMatrixElement.get_targetX(convolve);
    defer AnimatedInteger.deinit(target_x);

    try expectInteger(order_x, 3);
    try expectInteger(order_y, 3);
    try expectInteger(target_x, 0);
    try setAttr(convolve, "order", "5");
    try expectInteger(order_x, 5);
    try expectInteger(order_y, 5);
    try setAttr(convolve, "order", "5 7");
    try expectInteger(order_y, 7);
    try setAttr(convolve, "order", "-1.5"); // not an integer: the initial value
    try expectInteger(order_x, 3);
    try AnimatedInteger.set_baseVal(order_x, -2); // syntax only: a range error is the renderer's
    try expectInteger(order_x, -2);
    try expectAttr(convolve, "order", "-2 3");

    try AnimatedInteger.set_baseVal(target_x, 300);
    try expectAttr(convolve, "targetX", "300");
    try setAttr(convolve, "targetX", "1e2");
    try expectInteger(target_x, 0);

    const turbulence = try interfaces.SVGFETurbulenceElement.init(allocator, &realm.ctx);
    defer interfaces.SVGFETurbulenceElement.deinit(turbulence);
    const octaves = try interfaces.SVGFETurbulenceElement.get_numOctaves(turbulence);
    defer AnimatedInteger.deinit(octaves);
    try expectInteger(octaves, 1);
}

test "SVGAnimatedBoolean: \"true\" or \"false\" exactly, false otherwise" {
    var realm: Realm = undefined;
    try realm.init();
    defer realm.deinit();
    const convolve = try interfaces.SVGFEConvolveMatrixElement.init(allocator, &realm.ctx);
    defer interfaces.SVGFEConvolveMatrixElement.deinit(convolve);
    const preserve = try interfaces.SVGFEConvolveMatrixElement.get_preserveAlpha(convolve);
    defer AnimatedBoolean.deinit(preserve);

    try testing.expect(!try AnimatedBoolean.get_baseVal(preserve));
    try AnimatedBoolean.set_baseVal(preserve, true);
    try expectAttr(convolve, "preserveAlpha", "true");
    try testing.expect(try AnimatedBoolean.get_baseVal(preserve));
    try testing.expect(try AnimatedBoolean.get_animVal(preserve));
    try setAttr(convolve, "preserveAlpha", "TRUE");
    try testing.expect(!try AnimatedBoolean.get_baseVal(preserve));
    try AnimatedBoolean.set_baseVal(preserve, false);
    try expectAttr(convolve, "preserveAlpha", "false");
}

test "SVGAnimatedAngle: orient's angle, 0 unspecified for a keyword, written back through SVGAngle" {
    var realm: Realm = undefined;
    try realm.init();
    defer realm.deinit();
    const marker = try interfaces.SVGMarkerElement.init(allocator, &realm.ctx);
    defer interfaces.SVGMarkerElement.deinit(marker);
    const orient_angle = try interfaces.SVGMarkerElement.get_orientAngle(marker);
    defer interfaces.SVGAnimatedAngle.deinit(orient_angle);
    const base = try interfaces.SVGAnimatedAngle.get_baseVal(orient_angle);
    defer Angle.deinit(base);
    const anim = try interfaces.SVGAnimatedAngle.get_animVal(orient_angle);
    defer Angle.deinit(anim);

    try expectAngle(base, 0, 1, "0"); // SVG_ANGLETYPE_UNSPECIFIED
    try setAttr(marker, "orient", "45deg");
    try expectAngle(base, 45, 2, "45deg");
    try expectAngle(anim, 45, 2, "45deg");
    try setAttr(marker, "orient", "400grad");
    try expectAngle(base, 360, 4, "400grad");
    try setAttr(marker, "orient", "1turn");
    try expectAngle(base, 360, 0, "1turn"); // turn: SVG_ANGLETYPE_UNKNOWN, kept
    try Angle.set_value(base, 720); // the value setter keeps the unit, as all three browsers do
    try expectAttr(marker, "orient", "2turn");
    try setAttr(marker, "orient", "auto");
    try expectAngle(base, 0, 1, "0");

    // setOrientToAuto, then valueInSpecifiedUnits: orient becomes "1"
    // (svg/painting/scripted/SVGMarkerElement-orientType-synchronization.html).
    try interfaces.SVGMarkerElement.call_setOrientToAuto(marker);
    try expectAttr(marker, "orient", "auto");
    try Angle.set_valueInSpecifiedUnits(base, 1);
    try expectAttr(marker, "orient", "1");
    try interfaces.SVGMarkerElement.call_setOrientToAuto(marker);
    try Angle.call_convertToSpecifiedUnits(base, 1);
    try expectAttr(marker, "orient", "0");

    try Angle.call_newValueSpecifiedUnits(base, 3, 1.57); // RAD
    try expectAttr(marker, "orient", "1.57rad");
    try Angle.call_convertToSpecifiedUnits(base, 2); // DEG
    try testing.expectEqual(@as(u16, 2), try Angle.get_unitType(base));
    try testing.expectApproxEqAbs(@as(f32, 89.954), try Angle.get_valueInSpecifiedUnits(base), 0.01);

    // animVal is read only (4.5.3 "An SVGAngle reflected through the animVal
    // attribute is always read only").
    try testing.expectError(error.NoModificationAllowedError, Angle.set_value(anim, 10));
    try testing.expectError(error.NoModificationAllowedError, Angle.call_newValueSpecifiedUnits(anim, 2, 10));
    // Unit constants that name no unit throw NotSupportedError.
    try testing.expectError(error.NotSupportedError, Angle.call_newValueSpecifiedUnits(base, 0, 10));
    try testing.expectError(error.NotSupportedError, Angle.call_convertToSpecifiedUnits(base, 5));
    // valueAsString: a value that does not parse throws SyntaxError.
    try testing.expectError(error.SyntaxError, Angle.set_valueAsString(base, runtime.DOMString.initInterned("10px")));
}

test "createSVGAngle: a detached angle, its value its own" {
    var realm: Realm = undefined;
    try realm.init();
    defer realm.deinit();
    const svg = try interfaces.SVGSVGElement.init(allocator, &realm.ctx);
    defer interfaces.SVGSVGElement.deinit(svg);
    const marker = try interfaces.SVGMarkerElement.init(allocator, &realm.ctx);
    defer interfaces.SVGMarkerElement.deinit(marker);
    const angle = try interfaces.SVGSVGElement.call_createSVGAngle(svg);
    defer Angle.deinit(angle);
    try expectAngle(angle, 0, 1, "0");
    try Angle.set_valueAsString(angle, runtime.DOMString.initInterned("20deg"));
    try expectAngle(angle, 20, 2, "20deg");
    try Angle.set_value(angle, 10);
    try expectAngle(angle, 10, 2, "10deg");
    try interfaces.SVGMarkerElement.call_setOrientToAngle(marker, angle);
    try expectAttr(marker, "orient", "10deg");
}

test "SVGAnimatedPreserveAspectRatio: xMidYMid meet initially; align and meetOrSlice write the attribute" {
    var realm: Realm = undefined;
    try realm.init();
    defer realm.deinit();
    const image = try interfaces.SVGImageElement.init(allocator, &realm.ctx);
    defer interfaces.SVGImageElement.deinit(image);
    const animated = try interfaces.SVGImageElement.get_preserveAspectRatio(image);
    defer interfaces.SVGAnimatedPreserveAspectRatio.deinit(animated);
    const base = try interfaces.SVGAnimatedPreserveAspectRatio.get_baseVal(animated);
    defer interfaces.SVGPreserveAspectRatio.deinit(base);
    const anim = try interfaces.SVGAnimatedPreserveAspectRatio.get_animVal(animated);
    defer interfaces.SVGPreserveAspectRatio.deinit(anim);
    const PAR = interfaces.SVGPreserveAspectRatio;

    try testing.expectEqual(@as(u16, 6), try PAR.get_align(base)); // XMIDYMID
    try testing.expectEqual(@as(u16, 1), try PAR.get_meetOrSlice(base)); // MEET
    try setAttr(image, "preserveAspectRatio", " xMaxYMin  slice ");
    try testing.expectEqual(@as(u16, 4), try PAR.get_align(anim));
    try testing.expectEqual(@as(u16, 2), try PAR.get_meetOrSlice(anim));
    try setAttr(image, "preserveAspectRatio", "none");
    try testing.expectEqual(@as(u16, 1), try PAR.get_align(base));
    try testing.expectEqual(@as(u16, 1), try PAR.get_meetOrSlice(base));
    try setAttr(image, "preserveAspectRatio", "xmidymid");
    try testing.expectEqual(@as(u16, 6), try PAR.get_align(base)); // case-sensitive: invalid

    try PAR.set_align(base, 10);
    try expectAttr(image, "preserveAspectRatio", "xMaxYMax meet");
    try PAR.set_meetOrSlice(base, 2);
    try expectAttr(image, "preserveAspectRatio", "xMaxYMax slice");
    try testing.expectError(error.TypeError, PAR.set_align(base, 0));
    try testing.expectError(error.TypeError, PAR.set_align(base, 11));
    try testing.expectError(error.TypeError, PAR.set_meetOrSlice(base, 3));
    try testing.expectError(error.NoModificationAllowedError, PAR.set_align(anim, 2));
    try expectAttr(image, "preserveAspectRatio", "xMaxYMax slice");
}

test "filter primitives' in, in2 and result reflect as SVGAnimatedString" {
    var realm: Realm = undefined;
    try realm.init();
    defer realm.deinit();
    const composite = try interfaces.SVGFECompositeElement.init(allocator, &realm.ctx);
    defer interfaces.SVGFECompositeElement.deinit(composite);
    const in1 = try interfaces.SVGFECompositeElement.get_in1(composite);
    defer interfaces.SVGAnimatedString.deinit(in1);
    const in2 = try interfaces.SVGFECompositeElement.get_in2(composite);
    defer interfaces.SVGAnimatedString.deinit(in2);
    const result = try interfaces.SVGFECompositeElement.get_result(composite);
    defer interfaces.SVGAnimatedString.deinit(result);

    try setAttr(composite, "in", "SourceGraphic");
    try setAttr(composite, "in2", "blur");
    try setAttr(composite, "result", "out");
    for ([_]struct { *runtime.Instance, []const u8 }{ .{ in1, "SourceGraphic" }, .{ in2, "blur" }, .{ result, "out" } }) |case| {
        var value = try interfaces.SVGAnimatedString.get_baseVal(case[0]);
        defer value.deinit(allocator);
        try testing.expectEqualStrings(case[1], value.asSlice());
    }
}

test "SVGMarkerElement.orient reflects the orient attribute as a string; orientType and orientAngle follow it" {
    var realm: Realm = undefined;
    try realm.init();
    defer realm.deinit();
    const marker = try interfaces.SVGMarkerElement.init(allocator, &realm.ctx);
    defer interfaces.SVGMarkerElement.deinit(marker);
    const orient_type = try interfaces.SVGMarkerElement.get_orientType(marker);
    defer interfaces.SVGAnimatedEnumeration.deinit(orient_type);
    const orient_angle = try interfaces.SVGMarkerElement.get_orientAngle(marker);
    defer interfaces.SVGAnimatedAngle.deinit(orient_angle);
    const base = try interfaces.SVGAnimatedAngle.get_baseVal(orient_angle);
    defer Angle.deinit(base);

    var absent = try interfaces.SVGMarkerElement.get_orient(marker);
    defer absent.deinit(allocator);
    try testing.expectEqualStrings("", absent.asSlice()); // HTML reflection: absent is ""
    try interfaces.SVGMarkerElement.set_orient(marker, runtime.DOMString.initInterned("auto-start-reverse"));
    try expectAttr(marker, "orient", "auto-start-reverse");
    try testing.expectEqual(@as(u16, 3), try interfaces.SVGAnimatedEnumeration.get_baseVal(orient_type));
    try interfaces.SVGMarkerElement.set_orient(marker, runtime.DOMString.initInterned("30deg"));
    try testing.expectEqual(@as(u16, 2), try interfaces.SVGAnimatedEnumeration.get_baseVal(orient_type));
    try expectAngle(base, 30, 2, "30deg");
    try setAttr(marker, "orient", "nonsense");
    var invalid = try interfaces.SVGMarkerElement.get_orient(marker);
    defer invalid.deinit(allocator);
    try testing.expectEqualStrings("nonsense", invalid.asSlice()); // the attribute as written
}
