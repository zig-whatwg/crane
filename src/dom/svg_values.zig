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
const invariant = @import("invariant");
const geometry = @import("css").geometry;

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
// Points (SVG 2 shapes.html 10.6/10.7 'points'; lane svgtyped1, batch C)
// ============================================================================

pub const Point = struct {
    x: f32 = 0,
    y: f32 = 0,
};

/// A 'points' attribute: numbers separated by comma-wsp, taken in pairs.
/// An odd count keeps the complete pairs and drops the last number (shapes
/// 10.6: "If an odd number of coordinates is provided, then the element is
/// in error, with the same user agent behavior as occurs with an
/// incorrectly specified 'path' element" - which renders up to the error;
/// Blink SVGPointList::Parse emits a point per complete pair, Gecko
/// SVGPointList::SetValueFromString "drop[s] the last odd co-ordinate and
/// use[s] the rest"). Any other error - a token that is no number, a
/// leading or trailing comma - makes the value invalid: null, the empty
/// list (Blink SVGPointList::SetValueAsString clears on an error, Gecko
/// keeps the previous list only for the rendering; WPT
/// svg/types/scripted/SVGPointList-error-handling.html, all three
/// browsers). Empty or whitespace-only text is the empty list.
pub fn parsePoints(allocator: std.mem.Allocator, text: []const u8) std.mem.Allocator.Error!?[]Point {
    var out: std.ArrayList(Point) = .empty;
    errdefer out.deinit(allocator);
    var s = Scanner.init(text);
    s.skipWhitespace();
    var pending: ?f32 = null;
    while (!s.atEnd()) {
        const value = toFloat(s.number() orelse {
            out.deinit(allocator);
            return null;
        }) orelse {
            out.deinit(allocator);
            return null;
        };
        if (pending) |x| {
            try out.append(allocator, .{ .x = x, .y = value });
            pending = null;
        } else pending = value;
        s.skipWhitespace();
        if (s.peek() == ',') {
            s.pos += 1;
            s.skipWhitespace();
            // A trailing comma: coordinate-pairs ends with a coordinate
            // (SVG 1.1 list-of-points; Gecko's "trailing comma" error).
            if (s.atEnd()) {
                out.deinit(allocator);
                return null;
            }
        }
    }
    return try out.toOwnedSlice(allocator);
}

// ============================================================================
// Transform lists (CSS Transforms 1 6.2 "Syntax of the SVG transform
// attribute"; SVG 2 coords.html 8.15.1; lane svgtyped1, batch C)
// ============================================================================

/// SVGTransform's type constants (coords.html 8.15.1).
pub const TransformType = enum(u16) {
    unknown = 0,
    matrix = 1,
    translate = 2,
    scale = 3,
    rotate = 4,
    skew_x = 5,
    skew_y = 6,
};

/// An SVGTransform's value (coords.html 8.15.1): which function it is, the
/// angle of a rotate, skewX or skewY, and the 2D matrix it stands for,
/// [a b c d e f] in double precision as Blink's AffineTransform and
/// WebKit's SVGMatrix keep it. A translate's and a scale's arguments and a
/// rotate's center are read back from the matrix, as the three browsers
/// serialize them (Blink SVGTransform::ValueAsString, WebKit
/// SVGTransformValue::valueAsString: DecomposeRotationCenter).
pub const Transform = struct {
    type: TransformType = .matrix,
    matrix: Matrix = Matrix.identity,
    angle: f32 = 0,

    fn affine(a: f64, b: f64, c: f64, d: f64, e: f64, f: f64) Matrix {
        return Matrix.create2d(.{ a, b, c, d, e, f });
    }

    /// matrix(a b c d e f) - and what an SVGMatrix write or setMatrix makes:
    /// type matrix, angle 0 (8.15.1 setMatrix step 3).
    pub fn fromMatrix(matrix: Matrix) Transform {
        return .{ .type = .matrix, .matrix = matrix };
    }

    pub fn translate(tx: f32, ty: f32) Transform {
        return .{ .type = .translate, .matrix = affine(1, 0, 0, 1, tx, ty) };
    }

    pub fn scale(sx: f32, sy: f32) Transform {
        return .{ .type = .scale, .matrix = affine(sx, 0, 0, sy, 0, 0) };
    }

    /// rotate(angle cx cy): CSS Transforms 1 6.3, "an initial translation by
    /// cx, cy, a rotation ... followed by a translation by -cx, -cy". The
    /// rotation is [cos sin -sin cos 0 0] of the angle in radians, as
    /// Blink's AffineTransform::RotateRadians builds it.
    pub fn rotate(angle: f32, cx: f32, cy: f32) Transform {
        const radians = std.math.degreesToRadians(@as(f64, angle));
        const cos = @cos(radians);
        const sin = @sin(radians);
        const around = affine(1, 0, 0, 1, cx, cy)
            .multiplySelf(affine(cos, sin, -sin, cos, 0, 0))
            .multiplySelf(affine(1, 0, 0, 1, -@as(f64, cx), -@as(f64, cy)));
        return .{ .type = .rotate, .matrix = around, .angle = angle };
    }

    pub fn skewX(angle: f32) Transform {
        const t = @tan(std.math.degreesToRadians(@as(f64, angle)));
        return .{ .type = .skew_x, .matrix = affine(1, 0, t, 1, 0, 0), .angle = angle };
    }

    pub fn skewY(angle: f32) Transform {
        const t = @tan(std.math.degreesToRadians(@as(f64, angle)));
        return .{ .type = .skew_y, .matrix = affine(1, t, 0, 1, 0, 0), .angle = angle };
    }

    /// The matrix's [a b c d e f].
    pub fn components(self: Transform) [6]f64 {
        const m = self.matrix.m;
        return .{ m[geometry.index(1, 1)], m[geometry.index(1, 2)], m[geometry.index(2, 1)], m[geometry.index(2, 2)], m[geometry.index(4, 1)], m[geometry.index(4, 2)] };
    }

    /// A rotate's center, solved from its matrix (cx = (e (1 - cos a) - f
    /// sin a) / (1 - cos a) / 2, cy = (e sin a / (1 - cos a) + f) / 2; the
    /// origin when cos a is 1), as Blink's DecomposeRotationCenter and
    /// WebKit's appendRotate both read it back.
    pub fn rotationCenter(self: Transform) [2]f32 {
        const radians = std.math.degreesToRadians(@as(f64, self.angle));
        const cos = @cos(radians);
        const sin = @sin(radians);
        if (cos == 1) return .{ 0, 0 };
        const c = self.components();
        const e = c[4];
        const f = c[5];
        return .{
            clampToFloat((e * (1 - cos) - f * sin) / (1 - cos) / 2),
            clampToFloat((e * sin / (1 - cos) + f) / 2),
        };
    }
};

const Matrix = geometry.Matrix;

/// A transform function's name (case-sensitive, CSS Transforms 1 6.2's
/// literals) and how many numbers it takes: the required count and the
/// count with its optional ones.
fn transformFunction(name: []const u8) ?struct { TransformType, usize, usize } {
    const table = [_]struct { []const u8, TransformType, usize, usize }{
        .{ "matrix", .matrix, 6, 6 },
        .{ "translate", .translate, 1, 2 },
        .{ "scale", .scale, 1, 2 },
        .{ "rotate", .rotate, 1, 3 },
        .{ "skewX", .skew_x, 1, 1 },
        .{ "skewY", .skew_y, 1, 1 },
    };
    for (table) |entry| {
        if (std.mem.eql(u8, name, entry[0])) return .{ entry[1], entry[2], entry[3] };
    }
    return null;
}

/// One transform function at the cursor (CSS Transforms 1 6.2: name wsp*
/// "(" wsp* number (comma-wsp? number)* wsp* ")"), null on any error.
fn transformAt(s: *Scanner) ?Transform {
    const kind, const required, const most = transformFunction(s.letters()) orelse return null;
    s.skipWhitespace();
    if (s.peek() != '(') return null;
    s.pos += 1;
    s.skipWhitespace();
    var arguments: [6]f32 = undefined;
    var count: usize = 0;
    while (count < most) {
        arguments[count] = toFloat(s.number() orelse break) orelse return null;
        count += 1;
        if (count == most) break;
        // comma-wsp? between arguments; a comma must be followed by an
        // argument (Blink's ParseTransformArgumentsForType: a "trailing
        // delimiter" is an error).
        s.skipWhitespace();
        if (s.peek() == ',') {
            s.pos += 1;
            s.skipWhitespace();
            const at = s.pos;
            if (s.number() == null) return null;
            s.pos = at;
        }
    }
    if (count != required and count != most) return null;
    s.skipWhitespace();
    if (s.peek() != ')') return null;
    s.pos += 1;
    const a = arguments;
    return switch (kind) {
        .matrix => Transform.fromMatrix(Transform.affine(a[0], a[1], a[2], a[3], a[4], a[5])),
        // "If <ty> is not provided, ty has zero as a value."
        .translate => Transform.translate(a[0], if (count == 2) a[1] else 0),
        // "If <sy> is not provided, sy is equal to sx."
        .scale => Transform.scale(a[0], if (count == 2) a[1] else a[0]),
        .rotate => if (count == 3) Transform.rotate(a[0], a[1], a[2]) else Transform.rotate(a[0], 0, 0),
        .skew_x => Transform.skewX(a[0]),
        .skew_y => Transform.skewY(a[0]),
        .unknown => invariant.fail(@src(), "an unknown transform function fails to parse before this"),
    };
}

/// A transform, gradientTransform or patternTransform attribute (CSS
/// Transforms 1 6.2: transform-list = wsp* transforms? wsp*, the
/// functions separated by comma-wsp?). Only the six SVG functions parse:
/// translateX(), scale3d() and the rest of the CSS property's are "not
/// supported by the transform ... attributes". Any error makes the value
/// invalid: null, the empty list (Blink SVGTransformList::SetValueAsString
/// clears it; Gecko SVGTransformListParser::Parse fails whole). Empty or
/// whitespace-only text is the empty list.
pub fn parseTransformList(allocator: std.mem.Allocator, text: []const u8) std.mem.Allocator.Error!?[]Transform {
    var out: std.ArrayList(Transform) = .empty;
    errdefer out.deinit(allocator);
    var s = Scanner.init(text);
    s.skipWhitespace();
    while (!s.atEnd()) {
        const transform = transformAt(&s) orelse {
            out.deinit(allocator);
            return null;
        };
        try out.append(allocator, transform);
        s.skipWhitespace();
        if (s.peek() == ',') {
            s.pos += 1;
            s.skipWhitespace();
            // "transforms: transform comma-wsp? transforms": a comma is
            // followed by a function.
            if (s.atEnd()) {
                out.deinit(allocator);
                return null;
            }
        }
    }
    return try out.toOwnedSlice(allocator);
}

/// The transform a DOMMatrix2DInit stands for (coords.html 8.15.1
/// setMatrix steps 2-3: DOMMatrixReadOnly.fromMatrix(matrix), its
/// "validate and fixup (2D)" steps' TypeError rethrown; a 2D init always
/// makes a 2D matrix, so the value is a matrix(...)).
pub fn transformFromMatrixInit(init: anytype) error{TypeError}!Transform {
    var fixed = geometry.matrixInitFrom(init);
    try geometry.validateAndFixup2d(&fixed);
    return Transform.fromMatrix(Transform.affine(fixed.m11.?, fixed.m12.?, fixed.m21.?, fixed.m22.?, fixed.m41.?, fixed.m42.?));
}

/// The product of `transforms`' matrices, post-multiplied in order from the
/// identity (8.15.2 consolidate step 5).
pub fn consolidated(transforms: []const Transform) Transform {
    var matrix = Matrix.identity;
    for (transforms) |t| matrix = matrix.multiplySelf(t.matrix);
    return Transform.fromMatrix(matrix);
}

// ============================================================================
// String lists (SVG 2 struct.html 5.6.4 requiredExtensions, 5.6.5
// systemLanguage; types.html 4.5.7; lane svgtyped1, batch C)
// ============================================================================

/// How a string list attribute separates its items.
pub const StringSeparator = enum { space, comma };

/// HTML's ASCII whitespace (the tokens' trimming in both grammars).
const ascii_whitespace = " \t\n\x0c\r";

/// An SVGStringList's items from its attribute's text. Where the browsers
/// differ, each case follows its majority, which is Gecko's
/// SVGStringList::SetValue throughout:
/// - comma-separated (systemLanguage, "a set of comma-separated tokens"):
///   the text split at every comma, each token trimmed of whitespace - so
///   "" is one empty token and "a,,b" keeps the empty one (Blink
///   ParseCommaSeparated, WebKit splitAllowingEmptyEntries; WPT
///   svg/struct/systemLanguage-parsing.html passes in all three);
/// - space-separated (requiredExtensions): the whitespace-separated tokens,
///   except that "" is one empty token (Gecko, WebKit; Blink: none) and
///   whitespace alone is none (Gecko, Blink; WebKit: one empty token).
/// The items are slices of `text`.
pub fn parseStringList(allocator: std.mem.Allocator, text: []const u8, separator: StringSeparator) std.mem.Allocator.Error![][]const u8 {
    var out: std.ArrayList([]const u8) = .empty;
    errdefer out.deinit(allocator);
    if (text.len == 0) {
        try out.append(allocator, "");
        return out.toOwnedSlice(allocator);
    }
    switch (separator) {
        .comma => {
            var it = std.mem.splitScalar(u8, text, ',');
            while (it.next()) |token| try out.append(allocator, std.mem.trim(u8, token, ascii_whitespace));
        },
        .space => {
            var it = std.mem.tokenizeAny(u8, text, ascii_whitespace);
            while (it.next()) |token| try out.append(allocator, token);
        },
    }
    return out.toOwnedSlice(allocator);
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
    const text = std.fmt.bufPrint(&buffer, "{d}", .{value}) catch |err| invariant.unexpected(err, @src());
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

/// `value` to six significant digits, trailing zeros dropped - how all
/// three browsers write a transform's and a point's numbers (Blink
/// StringBuilder::AppendNumber(double, precision = 6), WebKit
/// FormattedNumber::fixedPrecision, Gecko "%g") - in ECMAScript
/// toPrecision(6)'s notation: plain decimal for exponents -6 to 5,
/// scientific outside them; both CSS <number> syntax. -0 is "0". The
/// transform's value is a double, so the shortest text that reads back
/// (formatNumber) would write rounding noise such as cos(30deg)'s
/// 0.8660254037844387 that the browsers do not.
pub fn formatPrecision6(buffer: *[number_buffer_size]u8, value: f64) []const u8 {
    if (value == 0 or !std.math.isFinite(value)) return "0";
    var scientific: [number_buffer_size]u8 = undefined;
    const text = std.fmt.float.render(&scientific, @abs(value), .{ .mode = .scientific, .precision = 5 }) catch return "0";
    // d.ddddde<exponent>: six digits, correctly rounded.
    const e_at = std.mem.indexOfScalar(u8, text, 'e') orelse return "0";
    const exponent = std.fmt.parseInt(i32, text[e_at + 1 ..], 10) catch return "0";
    var digits: [6]u8 = undefined;
    digits[0] = text[0];
    @memcpy(digits[1..6], text[2..7]);
    var count: usize = 6;
    while (count > 1 and digits[count - 1] == '0') count -= 1;
    var len: usize = 0;
    const put = struct {
        fn byte(buf: *[number_buffer_size]u8, at: *usize, c: u8) void {
            buf[at.*] = c;
            at.* += 1;
        }
    }.byte;
    if (value < 0) put(buffer, &len, '-');
    if (exponent < -6 or exponent >= 6) {
        put(buffer, &len, digits[0]);
        if (count > 1) {
            put(buffer, &len, '.');
            for (digits[1..count]) |d| put(buffer, &len, d);
        }
        const tail = std.fmt.bufPrint(buffer[len..], "e{s}{d}", .{ if (exponent < 0) "-" else "+", @abs(exponent) }) catch return "0";
        return buffer[0 .. len + tail.len];
    }
    if (exponent < 0) {
        put(buffer, &len, '0');
        put(buffer, &len, '.');
        const zeros: usize = @intCast(-exponent - 1);
        for (0..zeros) |_| put(buffer, &len, '0');
        for (digits[0..count]) |d| put(buffer, &len, d);
        return buffer[0..len];
    }
    const whole: usize = @intCast(exponent + 1);
    for (0..whole) |i| put(buffer, &len, if (i < count) digits[i] else '0');
    if (count > whole) {
        put(buffer, &len, '.');
        for (digits[whole..count]) |d| put(buffer, &len, d);
    }
    return buffer[0..len];
}

fn appendPrecision6(out: *std.ArrayList(u8), allocator: std.mem.Allocator, value: f64) std.mem.Allocator.Error!void {
    var buffer: [number_buffer_size]u8 = undefined;
    try out.appendSlice(allocator, formatPrecision6(&buffer, value));
}

/// A point's text in a 'points' attribute: "x y" (Blink SVGPoint::
/// ValueAsString and WebKit SVGPointList::valueAsString; Gecko writes
/// "x,y"), the items joined by spaces (appendList).
pub fn appendPoint(out: *std.ArrayList(u8), allocator: std.mem.Allocator, point: Point) std.mem.Allocator.Error!void {
    try appendPrecision6(out, allocator, point.x);
    try out.append(allocator, ' ');
    try appendPrecision6(out, allocator, point.y);
}

/// A transform function's text: its name, "(", its arguments separated by
/// single spaces, ")" - the arguments Blink's SVGTransform::ValueAsString
/// and WebKit's SVGTransformValue::valueAsString write (Gecko separates
/// them with ", " and shortens translate and scale): translate's e and f,
/// scale's a and d, rotate's angle and, when not the origin, its center,
/// skewX's and skewY's angle, matrix's six numbers.
pub fn appendTransform(out: *std.ArrayList(u8), allocator: std.mem.Allocator, transform: Transform) std.mem.Allocator.Error!void {
    const c = transform.components();
    var arguments: [6]f64 = undefined;
    var count: usize = 0;
    const name: []const u8 = switch (transform.type) {
        .unknown => return,
        .matrix => blk: {
            arguments = c;
            count = 6;
            break :blk "matrix";
        },
        .translate => blk: {
            arguments[0] = c[4];
            arguments[1] = c[5];
            count = 2;
            break :blk "translate";
        },
        .scale => blk: {
            arguments[0] = c[0];
            arguments[1] = c[3];
            count = 2;
            break :blk "scale";
        },
        .rotate => blk: {
            arguments[0] = transform.angle;
            count = 1;
            const center = transform.rotationCenter();
            if (center[0] != 0 or center[1] != 0) {
                arguments[1] = center[0];
                arguments[2] = center[1];
                count = 3;
            }
            break :blk "rotate";
        },
        .skew_x => blk: {
            arguments[0] = transform.angle;
            count = 1;
            break :blk "skewX";
        },
        .skew_y => blk: {
            arguments[0] = transform.angle;
            count = 1;
            break :blk "skewY";
        },
    };
    try out.appendSlice(allocator, name);
    try out.append(allocator, '(');
    for (arguments[0..count], 0..) |value, i| {
        if (i > 0) try out.append(allocator, ' ');
        try appendPrecision6(out, allocator, value);
    }
    try out.append(allocator, ')');
}

/// A string list's attribute text: its items joined by ", " when
/// comma-separated (Gecko SVGStringList::GetValue, WebKit
/// SVGStringList::valueAsString; Blink ","), by " " when space-separated.
pub fn appendStringList(out: *std.ArrayList(u8), allocator: std.mem.Allocator, items: []const []const u8, separator: StringSeparator) std.mem.Allocator.Error!void {
    for (items, 0..) |item, i| {
        if (i > 0) try out.appendSlice(allocator, if (separator == .comma) ", " else " ");
        try out.appendSlice(allocator, item);
    }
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

test "points: pairs separated by comma-wsp; an odd count drops its last number, any other error empties" {
    const allocator = testing.allocator;
    const odd = (try parsePoints(allocator, "10,10 70,10 40,50 20")).?;
    defer allocator.free(odd);
    try testing.expectEqual(@as(usize, 3), odd.len);
    try testing.expectEqual(Point{ .x = 40, .y = 50 }, odd[2]);
    const joined = (try parsePoints(allocator, " 1e1-2 ")).?;
    defer allocator.free(joined);
    try testing.expectEqual(Point{ .x = 10, .y = -2 }, joined[0]);
    const empty = (try parsePoints(allocator, " \n")).?;
    defer allocator.free(empty);
    try testing.expectEqual(@as(usize, 0), empty.len);
    for ([_][]const u8{ "bogus 1,1", ",1,1", "1,1 2,2 x", "1,1,", "1,,1", "1px 2" }) |invalid| {
        try testing.expect((try parsePoints(allocator, invalid)) == null);
    }
}

test "transform lists: CSS Transforms 1 6.2's six functions, one error empties the list" {
    const allocator = testing.allocator;
    const list = (try parseTransformList(allocator, " translate (10) , scale(2,3)rotate(90 1 2) skewX(45) matrix(1 2 3 4 5 6) ")).?;
    defer allocator.free(list);
    try testing.expectEqual(@as(usize, 5), list.len);
    try testing.expectEqual(TransformType.translate, list[0].type);
    try testing.expectEqual([6]f64{ 1, 0, 0, 1, 10, 0 }, list[0].components());
    try testing.expectEqual([6]f64{ 2, 0, 0, 3, 0, 0 }, list[1].components());
    try testing.expectEqual(@as(f32, 90), list[2].angle);
    const rotated = list[2].components();
    try testing.expectApproxEqAbs(@as(f64, 3), rotated[4], 1e-12);
    try testing.expectApproxEqAbs(@as(f64, 1), rotated[5], 1e-12);
    try testing.expectApproxEqAbs(@as(f64, 1), list[3].components()[2], 1e-12);
    try testing.expectEqual(TransformType.matrix, list[4].type);
    const empty = (try parseTransformList(allocator, "   ")).?;
    defer allocator.free(empty);
    try testing.expectEqual(@as(usize, 0), empty.len);
    for ([_][]const u8{ "translate(10,)", "translate(10) ,", "translateX(10)", "scale(1 2 3)", "rotate(1 2)", "matrix(1 2 3 4 5)", "none", "translate(10px)", "Translate(1)", "translate(1),,scale(2)", "translate()" }) |invalid| {
        try testing.expect((try parseTransformList(allocator, invalid)) == null);
    }
}

test "transform text: Blink's and WebKit's arguments, six significant digits" {
    const allocator = testing.allocator;
    var out: std.ArrayList(u8) = .empty;
    defer out.deinit(allocator);
    const list = [_]Transform{ .translate(5, 0), .scale(2, 2), .rotate(90, 1, 2), .rotate(30, 0, 0), .skewY(15), .rotate(30, 0, 0) };
    for (list[0..5], 0..) |t, i| {
        if (i > 0) try out.append(allocator, ' ');
        try appendTransform(&out, allocator, t);
    }
    try testing.expectEqualStrings("translate(5 0) scale(2 2) rotate(90 1 2) rotate(30) skewY(15)", out.items);
    out.clearRetainingCapacity();
    var m = list[5];
    m = Transform.fromMatrix(m.matrix);
    try appendTransform(&out, allocator, m);
    try testing.expectEqualStrings("matrix(0.866025 0.5 -0.5 0.866025 0 0)", out.items);
    const sum = consolidated(&.{ .translate(10, 20), .scale(2, 2) });
    try testing.expectEqual([6]f64{ 2, 0, 0, 2, 10, 20 }, sum.components());
}

test "formatPrecision6: toPrecision(6) with trailing zeros dropped" {
    var buffer: [number_buffer_size]u8 = undefined;
    const cases = [_]struct { f64, []const u8 }{
        .{ 0, "0" },                         .{ -0.0, "0" },                  .{ 1, "1" },             .{ -2.5, "-2.5" },
        .{ 0.8660254037844387, "0.866025" }, .{ 0.49999999999999994, "0.5" }, .{ 123456.7, "123457" }, .{ 1234567, "1.23457e+6" },
        .{ 0.000012345, "0.000012345" },     .{ 1.5e-7, "1.5e-7" },           .{ 100, "100" },         .{ 999999.5, "1e+6" },
    };
    for (cases) |case| try testing.expectEqualStrings(case[1], formatPrecision6(&buffer, case[0]));
}

test "string lists: comma-separated tokens trimmed, space-separated tokens, \"\" one empty token" {
    const allocator = testing.allocator;
    const Case = struct { []const u8, StringSeparator, []const []const u8 };
    const cases = [_]Case{
        .{ "en, fr ,,de", .comma, &.{ "en", "fr", "", "de" } },
        .{ "", .comma, &.{""} },
        .{ ",", .comma, &.{ "", "" } },
        .{ "  a  b ", .space, &.{ "a", "b" } },
        .{ "", .space, &.{""} },
        .{ "   ", .space, &.{} },
    };
    for (cases) |case| {
        const items = try parseStringList(allocator, case[0], case[1]);
        defer allocator.free(items);
        try testing.expectEqual(case[2].len, items.len);
        for (case[2], items) |want, got| try testing.expectEqualStrings(want, got);
    }
    var out: std.ArrayList(u8) = .empty;
    defer out.deinit(allocator);
    try appendStringList(&out, allocator, &.{ "en", "fr" }, .comma);
    try testing.expectEqualStrings("en, fr", out.items);
}
