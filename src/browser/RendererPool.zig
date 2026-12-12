//! The renderer pool's rules (lane conc1 B2, GH #208;
//! tmp/plans/conc1-design.md 4.1): how many renderers - Browsers on threads
//! of their own that share their context's Profile - a context's tabs may run
//! on, and which of them a new tab goes to. Host-neutral: the DevTools server
//! places Target.createTarget's tabs with it, and every other host that makes
//! tabs (BiDi, WebDriver, the C ABI, the console) will (design batch B7).
//!
//! Chrome (content/browser/renderer_host/render_process_host_impl.cc,
//! BSD-3; the algorithm reproduced, not the code): a BrowserContext's
//! renderer processes number at most GetMaxRendererProcessCount - the
//! --renderer-process-limit switch's value (content_switches.cc
//! kRendererProcessLimit, SetMaxRendererProcessCount, which keeps it at most
//! kMaxRendererProcessCount), else physical memory in MiB / 2 / 85 (an
//! estimated renderer's footprint), at least 3 and at most
//! kMaxRendererProcessCount (half the OS process limit; 82 where it is not
//! known). Past the limit Chrome reuses an existing process
//! (GetExistingProcessHost picks a random suitable one); Firefox picks the
//! content process with the fewest tabs (dom/ipc/ContentParent.cpp,
//! MinTabSelect), the deterministic one of the two, which this follows.

const std = @import("std");
const platform = @import("platform");

/// Chrome's kMaxRendererProcessCount where the OS process limit is not
/// known: the most renderers a context may run.
pub const max_limit: u32 = 82;

/// Chrome's kMinRendererProcessCount: the least its memory figure gives.
pub const chrome_min: u32 = 3;

/// Chrome's estimate of one renderer's footprint, in MiB
/// (kEstimatedWebContentsMemoryUsage).
pub const estimated_renderer_mib: f64 = 85;

/// Where a host-made tab goes.
pub const Choice = union(enum) {
    /// The live renderer at this index.
    renderer: usize,
    /// A renderer started for it.
    new,
};

/// Where a host-made tab of a context goes, given how many tabs each of the
/// context's live renderers runs (in the order they started) and the
/// context's limit:
/// 1. an idle renderer - one with no tab - the first of them (it costs no
///    start, and leaves no renderer idle beside a busy one);
/// 2. else a new renderer, while the context has fewer than `limit`;
/// 3. else the renderer with the fewest tabs, the first of equals.
/// A context with no renderer gets a new one whatever the limit.
pub fn place(tabs: []const u32, limit: u32) Choice {
    // 1. An idle renderer.
    for (tabs, 0..) |count, i| if (count == 0) return .{ .renderer = i };
    // 2. A new one under the limit.
    if (tabs.len < @max(limit, 1)) return .new;
    // 3. The fewest tabs.
    var best: usize = 0;
    for (tabs, 0..) |count, i| if (count < tabs[best]) {
        best = i;
    };
    return .{ .renderer = best };
}

/// The limit a --renderer-process-limit value gives: at least 1, at most
/// `max_limit` (SetMaxRendererProcessCount). None given: this machine's
/// `defaultCap`, as Chrome's GetMaxRendererProcessCount answers its own
/// figure when no override is set (lane conc1 B6b, [ruling conc1-52]: every
/// state a context's tabs share is its Profile's since B6a). 1 keeps every
/// tab of a context on its first renderer, with no Profile.
pub fn limitOf(requested: ?u32) u32 {
    const value = requested orelse return defaultCapHere();
    return std.math.clamp(value, 1, max_limit);
}

/// Chrome's own figure for a machine with `memory_gib` of physical memory:
/// MiB / 2 / 85, at least 3, at most `max_limit`.
pub fn chromeCap(memory_gib: f64) u32 {
    const mib = @max(memory_gib, 0) * 1024;
    const count = mib / 2 / estimated_renderer_mib;
    if (!(count < @as(f64, @floatFromInt(max_limit)))) return max_limit;
    return std.math.clamp(@as(u32, @intFromFloat(count)), chrome_min, max_limit);
}

/// The default limit once a context's tabs share everything through its
/// Profile (design 4.1, batch B6): what parallelism buys is bounded by
/// cores, and a Crane renderer costs far less than Chrome's process, so
/// min(Chrome's figure, max(4, logical processors)).
pub fn defaultCap(logical_processors: u32, memory_gib: f64) u32 {
    return @min(chromeCap(memory_gib), @max(4, logical_processors));
}

/// `defaultCap` for this machine.
pub fn defaultCapHere() u32 {
    return defaultCap(platform.logicalProcessorCount(), platform.deviceMemoryGiB());
}

test "place: an idle renderer first, then a new one under the limit, then the fewest tabs" {
    try std.testing.expectEqual(Choice.new, place(&.{}, 1));
    try std.testing.expectEqual(Choice.new, place(&.{}, 0));
    try std.testing.expectEqual(Choice{ .renderer = 0 }, place(&.{1}, 1));
    try std.testing.expectEqual(Choice.new, place(&.{1}, 2));
    try std.testing.expectEqual(Choice{ .renderer = 1 }, place(&.{ 1, 0 }, 3));
    try std.testing.expectEqual(Choice{ .renderer = 1 }, place(&.{ 2, 0, 0 }, 3));
    try std.testing.expectEqual(Choice{ .renderer = 0 }, place(&.{ 1, 1 }, 2));
    try std.testing.expectEqual(Choice{ .renderer = 1 }, place(&.{ 2, 1 }, 2));
    try std.testing.expectEqual(Choice{ .renderer = 2 }, place(&.{ 3, 2, 1, 2 }, 4));
}

test "limitOf: this machine's defaultCap when none is given, else the value kept between 1 and Chrome's maximum" {
    try std.testing.expectEqual(defaultCapHere(), limitOf(null));
    try std.testing.expect(limitOf(null) > 1);
    try std.testing.expectEqual(@as(u32, 1), limitOf(0));
    try std.testing.expectEqual(@as(u32, 5), limitOf(5));
    try std.testing.expectEqual(max_limit, limitOf(1000));
}

test "chromeCap: physical MiB / 2 / 85, at least 3, at most 82" {
    try std.testing.expectEqual(max_limit, chromeCap(16));
    try std.testing.expectEqual(@as(u32, 48), chromeCap(8));
    try std.testing.expectEqual(@as(u32, 12), chromeCap(2));
    try std.testing.expectEqual(chrome_min, chromeCap(0.25));
    try std.testing.expectEqual(chrome_min, chromeCap(0));
    try std.testing.expectEqual(max_limit, chromeCap(std.math.inf(f64)));
}

test "defaultCap: the logical processors, at least 4, at most Chrome's figure" {
    try std.testing.expectEqual(@as(u32, 4), defaultCap(2, 16));
    try std.testing.expectEqual(@as(u32, 18), defaultCap(18, 64));
    try std.testing.expectEqual(@as(u32, 12), defaultCap(64, 2));
    try std.testing.expectEqual(chrome_min, defaultCap(8, 0.25));
    try std.testing.expect(defaultCapHere() >= chrome_min);
}
