//! WHATWG Infra List Operations
//!
//! Spec: https://infra.spec.whatwg.org/#list
//! WHATWG Infra Standard §5.1 lines 828-908
//!
//! A list is an ordered sequence of items. This implementation uses
//! 4-element inline storage (stack-allocated) before spilling to heap,
//! matching browser implementations (Chromium WTF::Vector, Firefox mozilla::Vector).
//!
//! # Design
//!
//! - **Inline storage**: First 4 elements stored on stack (70-80% hit rate)
//! - **Heap fallback**: Allocates on heap when capacity > 4
//! - **Cache-friendly**: 4 elements fit in single cache line (64 bytes)
//!
//! # Usage
//!
//! ```zig
//! const std = @import("std");
//! const List = @import("list.zig").List;
//!
//! var list = List(u32).init(allocator);
//! defer list.deinit();
//!
//! try list.append(42);
//! try list.prepend(10);
//! const item = list.get(0);
//! ```

const std = @import("std");
const invariant = @import("invariant");
const Allocator = std.mem.Allocator;

pub fn List(comptime T: type) type {
    return ListWithCapacity(T, 4);
}

pub fn ListWithCapacity(comptime T: type, comptime inline_capacity: usize) type {
    return struct {
        const Self = @This();

        inline_storage: if (inline_capacity > 0) [inline_capacity]T else void = if (inline_capacity > 0) undefined else {},
        heap_storage: ?std.ArrayList(T) = null,
        len: usize = 0,
        allocator: Allocator,

        pub fn init(allocator: Allocator) Self {
            return Self{
                .allocator = allocator,
            };
        }

        pub fn deinit(self: *Self) void {
            if (self.heap_storage) |*heap| {
                heap.deinit(self.allocator);
            }
        }

        pub fn append(self: *Self, item: T) !void {
            // If we've already transitioned to heap, use heap
            if (self.heap_storage != null) {
                try self.heap_storage.?.append(self.allocator, item);
                self.len += 1;
                return;
            }

            // Otherwise try inline storage
            if (comptime inline_capacity > 0) {
                if (self.len < inline_capacity) {
                    self.inline_storage[self.len] = item;
                    self.len += 1;
                    return;
                }
            }

            // Inline storage full, transition to heap
            try self.ensureHeap();
            try self.heap_storage.?.append(self.allocator, item);
            self.len += 1;
        }

        /// Append multiple items at once (batch operation).
        /// More efficient than calling append() in a loop.
        pub fn appendSlice(self: *Self, slice: []const T) !void {
            // If we've already transitioned to heap, use heap
            if (self.heap_storage != null) {
                try self.heap_storage.?.appendSlice(self.allocator, slice);
                self.len += slice.len;
                return;
            }

            // Otherwise try inline storage
            if (comptime inline_capacity > 0) {
                if (self.len + slice.len <= inline_capacity) {
                    // Fast path: all fit in inline storage
                    @memcpy(
                        self.inline_storage[self.len..][0..slice.len],
                        slice,
                    );
                    self.len += slice.len;
                    return;
                } else if (self.len < inline_capacity) {
                    // Mixed: some in inline, rest in heap
                    const inline_space = inline_capacity - self.len;
                    @memcpy(
                        self.inline_storage[self.len..][0..inline_space],
                        slice[0..inline_space],
                    );
                    self.len = inline_capacity;

                    try self.ensureHeap();
                    try self.heap_storage.?.appendSlice(self.allocator, slice[inline_space..]);
                    self.len += slice.len - inline_space;
                    return;
                }
            }
            // Inline storage full, transition to heap
            try self.ensureHeap();
            try self.heap_storage.?.appendSlice(self.allocator, slice);
            self.len += slice.len;
        }

        pub fn prepend(self: *Self, item: T) !void {
            try self.insert(0, item);
        }

        pub fn insert(self: *Self, index: usize, item: T) !void {
            if (index > self.len) {
                return error.IndexOutOfBounds;
            }

            if (comptime inline_capacity > 0) {
                // Only while the items are still inline: a list that moved to
                // the heap stays there after shrinking, and items() reads the
                // heap, so an inline write would be lost.
                if (self.heap_storage == null and self.len < inline_capacity) {
                    var i = self.len;
                    while (i > index) : (i -= 1) {
                        self.inline_storage[i] = self.inline_storage[i - 1];
                    }
                    self.inline_storage[index] = item;
                    self.len += 1;
                    return;
                }
            }
            try self.ensureHeap();
            try self.heap_storage.?.insert(self.allocator, index, item);
            self.len += 1;
        }

        pub fn remove(self: *Self, index: usize) !T {
            if (index >= self.len) {
                return error.IndexOutOfBounds;
            }

            if (self.heap_storage) |*heap| {
                const item = heap.orderedRemove(index);
                self.len -= 1;
                return item;
            }

            if (comptime inline_capacity > 0) {
                const item = self.inline_storage[index];
                var i = index;
                while (i < self.len - 1) : (i += 1) {
                    self.inline_storage[i] = self.inline_storage[i + 1];
                }
                self.len -= 1;
                return item;
            }

            invariant.fail(@src(), "a nonempty list with no inline capacity has heap storage");
        }

        pub fn replace(self: *Self, index: usize, item: T) !T {
            if (index >= self.len) {
                return error.IndexOutOfBounds;
            }

            if (self.heap_storage) |*heap| {
                const old = heap.items[index];
                heap.items[index] = item;
                return old;
            }

            if (comptime inline_capacity > 0) {
                const old = self.inline_storage[index];
                self.inline_storage[index] = item;
                return old;
            }

            invariant.fail(@src(), "a nonempty list with no inline capacity has heap storage");
        }

        pub fn get(self: *const Self, index: usize) ?T {
            if (index >= self.len) {
                return null;
            }

            if (self.heap_storage) |heap| {
                return heap.items[index];
            }

            if (comptime inline_capacity > 0) {
                return self.inline_storage[index];
            }

            return null;
        }

        /// Get a pointer to an item at the specified index.
        /// Returns null if index is out of bounds.
        /// Useful when you need to modify an item in place.
        pub fn getPtr(self: *Self, index: usize) ?*T {
            if (index >= self.len) {
                return null;
            }

            if (self.heap_storage) |*heap| {
                return &heap.items[index];
            }

            if (comptime inline_capacity > 0) {
                return &self.inline_storage[index];
            }

            return null;
        }

        /// Compare two items for equality.
        /// For slices (like []const u8), compares contents instead of pointers.
        /// For other types, uses std.meta.eql.
        inline fn itemsEqual(a: T, b: T) bool {
            // Determine at compile time if T is a slice
            const is_slice = comptime blk: {
                const info = @typeInfo(T);
                break :blk info == .pointer and info.pointer.size == .slice;
            };

            if (is_slice) {
                // For slices, compare contents
                const child = @typeInfo(T).pointer.child;
                return std.mem.eql(child, a, b);
            } else {
                // For other types, use std.meta.eql
                return std.meta.eql(a, b);
            }
        }

        pub fn contains(self: *const Self, item: T) bool {
            if (self.heap_storage) |heap| {
                for (heap.items) |elem| {
                    if (itemsEqual(elem, item)) return true;
                }
                return false;
            }

            if (comptime inline_capacity > 0) {
                for (self.inline_storage[0..self.len]) |elem| {
                    if (itemsEqual(elem, item)) return true;
                }
            }
            return false;
        }

        pub fn size(self: *const Self) usize {
            return self.len;
        }

        pub fn isEmpty(self: *const Self) bool {
            return self.len == 0;
        }

        /// Get a const slice view of all items in the list.
        /// This is a temporary slice that is valid until the list is modified.
        /// Useful for iteration when you need to access items by index.
        pub fn toSlice(self: *const Self) []const T {
            if (self.heap_storage) |heap| {
                return heap.items;
            } else if (comptime inline_capacity > 0) {
                return self.inline_storage[0..self.len];
            } else {
                return &.{};
            }
        }

        /// Get a mutable slice view of all items in the list.
        /// This is a temporary slice that is valid until the list is modified.
        /// Use this when you need to modify items in place.
        pub fn toSliceMut(self: *Self) []T {
            if (self.heap_storage) |*heap| {
                return heap.items;
            } else if (comptime inline_capacity > 0) {
                return self.inline_storage[0..self.len];
            } else {
                return &.{};
            }
        }

        /// Transfer ownership of all items to the caller as a slice.
        /// The list is cleared and all heap storage is freed.
        /// The caller owns the returned slice and must free it with allocator.free().
        pub fn toOwnedSlice(self: *Self) ![]T {
            if (self.heap_storage) |*heap| {
                const owned = try heap.toOwnedSlice(self.allocator);
                self.len = 0;
                return owned;
            } else if (comptime inline_capacity > 0) {
                if (self.len > 0) {
                    const owned = try self.allocator.dupe(T, self.inline_storage[0..self.len]);
                    self.len = 0;
                    return owned;
                } else {
                    return &.{};
                }
            } else {
                return &.{};
            }
        }

        /// Clear all items from the list.
        /// WHATWG Infra Standard §5.1 line 882: "To **empty** a list is to remove all of its items."
        pub fn clear(self: *Self) void {
            if (self.heap_storage) |*heap| {
                heap.clearRetainingCapacity();
            }
            self.len = 0;
        }

        /// Alias for clear(). Remove all items from the list.
        /// WHATWG Infra Standard §5.1 line 882: "To **empty** a list is to remove all of its items."
        pub const empty = clear;

        pub fn clone(self: *const Self) !Self {
            var new_list = Self.init(self.allocator);

            if (self.heap_storage) |heap| {
                for (heap.items) |item| {
                    try new_list.append(item);
                }
            } else if (comptime inline_capacity > 0) {
                for (self.inline_storage[0..self.len]) |item| {
                    try new_list.append(item);
                }
            }

            return new_list;
        }

        pub fn extend(self: *Self, other: *const Self) !void {
            if (other.heap_storage) |heap| {
                for (heap.items) |item| {
                    try self.append(item);
                }
            } else if (comptime inline_capacity > 0) {
                for (other.inline_storage[0..other.len]) |item| {
                    try self.append(item);
                }
            }
        }

        pub fn sort(self: *Self, comptime lessThan: fn (T, T) bool) void {
            if (self.heap_storage) |*heap| {
                std.mem.sort(T, heap.items, {}, struct {
                    fn inner(_: void, a: T, b: T) bool {
                        return lessThan(a, b);
                    }
                }.inner);
            } else if (comptime inline_capacity > 0) {
                std.mem.sort(T, self.inline_storage[0..self.len], {}, struct {
                    fn inner(_: void, a: T, b: T) bool {
                        return lessThan(a, b);
                    }
                }.inner);
            }
        }

        pub fn sortDescending(self: *Self, comptime lessThan: fn (T, T) bool) void {
            if (self.heap_storage) |*heap| {
                std.mem.sort(T, heap.items, {}, struct {
                    fn inner(_: void, a: T, b: T) bool {
                        return lessThan(b, a);
                    }
                }.inner);
            } else if (comptime inline_capacity > 0) {
                std.mem.sort(T, self.inline_storage[0..self.len], {}, struct {
                    fn inner(_: void, a: T, b: T) bool {
                        return lessThan(b, a);
                    }
                }.inner);
            }
        }

        /// A byte sink over this list. Only valid for `List(u8)`.
        ///
        /// Zig 0.16 removed `std.io.GenericWriter`, which was generic over the
        /// context type. `std.Io.Writer` is a single non-generic struct instead,
        /// so the implementation is recovered from the interface pointer with
        /// `@fieldParentPtr` - which means the caller has to OWN the writer:
        ///
        ///     var w = list.writer();
        ///     try w.interface.print("{d}", .{n});
        ///
        /// rather than using it as a temporary. Unbuffered (`buffer = &.{}`), so
        /// every write lands in `drain` and reaches the list immediately; there
        /// is nothing to flush.
        pub const Writer = struct {
            list: *Self,
            interface: std.Io.Writer,

            fn drain(w: *std.Io.Writer, data: []const []const u8, splat: usize) std.Io.Writer.Error!usize {
                const self: *Writer = @alignCast(@fieldParentPtr("interface", w));
                // Anything already buffered is consumed first. buffer is empty
                // here, but honour the contract rather than assume.
                if (w.end != 0) {
                    self.list.appendSlice(w.buffer[0..w.end]) catch return error.WriteFailed;
                    w.end = 0;
                }
                // The last slice of `data` is a pattern repeated `splat` times.
                const head = data[0 .. data.len - 1];
                const pattern = data[data.len - 1];
                var written: usize = 0;
                for (head) |bytes| {
                    self.list.appendSlice(bytes) catch return error.WriteFailed;
                    written += bytes.len;
                }
                for (0..splat) |_| {
                    self.list.appendSlice(pattern) catch return error.WriteFailed;
                    written += pattern.len;
                }
                return written;
            }

            const vtable: std.Io.Writer.VTable = .{ .drain = drain };
        };

        pub fn writer(self: *Self) if (T == u8) Writer else void {
            if (T != u8) {
                @compileError("writer() is only available for List(u8)");
            }
            return .{
                .list = self,
                .interface = .{ .buffer = &.{}, .vtable = &Writer.vtable },
            };
        }

        pub fn getIndices(self: *const Self, allocator: Allocator) ![]const usize {
            const indices = try allocator.alloc(usize, self.len);
            for (0..self.len) |i| {
                indices[i] = i;
            }
            return indices;
        }

        /// Replace all items matching a condition with a given item.
        /// WHATWG Infra Standard §5.1 line 870: "To **replace** within a list that is not
        /// an ordered set is to replace all items from the list that match a given condition
        /// with the given item, or do nothing if none do."
        pub fn replaceMatching(self: *Self, condition: fn (T) bool, item: T) void {
            if (self.heap_storage) |*heap| {
                for (heap.items, 0..) |elem, i| {
                    if (condition(elem)) {
                        heap.items[i] = item;
                    }
                }
            } else if (comptime inline_capacity > 0) {
                for (self.inline_storage[0..self.len], 0..) |elem, i| {
                    if (condition(elem)) {
                        self.inline_storage[i] = item;
                    }
                }
            }
        }

        /// Remove all items matching a condition from the list.
        /// WHATWG Infra Standard §5.1 line 876: "To **remove** zero or more items from
        /// a list is to remove all items from the list that match a given condition,
        /// or do nothing if none do."
        pub fn removeMatching(self: *Self, condition: fn (T) bool) void {
            var i: usize = 0;
            while (i < self.len) {
                const elem = if (self.heap_storage) |heap|
                    heap.items[i]
                else if (comptime inline_capacity > 0)
                    self.inline_storage[i]
                else
                    invariant.fail(@src(), "a nonempty list with no inline capacity has heap storage");

                if (condition(elem)) {
                    _ = self.remove(i) catch |err| invariant.unexpected(err, @src());
                } else {
                    i += 1;
                }
            }
        }

        pub fn items(self: *const Self) []const T {
            if (self.heap_storage) |heap| {
                return heap.items;
            }

            if (comptime inline_capacity > 0) {
                return self.inline_storage[0..self.len];
            }

            return &[_]T{};
        }

        /// Get a mutable slice of items for sorting or other operations
        /// Returns a slice that can be passed to std.mem.sort
        /// Useful when you need to sort with custom context
        pub fn sortableSlice(self: *Self) []T {
            if (self.heap_storage) |*heap| {
                return heap.items;
            }

            if (comptime inline_capacity > 0) {
                return self.inline_storage[0..self.len];
            }

            return &[_]T{};
        }

        /// Make room for `capacity` items. Failure-atomic: on error the list
        /// is exactly as it was - no heap block is installed and nothing
        /// moves - so a caller that installs `errdefer list.deinit()` after
        /// this call leaks nothing when it fails.
        pub fn ensureCapacity(self: *Self, capacity: usize) !void {
            if (capacity <= inline_capacity) {
                return;
            }

            if (self.heap_storage) |*heap| {
                // std.ArrayList grows failure-atomically.
                if (heap.capacity < capacity) {
                    try heap.ensureTotalCapacity(self.allocator, capacity);
                }
                return;
            }

            // One allocation for the whole capacity, installed only once it
            // succeeded: moving to the heap first and growing it second left
            // the first block owned by the list when the second failed.
            try self.moveToHeap(capacity);
        }

        fn ensureHeap(self: *Self) !void {
            if (self.heap_storage == null) try self.moveToHeap(0);
        }

        /// Move the items to a heap block of at least `capacity` (and at
        /// least the initial heap capacity). Failure-atomic: the block is
        /// installed only after its one allocation succeeded.
        fn moveToHeap(self: *Self, capacity: usize) !void {
            invariant.assert(self.heap_storage == null, @src());
            const initial_capacity = if (inline_capacity > 0) inline_capacity * 2 else 4;
            var heap = try std.ArrayList(T).initCapacity(self.allocator, @max(capacity, initial_capacity, self.len));
            if (comptime inline_capacity > 0) {
                heap.appendSliceAssumeCapacity(self.inline_storage[0..self.len]);
            }
            self.heap_storage = heap;
        }
    };
}

// ============================================================================
// Configurable Inline Capacity Tests
// ============================================================================

test "insert into a list that moved to the heap and shrank back stays in step" {
    var list = ListWithCapacity(u32, 4).init(std.testing.allocator);
    defer list.deinit();

    // A fifth item moves the list onto the heap, where it stays after
    // shrinking below the inline capacity again.
    for (0..5) |i| try list.append(@intCast(i));
    _ = try list.remove(4);
    _ = try list.remove(3);

    try list.insert(0, 99);
    try std.testing.expectEqual(@as(usize, 4), list.size());
    try std.testing.expectEqualSlices(u32, &.{ 99, 0, 1, 2 }, list.items());
}

// ============================================================================
// ensureCapacity is failure-atomic
// ============================================================================

test "a failed ensureCapacity leaves the list as it was" {
    // Each allocation in turn fails: either the call succeeds with the room
    // asked for, or it fails with the list untouched - never a heap block
    // installed by a step before the one that failed.
    for (0..4) |fail_index| {
        var failing: std.testing.FailingAllocator = .init(std.testing.allocator, .{ .fail_index = fail_index });
        var list = List(u16).init(failing.allocator());
        defer list.deinit();
        try list.append(1);
        try list.append(2);

        if (list.ensureCapacity(64)) {
            try std.testing.expect(list.heap_storage.?.capacity >= 64);
        } else |err| {
            try std.testing.expectEqual(error.OutOfMemory, err);
            try std.testing.expect(list.heap_storage == null);
        }
        try std.testing.expectEqualSlices(u16, &.{ 1, 2 }, list.items());
    }
}

test "ensureCapacity with no errdefer yet leaks nothing on any failure" {
    const Build = struct {
        // The order string.zig's helpers used: the errdefer came only after
        // the capacity was reserved.
        fn run(allocator: Allocator) !void {
            var list = List(u16).init(allocator);
            try list.append(7);
            try list.ensureCapacity(100);
            defer list.deinit();
            for (0..100) |i| try list.append(@intCast(i));
            try std.testing.expectEqual(@as(usize, 101), list.size());
            try std.testing.expect(list.heap_storage.?.capacity >= 100);
        }
    };
    try std.testing.checkAllAllocationFailures(std.testing.allocator, Build.run, .{});
}

test "ensureCapacity keeps the inline items when it moves to the heap" {
    var list = List(u32).init(std.testing.allocator);
    defer list.deinit();
    for (0..3) |i| try list.append(@intCast(i));
    try list.ensureCapacity(3);
    try std.testing.expect(list.heap_storage == null);
    try list.ensureCapacity(5);
    try std.testing.expect(list.heap_storage.?.capacity >= 8);
    try list.ensureCapacity(1000);
    try std.testing.expect(list.heap_storage.?.capacity >= 1000);
    try std.testing.expectEqualSlices(u32, &.{ 0, 1, 2 }, list.items());
}
