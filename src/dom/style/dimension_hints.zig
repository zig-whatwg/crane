//! HTML's attribute presentational hints that are algorithms rather than CSS
//! rules (HTML 15 "Rendering", specs/whatwg/html.md; GitHub #522, #238):
//! attributes that "map to the pixel length property", "map to the
//! dimension property" (or "ignoring zero") and "map to the aspect-ratio
//! property" (or "using dimension rules"). They enter the cascade as one
//! declaration block at the presentational hint origin, cached on the
//! element's style state the way font_hints.zig caches the font element's.
//!
//! - 15.3.2 The page: the body's margin-top/bottom from marginheight, else
//!   topmargin/bottommargin; margin-left/right from marginwidth, else
//!   leftmargin/rightmargin - the first that exists, as a pixel length. The
//!   8px default is html.css's `body { margin: 8px }`, as Chrome's, Firefox's
//!   and Safari's UA sheets put it (Blink's html.css and
//!   HTMLBodyElement::CollectStyleForPresentationAttribute; read for the
//!   rule). The container frame's marginheight/marginwidth are not read
//!   (APPROXIMATION: a frame's attribute styling another document).
//! - 15.3.8 Tables: table cellspacing (border-spacing), cellpadding (the
//!   padding of its td and th cells: #238), height, width (ignoring zero) and
//!   border (its border widths; 1px when present but unparsable); col width;
//!   thead, tbody, tfoot and tr height; td and th width and height (ignoring
//!   zero).
//! - 15.3.11 The hr element: size (one: a zero bottom border; more: a height
//!   two less) and width.
//! - 15.4.3 Embedded content: hspace and vspace (img, embed, object, input
//!   type=image, marquee) as margins; iframe frameborder (zero or an error:
//!   no borders); img, object and input type=image border (solid borders of
//!   that width); width and height of img, embed, iframe, object, video,
//!   input type=image and marquee; the aspect ratio from width and height of
//!   img, video and input type=image (dimension rules) and canvas (integers).
//!   An img's "dimension attribute source" is taken to be the img itself
//!   (APPROXIMATION: a picture's selected source with its own width and
//!   height is not read).

const std = @import("std");
const css = @import("css");
const ElementStyle = @import("element_style.zig").ElementStyle;
const Hint = @import("element_style.zig").Hint;
const reflection = @import("../reflection.zig");

const Allocator = std.mem.Allocator;
const DeclarationBlock = css.declarations.DeclarationBlock;

/// The attributes a hint reads, by name; index into `Attributes.values`.
pub const Name = enum(u8) {
    width,
    height,
    hspace,
    vspace,
    border,
    size,
    cellspacing,
    marginheight,
    marginwidth,
    topmargin,
    bottommargin,
    leftmargin,
    rightmargin,
    frameborder,
    type,
    /// Not the element's own: a td's or th's table's cellpadding.
    table_cellpadding,
};

const name_count = @typeInfo(Name).@"enum".field_names.len;

/// The HTML elements that take a hint here.
pub fn eligible(local: []const u8) bool {
    const tags = [_][]const u8{ "body", "table", "col", "thead", "tbody", "tfoot", "tr", "td", "th", "hr", "img", "embed", "object", "iframe", "video", "canvas", "input", "marquee" };
    for (tags) |tag| if (std.mem.eql(u8, tag, local)) return true;
    return false;
}

/// An element's hint attribute values, as the style engine's attribute scan
/// finds them (borrowed for the resolve).
pub const Attributes = struct {
    values: [name_count]?[]const u8 = @splat(null),

    /// Note the no-namespace attribute `name` = `value` if a hint reads it.
    pub fn take(self: *Attributes, name: []const u8, value: []const u8) void {
        inline for (@typeInfo(Name).@"enum".field_names, 0..) |field, i| {
            if (comptime std.mem.eql(u8, field, "table_cellpadding")) continue;
            if (std.mem.eql(u8, name, field)) {
                self.values[i] = value;
                return;
            }
        }
    }

    pub fn get(self: Attributes, name: Name) ?[]const u8 {
        return self.values[@backingInt(name)];
    }

    pub fn set(self: *Attributes, name: Name, value: ?[]const u8) void {
        self.values[@backingInt(name)] = value;
    }

    fn any(self: Attributes) bool {
        for (self.values) |v| if (v != null) return true;
        return false;
    }
};

/// One element's hint: the inputs it was built from (owned copies) and the
/// declarations. No DOM or realm back link.
pub const DimensionHint = struct {
    /// The slot's header (element_style.Hint).
    header: Hint = .{ .kind = .dimension },
    allocator: Allocator,
    local: []u8,
    inputs: [name_count]?[]u8,
    block: DeclarationBlock,

    pub fn destroy(self: *DimensionHint) void {
        self.block.deinit();
        for (self.inputs) |v| if (v) |s| self.allocator.free(s);
        self.allocator.free(self.local);
        self.allocator.destroy(self);
    }

    fn matches(self: *const DimensionHint, local: []const u8, attributes: Attributes) bool {
        if (!std.mem.eql(u8, self.local, local)) return false;
        for (self.inputs, attributes.values) |owned, given| {
            if (owned == null and given == null) continue;
            if (owned == null or given == null) return false;
            if (!std.mem.eql(u8, owned.?, given.?)) return false;
        }
        return true;
    }
};

/// The presentational hint block of HTML element `local` with `attributes`,
/// cached on `state` and rebuilt only when an input changes; null when no
/// attribute gives a hint (the cache is dropped then).
pub fn dimensionHint(state: *ElementStyle, local: []const u8, attributes: Attributes) Allocator.Error!?*const DeclarationBlock {
    if (!attributes.any()) {
        state.dropDimensionHint();
        return null;
    }
    if (state.dimensionHint()) |old| {
        if (old.matches(local, attributes)) return &old.block;
    }
    const allocator = state.allocator;
    const hint = try allocator.create(DimensionHint);
    errdefer allocator.destroy(hint);
    hint.* = .{ .allocator = allocator, .local = &.{}, .inputs = @splat(null), .block = DeclarationBlock.init(allocator) };
    errdefer {
        hint.block.deinit();
        for (hint.inputs) |v| if (v) |s| allocator.free(s);
        allocator.free(hint.local);
    }
    hint.local = try allocator.dupe(u8, local);
    for (attributes.values, 0..) |value, i| {
        if (value) |v| hint.inputs[i] = try allocator.dupe(u8, v);
    }
    var builder: Builder = .{ .allocator = allocator, .block = &hint.block };
    try build(&builder, local, attributes);
    if (hint.block.entries.items.len == 0) {
        // Attributes present, none giving a hint (a value that does not
        // parse): nothing to cascade.
        hint.destroy();
        state.dropDimensionHint();
        return null;
    }
    state.setHint(&hint.header);
    return &hint.block;
}

const Builder = struct {
    allocator: Allocator,
    block: *DeclarationBlock,

    fn set(self: *Builder, property: []const u8, text: []const u8) Allocator.Error!void {
        _ = try self.block.setProperty(.{ .allocator = self.allocator }, property, text, "");
    }

    fn px(self: *Builder, property: []const u8, value: f64) Allocator.Error!void {
        var buffer: [48]u8 = undefined;
        const text = std.fmt.bufPrint(&buffer, "{d}px", .{value}) catch return;
        try self.set(property, text);
    }

    fn dimension(self: *Builder, property: []const u8, value: Dimension) Allocator.Error!void {
        var buffer: [48]u8 = undefined;
        const text = std.fmt.bufPrint(&buffer, "{d}{s}", .{ value.value, if (value.percentage) "%" else "px" }) catch return;
        try self.set(property, text);
    }

    /// "maps to the pixel length property": the rules for parsing
    /// non-negative integers, as a pixel length.
    fn pixelLength(self: *Builder, input: ?[]const u8, properties: []const []const u8) Allocator.Error!void {
        const value = reflection.parseNonNegativeInteger(input orelse return) orelse return;
        for (properties) |property| try self.px(property, @floatFromInt(value));
    }

    /// "maps to the dimension property": the rules for parsing dimension
    /// values, a pixel length or a percentage.
    fn dimensionProperty(self: *Builder, input: ?[]const u8, properties: []const []const u8) Allocator.Error!void {
        const value = parseDimension(input orelse return) orelse return;
        for (properties) |property| try self.dimension(property, value);
    }

    /// "maps to the dimension property (ignoring zero)".
    fn nonzeroDimensionProperty(self: *Builder, input: ?[]const u8, properties: []const []const u8) Allocator.Error!void {
        const value = parseNonzeroDimension(input orelse return) orelse return;
        for (properties) |property| try self.dimension(property, value);
    }

    /// "map to the aspect-ratio property (using dimension rules)": both
    /// parse, neither as a percentage - `auto w / h`.
    fn aspectRatioDimensions(self: *Builder, w_input: ?[]const u8, h_input: ?[]const u8) Allocator.Error!void {
        const w = parseDimension(w_input orelse return) orelse return;
        const h = parseDimension(h_input orelse return) orelse return;
        if (w.percentage or h.percentage) return;
        try self.aspectRatio(w.value, h.value);
    }

    /// "map to the aspect-ratio property": the rules for parsing
    /// non-negative integers for both.
    fn aspectRatioIntegers(self: *Builder, w_input: ?[]const u8, h_input: ?[]const u8) Allocator.Error!void {
        const w = reflection.parseNonNegativeInteger(w_input orelse return) orelse return;
        const h = reflection.parseNonNegativeInteger(h_input orelse return) orelse return;
        try self.aspectRatio(@floatFromInt(w), @floatFromInt(h));
    }

    fn aspectRatio(self: *Builder, w: f64, h: f64) Allocator.Error!void {
        var buffer: [80]u8 = undefined;
        const text = std.fmt.bufPrint(&buffer, "auto {d} / {d}", .{ w, h }) catch return;
        try self.set("aspect-ratio", text);
    }
};

const margins_horizontal = [_][]const u8{ "margin-left", "margin-right" };
const margins_vertical = [_][]const u8{ "margin-top", "margin-bottom" };
const border_widths = [_][]const u8{ "border-top-width", "border-right-width", "border-bottom-width", "border-left-width" };
const border_styles = [_][]const u8{ "border-top-style", "border-right-style", "border-bottom-style", "border-left-style" };
const paddings = [_][]const u8{ "padding-top", "padding-right", "padding-bottom", "padding-left" };

fn eql(a: []const u8, b: []const u8) bool {
    return std.mem.eql(u8, a, b);
}

/// Whether an input element's type attribute is in the Image Button state.
fn isImageButton(type_value: ?[]const u8) bool {
    const value = type_value orelse return false;
    return std.ascii.eqlIgnoreCase(std.mem.trim(u8, value, " \t\n\r\x0c"), "image");
}

fn build(b: *Builder, local: []const u8, a: Attributes) Allocator.Error!void {
    if (eql(local, "body")) {
        // 15.3.2: the first of the attributes that exists, for each side.
        try b.pixelLength(a.get(.marginheight) orelse a.get(.topmargin), &.{"margin-top"});
        try b.pixelLength(a.get(.marginheight) orelse a.get(.bottommargin), &.{"margin-bottom"});
        try b.pixelLength(a.get(.marginwidth) orelse a.get(.leftmargin), &.{"margin-left"});
        try b.pixelLength(a.get(.marginwidth) orelse a.get(.rightmargin), &.{"margin-right"});
    } else if (eql(local, "table")) {
        try b.pixelLength(a.get(.cellspacing), &.{"border-spacing"});
        try b.dimensionProperty(a.get(.height), &.{"height"});
        try b.nonzeroDimensionProperty(a.get(.width), &.{"width"});
        // 15.3.8: border maps to the pixel length properties of the border
        // widths, 1px when present but not a non-negative integer.
        if (a.get(.border)) |input| {
            const value: f64 = if (reflection.parseNonNegativeInteger(input)) |v| @floatFromInt(v) else 1;
            for (border_widths) |property| try b.px(property, value);
        }
    } else if (eql(local, "col")) {
        try b.dimensionProperty(a.get(.width), &.{"width"});
    } else if (eql(local, "thead") or eql(local, "tbody") or eql(local, "tfoot") or eql(local, "tr")) {
        try b.dimensionProperty(a.get(.height), &.{"height"});
    } else if (eql(local, "td") or eql(local, "th")) {
        try b.nonzeroDimensionProperty(a.get(.width), &.{"width"});
        try b.nonzeroDimensionProperty(a.get(.height), &.{"height"});
        try b.pixelLength(a.get(.table_cellpadding), &paddings);
    } else if (eql(local, "hr")) {
        // 15.3.11: size one is a zero bottom border; more, a height two less.
        if (a.get(.size)) |input| if (reflection.parseNonNegativeInteger(input)) |size| {
            if (size == 1) {
                try b.px("border-bottom-width", 0);
            } else if (size > 1) {
                try b.px("height", @floatFromInt(size - 2));
            }
        };
        try b.dimensionProperty(a.get(.width), &.{"width"});
    } else if (eql(local, "canvas")) {
        try b.aspectRatioIntegers(a.get(.width), a.get(.height));
    } else if (eql(local, "iframe")) {
        // 15.4.3: frameborder zero or an error (the rules for parsing
        // integers): no borders.
        if (a.get(.frameborder)) |input| {
            const zero = if (reflection.parseInteger(input)) |v| v == 0 else true;
            if (zero) for (border_widths) |property| try b.px(property, 0);
        }
        try b.dimensionProperty(a.get(.width), &.{"width"});
        try b.dimensionProperty(a.get(.height), &.{"height"});
    } else if (eql(local, "video")) {
        try b.dimensionProperty(a.get(.width), &.{"width"});
        try b.dimensionProperty(a.get(.height), &.{"height"});
        try b.aspectRatioDimensions(a.get(.width), a.get(.height));
    } else if (eql(local, "marquee")) {
        try b.dimensionProperty(a.get(.width), &.{"width"});
        try b.dimensionProperty(a.get(.height), &.{"height"});
        try b.dimensionProperty(a.get(.hspace), &margins_horizontal);
        try b.dimensionProperty(a.get(.vspace), &margins_vertical);
    } else if (eql(local, "img") or eql(local, "embed") or eql(local, "object") or (eql(local, "input") and isImageButton(a.get(.type)))) {
        try b.dimensionProperty(a.get(.hspace), &margins_horizontal);
        try b.dimensionProperty(a.get(.vspace), &margins_vertical);
        // img, object and input type=image: a border attribute greater
        // than zero, solid borders of that width.
        if (!eql(local, "embed")) if (a.get(.border)) |input| if (reflection.parseNonNegativeInteger(input)) |width| if (width > 0) {
            for (border_widths) |property| try b.px(property, @floatFromInt(width));
            for (border_styles) |property| try b.set(property, "solid");
        };
        try b.dimensionProperty(a.get(.width), &.{"width"});
        try b.dimensionProperty(a.get(.height), &.{"height"});
        if (eql(local, "img") or eql(local, "input")) try b.aspectRatioDimensions(a.get(.width), a.get(.height));
    }
}

pub const Dimension = struct { value: f64, percentage: bool };

/// HTML 2.3.4.4 "rules for parsing dimension values"; null is failure.
pub fn parseDimension(input: []const u8) ?Dimension {
    // Step 2.
    var position: usize = 0;
    // Step 3.
    while (position < input.len and isAsciiWhitespace(input[position])) position += 1;
    // Step 4.
    if (position >= input.len or !std.ascii.isDigit(input[position])) return null;
    // Step 5.
    var value: f64 = 0;
    while (position < input.len and std.ascii.isDigit(input[position])) : (position += 1) {
        value = value * 10 + @as(f64, @floatFromInt(input[position] - '0'));
    }
    // Step 6.
    if (position >= input.len) return .{ .value = value, .percentage = false };
    // Step 7.
    if (input[position] == '.') {
        position += 1;
        if (position >= input.len or !std.ascii.isDigit(input[position])) return current(value, input, position);
        var divisor: f64 = 1;
        while (true) {
            divisor *= 10;
            value += @as(f64, @floatFromInt(input[position] - '0')) / divisor;
            position += 1;
            if (position >= input.len) return .{ .value = value, .percentage = false };
            if (!std.ascii.isDigit(input[position])) break;
        }
    }
    // Step 8.
    return current(value, input, position);
}

/// "The current dimension value".
fn current(value: f64, input: []const u8, position: usize) Dimension {
    if (position >= input.len) return .{ .value = value, .percentage = false };
    return .{ .value = value, .percentage = input[position] == '%' };
}

/// HTML 2.3.4.5 "rules for parsing nonzero dimension values".
pub fn parseNonzeroDimension(input: []const u8) ?Dimension {
    const value = parseDimension(input) orelse return null;
    if (value.value == 0) return null;
    return value;
}

fn isAsciiWhitespace(c: u8) bool {
    return c == ' ' or c == '\t' or c == '\n' or c == 0x0c or c == '\r';
}

const testing = std.testing;

test "rules for parsing dimension values: lengths, fractions, percentages, failure" {
    try testing.expectEqual(Dimension{ .value = 100, .percentage = false }, parseDimension("100").?);
    try testing.expectEqual(Dimension{ .value = 100, .percentage = false }, parseDimension("  100px").?);
    try testing.expectEqual(Dimension{ .value = 50, .percentage = true }, parseDimension("50%").?);
    try testing.expectEqual(Dimension{ .value = 12.5, .percentage = true }, parseDimension("12.5%").?);
    try testing.expectEqual(Dimension{ .value = 7, .percentage = false }, parseDimension("7.").?);
    try testing.expectEqual(Dimension{ .value = 7, .percentage = true }, parseDimension("7.%").?);
    try testing.expectEqual(Dimension{ .value = 0, .percentage = false }, parseDimension("0").?);
    try testing.expectEqual(@as(?Dimension, null), parseDimension(""));
    try testing.expectEqual(@as(?Dimension, null), parseDimension("-5"));
    try testing.expectEqual(@as(?Dimension, null), parseDimension(".5"));
    try testing.expectEqual(@as(?Dimension, null), parseNonzeroDimension("0"));
    try testing.expectEqual(@as(?Dimension, null), parseNonzeroDimension("0.0%"));
}

test "attributes a hint reads are taken by name; others are not" {
    var a: Attributes = .{};
    a.take("width", "10");
    a.take("class", "x");
    a.take("table_cellpadding", "4");
    try testing.expectEqualStrings("10", a.get(.width).?);
    try testing.expect(a.get(.table_cellpadding) == null);
    try testing.expect(eligible("td") and eligible("img") and !eligible("div"));
}
