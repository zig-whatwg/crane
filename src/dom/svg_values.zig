//! The values of SVG's typed attributes, as the SVG DOM reads and writes
//! them (SVG 2 types.html 4.2 "Attribute syntax", 4.3.5 "reserialize"):
//! parsing an attribute's text into its value, and serializing a value
//! back into attribute text.
//!
//! - Parsing follows the attribute's grammar (types.html 4.2: "parsing the
//!   attribute's value according to the grammar ... CSS syntax"): CSS
//!   whitespace around a value is ignored, a CSS <number> is
//!   [+-]? (digits [. digits] | . digits) ([eE] [+-]? digits)?, and anything
//!   left over makes the value invalid (WPT
//!   svg/types/scripted/SVGAnimatedNumber-invalid-values.html: " 5 " is 5;
//!   "5.", "5px", "--3", "-" and "" are invalid). A value outside float's
//!   range is invalid, as Blink's ParseNumber and Gecko's
//!   SVGContentUtils::ParseNumber refuse a non-finite result. A caller that
//!   gets null uses the attribute's initial value (types.html 4.2: "the
//!   attribute is assumed to have been specified as the given initial
//!   value").
//! - Serializing writes "an implementation specific string that, if parsed
//!   as a <number> using CSS syntax, would return the number value closest
//!   to value" (types.html 4.3.5): the shortest decimal that reads back as
//!   the same float, -0 as "0".
//!
//! Engine-free: no instance is read here (dom.svg_reflection reads the
//! attributes). Lane svgtyped1, #96.
const std = @import("std");

/// CSS whitespace (CSS Syntax 4.2: space, tab, newline; the preprocessed
/// CR and FF are newlines).
pub const whitespace = " \t\n\r\x0c";

fn isWhitespace(c: u8) bool {
    return std.mem.indexOfScalar(u8, whitespace, c) != null;
}

fn isDigit(c: u8) bool {
    return c >= '0' and c <= '9';
}

fn isNameStart(c: u8) bool {
    return (c >= 'a' and c <= 'z') or (c >= 'A' and c <= 'Z') or c == '_' or c >= 0x80;
}

/// A cursor over attribute text.
pub const Scanner = struct {
    text: []const u8,
    pos: usize = 0,

    pub fn init(text: []const u8) Scanner {
        return .{ .text = text };
    }

    pub fn atEnd(self: *const Scanner) bool {
        return self.pos >= self.text.len;
    }

    pub fn peek(self: *const Scanner) ?u8 {
        return if (self.atEnd()) null else self.text[self.pos];
    }

    pub fn skipWhitespace(self: *Scanner) void {
        while (self.peek()) |c| {
            if (!isWhitespace(c)) break;
            self.pos += 1;
        }
    }

    /// SVG's comma-wsp between list items: whitespace, or whitespace, one
    /// comma and whitespace. Whether one was there.
    pub fn skipCommaWhitespace(self: *Scanner) bool {
        const start = self.pos;
        self.skipWhitespace();
        if (self.peek() == ',') {
            self.pos += 1;
            self.skipWhitespace();
        }
        return self.pos > start;
    }

    /// A CSS <number>'s characters at the cursor (CSS Syntax 4.3.12
    /// "consume a number"), as a double; null, the cursor unmoved, when no
    /// number starts here.
    pub fn number(self: *Scanner) ?f64 {
        const start = self.pos;
        var i = self.pos;
        const text = self.text;
        if (i < text.len and (text[i] == '+' or text[i] == '-')) i += 1;
        const int_start = i;
        while (i < text.len and isDigit(text[i])) i += 1;
        var digits = i - int_start;
        if (i + 1 < text.len and text[i] == '.' and isDigit(text[i + 1])) {
            i += 1;
            while (i < text.len and isDigit(text[i])) i += 1;
            digits += 1;
        }
        if (digits == 0) return null;
        // An exponent only when digits follow the e and its sign (4.3.12
        // step 5); "1e" is the number 1 and an identifier.
        if (i < text.len and (text[i] == 'e' or text[i] == 'E')) {
            var j = i + 1;
            if (j < text.len and (text[j] == '+' or text[j] == '-')) j += 1;
            if (j < text.len and isDigit(text[j])) {
                while (j < text.len and isDigit(text[j])) j += 1;
                i = j;
            }
        }
        const value = std.fmt.parseFloat(f64, text[start..i]) catch return null;
        self.pos = i;
        return value;
    }

    /// A float at the cursor that is a whole number token: a <number> not
    /// followed by a unit or a percent sign (which would make it a dimension
    /// or a percentage token).
    pub fn plainNumber(self: *Scanner) ?f32 {
        const start = self.pos;
        const value = self.number() orelse return null;
        if (self.peek()) |c| {
            if (c == '%' or isNameStart(c) or c == '\\' or c == '-' or c == '.' or isDigit(c)) {
                self.pos = start;
                return null;
            }
        }
        return toFloat(value) orelse {
            self.pos = start;
            return null;
        };
    }

    /// An ASCII identifier (unit) at the cursor: letters only.
    pub fn letters(self: *Scanner) []const u8 {
        const start = self.pos;
        while (self.peek()) |c| {
            if (!((c >= 'a' and c <= 'z') or (c >= 'A' and c <= 'Z'))) break;
            self.pos += 1;
        }
        return self.text[start..self.pos];
    }

    /// The rest of the text is whitespace (the cursor moves past it).
    pub fn onlyWhitespaceLeft(self: *Scanner) bool {
        self.skipWhitespace();
        return self.atEnd();
    }
};

/// The smallest double that rounds to float infinity: halfway between the
/// largest float and the next power of two (2^128 - 2^103).
const float_overflow: f64 = 3.4028235677973366e38;

/// `value` rounded to the nearest float, or null when that is infinite: a
/// value outside float's range. Rounding first, so the shortest text of the
/// largest float ("3.4028235e38", above it as a double) reads back.
pub fn toFloat(value: f64) ?f32 {
    if (!std.math.isFinite(value)) return null;
    if (value >= float_overflow or value <= -float_overflow) return null;
    return @floatCast(value);
}

/// A <number> attribute (types.html 4.2): one number, with CSS whitespace
/// around it.
pub fn parseNumber(text: []const u8) ?f32 {
    var s = Scanner.init(text);
    s.skipWhitespace();
    const value = s.plainNumber() orelse return null;
    if (!s.onlyWhitespaceLeft()) return null;
    return value;
}

/// SVG 2 pservers.html, the stop element's offset: <number> | <percentage>,
/// a percentage read as its fraction ("50%" is 0.5; Blink
/// SVGNumberAcceptPercentage, Gecko SVGAnimatedNumber with
/// aPercentagesAllowed).
pub fn parseNumberOrPercentage(text: []const u8) ?f32 {
    var s = Scanner.init(text);
    s.skipWhitespace();
    const value = s.number() orelse return null;
    var result = value;
    if (s.peek() == '%') {
        s.pos += 1;
        result = value / 100;
    } else if (s.peek()) |c| {
        if (isNameStart(c) or c == '\\' or c == '-' or c == '.' or isDigit(c)) return null;
    }
    if (!s.onlyWhitespaceLeft()) return null;
    return toFloat(result);
}

/// A CSS <integer> (CSS Values 4 5.2: a number token whose type flag is
/// "integer"): [+-]? digits, no fraction or exponent. Range errors are
/// rendering errors, not syntax: "-2" parses (WPT
/// svg/types/scripted/SVGAnimatedInteger.html reads orderX -2), "-1.5"
/// does not.
fn integerAt(s: *Scanner) ?i32 {
    const start = s.pos;
    var i = s.pos;
    const text = s.text;
    if (i < text.len and (text[i] == '+' or text[i] == '-')) i += 1;
    const digits_start = i;
    while (i < text.len and isDigit(text[i])) i += 1;
    if (i == digits_start) return null;
    if (i < text.len) {
        const c = text[i];
        if (c == '.' or c == 'e' or c == 'E' or c == '%' or isNameStart(c) or c == '\\') return null;
    }
    const value = std.fmt.parseInt(i32, text[start..i], 10) catch return null;
    s.pos = i;
    return value;
}

/// An <integer> attribute: one integer, with CSS whitespace around it.
pub fn parseInteger(text: []const u8) ?i32 {
    var s = Scanner.init(text);
    s.skipWhitespace();
    const value = integerAt(&s) orelse return null;
    if (!s.onlyWhitespaceLeft()) return null;
    return value;
}

/// A <number-optional-number> or <integer-optional-integer> value: the
/// first number and, when given, the second.
pub fn Pair(comptime T: type) type {
    return struct {
        first: T,
        second: ?T,

        /// The second value, or the implicit one the attribute's definition
        /// gives (Filter Effects 1: every such attribute's implicit second
        /// value is its first - order, kernelUnitLength, stdDeviation,
        /// radius, baseFrequency).
        pub fn secondOrFirst(self: @This()) T {
            return self.second orelse self.first;
        }
    };
}

/// Filter Effects 1's <number-optional-number> (and <integer-optional-
/// integer>): one value, or two separated by comma-wsp - whitespace, a
/// comma, or both ("3 4", "3,4", "3, 4"; WPT
/// SVGAnimatedNumber-invalid-values.html). A trailing separator, a third
/// value, or one value that fails makes the whole pair invalid ("3 abc",
/// "3px" and "" revert both halves), as Gecko's ParseNumberOptionalNumber
/// (SVGAnimatedNumberPair.cpp) and Blink's (svg_parser_utilities.cc) do.
fn parsePairOf(comptime T: type, text: []const u8, comptime scan: fn (*Scanner) ?T) ?Pair(T) {
    var s = Scanner.init(text);
    s.skipWhitespace();
    const first = scan(&s) orelse return null;
    const after_first = s.pos;
    if (s.onlyWhitespaceLeft()) return .{ .first = first, .second = null };
    s.pos = after_first;
    if (!s.skipCommaWhitespace()) return null;
    const second = scan(&s) orelse return null;
    if (!s.onlyWhitespaceLeft()) return null;
    return .{ .first = first, .second = second };
}

fn scanNumber(s: *Scanner) ?f32 {
    return s.plainNumber();
}

pub fn parseNumberOptionalNumber(text: []const u8) ?Pair(f32) {
    return parsePairOf(f32, text, scanNumber);
}

pub fn parseIntegerOptionalInteger(text: []const u8) ?Pair(i32) {
    return parsePairOf(i32, text, integerAt);
}

/// SVG 2 types.html: a <boolean> attribute is "true" or "false", exactly
/// (Filter Effects 1's preserveAlpha; Blink SVGBoolean::SetValueAsString,
/// Gecko SVGAnimatedBoolean GetValueFromString).
pub fn parseBoolean(text: []const u8) ?bool {
    if (std.mem.eql(u8, text, "true")) return true;
    if (std.mem.eql(u8, text, "false")) return false;
    return null;
}

// ============================================================================
// Angles (SVG 2 types.html 4.5.3, SVGAngle)
// ============================================================================

/// The unit of an <angle> or <number> value. A unit SVGAngle has no
/// constant for (turn) is kept, and reported as SVG_ANGLETYPE_UNKNOWN
/// (4.5.3 unitType step 2).
pub const AngleUnit = enum(u16) {
    unknown = 0,
    unspecified = 1,
    deg = 2,
    rad = 3,
    grad = 4,
    turn = 5,

    /// The SVGAngle constant for the unit (turn: UNKNOWN).
    pub fn constant(self: AngleUnit) u16 {
        return switch (self) {
            .turn => 0,
            else => @backingInt(self),
        };
    }

    /// The unit an SVGAngle constant names, or null for UNKNOWN and any
    /// number that is no constant.
    pub fn fromConstant(value: u16) ?AngleUnit {
        return switch (value) {
            1 => .unspecified,
            2 => .deg,
            3 => .rad,
            4 => .grad,
            else => null,
        };
    }

    pub fn suffix(self: AngleUnit) []const u8 {
        return switch (self) {
            .unknown, .unspecified => "",
            .deg => "deg",
            .rad => "rad",
            .grad => "grad",
            .turn => "turn",
        };
    }

    /// How many degrees one of the unit is (CSS Values 4 7.1).
    pub fn degrees(self: AngleUnit) f64 {
        return switch (self) {
            .unknown, .unspecified, .deg => 1,
            .rad => 180.0 / std.math.pi,
            .grad => 360.0 / 400.0,
            .turn => 360,
        };
    }
};

pub const Angle = struct {
    value: f32,
    unit: AngleUnit = .unspecified,

    /// The angle in degrees (4.5.3 value getter step 3), clamped to float's
    /// range: a conversion that overflows reads as the largest float
    /// (WPT svg/types/scripted/SVGAngle-valueAsString.html: 1e38rad reads
    /// as 3.4028234663852886e38).
    pub fn inDegrees(self: Angle) f32 {
        return clampToFloat(@as(f64, self.value) * self.unit.degrees());
    }

    /// `degrees` in `unit`, clamped to float's range.
    pub fn fromDegrees(degrees_value: f64, unit: AngleUnit) Angle {
        return .{ .value = clampToFloat(degrees_value / unit.degrees()), .unit = unit };
    }
};

/// `value` clamped to the finite floats.
pub fn clampToFloat(value: f64) f32 {
    const max: f64 = std.math.floatMax(f32);
    if (std.math.isNan(value)) return 0;
    if (value > max) return std.math.floatMax(f32);
    if (value < -max) return -std.math.floatMax(f32);
    return @floatCast(value);
}

fn angleUnitNamed(name: []const u8) ?AngleUnit {
    // CSS dimension units match ASCII case-insensitively (CSS Values 4 2.2).
    if (std.ascii.eqlIgnoreCase(name, "deg")) return .deg;
    if (std.ascii.eqlIgnoreCase(name, "rad")) return .rad;
    if (std.ascii.eqlIgnoreCase(name, "grad")) return .grad;
    if (std.ascii.eqlIgnoreCase(name, "turn")) return .turn;
    return null;
}

/// An <angle> | <number> value (SVGAngle.valueAsString's grammar, and
/// orient's angle): a number, optionally followed directly by an angle
/// unit; CSS whitespace around it.
pub fn parseAngle(text: []const u8) ?Angle {
    var s = Scanner.init(text);
    s.skipWhitespace();
    const value = s.number() orelse return null;
    const unit_name = s.letters();
    const unit: AngleUnit = if (unit_name.len == 0) .unspecified else angleUnitNamed(unit_name) orelse return null;
    if (!s.onlyWhitespaceLeft()) return null;
    return .{ .value = toFloat(value) orelse return null, .unit = unit };
}

// ============================================================================
// viewBox (SVG 2 coords.html 8.6)
// ============================================================================

pub const Rect = struct {
    x: f32 = 0,
    y: f32 = 0,
    width: f32 = 0,
    height: f32 = 0,
};

/// viewBox: four numbers separated by whitespace and/or a comma. "A
/// negative value for <width> or <height> is an error: the viewBox
/// attribute is invalid and must be treated as if it had not been
/// specified" - null, the initial value: a zero rect in the SVG DOM
/// (types.html 4.3.6, "Reflecting an empty initial value"). Firefox and
/// Safari read it so (svg/coordinate-systems/viewBox-invalid-attribute-
/// baseval.tentative.html; Chrome keeps the parsed values: ruling
/// svgtyped1-5).
pub fn parseViewBox(text: []const u8) ?Rect {
    var s = Scanner.init(text);
    s.skipWhitespace();
    var values: [4]f32 = undefined;
    for (&values, 0..) |*value, i| {
        if (i > 0 and !s.skipCommaWhitespace()) return null;
        value.* = s.plainNumber() orelse return null;
    }
    if (!s.onlyWhitespaceLeft()) return null;
    if (values[2] < 0 or values[3] < 0) return null;
    return .{ .x = values[0], .y = values[1], .width = values[2], .height = values[3] };
}

// ============================================================================
// preserveAspectRatio (SVG 2 coords.html 8.7, 8.15.4)
// ============================================================================

/// SVGPreserveAspectRatio's alignment constants (coords.html 8.15.4).
pub const Align = enum(u16) {
    unknown = 0,
    none = 1,
    xMinYMin = 2,
    xMidYMin = 3,
    xMaxYMin = 4,
    xMinYMid = 5,
    xMidYMid = 6,
    xMaxYMid = 7,
    xMinYMax = 8,
    xMidYMax = 9,
    xMaxYMax = 10,

    pub fn keyword(self: Align) []const u8 {
        return if (self == .unknown) "" else @tagName(self);
    }
};

/// SVGPreserveAspectRatio's meet-or-slice constants.
pub const MeetOrSlice = enum(u16) {
    unknown = 0,
    meet = 1,
    slice = 2,

    pub fn keyword(self: MeetOrSlice) []const u8 {
        return if (self == .unknown) "" else @tagName(self);
    }
};

pub const PreserveAspectRatio = struct {
    @"align": Align = .xMidYMid,
    meet_or_slice: MeetOrSlice = .meet,
};

/// `<align> [<meetOrSlice>]?` (coords.html 8.7): keywords match
/// case-sensitively, separated by whitespace.
pub fn parsePreserveAspectRatio(text: []const u8) ?PreserveAspectRatio {
    var s = Scanner.init(text);
    s.skipWhitespace();
    const align_name = s.letters();
    const align_value = std.meta.stringToEnum(Align, align_name) orelse return null;
    if (align_value == .unknown) return null;
    const before = s.pos;
    if (s.onlyWhitespaceLeft()) return .{ .@"align" = align_value };
    s.pos = before;
    s.skipWhitespace();
    if (s.pos == before) return null;
    const meet_name = s.letters();
    const meet = std.meta.stringToEnum(MeetOrSlice, meet_name) orelse return null;
    if (meet == .unknown) return null;
    if (!s.onlyWhitespaceLeft()) return null;
    return .{ .@"align" = align_value, .meet_or_slice = meet };
}

// ============================================================================
// Lengths (SVG 2 types.html 4.5.2, SVGLength)
// ============================================================================

/// A length's unit: a unitless number, a percentage, or a CSS length unit
/// (CSS Values 4 6). SVGLength's ten constants name only the first ten;
/// every other unit reads as SVG_LENGTHTYPE_UNKNOWN (4.5.2 unitType step 2)
/// and is kept as written.
pub const LengthUnit = enum {
    number,
    percentage,
    em,
    ex,
    px,
    cm,
    mm,
    in,
    pt,
    pc,
    q,
    rem,
    rex,
    ch,
    rch,
    ic,
    ric,
    cap,
    rcap,
    lh,
    rlh,
    vw,
    vh,
    vi,
    vb,
    vmin,
    vmax,
    svw,
    svh,
    svi,
    svb,
    svmin,
    svmax,
    lvw,
    lvh,
    lvi,
    lvb,
    lvmin,
    lvmax,
    dvw,
    dvh,
    dvi,
    dvb,
    dvmin,
    dvmax,

    /// The SVGLength constant for the unit (4.5.2's table), UNKNOWN (0)
    /// for the rest.
    pub fn constant(self: LengthUnit) u16 {
        return switch (self) {
            .number => 1,
            .percentage => 2,
            .em => 3,
            .ex => 4,
            .px => 5,
            .cm => 6,
            .mm => 7,
            .in => 8,
            .pt => 9,
            .pc => 10,
            else => 0,
        };
    }

    /// The unit an SVGLength constant names; null for UNKNOWN and any
    /// number that is no constant.
    pub fn fromConstant(value: u16) ?LengthUnit {
        return switch (value) {
            1 => .number,
            2 => .percentage,
            3 => .em,
            4 => .ex,
            5 => .px,
            6 => .cm,
            7 => .mm,
            8 => .in,
            9 => .pt,
            10 => .pc,
            else => null,
        };
    }

    /// The unit's canonical spelling (4.5.2 valueAsString step 3.4):
    /// lowercase, "%" for a percentage, nothing for a number.
    pub fn suffix(self: LengthUnit) []const u8 {
        return switch (self) {
            .number => "",
            .percentage => "%",
            else => @tagName(self),
        };
    }

    /// How many user units (px) one of an absolute unit is (CSS Values 4
    /// 6.2: 1in = 96px = 2.54cm = 25.4mm = 101.6Q = 72pt = 6pc), or null
    /// for a relative unit.
    pub fn absolutePixels(self: LengthUnit) ?f64 {
        return switch (self) {
            .number, .px => 1,
            .cm => 96.0 / 2.54,
            .mm => 96.0 / 25.4,
            .q => 96.0 / 101.6,
            .in => 96,
            .pt => 96.0 / 72.0,
            .pc => 16,
            else => null,
        };
    }
};

pub const Length = struct {
    value: f32 = 0,
    unit: LengthUnit = .number,
};

fn lengthUnitNamed(name: []const u8) ?LengthUnit {
    // CSS dimension units match ASCII case-insensitively (CSS Values 4 2.2).
    var lower: [8]u8 = undefined;
    if (name.len > lower.len) return null;
    const folded = std.ascii.lowerString(&lower, name);
    if (std.mem.eql(u8, folded, "number") or std.mem.eql(u8, folded, "percentage")) return null;
    return std.meta.stringToEnum(LengthUnit, folded);
}

/// A [<length> | <percentage> | <number>] value (SVGLength.valueAsString's
/// grammar; the length attributes' with their presentation-attribute
/// <number>, types.html 4.2): a number, optionally followed directly by "%"
/// or a CSS length unit; CSS whitespace around it.
pub fn lengthAt(s: *Scanner) ?Length {
    const start = s.pos;
    const value = s.number() orelse return null;
    var unit: LengthUnit = .number;
    if (s.peek() == '%') {
        s.pos += 1;
        unit = .percentage;
    } else {
        const name = s.letters();
        if (name.len > 0) {
            unit = lengthUnitNamed(name) orelse {
                s.pos = start;
                return null;
            };
        }
    }
    if (s.peek()) |c| {
        if (isNameStart(c) or c == '\\' or c == '%' or isDigit(c) or c == '.') {
            s.pos = start;
            return null;
        }
    }
    return .{ .value = toFloat(value) orelse {
        s.pos = start;
        return null;
    }, .unit = unit };
}

pub fn parseLength(text: []const u8) ?Length {
    var s = Scanner.init(text);
    s.skipWhitespace();
    const length = lengthAt(&s) orelse return null;
    if (!s.onlyWhitespaceLeft()) return null;
    return length;
}

// ============================================================================
// Lists (SVG 2 types.html 4.5.4; text.html x, y, dx, dy and rotate; Filter
// Effects 1's values, tableValues and kernelMatrix)
// ============================================================================

/// A list of values separated by comma-wsp (SVG 2's list grammars:
/// "[<length-percentage> | <number>]#" written with whitespace and/or a
/// comma between items), each read by `item`. Empty or whitespace-only text
/// is the empty list. One item that does not parse, a leading, trailing or
/// doubled separator makes the whole list invalid: null (the attribute's
/// initial value, the empty list), as Blink's SVGListPropertyHelper and
/// Gecko's SVGLengthList::SetValueFromString refuse it whole.
pub fn parseList(comptime T: type, allocator: std.mem.Allocator, text: []const u8, comptime item: fn (*Scanner) ?T) std.mem.Allocator.Error!?[]T {
    var out: std.ArrayList(T) = .empty;
    errdefer out.deinit(allocator);
    var s = Scanner.init(text);
    s.skipWhitespace();
    if (s.atEnd()) return try out.toOwnedSlice(allocator);
    while (true) {
        const value = item(&s) orelse {
            out.deinit(allocator);
            return null;
        };
        try out.append(allocator, value);
        const after = s.pos;
        if (s.onlyWhitespaceLeft()) break;
        s.pos = after;
        if (!s.skipCommaWhitespace() or s.atEnd()) {
            out.deinit(allocator);
            return null;
        }
    }
    return try out.toOwnedSlice(allocator);
}

pub fn numberAt(s: *Scanner) ?f32 {
    return s.plainNumber();
}

// ============================================================================
// Serializing (types.html 4.3.5)
// ============================================================================

/// Room for any float `writeNumber` writes.
pub const number_buffer_size = 64;

/// The shortest decimal that parses back to `value` as a float (4.3.5:
/// "would return the number value closest to value"), in plain decimal
/// notation within [1e-6, 1e21) and in scientific notation outside it,
/// both CSS <number> syntax; -0 is "0".
pub fn formatNumber(buffer: *[number_buffer_size]u8, value: f32) []const u8 {
    if (value == 0) return "0";
    const magnitude = @abs(value);
    const mode: std.fmt.float.Mode = if (magnitude >= 1e-6 and magnitude < 1e21) .decimal else .scientific;
    return std.fmt.float.render(buffer, value, .{ .mode = mode }) catch "0";
}

/// Append `value` (formatNumber) to `out`.
pub fn appendNumber(out: *std.ArrayList(u8), allocator: std.mem.Allocator, value: f32) std.mem.Allocator.Error!void {
    var buffer: [number_buffer_size]u8 = undefined;
    try out.appendSlice(allocator, formatNumber(&buffer, value));
}

/// Append `value` (an integer, written as a <number> would read it back).
pub fn appendInteger(out: *std.ArrayList(u8), allocator: std.mem.Allocator, value: i32) std.mem.Allocator.Error!void {
    var buffer: [16]u8 = undefined;
    const text = std.fmt.bufPrint(&buffer, "{d}", .{value}) catch unreachable;
    try out.appendSlice(allocator, text);
}

/// An angle's valueAsString (4.5.3): its number and its unit's suffix.
pub fn appendAngle(out: *std.ArrayList(u8), allocator: std.mem.Allocator, angle: Angle) std.mem.Allocator.Error!void {
    try appendNumber(out, allocator, angle.value);
    try out.appendSlice(allocator, angle.unit.suffix());
}

/// A pair's attribute text (types.html 4.6.3 / 4.6.4 setter step 5: the
/// numbers "joined and separated by a single U+0020 SPACE character").
/// Equal values are written once, as Blink (SVGNumberOptionalNumber::
/// ValueAsString) and Gecko (SVGAnimatedNumberPair::GetBaseValueString)
/// both do; the second number follows a single space, as the spec and
/// Blink write it (Gecko writes ", ").
pub fn appendPair(comptime T: type, out: *std.ArrayList(u8), allocator: std.mem.Allocator, first: T, second: T) std.mem.Allocator.Error!void {
    const append = if (T == f32) appendNumber else appendInteger;
    try append(out, allocator, first);
    if (first == second) return;
    try out.append(allocator, ' ');
    try append(out, allocator, second);
}

/// viewBox text (4.3.5 DOMRect: the four numbers "joined and separated by
/// single U+0020 SPACE characters").
pub fn appendRect(out: *std.ArrayList(u8), allocator: std.mem.Allocator, rect: Rect) std.mem.Allocator.Error!void {
    try appendNumber(out, allocator, rect.x);
    try out.append(allocator, ' ');
    try appendNumber(out, allocator, rect.y);
    try out.append(allocator, ' ');
    try appendNumber(out, allocator, rect.width);
    try out.append(allocator, ' ');
    try appendNumber(out, allocator, rect.height);
}

/// A length's valueAsString (4.5.2 getter step 3): its number and its
/// unit's canonical spelling.
pub fn appendLength(out: *std.ArrayList(u8), allocator: std.mem.Allocator, length: Length) std.mem.Allocator.Error!void {
    try appendNumber(out, allocator, length.value);
    try out.appendSlice(allocator, length.unit.suffix());
}

/// A list's attribute text (4.3.5 reserialize, list types): the items'
/// strings "joined and separated by single U+0020 SPACE characters".
pub fn appendList(comptime T: type, out: *std.ArrayList(u8), allocator: std.mem.Allocator, items: []const T, comptime append: fn (*std.ArrayList(u8), std.mem.Allocator, T) std.mem.Allocator.Error!void) std.mem.Allocator.Error!void {
    for (items, 0..) |value, i| {
        if (i > 0) try out.append(allocator, ' ');
        try append(out, allocator, value);
    }
}

/// preserveAspectRatio text (coords.html 8.15.4 align setter steps 3-6).
pub fn appendPreserveAspectRatio(out: *std.ArrayList(u8), allocator: std.mem.Allocator, value: PreserveAspectRatio) std.mem.Allocator.Error!void {
    try out.appendSlice(allocator, value.@"align".keyword());
    try out.append(allocator, ' ');
    try out.appendSlice(allocator, value.meet_or_slice.keyword());
}

const testing = std.testing;

test "parseNumber: CSS <number> with whitespace around it, nothing else" {
    try testing.expectEqual(@as(?f32, 5), parseNumber(" 5 "));
    try testing.expectEqual(@as(?f32, 5), parseNumber("\n5\t"));
    try testing.expectEqual(@as(?f32, 5), parseNumber("+5"));
    try testing.expectEqual(@as(?f32, 0.5), parseNumber(".5"));
    try testing.expectEqual(@as(?f32, 1500), parseNumber("1.5e3"));
    for ([_][]const u8{ "", " ", "5px", "12abc", "5.", "--3", "-", "3 4", "1e39", "5%", "e5" }) |invalid| {
        try testing.expectEqual(@as(?f32, null), parseNumber(invalid));
    }
}

test "pairs: one value, or two separated by whitespace and/or one comma" {
    const one = parseNumberOptionalNumber(" 3 ").?;
    try testing.expectEqual(@as(f32, 3), one.first);
    try testing.expectEqual(@as(?f32, null), one.second);
    for ([_][]const u8{ "3 4", " 3 4 ", "3,4", "3, 4", "3 ,4" }) |text| {
        const pair = parseNumberOptionalNumber(text).?;
        try testing.expectEqual(@as(f32, 3), pair.first);
        try testing.expectEqual(@as(?f32, 4), pair.second);
    }
    for ([_][]const u8{ "3 abc", "3px", "", "3,", "1 2 3", "3,,4" }) |invalid| {
        try testing.expect(parseNumberOptionalNumber(invalid) == null);
    }
    try testing.expectEqual(@as(?i32, 7), parseIntegerOptionalInteger("5 7").?.second);
    try testing.expect(parseIntegerOptionalInteger("-1.5") == null);
    try testing.expectEqual(@as(?i32, -2), parseInteger(" -2 "));
    try testing.expectEqual(@as(?i32, null), parseInteger("1e2"));
}

test "angles, viewBox and preserveAspectRatio" {
    try testing.expectEqual(Angle{ .value = 45, .unit = .deg }, parseAngle("45deg").?);
    try testing.expectEqual(Angle{ .value = 1, .unit = .turn }, parseAngle(" 1TURN ").?);
    try testing.expectEqual(Angle{ .value = 30, .unit = .unspecified }, parseAngle("30").?);
    try testing.expect(parseAngle("30 deg") == null);
    try testing.expect(parseAngle("30px") == null);
    try testing.expectApproxEqAbs(@as(f32, 360), (Angle{ .value = 400, .unit = .grad }).inDegrees(), 1e-4);
    try testing.expectEqual(std.math.floatMax(f32), (Angle{ .value = 1e38, .unit = .rad }).inDegrees());

    try testing.expectEqual(Rect{ .x = 1, .y = 2, .width = 3, .height = 4 }, parseViewBox("1, 2 3,4").?);
    try testing.expect(parseViewBox("0 0 -1 5") == null);
    try testing.expect(parseViewBox("0 0 1") == null);

    const par = parsePreserveAspectRatio(" xMaxYMin  slice ").?;
    try testing.expectEqual(Align.xMaxYMin, par.@"align");
    try testing.expectEqual(MeetOrSlice.slice, par.meet_or_slice);
    try testing.expectEqual(MeetOrSlice.meet, parsePreserveAspectRatio("none").?.meet_or_slice);
    try testing.expect(parsePreserveAspectRatio("xmidymid") == null);
    try testing.expect(parsePreserveAspectRatio("xMidYMidslice") == null);
    try testing.expect(parsePreserveAspectRatio("unknown") == null);
}

test "formatNumber: the shortest text that reads back as the float" {
    var buffer: [number_buffer_size]u8 = undefined;
    try testing.expectEqualStrings("0", formatNumber(&buffer, -0.0));
    try testing.expectEqualStrings("0.1", formatNumber(&buffer, 0.1));
    try testing.expectEqualStrings("1.57", formatNumber(&buffer, 1.57));
    try testing.expectEqualStrings("-2", formatNumber(&buffer, -2));
    for ([_]f32{ 1.0 / 3.0, std.math.floatMax(f32), -std.math.floatMax(f32), 1e-7, 123456.789 }) |value| {
        try testing.expectEqual(@as(?f32, value), parseNumber(formatNumber(&buffer, value)));
    }
}

test "lengths: a number, a percentage or a CSS length unit, case-insensitive" {
    try testing.expectEqual(Length{ .value = 10, .unit = .px }, parseLength(" 10px ").?);
    try testing.expectEqual(Length{ .value = 5, .unit = .percentage }, parseLength("5%").?);
    try testing.expectEqual(Length{ .value = 4, .unit = .q }, parseLength("4Q").?);
    try testing.expectEqual(Length{ .value = 3, .unit = .number }, parseLength("3").?);
    try testing.expectEqual(@as(u16, 0), LengthUnit.rem.constant());
    for ([_][]const u8{ "10 px", "10pxx", "px", "", "10%%", "1number", "5percentage" }) |invalid| {
        try testing.expect(parseLength(invalid) == null);
    }
}

test "lists: comma-wsp separated, empty text the empty list, one bad item the whole list invalid" {
    const allocator = testing.allocator;
    const three = (try parseList(Length, allocator, "1 2px,3%", lengthAt)).?;
    defer allocator.free(three);
    try testing.expectEqual(@as(usize, 3), three.len);
    try testing.expectEqual(LengthUnit.percentage, three[2].unit);
    const empty = (try parseList(f32, allocator, "  ", numberAt)).?;
    defer allocator.free(empty);
    try testing.expectEqual(@as(usize, 0), empty.len);
    for ([_][]const u8{ "1 x", "1,", ",1", "1,,2" }) |invalid| {
        try testing.expect((try parseList(f32, allocator, invalid, numberAt)) == null);
    }
}
