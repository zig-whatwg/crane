//! Storage Backend Work Benchmarks
//!
//! How much work each memory-backend operation takes, counted in retired
//! instructions (tests/support/instruction_count.zig), never in time: the
//! user, 2026-12-14, "tests shouldn't be checking time, they should be
//! checking instruction count" (tests/AGENTS.md, "Tests come first"). Wall
//! time is what a loaded host changes - this file's write benchmark measured
//! 3.6x its idle average under load and 119x its maximum, and a different
//! test of it failed on each loaded run - while the work an operation does is
//! the same on a quiet host and a busy one.
//!
//! Each bound is about ten times what the plain Debug build retires on the
//! pool (Linux x86-64 user space; macOS arm64 process, kernel included),
//! scaled for ThreadSanitizer by `instruction_count.budget`: a check against
//! an order-of-magnitude regression, as the time bounds it replaces were.
//!
//! ## Running Benchmarks
//!
//! ```bash
//! zig build test -j2 -Dtest-filter='backend_benchmark_test*'
//! ```
//!
//! Note: SQLite/LevelDB backends are stubs - benchmarks will measure
//! actual work once FFI implementations are complete.

const std = @import("std");
const builtin = @import("builtin");
const storage = @import("storage");
const instruction_count = @import("instruction_count");

const StorageBackend = storage.StorageBackend;
const BackendType = storage.BackendType;
const TransactionMode = storage.TransactionMode;
const KeyRange = storage.KeyRange;
const CursorDirection = storage.CursorDirection;

// The plain Debug build's counts on the pool (lane count1, 2026-12-14; Linux
// server2 x86-64 user space / macOS chat3 arm64 process, kernel included -
// the testing allocator's page maps are the kernel's work there): write
// 96,304 / 1,137,559 instructions; read 49,205 / 631,150; exists 3,370 /
// 5,669; a transaction 352,469 / 3,987,248; a batched write 197,941 /
// 2,436,901; a scan of 100 items 14,899,705 / 190,017,706. Each bound is
// about ten times its count.

// ============================================================================
// Benchmark Utilities
// ============================================================================

/// A bound for this OS's count: `linux` on Linux (user-space instructions,
/// x86-64 on the pool), `macos` on macOS (the process's, kernel included),
/// each scaled for ThreadSanitizer.
fn bound(linux: u64, macos: u64) u64 {
    return instruction_count.budget(if (builtin.os.tag == .macos) macos else linux);
}

/// Checks `count` against `limit`, printing both: the count is the test's
/// record, read when a bound is set or moved.
fn expectAtMost(name: []const u8, count: u64, limit: u64) !void {
    std.debug.print("\n{s}: {d} instructions (bound {d})\n", .{ name, count, limit });
    if (count > limit) return error.TestExpectedAtMostBound;
}

// ============================================================================
// Memory Backend Benchmarks
// ============================================================================

const MemoryBenchContext = struct {
    backend: StorageBackend,
    txn: storage.TransactionHandle,
    key: []const u8,
    value: []const u8,
    allocator: std.mem.Allocator,
};

fn benchMemoryWrite(ctx: MemoryBenchContext) void {
    ctx.backend.write(ctx.txn, ctx.key, ctx.value) catch {};
}

fn benchMemoryRead(ctx: MemoryBenchContext) void {
    if (ctx.backend.vtable.read(ctx.backend.ptr, ctx.allocator, ctx.txn, ctx.key) catch null) |val| {
        ctx.allocator.free(val);
    }
}

fn benchMemoryExists(ctx: MemoryBenchContext) void {
    _ = ctx.backend.exists(ctx.txn, ctx.key) catch false;
}

test "benchmark: Memory backend write performance" {
    const allocator = std.testing.allocator;

    const backend = try storage.createBackend(allocator, .memory);
    defer backend.destroy();

    try backend.open("bench_db", .{});
    defer backend.close();

    const txn = try backend.beginTransaction(.readwrite);
    defer backend.rollback(txn);

    const ctx = MemoryBenchContext{
        .backend = backend,
        .txn = txn,
        .key = "benchmark_key_0001",
        .value = "benchmark_value_with_some_reasonable_length_for_testing",
        .allocator = allocator,
    };

    const per_write = try instruction_count.perCall(10_000, 3, benchMemoryWrite, .{ctx});
    try expectAtMost("Memory write", per_write, bound(1_000_000, 12_000_000));
}

test "benchmark: Memory backend read performance" {
    const allocator = std.testing.allocator;

    const backend = try storage.createBackend(allocator, .memory);
    defer backend.destroy();

    try backend.open("bench_db", .{});
    defer backend.close();

    const txn = try backend.beginTransaction(.readwrite);
    defer backend.rollback(txn);

    // Setup: write the key first
    try backend.write(txn, "benchmark_key_0001", "benchmark_value_with_some_reasonable_length_for_testing");

    const ctx = MemoryBenchContext{
        .backend = backend,
        .txn = txn,
        .key = "benchmark_key_0001",
        .value = "",
        .allocator = allocator,
    };

    const per_read = try instruction_count.perCall(10_000, 3, benchMemoryRead, .{ctx});
    try expectAtMost("Memory read", per_read, bound(500_000, 6_500_000));
}

test "benchmark: Memory backend exists performance" {
    const allocator = std.testing.allocator;

    const backend = try storage.createBackend(allocator, .memory);
    defer backend.destroy();

    try backend.open("bench_db", .{});
    defer backend.close();

    const txn = try backend.beginTransaction(.readwrite);
    defer backend.rollback(txn);

    // Setup: write the key first
    try backend.write(txn, "benchmark_key_0001", "value");

    const ctx = MemoryBenchContext{
        .backend = backend,
        .txn = txn,
        .key = "benchmark_key_0001",
        .value = "",
        .allocator = allocator,
    };

    const per_exists = try instruction_count.perCall(10_000, 3, benchMemoryExists, .{ctx});
    try expectAtMost("Memory exists", per_exists, bound(40_000, 60_000));
}

// ============================================================================
// Transaction Overhead Benchmarks
// ============================================================================

test "benchmark: Memory backend transaction overhead" {
    const allocator = std.testing.allocator;

    const backend = try storage.createBackend(allocator, .memory);
    defer backend.destroy();

    try backend.open("bench_db", .{});
    defer backend.close();

    const per_transaction = try instruction_count.perCall(100, 3, oneTransaction, .{backend});
    try expectAtMost("Memory transaction (begin+write+commit)", per_transaction, bound(3_500_000, 40_000_000));
}

fn oneTransaction(backend: StorageBackend) !void {
    const txn = try backend.beginTransaction(.readwrite);
    try backend.write(txn, "key", "value");
    try backend.commit(txn);
}

// ============================================================================
// Batch Write Benchmarks
// ============================================================================

test "benchmark: Memory backend batch write" {
    const allocator = std.testing.allocator;

    const backend = try storage.createBackend(allocator, .memory);
    defer backend.destroy();

    try backend.open("bench_db", .{});
    defer backend.close();

    const batch_size: usize = 100; // Reduced for faster tests
    var keys: [batch_size][32]u8 = undefined;
    var key_slices: [batch_size][]const u8 = undefined;

    // Pre-generate keys
    for (0..batch_size) |i| {
        const slice = std.fmt.bufPrint(&keys[i], "{d}", .{i}) catch unreachable;
        key_slices[i] = slice;
    }
    const value = "batch_value_with_some_reasonable_length";

    // The memory backend overwrites the same keys each batch, so the work
    // per batch is identical.
    const per_batch = try instruction_count.perCall(20, 3, oneBatch, .{ backend, &key_slices, value });
    try expectAtMost("Memory batch of 100 writes (per write)", per_batch / batch_size, bound(2_000_000, 25_000_000));
}

fn oneBatch(backend: StorageBackend, key_slices: []const []const u8, value: []const u8) !void {
    const txn = try backend.beginTransaction(.readwrite);
    for (key_slices) |key| try backend.write(txn, key, value);
    try backend.commit(txn);
}

// ============================================================================
// Cursor Benchmarks
// ============================================================================

test "benchmark: Memory backend cursor scan" {
    const allocator = std.testing.allocator;

    const backend = try storage.createBackend(allocator, .memory);
    defer backend.destroy();

    try backend.open("bench_db", .{});
    defer backend.close();

    // Setup: insert data
    const txn_setup = try backend.beginTransaction(.readwrite);
    for (0..100) |i| {
        var key_buf: [32]u8 = undefined;
        const key_slice = std.fmt.bufPrint(&key_buf, "{d}", .{i}) catch unreachable;
        try backend.write(txn_setup, key_slice, "value");
    }
    try backend.commit(txn_setup);

    // A scan of the 100 items, the transaction's begin and end included.
    const per_scan = try instruction_count.perCall(100, 3, oneScan, .{ backend, allocator });
    try expectAtMost("Memory cursor scan of 100 items", per_scan, bound(150_000_000, 2_000_000_000));
}

fn oneScan(backend: StorageBackend, allocator: std.mem.Allocator) !void {
    const txn = try backend.beginTransaction(.readonly);
    defer backend.rollback(txn);
    const cursor = try backend.cursorOpen(txn, KeyRange{}, .next);
    defer backend.cursorClose(cursor);
    var count: usize = 0;
    while (try backend.vtable.cursor_next(backend.ptr, allocator, cursor)) |kv| {
        var kv_mut = kv;
        kv_mut.deinit();
        count += 1;
    }
    if (count != 100) return error.TestUnexpectedResult;
}

// ============================================================================
// Comparative Summary
// ============================================================================

test "benchmark: Print backend availability summary" {
    std.debug.print("\n\n=== Storage Backend Benchmark Summary ===\n", .{});
    std.debug.print("Platform: {}\n", .{storage.Platform.detect()});
    std.debug.print("Default Backend: {}\n", .{storage.getDefaultBackendType()});
    std.debug.print("\nBackend Availability:\n", .{});
    std.debug.print("  Memory:  {} (functional)\n", .{storage.isBackendAvailable(.memory)});
    std.debug.print("\nNote: SQLite and LevelDB benchmarks will be meaningful\n", .{});
    std.debug.print("      once FFI implementations are complete.\n", .{});
    std.debug.print("==========================================\n\n", .{});
}
