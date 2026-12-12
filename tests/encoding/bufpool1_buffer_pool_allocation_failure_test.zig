//! src/encoding/buffer_pool.zig at every allocation failure (GitHub #407).
//!
//! decodeWithPool and encodeWithPool allocate a scratch buffer (acquire, when
//! the pool is empty), then their output, then hand the scratch buffer back
//! (release). release appends it to the pool's list, and that append can
//! allocate: the list holds four buffers inline, and the fifth moves it to the
//! heap. A buffer handed to release is the pool's from the call on, so a
//! failure inside release must not orphan it, and no failure may orphan the
//! output.
const std = @import("std");
const encoding = @import("encoding");

const Allocator = std.mem.Allocator;

/// "naïve café 💩": two two-byte sequences and a supplementary scalar.
const decode_input = "na\xc3\xafve caf\xc3\xa9 \xf0\x9f\x92\xa9";
const decode_expected = [_]u16{ 'n', 'a', 0x00ef, 'v', 'e', ' ', 'c', 'a', 'f', 0x00e9, ' ', 0xd83d, 0xdca9 };

const encode_input = [_]u16{ 'n', 'a', 0x00ef, 'v', 'e', ' ', 0xd83d, 0xdca9 };
const encode_expected = "na\xc3\xafve \xf0\x9f\x92\xa9";

/// Room for either input's output.
const buffer_size = 64;

/// Hands `buffer` to the pool. From this call on the buffer is the pool's,
/// whatever release returns: a failure inside release is release's to clean
/// up, never the caller's.
fn handBack(pool: anytype, buffer: anytype) void {
    const returned = pool.release(buffer);
    if (@typeInfo(@TypeOf(returned)) == .error_union) returned catch {};
}

/// Acquires `count` buffers of `T` and hands them back, so the pool holds
/// `count` (at most four: inline, so handing them back allocates nothing).
fn warmUp(comptime T: type, allocator: Allocator, pool: anytype, count: usize) !void {
    var held: [4][]T = undefined;
    var acquired: usize = 0;
    errdefer for (held[0..acquired]) |buffer| allocator.free(buffer);
    while (acquired < count) : (acquired += 1) held[acquired] = try pool.acquire();
    for (held[0..count]) |buffer| handBack(pool, buffer);
}

fn decodeOnce(allocator: Allocator, warm: usize) !void {
    var pool = encoding.DecodeBufferPool.init(allocator, buffer_size);
    defer pool.deinit();
    try warmUp(u16, allocator, &pool, warm);
    const output = try pool.decodeWithPool(decode_input);
    defer allocator.free(output);
    try std.testing.expectEqualSlices(u16, &decode_expected, output);
}

fn encodeOnce(allocator: Allocator, warm: usize) !void {
    var pool = encoding.EncodeBufferPool.init(allocator, buffer_size);
    defer pool.deinit();
    try warmUp(u8, allocator, &pool, warm);
    const output = try pool.encodeWithPool(&encode_input);
    defer allocator.free(output);
    try std.testing.expectEqualSlices(u8, encode_expected, output);
}

test "decodeWithPool frees its scratch buffer and its output at every allocation failure, pool empty" {
    try std.testing.checkAllAllocationFailures(std.testing.allocator, decodeOnce, .{0});
}

test "decodeWithPool frees its scratch buffer and its output at every allocation failure, pool holding four" {
    try std.testing.checkAllAllocationFailures(std.testing.allocator, decodeOnce, .{4});
}

test "encodeWithPool frees its scratch buffer and its output at every allocation failure, pool empty" {
    try std.testing.checkAllAllocationFailures(std.testing.allocator, encodeOnce, .{0});
}

test "encodeWithPool frees its scratch buffer and its output at every allocation failure, pool holding four" {
    try std.testing.checkAllAllocationFailures(std.testing.allocator, encodeOnce, .{4});
}

/// Runs `body` once per allocation it makes, failing that allocation, and
/// requires every run to free all it allocated - whether the run failed or
/// went on without the allocation (a pool that cannot keep a buffer may drop
/// it, so std.testing.checkAllAllocationFailures' "swallowed" verdict does not
/// apply here).
fn sweepEveryOutcome(comptime body: fn (Allocator) anyerror!void) !void {
    const needed = needed: {
        var failing = std.testing.FailingAllocator.init(std.testing.allocator, .{});
        try body(failing.allocator());
        try std.testing.expectEqual(failing.allocated_bytes, failing.freed_bytes);
        break :needed failing.alloc_index;
    };
    for (0..needed) |fail_index| {
        var failing = std.testing.FailingAllocator.init(std.testing.allocator, .{ .fail_index = fail_index });
        body(failing.allocator()) catch |err| switch (err) {
            error.OutOfMemory => {},
            else => return err,
        };
        if (failing.allocated_bytes != failing.freed_bytes) {
            std.debug.print("\nfail_index {d}/{d}: allocated {d} bytes, freed {d}\nallocation made to fail: {f}\n", .{
                fail_index,
                needed,
                failing.allocated_bytes,
                failing.freed_bytes,
                std.debug.FormatStackTrace{ .stack_trace = failing.getStackTrace() },
            });
            return error.MemoryLeakDetected;
        }
    }
}

/// Acquires five buffers and hands all five back: the fifth moves the pool's
/// list from its inline storage to the heap, release's one allocation.
fn handFiveBack(comptime Pool: type, comptime T: type) fn (Allocator) anyerror!void {
    return struct {
        fn body(allocator: Allocator) anyerror!void {
            var pool = Pool.init(allocator, buffer_size);
            defer pool.deinit();
            var held: [5][]T = undefined;
            var acquired: usize = 0;
            errdefer for (held[0..acquired]) |buffer| allocator.free(buffer);
            while (acquired < held.len) : (acquired += 1) held[acquired] = try pool.acquire();
            for (held) |buffer| handBack(&pool, buffer);
        }
    }.body;
}

test "DecodeBufferPool.release keeps or frees every buffer it is handed at every allocation failure" {
    try sweepEveryOutcome(comptime handFiveBack(encoding.DecodeBufferPool, u16));
}

test "EncodeBufferPool.release keeps or frees every buffer it is handed at every allocation failure" {
    try sweepEveryOutcome(comptime handFiveBack(encoding.EncodeBufferPool, u8));
}
