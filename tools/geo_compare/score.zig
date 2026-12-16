//! Scores a candidate collection against a reference one (record.zig).
//!
//! GEOMETRY, over every element the reference gives a box (a client rect):
//! the element is matched by key in the candidate's record of the same case,
//! and is within N px when each of its four edges - left, top, right,
//! bottom of getBoundingClientRect - is within N CSS px of the reference's.
//! An unmatched element, or one in a case the candidate could not read,
//! counts against every threshold. Thresholds: 1, 4 and 16 px. Also: the
//! share of those elements the candidate gives a box at all, and of the
//! reference's no-box elements (display: none, a <head>) the share it gives
//! none.
//!
//! HIT TESTS, over the reference's click points (each clickable element's
//! first client rect's centre, in the viewport): agreement is the
//! candidate's elementFromPoint at the reference's point naming the element
//! the reference's names (its probe at that point: `collect --probes`).
//! Self-hit is each engine's own click points hitting their element or one
//! of its descendants - what a click by an agent needs - for the reference,
//! and for the candidate over the clickables both engines list.
//!
//! Broken down by the reference's feature letters (record.zig `features`)
//! and by corpus group.

const std = @import("std");
const Allocator = std.mem.Allocator;
const record = @import("record.zig");

pub const thresholds = [_]f64{ 1, 4, 16 };

pub const Tally = struct {
    /// Reference elements with a box.
    boxed: u64 = 0,
    /// Of those, matched by key in a readable candidate case.
    matched: u64 = 0,
    /// Of those, given a box by the candidate.
    candidate_boxed: u64 = 0,
    /// Within each threshold (all four edges).
    within: [thresholds.len]u64 = .{ 0, 0, 0 },

    fn add(t: *Tally, o: Tally) void {
        t.boxed += o.boxed;
        t.matched += o.matched;
        t.candidate_boxed += o.candidate_boxed;
        for (&t.within, o.within) |*a, b| a.* += b;
    }
};

pub const Hits = struct {
    /// Reference click points.
    points: u64 = 0,
    /// The candidate's hit at the reference's point names the reference's element.
    agree: u64 = 0,
    /// Reference click points whose own element (or a descendant) is hit.
    reference_self: u64 = 0,
    /// Clickables both engines list with a click point.
    shared_clicks: u64 = 0,
    reference_self_shared: u64 = 0,
    candidate_self_shared: u64 = 0,
};

pub const Named = struct {
    name: []const u8,
    tally: Tally = .{},
};

pub const Score = struct {
    reference_cases: u64 = 0,
    reference_ok: u64 = 0,
    candidate_ok: u64 = 0,
    /// Reference-ok cases the candidate lacks or could not read.
    candidate_failed: u64 = 0,
    reference_failed: u64 = 0,
    truncated: u64 = 0,
    all: Tally = .{},
    no_box: u64 = 0,
    no_box_agree: u64 = 0,
    hits: Hits = .{},
    by_feature: []Named,
    by_group: []Named,
};

/// The largest of the four edge differences, in CSS px.
pub fn edgeError(a: [4]f64, b: [4]f64) f64 {
    const dl = @abs(a[0] - b[0]);
    const dt = @abs(a[1] - b[1]);
    const dr = @abs((a[0] + a[2]) - (b[0] + b[2]));
    const db = @abs((a[1] + a[3]) - (b[1] + b[3]));
    return @max(@max(dl, dt), @max(dr, db));
}

/// Whether `hit` is `key` or below it (a descendant's key starts with
/// `key` and a '/').
pub fn hitsOwn(key: []const u8, hit: ?[]const u8) bool {
    const h = hit orelse return false;
    if (std.mem.eql(u8, h, key)) return true;
    return h.len > key.len and std.mem.startsWith(u8, h, key) and h[key.len] == '/';
}

fn pointEq(a: [2]f64, b: [2]f64) bool {
    return @abs(a[0] - b[0]) < 0.005 and @abs(a[1] - b[1]) < 0.005;
}

fn optEq(a: ?[]const u8, b: ?[]const u8) bool {
    if (a == null or b == null) return a == null and b == null;
    return std.mem.eql(u8, a.?, b.?);
}

pub fn score(arena: Allocator, reference: record.Collection, candidate: record.Collection) !Score {
    var by_feature = try arena.alloc(Named, record.features.len);
    for (record.features, 0..) |f, i| by_feature[i] = .{ .name = f.name };
    var groups: std.ArrayList(Named) = .empty;
    var s: Score = .{ .by_feature = by_feature, .by_group = undefined };

    for (reference.cases) |*rc| {
        s.reference_cases += 1;
        if (!rc.ok()) {
            s.reference_failed += 1;
            continue;
        }
        s.reference_ok += 1;
        const rp = rc.page.?;
        if (rp.truncated) s.truncated += 1;
        const cc = candidate.find(rc.case);
        const cp: ?record.Page = if (cc) |c| (if (c.ok()) c.page.? else null) else null;
        if (cp != null) s.candidate_ok += 1 else s.candidate_failed += 1;

        var by_key: std.StringHashMapUnmanaged(*const record.Element) = .empty;
        if (cp) |p| for (p.elements) |*e| try by_key.put(arena, e.k, e);

        const group = for (groups.items) |*g| {
            if (std.mem.eql(u8, g.name, rc.group)) break g;
        } else blk: {
            try groups.append(arena, .{ .name = rc.group });
            break :blk &groups.items[groups.items.len - 1];
        };

        for (rp.elements) |re| {
            const candidate_element = by_key.get(re.k);
            if (re.n == 0) {
                s.no_box += 1;
                if (candidate_element) |ce| {
                    if (ce.n == 0) s.no_box_agree += 1;
                }
                continue;
            }
            var t: Tally = .{ .boxed = 1 };
            if (candidate_element) |ce| {
                t.matched = 1;
                if (ce.n > 0) t.candidate_boxed = 1;
                const err = edgeError(re.r, ce.r);
                for (thresholds, 0..) |limit, i| {
                    if (err <= limit) t.within[i] = 1;
                }
            }
            s.all.add(t);
            group.tally.add(t);
            for (record.features, 0..) |f, i| {
                if (std.mem.indexOfScalar(u8, re.f, f.letter) != null) by_feature[i].tally.add(t);
            }
        }

        // Hit tests.
        var candidate_clicks: std.StringHashMapUnmanaged(*const record.Click) = .empty;
        if (cp) |p| for (p.clicks) |*c| try candidate_clicks.put(arena, c.k, c);
        for (rp.clicks) |rclick| {
            s.hits.points += 1;
            const self_hit = hitsOwn(rclick.k, rclick.h);
            if (self_hit) s.hits.reference_self += 1;
            if (cp) |p| {
                for (p.probes) |probe| {
                    if (pointEq(probe.p, rclick.p)) {
                        if (optEq(probe.h, rclick.h)) s.hits.agree += 1;
                        break;
                    }
                }
            }
            if (candidate_clicks.get(rclick.k)) |cclick| {
                s.hits.shared_clicks += 1;
                if (self_hit) s.hits.reference_self_shared += 1;
                if (hitsOwn(cclick.k, cclick.h)) s.hits.candidate_self_shared += 1;
            }
        }
    }
    s.by_group = groups.items;
    return s;
}

fn pct(n: u64, d: u64) f64 {
    if (d == 0) return 0;
    return @as(f64, @floatFromInt(n)) * 100.0 / @as(f64, @floatFromInt(d));
}

fn tallyLine(w: *std.Io.Writer, name: []const u8, t: Tally) !void {
    try w.print("  {s:<52} n={d:>6}  1px {d:>5.1}%  4px {d:>5.1}%  16px {d:>5.1}%  box {d:>5.1}%  matched {d:>5.1}%\n", .{
        name,
        t.boxed,
        pct(t.within[0], t.boxed),
        pct(t.within[1], t.boxed),
        pct(t.within[2], t.boxed),
        pct(t.candidate_boxed, t.boxed),
        pct(t.matched, t.boxed),
    });
}

/// The report a person reads.
pub fn writeText(w: *std.Io.Writer, s: Score, reference: record.Run, candidate: record.Run) !void {
    try w.print("geo_compare score ({s})\n", .{record.schema});
    try w.print("reference: {s} {s} (sha256 {s}) on {s}\n", .{ reference.engine, reference.product, reference.sha256, reference.host });
    try w.print("candidate: {s} {s} (sha256 {s}) on {s}\n", .{ candidate.engine, candidate.product, candidate.sha256, candidate.host });
    try w.print("cases: {d} in the reference ({d} read, {d} failed); the candidate read {d} of those, failed or lacked {d}; {d} reference pages truncated at 5,000 elements\n\n", .{ s.reference_cases, s.reference_ok, s.reference_failed, s.candidate_ok, s.candidate_failed, s.truncated });
    try w.writeAll("GEOMETRY: reference elements with a box; within N px = all four edges of getBoundingClientRect within N CSS px\n");
    try tallyLine(w, "all", s.all);
    try w.print("  no-box elements (reference has none): {d}; the candidate has none either: {d:.1}%\n\n", .{ s.no_box, pct(s.no_box_agree, s.no_box) });
    try w.writeAll("by feature (the reference's computed style; an element may have several):\n");
    for (s.by_feature, record.features) |n, f| {
        var label_buf: [80]u8 = undefined;
        const label = try std.fmt.bufPrint(&label_buf, "{c} {s}", .{ f.letter, n.name });
        try tallyLine(w, label, n.tally);
    }
    try w.writeAll("\nby group:\n");
    for (s.by_group) |g| try tallyLine(w, g.name, g.tally);
    try w.writeAll("\nHIT TESTS: the reference's click points (a clickable's first client rect's centre, in the viewport)\n");
    try w.print("  points {d}; agreement (the candidate's elementFromPoint there names the reference's element): {d:.1}%\n", .{ s.hits.points, pct(s.hits.agree, s.hits.points) });
    try w.print("  self-hit (an engine's own click point hits its element or a descendant): reference {d:.1}% of {d}; over the {d} clickables both list: reference {d:.1}%, candidate {d:.1}%\n", .{
        pct(s.hits.reference_self, s.hits.points),
        s.hits.points,
        s.hits.shared_clicks,
        pct(s.hits.reference_self_shared, s.hits.shared_clicks),
        pct(s.hits.candidate_self_shared, s.hits.shared_clicks),
    });
}

fn writeTallyJson(w: *std.Io.Writer, t: Tally) !void {
    try w.print("{{\"boxed\":{d},\"matched\":{d},\"candidate_boxed\":{d},\"within_1px\":{d},\"within_4px\":{d},\"within_16px\":{d},\"pct_1px\":{d:.2},\"pct_4px\":{d:.2},\"pct_16px\":{d:.2}}}", .{
        t.boxed,                   t.matched,                 t.candidate_boxed,         t.within[0], t.within[1], t.within[2],
        pct(t.within[0], t.boxed), pct(t.within[1], t.boxed), pct(t.within[2], t.boxed),
    });
}

/// The same numbers as JSON, for acceptance checks.
pub fn writeJson(w: *std.Io.Writer, s: Score, reference: record.Run, candidate: record.Run) !void {
    try w.print("{{\"schema\":\"{s}-score\",\"reference\":{{\"engine\":{f},\"product\":{f},\"sha256\":{f}}},\"candidate\":{{\"engine\":{f},\"product\":{f},\"sha256\":{f}}},", .{
        record.schema,
        std.json.fmt(reference.engine, .{}),
        std.json.fmt(reference.product, .{}),
        std.json.fmt(reference.sha256, .{}),
        std.json.fmt(candidate.engine, .{}),
        std.json.fmt(candidate.product, .{}),
        std.json.fmt(candidate.sha256, .{}),
    });
    try w.print("\"cases\":{{\"reference\":{d},\"reference_ok\":{d},\"candidate_ok\":{d},\"candidate_failed\":{d},\"truncated\":{d}}},", .{ s.reference_cases, s.reference_ok, s.candidate_ok, s.candidate_failed, s.truncated });
    try w.writeAll("\"all\":");
    try writeTallyJson(w, s.all);
    try w.print(",\"no_box\":{{\"n\":{d},\"agree\":{d}}},", .{ s.no_box, s.no_box_agree });
    try w.print("\"hits\":{{\"points\":{d},\"agree\":{d},\"pct_agree\":{d:.2},\"reference_self\":{d},\"shared_clicks\":{d},\"reference_self_shared\":{d},\"candidate_self_shared\":{d}}},", .{
        s.hits.points, s.hits.agree, pct(s.hits.agree, s.hits.points), s.hits.reference_self, s.hits.shared_clicks, s.hits.reference_self_shared, s.hits.candidate_self_shared,
    });
    try w.writeAll("\"by_feature\":{");
    for (s.by_feature, record.features, 0..) |n, f, i| {
        if (i != 0) try w.writeByte(',');
        try w.print("\"{c}\":", .{f.letter});
        try writeTallyJson(w, n.tally);
    }
    try w.writeAll("},\"by_group\":{");
    for (s.by_group, 0..) |g, i| {
        if (i != 0) try w.writeByte(',');
        try w.print("{f}:", .{std.json.fmt(g.name, .{})});
        try writeTallyJson(w, g.tally);
    }
    try w.writeAll("}}\n");
}

const testing = std.testing;

test "edge error: the largest of the four edges' differences" {
    try testing.expectEqual(@as(f64, 0), edgeError(.{ 1, 2, 3, 4 }, .{ 1, 2, 3, 4 }));
    // Same left, 3 px wider: the right edge is 3 px off.
    try testing.expectEqual(@as(f64, 3), edgeError(.{ 10, 10, 100, 20 }, .{ 10, 10, 103, 20 }));
    // Moved 2 px down and 5 px shorter: the bottom edge is 3 px off, the top 2.
    try testing.expectEqual(@as(f64, 3), edgeError(.{ 0, 0, 50, 50 }, .{ 0, 2, 50, 45 }));
    // A zero box at the origin against a real one: the far edges.
    try testing.expectEqual(@as(f64, 708), edgeError(.{ 8, 8, 700, 18 }, .{ 0, 0, 0, 0 }));
}

test "a hit is the element's own when it names the element or a descendant, never a sibling sharing a prefix" {
    try testing.expect(hitsOwn("html/body[0]/a[0]", "html/body[0]/a[0]"));
    try testing.expect(hitsOwn("html/body[0]/a[0]", "html/body[0]/a[0]/span[0]"));
    try testing.expect(hitsOwn("html/body[0]/x-app[0]", "html/body[0]/x-app[0]/#s/button[0]"));
    try testing.expect(!hitsOwn("html/body[0]/a[1]", "html/body[0]/a[10]"));
    try testing.expect(!hitsOwn("html/body[0]/a[0]", "html/body[0]"));
    try testing.expect(!hitsOwn("html/body[0]/a[0]", null));
}

fn sampleCollections(arena: Allocator) !struct { record.Collection, record.Collection } {
    const reference = try record.parse(arena,
        \\{"schema":"crane-geo/1","kind":"run","engine":"chrome","product":"C"}
        \\{"schema":"crane-geo/1","kind":"case","case":"flex/a.html#loaded","group":"flex","status":"ok","page":{"viewport":[1280,720,1],"elements":[{"k":"html","r":[0,0,1280,100],"n":1,"f":"B"},{"k":"html/head[0]","r":[0,0,0,0],"n":0,"f":"N"},{"k":"html/body[0]","r":[8,8,1264,84],"n":1,"f":"Bf"},{"k":"html/body[0]/a[0]","r":[8,8,100,20],"n":1,"f":"IFT"},{"k":"html/body[0]/div[0]","r":[108,8,50,50],"n":1,"f":"BF"}],"clicks":[{"k":"html/body[0]/a[0]","p":[58,18],"h":"html/body[0]/a[0]"}],"probes":[]}}
        \\{"schema":"crane-geo/1","kind":"case","case":"grid/b.html#loaded","group":"grid","status":"ok","page":{"viewport":[1280,720,1],"elements":[{"k":"html","r":[0,0,1280,40],"n":1,"f":"B"}],"clicks":[],"probes":[]}}
    );
    const candidate = try record.parse(arena,
        \\{"schema":"crane-geo/1","kind":"run","engine":"crane","product":"K"}
        \\{"schema":"crane-geo/1","kind":"case","case":"flex/a.html#loaded","group":"flex","status":"ok","page":{"viewport":[1280,720,1],"elements":[{"k":"html","r":[0,0,1280,100.5],"n":1,"f":"B"},{"k":"html/head[0]","r":[0,0,0,0],"n":0,"f":"N"},{"k":"html/body[0]","r":[8,8,1264,90],"n":1,"f":"Bf"},{"k":"html/body[0]/a[0]","r":[8,8,110,20],"n":2,"f":"IFT"}],"clicks":[{"k":"html/body[0]/a[0]","p":[63,18],"h":"html/body[0]/a[0]/span[0]"}],"probes":[{"p":[58,18],"h":"html/body[0]/a[0]"}]}}
        \\{"schema":"crane-geo/1","kind":"case","case":"grid/b.html#loaded","group":"grid","status":"timeout","page":null}
    );
    return .{ reference, candidate };
}

test "score: thresholds per element, unmatched and unread cases count against them, no-box agreement, hits, groups and features" {
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const reference, const candidate = try sampleCollections(arena);
    const s = try score(arena, reference, candidate);
    try testing.expectEqual(@as(u64, 2), s.reference_ok);
    try testing.expectEqual(@as(u64, 1), s.candidate_ok);
    try testing.expectEqual(@as(u64, 1), s.candidate_failed);
    // Boxed reference elements: html, body, a, div (flex) + html (grid) = 5;
    // the div is missing in the candidate and the grid case did not read.
    try testing.expectEqual(@as(u64, 5), s.all.boxed);
    try testing.expectEqual(@as(u64, 3), s.all.matched);
    // html off 0.5 (all three), body off 6 (16 only), a off 10 (16 only).
    try testing.expectEqual([3]u64{ 1, 1, 3 }, s.all.within);
    try testing.expectEqual(@as(u64, 1), s.no_box);
    try testing.expectEqual(@as(u64, 1), s.no_box_agree);
    // Features: F (flex item) = a and div; T = a.
    const flex_item = for (record.features, 0..) |f, i| {
        if (f.letter == 'F') break s.by_feature[i].tally;
    } else unreachable;
    try testing.expectEqual(@as(u64, 2), flex_item.boxed);
    try testing.expectEqual([3]u64{ 0, 0, 1 }, flex_item.within);
    // Groups in the reference's order.
    try testing.expectEqual(@as(usize, 2), s.by_group.len);
    try testing.expectEqualStrings("flex", s.by_group[0].name);
    try testing.expectEqual(@as(u64, 4), s.by_group[0].tally.boxed);
    try testing.expectEqual(@as(u64, 1), s.by_group[1].tally.boxed);
    try testing.expectEqual(@as(u64, 0), s.by_group[1].tally.matched);
    // One click point: the candidate's probe there agrees; both self-hit.
    try testing.expectEqual(@as(u64, 1), s.hits.points);
    try testing.expectEqual(@as(u64, 1), s.hits.agree);
    try testing.expectEqual(@as(u64, 1), s.hits.shared_clicks);
    try testing.expectEqual(@as(u64, 1), s.hits.candidate_self_shared);
}

test "the zero layout scores nothing on boxed elements and agrees on every no-box one" {
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const reference, _ = try sampleCollections(arena);
    const zero = try record.parse(arena,
        \\{"schema":"crane-geo/1","kind":"run","engine":"crane","product":"K"}
        \\{"schema":"crane-geo/1","kind":"case","case":"flex/a.html#loaded","group":"flex","status":"ok","page":{"viewport":[1280,720,1],"elements":[{"k":"html","r":[0,0,0,0],"n":0,"f":"N"},{"k":"html/head[0]","r":[0,0,0,0],"n":0,"f":"N"},{"k":"html/body[0]","r":[0,0,0,0],"n":0,"f":"N"},{"k":"html/body[0]/a[0]","r":[0,0,0,0],"n":0,"f":"N"},{"k":"html/body[0]/div[0]","r":[0,0,0,0],"n":0,"f":"N"}],"clicks":[],"probes":[{"p":[58,18],"h":null}]}}
        \\{"schema":"crane-geo/1","kind":"case","case":"grid/b.html#loaded","group":"grid","status":"ok","page":{"viewport":[1280,720,1],"elements":[{"k":"html","r":[0,0,0,0],"n":0,"f":"N"}],"clicks":[],"probes":[]}}
    );
    const s = try score(arena, reference, zero);
    try testing.expectEqual(@as(u64, 5), s.all.matched);
    try testing.expectEqual(@as(u64, 0), s.all.candidate_boxed);
    try testing.expectEqual([3]u64{ 0, 0, 0 }, s.all.within);
    try testing.expectEqual(@as(u64, 1), s.no_box_agree);
    try testing.expectEqual(@as(u64, 0), s.hits.agree);
    try testing.expectEqual(@as(u64, 0), s.hits.shared_clicks);

    var text: std.Io.Writer.Allocating = .init(arena);
    try writeText(&text.writer, s, reference.run, zero.run);
    try testing.expect(std.mem.indexOf(u8, text.written(), "  all ") != null);
    var json: std.Io.Writer.Allocating = .init(arena);
    try writeJson(&json.writer, s, reference.run, zero.run);
    const parsed = try std.json.parseFromSliceLeaky(std.json.Value, arena, json.written(), .{});
    try testing.expectEqual(@as(i64, 5), parsed.object.get("all").?.object.get("boxed").?.integer);
    try testing.expectEqual(@as(i64, 0), parsed.object.get("hits").?.object.get("agree").?.integer);
    try testing.expect(parsed.object.get("by_group").?.object.get("grid") != null);
}
