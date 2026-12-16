//! A collection's JSONL file: one `run` line, then one `case` line per case
//! (schema crane-geo/1).
//!
//!   {"schema":"crane-geo/1","kind":"run","engine":"chrome","product":"HeadlessChrome/...",
//!    "binary":"<path>","sha256":"<hex>","host":"<name>","fonts":"<fc-match lines>",
//!    "corpus_sha256":"<hex>","viewport":[1280,720],"probes_from":"<file>|"}
//!   {"schema":"crane-geo/1","kind":"case","case":"<group>/<path>#<state>","group":"<g>",
//!    "status":"ok"|"<why it failed>","ms":<n>,"page":<Page>|null}
//!
//! `Page` is the page script's answer (page_script.zig): rects in CSS
//! pixels relative to the viewport, rounded to 0.01.

const std = @import("std");
const Allocator = std.mem.Allocator;

pub const schema = "crane-geo/1";

pub const Element = struct {
    /// The element's key (page_script.zig).
    k: []const u8,
    /// getBoundingClientRect: x, y, width, height.
    r: [4]f64,
    /// getClientRects().length: 0 is "no box".
    n: u32,
    /// Feature letters (`features`).
    f: []const u8,
};

pub const Click = struct {
    k: []const u8,
    /// The centre of the element's first client rect.
    p: [2]f64,
    /// elementFromPoint there: a key, "?" for an element the page record
    /// did not list, null for none.
    h: ?[]const u8 = null,
};

pub const Probe = struct {
    p: [2]f64,
    h: ?[]const u8 = null,
};

pub const Page = struct {
    viewport: [3]f64,
    elements: []const Element = &.{},
    clicks: []const Click = &.{},
    probes: []const Probe = &.{},
    truncated: bool = false,
};

pub const Run = struct {
    schema: []const u8,
    kind: []const u8,
    engine: []const u8,
    product: []const u8 = "",
    binary: []const u8 = "",
    sha256: []const u8 = "",
    host: []const u8 = "",
    fonts: []const u8 = "",
    corpus_sha256: []const u8 = "",
    viewport: [2]u32 = .{ 0, 0 },
    probes_from: []const u8 = "",
};

pub const Case = struct {
    schema: []const u8,
    kind: []const u8,
    case: []const u8,
    group: []const u8,
    status: []const u8,
    ms: u64 = 0,
    page: ?Page = null,

    pub fn ok(c: Case) bool {
        return std.mem.eql(u8, c.status, "ok") and c.page != null;
    }
};

/// A feature letter a reference element's computed style gave it, and the
/// name the report prints. The page script writes them; an element may
/// have several.
pub const Feature = struct { letter: u8, name: []const u8 };

pub const features = [_]Feature{
    .{ .letter = 'B', .name = "block-level (display block, flow-root, list-item)" },
    .{ .letter = 'I', .name = "inline (display inline)" },
    .{ .letter = 'A', .name = "atomic inline (inline-block/flex/grid/table)" },
    .{ .letter = 'T', .name = "has its own text" },
    .{ .letter = 'F', .name = "flex item" },
    .{ .letter = 'f', .name = "flex container" },
    .{ .letter = 'G', .name = "grid item" },
    .{ .letter = 'g', .name = "grid container" },
    .{ .letter = 't', .name = "table box" },
    .{ .letter = 'P', .name = "absolute or fixed" },
    .{ .letter = 'R', .name = "relative or sticky" },
    .{ .letter = 'L', .name = "float" },
    .{ .letter = 'X', .name = "transformed" },
    .{ .letter = 'O', .name = "overflow not visible" },
    .{ .letter = 'E', .name = "replaced or form control" },
    .{ .letter = 'W', .name = "vertical writing mode" },
};

pub const Collection = struct {
    run: Run,
    cases: []const Case,

    pub fn find(self: Collection, id: []const u8) ?*const Case {
        for (self.cases) |*c| if (std.mem.eql(u8, c.case, id)) return c;
        return null;
    }
};

pub const ParseError = error{ OutOfMemory, BadRecord, NoRunLine, WrongSchema };

/// A whole JSONL file, in `arena`. A truncated last line (a run stopped
/// mid-write) is skipped; any other line that is not a record fails.
pub fn parse(arena: Allocator, text: []const u8) ParseError!Collection {
    var run: ?Run = null;
    var list: std.ArrayList(Case) = .empty;
    var lines = std.mem.splitScalar(u8, text, '\n');
    while (lines.next()) |raw| {
        const line = std.mem.trim(u8, raw, " \r\t");
        if (line.len == 0) continue;
        const last = lines.peek() == null or std.mem.trim(u8, lines.rest(), " \r\t\n").len == 0;
        const kind = kindOf(arena, line) catch {
            if (last) break;
            return error.BadRecord;
        };
        if (std.mem.eql(u8, kind, "run")) {
            const r = std.json.parseFromSliceLeaky(Run, arena, line, .{ .ignore_unknown_fields = true }) catch return error.BadRecord;
            if (!std.mem.eql(u8, r.schema, schema)) return error.WrongSchema;
            run = r;
        } else if (std.mem.eql(u8, kind, "case")) {
            const c = std.json.parseFromSliceLeaky(Case, arena, line, .{ .ignore_unknown_fields = true }) catch {
                if (last) break;
                return error.BadRecord;
            };
            if (!std.mem.eql(u8, c.schema, schema)) return error.WrongSchema;
            try list.append(arena, c);
        } else return error.BadRecord;
    }
    return .{ .run = run orelse return error.NoRunLine, .cases = list.items };
}

fn kindOf(arena: Allocator, line: []const u8) ![]const u8 {
    const v = try std.json.parseFromSliceLeaky(std.json.Value, arena, line, .{});
    if (v != .object) return error.BadRecord;
    const k = v.object.get("kind") orelse return error.BadRecord;
    if (k != .string) return error.BadRecord;
    return k.string;
}

const testing = std.testing;

test "a collection: its run line, its cases, a failed case, and a truncated last line skipped" {
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const text =
        \\{"schema":"crane-geo/1","kind":"run","engine":"chrome","product":"HeadlessChrome/1","viewport":[1280,720]}
        \\{"schema":"crane-geo/1","kind":"case","case":"g/a.html#loaded","group":"g","status":"ok","ms":12,"page":{"viewport":[1280,720,1],"elements":[{"k":"html","r":[0,0,1280,100],"n":1,"f":"B"}],"clicks":[{"k":"html/body[0]/a[0]","p":[10,10],"h":"html/body[0]/a[0]"}],"probes":[{"p":[1,2],"h":null}],"truncated":false}}
        \\{"schema":"crane-geo/1","kind":"case","case":"g/b.html#loaded","group":"g","status":"timeout","ms":60000,"page":null}
        \\{"schema":"crane-geo/1","kind":"case","case":"g/c.ht
    ;
    const c = try parse(arena, text);
    try testing.expectEqualStrings("chrome", c.run.engine);
    try testing.expectEqual(@as(u32, 1280), c.run.viewport[0]);
    try testing.expectEqual(@as(usize, 2), c.cases.len);
    try testing.expect(c.cases[0].ok());
    try testing.expect(!c.cases[1].ok());
    const page = c.cases[0].page.?;
    try testing.expectEqualStrings("html", page.elements[0].k);
    try testing.expectEqual(@as(f64, 1280), page.elements[0].r[2]);
    try testing.expectEqualStrings("html/body[0]/a[0]", page.clicks[0].h.?);
    try testing.expectEqual(@as(?[]const u8, null), page.probes[0].h);
    try testing.expect(c.find("g/b.html#loaded") != null);
    try testing.expect(c.find("g/z.html#loaded") == null);
}

test "a collection without its run line, with another schema, or with a broken line inside is refused" {
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    try testing.expectError(error.NoRunLine, parse(arena, "{\"schema\":\"crane-geo/1\",\"kind\":\"case\",\"case\":\"a\",\"group\":\"g\",\"status\":\"ok\"}\n"));
    try testing.expectError(error.WrongSchema, parse(arena, "{\"schema\":\"crane-geo/0\",\"kind\":\"run\",\"engine\":\"x\"}\n"));
    try testing.expectError(error.BadRecord, parse(arena, "{\"schema\":\"crane-geo/1\",\"kind\":\"run\",\"engine\":\"x\"}\nnot json\n{\"schema\":\"crane-geo/1\",\"kind\":\"run\",\"engine\":\"x\"}\n"));
}
