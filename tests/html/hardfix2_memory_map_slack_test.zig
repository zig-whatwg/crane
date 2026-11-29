//! The memory map (`--memory-map`) reports free bytes inside active spans,
//! per partition and per class (lane hardfix2; audit report-B M5;
//! allocator-hardening design 5.1: "Batch A reports 'free bytes in active
//! spans' per class. If large classes show such runs, a discard pass for
//! classes of 4 KiB and over is a follow-up" - and 7 C.5, the stats where a
//! person reads them). The heap computed both figures (PartitionStats.
//! free_bytes_in_active_spans, Engine.classStats) and nothing printed them.

const std = @import("std");
const testing = std.testing;
const runtime = @import("runtime");
const browser_mod = @import("browser");
const heap = runtime.heap;

/// An Event's State: no node, 112 bytes - the objects partition.
const EventState = struct { words: [14]u64 = @splat(0) };

fn objectsSlackOf112(engine: *heap.Engine) usize {
    const Find = struct {
        free: usize = 0,
        fn visit(self: *@This(), cs: heap.ClassStats) void {
            if (!cs.general and cs.block_bytes == 112) self.free += cs.free_bytes_in_active_spans;
        }
    };
    var find: Find = .{};
    engine.classStats(.objects, &find, Find.visit);
    return find.free;
}

test "the memory map prints free bytes in active spans, per partition and per class" {
    var scope = runtime.BrowserScope.init(testing.allocator);
    defer scope.deinit();
    const engine = try scope.heapEngine();

    // Three blocks in a fresh span of the 112-byte class: the rest of the
    // span is slack.
    var states: [3]*EventState = undefined;
    for (&states) |*s| s.* = try scope.arena.create(EventState);
    defer for (states) |s| scope.arena.destroy(EventState, s);
    const slack = objectsSlackOf112(engine);
    try testing.expect(slack > 0);
    try testing.expect(engine.stats().objects.free_bytes_in_active_spans >= slack);

    var report = try browser_mod.memory_map.collect(&scope, testing.allocator);
    defer report.deinit(testing.allocator);
    var out: std.Io.Writer.Allocating = .init(testing.allocator);
    defer out.deinit();
    try browser_mod.memory_map.writeReport(&report, &out.writer);
    const text = out.written();

    // The partition table has the column.
    try testing.expect(std.mem.indexOf(u8, text, "free B act") != null);
    // The per-class table names the class and its slack.
    try testing.expect(std.mem.indexOf(u8, text, "Free bytes in active spans, by class") != null);
    var line_buf: [128]u8 = undefined;
    const row = try std.fmt.bufPrint(&line_buf, "objects state       {d:>8}", .{@as(usize, 112)});
    const at = std.mem.indexOf(u8, text, row) orelse {
        std.debug.print("no row \"{s}\" in:\n{s}\n", .{ row, text });
        return error.MissingClassRow;
    };
    const line_end = std.mem.indexOfScalarPos(u8, text, at, '\n') orelse text.len;
    var number_buf: [32]u8 = undefined;
    const slack_text = try std.fmt.bufPrint(&number_buf, " {d}", .{slack});
    try testing.expect(std.mem.endsWith(u8, text[at..line_end], slack_text));
}
