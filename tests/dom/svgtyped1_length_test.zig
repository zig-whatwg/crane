//! SVG 2's SVGLength and SVGAnimatedLength (types.html 4.5.2, 4.6.5): a
//! length attribute read through its grammar - each element's initial
//! value when absent or invalid - its unit kept, resolved to user units
//! without layout (ruling svgtyped1-4: absolute units exact; percentages,
//! which need a tree, are tests/v8/svgtyped1_lists_wrap_test.zig's), and
//! written back serialized (4.3.5). Lane svgtyped1, batch B, #96.
const std = @import("std");
const testing = std.testing;
const runtime = @import("runtime");
const interfaces = @import("interfaces");

const allocator = testing.allocator;
const Length = interfaces.SVGLength;
const AnimatedLength = interfaces.SVGAnimatedLength;

const NUMBER: u16 = 1;
const PERCENTAGE: u16 = 2;
const EMS: u16 = 3;
const PX: u16 = 5;
const CM: u16 = 6;
const MM: u16 = 7;
const IN: u16 = 8;
const PT: u16 = 9;
const PC: u16 = 10;
const UNKNOWN: u16 = 0;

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

fn expectAttr(element: *runtime.Instance, name: []const u8, expected: []const u8) !void {
    var value = (try interfaces.Element.call_getAttribute(element, runtime.DOMString.initInterned(name))) orelse return error.TestExpectedAttribute;
    defer value.deinit(allocator);
    try testing.expectEqualStrings(expected, value.asSlice());
}

fn expectString(length: *runtime.Instance, expected: []const u8) !void {
    var s = try Length.get_valueAsString(length);
    defer s.deinit(allocator);
    try testing.expectEqualStrings(expected, s.asSlice());
}

fn expectLength(length: *runtime.Instance, unit: u16, in_units: f32, as_string: []const u8) !void {
    try testing.expectEqual(unit, try Length.get_unitType(length));
    try testing.expectApproxEqAbs(in_units, try Length.get_valueInSpecifiedUnits(length), 1e-4);
    try expectString(length, as_string);
}

/// `animated`'s baseVal, made once and kept for the test.
fn baseOf(animated: *runtime.Instance) !*runtime.Instance {
    return AnimatedLength.get_baseVal(animated);
}

test "SVGLength reflecting rect.x: units kept, absolute units resolved, written back" {
    var realm: Realm = undefined;
    try realm.init();
    defer realm.deinit();
    const rect = try interfaces.SVGRectElement.init(allocator, &realm.ctx);
    defer interfaces.SVGRectElement.deinit(rect);
    const x = try interfaces.SVGRectElement.get_x(rect);
    defer runtime.Instance.deinit(x);
    const base = try baseOf(x);
    defer runtime.Instance.deinit(base);
    const anim = try AnimatedLength.get_animVal(x);
    defer runtime.Instance.deinit(anim);

    try expectLength(base, NUMBER, 0, "0"); // initial value 0
    try testing.expectEqual(@as(f32, 0), try Length.get_value(base));
    try setAttr(rect, "x", "10px");
    try expectLength(base, PX, 10, "10px");
    try testing.expectEqual(@as(f32, 10), try Length.get_value(anim));
    try setAttr(rect, "x", "1in");
    try testing.expectEqual(@as(f32, 96), try Length.get_value(base));
    try expectLength(base, IN, 1, "1in");
    for ([_]struct { []const u8, u16, f32 }{ .{ "2.54cm", CM, 96 }, .{ "25.4mm", MM, 96 }, .{ "72pt", PT, 96 }, .{ "6pc", PC, 96 }, .{ "7", NUMBER, 7 } }) |case| {
        try setAttr(rect, "x", case[0]);
        try testing.expectEqual(case[1], try Length.get_unitType(base));
        try testing.expectApproxEqAbs(case[2], try Length.get_value(base), 1e-3);
    }
    // A unit with no SVGLength constant: UNKNOWN, still resolved.
    try setAttr(rect, "x", "4Q");
    try testing.expectEqual(UNKNOWN, try Length.get_unitType(base));
    try testing.expectApproxEqAbs(@as(f32, 96.0 / 25.4), try Length.get_value(base), 1e-3);
    // Invalid: the initial value; the attribute is not rewritten.
    try setAttr(rect, "x", "10 px");
    try expectLength(base, NUMBER, 0, "0");
    try expectAttr(rect, "x", "10 px");

    // The value setter keeps the unit, as the browsers do (SVG 1.1's value).
    try setAttr(rect, "x", "1in");
    try Length.set_value(base, 48);
    try expectAttr(rect, "x", "0.5in");
    try Length.set_valueInSpecifiedUnits(base, 2);
    try expectAttr(rect, "x", "2in");
    try Length.set_valueAsString(base, runtime.DOMString.initInterned("3mm"));
    try expectAttr(rect, "x", "3mm");
    try Length.call_newValueSpecifiedUnits(base, CM, 1.5);
    try expectAttr(rect, "x", "1.5cm");
    try Length.call_convertToSpecifiedUnits(base, MM);
    try expectLength(base, MM, 15, "15mm");
    try expectAttr(rect, "x", "15mm");

    try testing.expectError(error.SyntaxError, Length.set_valueAsString(base, runtime.DOMString.initInterned("abc")));
    try testing.expectError(error.NotSupportedError, Length.call_newValueSpecifiedUnits(base, UNKNOWN, 1));
    try testing.expectError(error.NotSupportedError, Length.call_convertToSpecifiedUnits(base, 11));
    try testing.expectError(error.NoModificationAllowedError, Length.set_value(anim, 1));
    try testing.expectError(error.NoModificationAllowedError, Length.call_convertToSpecifiedUnits(anim, PX));
}

test "each element's initial values: filter -10%/120%, filter primitives 0%/100%, marker 3, radial 50%" {
    var realm: Realm = undefined;
    try realm.init();
    defer realm.deinit();

    const filter = try interfaces.SVGFilterElement.init(allocator, &realm.ctx);
    defer interfaces.SVGFilterElement.deinit(filter);
    const fx = try interfaces.SVGFilterElement.get_x(filter);
    defer runtime.Instance.deinit(fx);
    const fx_base = try baseOf(fx);
    defer runtime.Instance.deinit(fx_base);
    try expectLength(fx_base, PERCENTAGE, -10, "-10%");
    const fw = try interfaces.SVGFilterElement.get_width(filter);
    defer runtime.Instance.deinit(fw);
    const fw_base = try baseOf(fw);
    defer runtime.Instance.deinit(fw_base);
    try expectLength(fw_base, PERCENTAGE, 120, "120%");

    const blend = try interfaces.SVGFEBlendElement.init(allocator, &realm.ctx);
    defer interfaces.SVGFEBlendElement.deinit(blend);
    const bw = try interfaces.SVGFEBlendElement.get_width(blend);
    defer runtime.Instance.deinit(bw);
    const bw_base = try baseOf(bw);
    defer runtime.Instance.deinit(bw_base);
    try expectLength(bw_base, PERCENTAGE, 100, "100%");

    const marker = try interfaces.SVGMarkerElement.init(allocator, &realm.ctx);
    defer interfaces.SVGMarkerElement.deinit(marker);
    const mw = try interfaces.SVGMarkerElement.get_markerWidth(marker);
    defer runtime.Instance.deinit(mw);
    const mw_base = try baseOf(mw);
    defer runtime.Instance.deinit(mw_base);
    try expectLength(mw_base, NUMBER, 3, "3");

    const radial = try interfaces.SVGRadialGradientElement.init(allocator, &realm.ctx);
    defer interfaces.SVGRadialGradientElement.deinit(radial);
    const r = try interfaces.SVGRadialGradientElement.get_r(radial);
    defer runtime.Instance.deinit(r);
    const r_base = try baseOf(r);
    defer runtime.Instance.deinit(r_base);
    try expectLength(r_base, PERCENTAGE, 50, "50%");
    const fr = try interfaces.SVGRadialGradientElement.get_fr(radial);
    defer runtime.Instance.deinit(fr);
    const fr_base = try baseOf(fr);
    defer runtime.Instance.deinit(fr_base);
    try expectLength(fr_base, PERCENTAGE, 0, "0%");
}

test "createSVGLength: a detached length, percentages against 100 and em against 16px" {
    var realm: Realm = undefined;
    try realm.init();
    defer realm.deinit();
    const svg = try interfaces.SVGSVGElement.init(allocator, &realm.ctx);
    defer interfaces.SVGSVGElement.deinit(svg);
    const length = try interfaces.SVGSVGElement.call_createSVGLength(svg);
    defer runtime.Instance.deinit(length);
    try expectLength(length, NUMBER, 0, "0");
    try Length.set_valueAsString(length, runtime.DOMString.initInterned("2px"));
    try Length.call_convertToSpecifiedUnits(length, PERCENTAGE);
    try expectLength(length, PERCENTAGE, 2, "2%");
    try testing.expectEqual(@as(f32, 2), try Length.get_value(length));
    try Length.set_valueAsString(length, runtime.DOMString.initInterned("48px"));
    try Length.call_convertToSpecifiedUnits(length, CM);
    try expectLength(length, CM, 1.27, "1.27cm");
    try Length.set_valueAsString(length, runtime.DOMString.initInterned("32px"));
    try Length.call_convertToSpecifiedUnits(length, EMS);
    try expectLength(length, EMS, 2, "2em");
}
