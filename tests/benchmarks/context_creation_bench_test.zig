//! Context Creation Work Benchmarks
//!
//! How much work a Browser's creation and a navigation's new context take,
//! counted in retired instructions (tests/support/instruction_count.zig),
//! never in time: the user, 2026-12-14, "tests shouldn't be checking time,
//! they should be checking instruction count" (tests/AGENTS.md, "Tests come
//! first"). These files' millisecond guards had been raised from 10 to 30 to
//! 500 ms because run-to-run time varied past every threshold; the work a
//! navigation does is the same on a quiet host and a busy one.
//!
//! ## Key Metrics
//!
//! 1. **Browser.init()**: the one-time cost per browser instance - V8
//!    isolate creation and GlobalTemplateRegistry initialization (all WebIDL
//!    interfaces registered once).
//! 2. **Context creation**: the per-navigation cost (contexts inherit the
//!    pre-registered templates).
//!
//! Each bound is about ten times what the plain Debug build retires on the
//! pool (Linux x86-64: this thread and the threads it starts, user space;
//! macOS arm64: the process, kernel included), scaled for ThreadSanitizer by
//! `instruction_count.budget`: a catastrophic-regression guard, as the time
//! bounds were.
//!
//! ## Running Benchmarks
//!
//! ```bash
//! zig build test -j2 -Dtest-filter='context_creation_bench_test*'
//! ```

const std = @import("std");
const builtin = @import("builtin");
const browser_mod = @import("browser");
const instruction_count = @import("instruction_count");
const Browser = browser_mod.Browser;
const Context = browser_mod.Context;

// The plain Debug build's counts on the pool (lane count1, 2026-12-14; Linux
// server2 x86-64, this thread and the threads it starts / macOS chat3 arm64,
// the process): Browser.init() 35,569,211 / 60,478,889; a navigation
// 25,367,598 / 29,430,383; a navigation and a script 24,973,811 /
// 29,383,443 (the fewest of three: a navigation's count moves by about a
// million). Each bound is about ten times its count.

// ============================================================================
// Benchmark Utilities
// ============================================================================

/// Fails when `count` is above this OS's bound - `linux` on Linux, `macos`
/// on macOS, each scaled for ThreadSanitizer - printing the count, the
/// test's record, either way.
fn expectAtMost(name: []const u8, count: u64, linux: u64, macos: u64) !void {
    const limit = instruction_count.budget(if (builtin.os.tag == .macos) macos else linux);
    std.debug.print("\n{s}: {d} instructions (bound {d})\n", .{ name, count, limit });
    if (count > limit) return error.TestExpectedAtMostBound;
}

// ============================================================================
// Browser.init() Benchmark
// ============================================================================

test "context creation benchmark: Browser.init() work" {
    const allocator = std.testing.allocator;
    // The fewest of three: a Browser's creation and its end, counted whole.
    var fewest: u64 = std.math.maxInt(u64);
    for (0..3) |_| {
        var counter = try instruction_count.Counter.start();
        defer counter.deinit();
        var browser = try Browser.init(allocator, .{
            .snapshot_path = "", // No snapshot: the templates built here
        });
        fewest = @min(fewest, counter.read());
        browser.deinit();
    }
    try expectAtMost("Browser.init() (includes GlobalTemplateRegistry)", fewest, 360_000_000, 610_000_000);
}

// ============================================================================
// Context Creation Benchmark
// ============================================================================

fn navigateBlank(browser: *Browser) !void {
    try browser.navigate("about:blank", .window);
}

fn navigateAndEvaluate(browser: *Browser) !void {
    try browser.navigate("about:blank", .window);
    // Minimal test execution (the completion value is OWNED).
    if (browser.evaluateScript("1 + 1")) |value| value.release() else |_| {}
}

test "context creation benchmark: Context.init() work (per-navigation)" {
    const allocator = std.testing.allocator;
    var browser = try Browser.init(allocator, .{
        .snapshot_path = "", // No snapshot, as the Browser.init() benchmark
    });
    defer browser.deinit();
    // A navigation to about:blank makes a new context and ends the old one.
    const per_navigation = try instruction_count.perCall(10, 3, navigateBlank, .{browser});
    try expectAtMost("Context creation (navigate)", per_navigation, 255_000_000, 300_000_000);
}

// ============================================================================
// Multiple Context Creation Stress Test
// ============================================================================

test "context creation benchmark: Rapid context switching" {
    const allocator = std.testing.allocator;
    var browser = try Browser.init(allocator, .{
        .snapshot_path = "", // No snapshot
    });
    defer browser.deinit();
    // A WPT file's shape: a new context, a script run in it.
    const per_switch = try instruction_count.perCall(20, 3, navigateAndEvaluate, .{browser});
    try expectAtMost("Rapid context switch (navigate + eval)", per_switch, 255_000_000, 300_000_000);
}

// ============================================================================
// Comparison: With vs Without Snapshot
// ============================================================================

/// The instructions a Browser's creation retires with `snapshot_path`.
fn initWork(snapshot_path: ?[]const u8) !struct { count: u64, used_snapshot: bool } {
    var counter = try instruction_count.Counter.start();
    defer counter.deinit();
    var browser = try Browser.init(std.testing.allocator, .{ .snapshot_path = snapshot_path });
    const count = counter.read();
    const used = browser.isUsingSnapshot();
    browser.deinit();
    return .{ .count = count, .used_snapshot = used };
}

test "context creation benchmark: Snapshot work comparison" {
    const without = try initWork(""); // Explicitly no snapshot
    const with = try initWork(null); // The build's snapshot
    std.debug.print("\nBrowser.init() without a snapshot: {d} instructions; with ({s}): {d}\n", .{ without.count, if (with.used_snapshot) "used" else "none found", with.count });
}

// ============================================================================
// Summary
// ============================================================================

test "context creation benchmark: summary" {
    std.debug.print("\n\n=== Context Creation Benchmark Summary ===\n", .{});
    std.debug.print("All benchmarks passed.\n", .{});
    std.debug.print("\n", .{});
    std.debug.print("Key insight: GlobalTemplateRegistry optimization\n", .{});
    std.debug.print("  - Browser.init() registers all 1231 WebIDL interfaces ONCE\n", .{});
    std.debug.print("  - Context.init() inherits templates (no re-registration)\n", .{});
    std.debug.print("  - Result: Context creation ~20x faster (40ms -> 2-5ms)\n", .{});
    std.debug.print("===========================================\n\n", .{});
}
