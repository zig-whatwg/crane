//! The values an <animate> of a CSS property computes with (SVG Animations 2
//! 2.6, 2.17; SMIL Animation 3.2.2-3.3.6): COMPUTED values of the target's
//! property, so that inherit, currentcolor and relative units mean what they
//! mean on the target - Gecko's model (dom/smil/SMILCSSValueType: values are
//! computed through the element's style; SMILCSSProperty::GetBaseValue: the
//! underlying value is the style without SMIL). Which properties interpolate
//! is Chrome's and Safari's table (attribute_types.ofCssProperty, ruling
//! smil2-2), and so is the arithmetic of their types:
//!
//! - <color>: straight (not premultiplied) sRGB channels on the 0-255 scale
//!   and alpha, each combined as a number, clamped at the end - Blink's
//!   SVGColorProperty::CalculateAnimatedValue and WebKit's
//!   SVGAnimationColorFunction (per channel, no premultiplication), not CSS
//!   Values 4's premultiplied interpolation (svg/animations/animate-color-
//!   transparent.html passes in Chrome and Safari, fails in Firefox).
//! - <number>, <length-percentage>, the length list and path data: CSS
//!   Values 4 3's combinations of the computed values (css.interpolation),
//!   scaled by extrapolating the interpolation (it is linear in p).
//!
//! Every Value here is OWNED by whoever holds it (`Ops.release`); the `css`
//! case holds one reference.
const std = @import("std");
const css = @import("css");

const Allocator = std.mem.Allocator;
const CssValue = css.style_values.Value;
const Longhand = css.properties.Longhand;
const interpolation = css.interpolation;

pub const Value = union(enum) {
    /// sRGB red, green, blue on 0-255 and alpha on 0-1, straight, unclamped.
    color: [4]f64,
    /// Any other computed value (one reference).
    css: CssValue,
};

/// A computed color value of `longhand` as SMIL combines it; `current` is
/// the target's computed `color`, for currentcolor. Null when `computed` is
/// no color (a paint server, `none`): Chrome's and Safari's color type does
/// not parse it, and the layer has no effect (Blink SVGColorProperty::
/// SetValueAsString).
pub fn colorOf(computed: CssValue, current: CssValue) ?Value {
    if (computed != .color) return null;
    const color = if (computed.color == .current) blk: {
        if (current != .color or current.color == .current) return null;
        break :blk current.color;
    } else computed.color;
    const srgb = css.color_values.legacySrgb(color) orelse return null;
    return .{ .color = .{ srgb[0] * 255, srgb[1] * 255, srgb[2] * 255, srgb[3] } };
}

/// The final value as a computed CSS value of `longhand`: a color clamped to
/// its range and rounded to bytes, any other value clamped as the property
/// requires (SMIL Animation 3.5: "clamp the results to the legal range as
/// late as possible"; Values 4 3.1). Takes `v`; the result is OWNED.
pub fn finish(longhand: Longhand, v: Value) CssValue {
    switch (v) {
        .color => |c| {
            var bytes: [3]u8 = undefined;
            for (0..3) |i| bytes[i] = @intFromFloat(@round(std.math.clamp(c[i], 0, 255)));
            const alpha: f32 = @floatCast(std.math.clamp(c[3], 0, 1));
            return .{ .color = .{ .rgba = .{ .r = bytes[0], .g = bytes[1], .b = bytes[2], .a = alpha } } };
        },
        .css => |value| return interpolation.clampFinal(longhand, value),
    }
}

/// calcMode paced's distance between two values (SVG Animations 2 2.8):
/// |a - b| for numbers and lengths of one unit, the Euclidean distance of
/// the red, green and blue components for colors; null for any other pair
/// (the values are then spaced as for linear).
pub fn distance(a: Value, b: Value) ?f64 {
    switch (a) {
        .color => |x| {
            if (b != .color) return null;
            const y = b.color;
            const dr = x[0] - y[0];
            const dg = x[1] - y[1];
            const db = x[2] - y[2];
            return @sqrt(dr * dr + dg * dg + db * db);
        },
        .css => |x| {
            if (b != .css) return null;
            const y = b.css;
            if (x == .number and y == .number) return @abs(x.number - y.number);
            if (x == .length and y == .length and x.length.unit == y.length.unit) return @abs(x.length.value - y.length.value);
            return null;
        },
    }
}

pub const Error = Allocator.Error || error{
    /// Two values that do not combine - path data of different commands,
    /// a path and an empty one: the layer has no effect, as in Chrome
    /// (Blink SVGPath: "blending and addition both fail", svg/animations/
    /// animate-path-*-mismatch.tentative.html and -empty-base).
    NotCombinable,
};

/// The value operations animation_function.effectValue combines with.
pub const Ops = struct {
    allocator: Allocator,
    longhand: Longhand,

    pub fn interpolate(self: Ops, a: Value, b: Value, t: f64) Error!Value {
        return self.mix(a, 1 - t, b, t, t);
    }

    pub fn add(self: Ops, underlying: Value, value: Value) Error!Value {
        if (underlying == .color and value == .color) return colorMix(underlying.color, 1, value.color, 1);
        if (underlying == .css and value == .css) {
            try self.requireCombinable(underlying.css, value.css);
            return .{ .css = try interpolation.add(self.allocator, self.longhand, underlying.css, value.css) };
        }
        return error.NotCombinable;
    }

    /// SMIL Animation 3.3.1: value + last * count.
    pub fn accumulate(self: Ops, value: Value, last: Value, count: u32) Error!Value {
        const k: f64 = @floatFromInt(count);
        if (value == .color and last == .color) return colorMix(value.color, 1, last.color, k);
        const scaled = try self.scale(last, k);
        defer self.release(scaled);
        return self.add(value, scaled);
    }

    /// A delta of 0 of `like`'s type (by-animation starts from it).
    pub fn zero(self: Ops, like: Value) Error!Value {
        return self.scale(like, 0);
    }

    pub fn retain(_: Ops, v: Value) Value {
        if (v == .css) v.css.retain();
        return v;
    }

    pub fn release(_: Ops, v: Value) void {
        if (v == .css) v.css.release();
    }

    /// `a` * `ka` + `b` * `kb`, with `t` the interpolation's p for CSS values.
    fn mix(self: Ops, a: Value, ka: f64, b: Value, kb: f64, t: f64) Error!Value {
        if (a == .color and b == .color) return colorMix(a.color, ka, b.color, kb);
        if (a == .css and b == .css) {
            try self.requireCombinable(a.css, b.css);
            return .{ .css = try interpolation.interpolate(self.allocator, self.longhand, a.css, b.css, t) };
        }
        return error.NotCombinable;
    }

    /// Numbers and lengths always combine; any other pair (path data, a
    /// dash array) only when CSS gives it a smooth interpolation - never by
    /// the discrete fallback css.interpolation would take.
    fn requireCombinable(self: Ops, a: CssValue, b: CssValue) Error!void {
        if (simple(a) and simple(b)) return;
        if (!try interpolation.transitionable(self.allocator, self.longhand, a, b)) return error.NotCombinable;
    }

    /// `v` * `k`: the interpolation from v to v + v at k - 1, which is linear
    /// in its parameter for every type here (numbers, lengths, path data).
    fn scale(self: Ops, v: Value, k: f64) Error!Value {
        if (v == .color) return colorMix(v.color, k, v.color, 0);
        const doubled = try interpolation.add(self.allocator, self.longhand, v.css, v.css);
        defer doubled.release();
        return .{ .css = try interpolation.interpolate(self.allocator, self.longhand, v.css, doubled, k - 1) };
    }
};

fn simple(v: CssValue) bool {
    return switch (v) {
        .number, .length => true,
        .calculation => |c| c.computed,
        else => false,
    };
}

fn colorMix(a: [4]f64, ka: f64, b: [4]f64, kb: f64) Value {
    var out: [4]f64 = undefined;
    for (0..4) |i| out[i] = a[i] * ka + b[i] * kb;
    return .{ .color = out };
}
