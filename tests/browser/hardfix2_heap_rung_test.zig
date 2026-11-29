//! A Browser says which rung of the heap's reservation ladder it got
//! (lane hardfix2; audit report-B H1). The bug-finding gate fails a run whose
//! Browsers fell off the full rung - their general memory then stayed on the
//! host's allocator, and the run did not exercise the hardened pools
//! (allocator-hardening design 10.2) - and it reads the rung from each
//! journal record, which the WPT runner stamps from the Browser that ran
//! the file (tests/wpt_runner/main.zig `heapRungOf`). This is that reading,
//! from a real Browser, in both runners' configurations.

const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const runtime = @import("runtime");
const Browser = browser_mod.Browser;
const Rung = runtime.BrowserScope.Heap.Rung;

test "a Browser reports its heap's rung - the full one on a 64-bit host - in the production and the bug-finding configuration" {
    inline for (.{ false, true }) |poison| {
        const browser = try Browser.init(testing.allocator, .{ .snapshot_path = "", .poison_freed_state = poison });
        defer browser.deinit();
        const rung = browser.heapRung() orelse return error.NoHeap;
        // What the scope reserved, as the runner reads it.
        try testing.expectEqual(browser.scope.heap.?.rung, rung);
        // The pool hosts are 64-bit with the address space to spare: anything
        // else here is the gate's failure, not this test's to excuse.
        if (runtime.BrowserScope.Heap.profile == .full) {
            try testing.expectEqual(Rung.full, rung);
            // On the full rung the Browser's general memory is its heap's.
            try testing.expect(browser.scope.heap.?.general_pools);
        }
    }
}
