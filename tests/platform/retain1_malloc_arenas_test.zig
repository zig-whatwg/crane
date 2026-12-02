//! glibc's malloc arenas after the platform's part of the process start before
//! any thread (platform.initializeBeforeThreadCreation, docs/platform-protocol.md
//! 6.1, which every host's main calls first, and the test runner too): every
//! thread allocates from two shared arenas - the main one and one more - as
//! every browser's threads share their allocator.
//!
//! glibc gives a thread that first calls malloc an arena of its own while the
//! process has fewer than 8 per CPU (malloc/arena.c arena_get2, glibc 2.43), a
//! 64 MiB reservation whose free top chunk only a free of its own trims, once
//! the top passes the trim threshold - which glibc raises by itself as large
//! blocks come and go - and that malloc_trim(0), the platform's idle release,
//! never trims (malloc.c mtrim: systrim for the main arena only). Lane retain1
//! (2026-12-01, server1, 32 CPUs): V8's 16 worker threads made 19 arenas on
//! the perf suite's attributes page, holding 16.5 MB resident at its marks
//! (12.3 to 19.1 MB launch to launch) - nearly all of it free tops - against
//! 2.3 MB in Crane's own heap; with the cap the page reads far less (one arena
//! 9.7 MB against 25.8; two, the cap kit/posix sets, 11.1 against 23.9).
//!
//! Chrome replaces malloc with PartitionAlloc in every thread on Linux (one
//! root, a small cache per thread); Firefox replaces it with mozjemalloc, whose
//! threads share its default arena unless they ask for one of their own. glibc's
//! shape of the same is a cap on its arenas with its per-thread cache (tcache)
//! in front: mallopt(M_ARENA_MAX, 2) - two, because glibc's tcache is too small
//! to keep one arena from making threads wait on each other (kit/posix
//! `shareMallocArenas`).
//!
//! glibc fixes its arena limit when its ninth arena is made (arena_get2's
//! narenas_limit, arena_test 8 on 64-bit), and a thread takes its arena at its
//! first malloc, so the cap holds only where it comes before the threads: the
//! process start (tests/v8/retain1_engine_workers_arena_test.zig checks it
//! against the engine's workers). A test process that had already made more
//! than 8 is not that, and the test says so and skips.
//!
//! Not under ThreadSanitizer: its own allocator serves malloc there, so the
//! threads below never reach glibc's arenas, capped or not.

const std = @import("std");
const builtin = @import("builtin");
const platform = @import("platform");
const testing = std.testing;

const glibc = builtin.os.tag == .linux and builtin.abi.isGnu();

/// The most arenas the platform's start lets glibc make (kit/posix
/// `malloc_arenas`): the main one and one more.
const platform_cap = 2;

extern "c" fn malloc_info(options: c_int, stream: *anyopaque) c_int;
extern "c" fn open_memstream(buffer: *?[*]u8, size: *usize) ?*anyopaque;
extern "c" fn fclose(stream: *anyopaque) c_int;

/// The arenas glibc has made in this process, the main one included: the
/// `<heap nr="...">` elements of malloc_info's report (one per arena).
fn arenaCount() !usize {
    var buffer: ?[*]u8 = null;
    var size: usize = 0;
    const stream = open_memstream(&buffer, &size) orelse return error.OpenMemstreamFailed;
    const reported = malloc_info(0, stream);
    if (fclose(stream) != 0) return error.FcloseFailed;
    defer std.c.free(buffer);
    if (reported != 0) return error.MallocInfoFailed;
    const report = (buffer orelse return error.NoReport)[0..size];
    return std.mem.count(u8, report, "<heap nr=");
}

const threads = 8;
const blocks_per_thread = 8;
const block_size = 32 * 1024;

/// Every thread holds its blocks until all have theirs, so none can take an
/// arena another has finished with.
const Run = struct {
    allocated: std.atomic.Value(usize) = .init(0),
    failed: std.atomic.Value(bool) = .init(false),

    fn work(run: *Run) void {
        var held: [blocks_per_thread]?[*]u8 = @splat(null);
        defer for (held) |block| std.c.free(block);
        for (&held) |*slot| {
            const block: [*]u8 = @ptrCast(std.c.malloc(block_size) orelse {
                run.failed.store(true, .release);
                break;
            });
            @memset(block[0..block_size], 0x5a);
            slot.* = block;
        }
        _ = run.allocated.fetchAdd(1, .acq_rel);
        while (run.allocated.load(.acquire) < threads and !run.failed.load(.acquire)) std.Thread.yield() catch {};
    }
};

test "platform start: threads that first allocate after it share glibc's capped arenas; none makes one of its own" {
    if (comptime !glibc or builtin.sanitize_thread) return error.SkipZigTest;
    // The process start already made it (the test runner, as a host's main);
    // a second call changes nothing.
    platform.initializeBeforeThreadCreation();

    const before = try arenaCount();
    // A process that made a ninth arena before the platform's start has its
    // arena limit fixed already (see the file's comment).
    if (before > 8) return error.SkipZigTest;

    var run: Run = .{};
    var spawned: [threads]?std.Thread = @splat(null);
    defer for (spawned) |thread| if (thread) |t| t.join();
    for (&spawned) |*slot| slot.* = std.Thread.spawn(.{}, Run.work, .{&run}) catch |err| {
        // The threads already running stop waiting for the rest; the defer joins them.
        run.failed.store(true, .release);
        return err;
    };
    for (&spawned) |*slot| {
        slot.*.?.join();
        slot.* = null;
    }
    try testing.expect(!run.failed.load(.acquire));

    const after = try arenaCount();
    std.debug.print("glibc arenas: {d} before {d} threads allocated, {d} after (the cap: {d})\n", .{ before, threads, after, platform_cap });
    // At most the one arena besides the main one that the cap allows, made by
    // the first thread that found the main one busy - not one per thread.
    try testing.expect(after <= platform_cap);
    try testing.expect(after <= before + 1);
}
