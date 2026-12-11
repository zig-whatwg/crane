//! GH #220, the browser console's path: `.open` is the address bar
//! (Browser.navigateTraversable, user involvement "browser UI"), and it
//! navigates a tab away from a page that keeps the agent's thread busy with
//! tasks that each return within the bound Chrome keeps - the new page
//! loads after at most one queue of the old page's tasks
//! (tests/devtools/busynav1_busy_page_navigation_test.zig has Chrome's
//! numbers and the browser-side design; the pages are busynav1_site.zig's).
//! Before the fix the navigation's response and commit each waited behind
//! the page's queued tasks.
const std = @import("std");
const testing = std.testing;
const Browser = @import("browser").Browser;
const Console = @import("repl").Console;
const clock = @import("clock");
const Site = @import("busynav1_site.zig").Site;

/// /heavy.html's queue holds about 2 s of tasks: the new page loads within
/// one queue and a task.
const bound_ms: i64 = 3_000;

test "busy page: .open navigates away from a page whose every task runs 500 ms, and the new page loads within one queue" {
    const site = try Site.start(testing.allocator);
    defer site.stop();
    const heavy = try site.url(testing.allocator, "/heavy.html");
    defer testing.allocator.free(heavy);
    const other = try site.url(testing.allocator, "/other.html");
    defer testing.allocator.free(other);

    const browser = try Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    var output: std.Io.Writer.Allocating = .init(testing.allocator);
    defer output.deinit();
    var console = Console.init(testing.allocator, browser, &output.writer);
    defer console.deinit();
    console.load_timeout_ms = 30_000;

    const open_heavy = try std.fmt.allocPrint(testing.allocator, ".open {s}", .{heavy});
    defer testing.allocator.free(open_heavy);
    _ = try console.feedLine(open_heavy);
    // The page runs, as it does while the console waits for input.
    const Never = struct {
        fn met(_: *anyopaque) bool {
            return false;
        }
    };
    var nothing: u8 = 0;
    _ = try browser.spinEventLoopUntil(.{ .context = &nothing, .met = Never.met }, 1_500);

    output.clearRetainingCapacity();
    const open_other = try std.fmt.allocPrint(testing.allocator, ".open {s}", .{other});
    defer testing.allocator.free(open_other);
    const start = clock.monotonicMillis();
    _ = try console.feedLine(open_other);
    const took = clock.monotonicMillis() - start;
    const navigated = try std.fmt.allocPrint(testing.allocator, "Navigated to {s} (200)\n", .{other});
    defer testing.allocator.free(navigated);
    if (std.mem.indexOf(u8, output.written(), navigated) == null or took > bound_ms)
        std.debug.print(".open took {d} ms and printed:\n{s}\n", .{ took, output.written() });
    try testing.expect(std.mem.indexOf(u8, output.written(), navigated) != null);
    try testing.expect(took <= bound_ms);
}
