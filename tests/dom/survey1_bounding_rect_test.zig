//! CSSOM View's bounding rect of a list of client rects (dom.client_rects):
//! Range.getBoundingClientRect steps 2-4 and Element.getBoundingClientRect
//! steps 2-4 derive one DOMRect from the getClientRects() list. Each case
//! pins one branch: the empty list, a list whose every rect has a zero width
//! or height, and the union of the rects with a non-zero width and height.
const std = @import("std");
const testing = std.testing;
const dom = @import("dom");

const Rect = dom.client_rects.Rect;

fn expectRect(expected: Rect, actual: Rect) !void {
    try testing.expectEqual(expected.x, actual.x);
    try testing.expectEqual(expected.y, actual.y);
    try testing.expectEqual(expected.width, actual.width);
    try testing.expectEqual(expected.height, actual.height);
}

test "an empty list gives a DOMRect whose x, y, width and height are zero" {
    try expectRect(.{ .x = 0, .y = 0, .width = 0, .height = 0 }, dom.client_rects.boundingRect(&.{}));
}

test "a list whose every rect has a zero width or height gives its first rect" {
    const list = [_]Rect{
        .{ .x = 5, .y = 7, .width = 0, .height = 12 },
        .{ .x = 50, .y = 70, .width = 30, .height = 0 },
        .{ .x = 1, .y = 2, .width = 0, .height = 0 },
    };
    try expectRect(list[0], dom.client_rects.boundingRect(&list));
}

test "a single rect with an area is its own bounding rect" {
    const list = [_]Rect{.{ .x = -3, .y = 4.5, .width = 10, .height = 2.25 }};
    try expectRect(list[0], dom.client_rects.boundingRect(&list));
}

test "the union covers every rect with a non-zero width and height and skips the others" {
    const list = [_]Rect{
        // Zero height: left out, though it lies far outside the others.
        .{ .x = -100, .y = -100, .width = 500, .height = 0 },
        .{ .x = 10, .y = 20, .width = 30, .height = 40 },
        // Zero width: left out.
        .{ .x = 900, .y = 900, .width = 0, .height = 5 },
        .{ .x = 25, .y = 5, .width = 100, .height = 10 },
    };
    // x from 10 to 125, y from 5 to 60.
    try expectRect(.{ .x = 10, .y = 5, .width = 115, .height = 55 }, dom.client_rects.boundingRect(&list));
}

test "a rect with a negative width or height is measured from its far edge" {
    // DOMRect's left is min(x, x + width) and its top min(y, y + height)
    // (Geometry Interfaces 1, DOMRectReadOnly): a renderer may report a
    // fragment that way, and the union spans its real extent.
    const list = [_]Rect{
        .{ .x = 50, .y = 50, .width = -20, .height = -10 },
        .{ .x = 60, .y = 45, .width = 5, .height = 5 },
    };
    // Extents: x 30..50 and 60..65, y 40..50 and 45..50.
    try expectRect(.{ .x = 30, .y = 40, .width = 35, .height = 10 }, dom.client_rects.boundingRect(&list));
}
