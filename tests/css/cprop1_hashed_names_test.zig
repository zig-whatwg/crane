//! GH #426 (1d): custom property names compared by a stored hash before
//! their bytes - a record's lookup through its hash-sorted index, the
//! cascade's candidate order, a registration snapshot's find - give the
//! answers a byte comparison gives, two names with one hash included.
const std = @import("std");
const css = @import("css");
const testing = std.testing;
const custom = css.custom_properties;
const CustomProperties = custom.CustomProperties;

/// Two distinct names whose hashes are equal, found by search (a 32-bit
/// hash collides among ~2^16 names; 300,000 make one near certain).
fn collidingNames(buffer_a: []u8, buffer_b: []u8) !struct { []const u8, []const u8 } {
    var seen: std.AutoHashMapUnmanaged(u32, u32) = .empty;
    defer seen.deinit(testing.allocator);
    try seen.ensureTotalCapacity(testing.allocator, 300_000);
    var name_buffer: [32]u8 = undefined;
    for (0..300_000) |i| {
        const name = try std.fmt.bufPrint(&name_buffer, "--c{d}", .{i});
        const gop = seen.getOrPutAssumeCapacity(custom.nameHash(name));
        if (gop.found_existing) {
            const a = try std.fmt.bufPrint(buffer_a, "--c{d}", .{gop.value_ptr.*});
            const b = try std.fmt.bufPrint(buffer_b, "--c{d}", .{i});
            return .{ a, b };
        }
        gop.value_ptr.* = @intCast(i);
    }
    return error.NoCollision;
}

fn entry(name: []const u8, value: []const u8) !CustomProperties.Entry {
    return .{ .name = try custom.Text.create(testing.allocator, name), .value = try custom.Text.create(testing.allocator, value) };
}

fn releaseEntries(entries: []const CustomProperties.Entry) void {
    for (entries) |e| {
        e.name.release();
        if (e.value) |v| v.release();
    }
}

fn lessThan(_: void, a: CustomProperties.Entry, b: CustomProperties.Entry) bool {
    return std.mem.order(u8, a.name.bytes, b.name.bytes) == .lt;
}

test "two names with one hash are each found by their bytes, in a record and through its chain" {
    var buffer_a: [32]u8 = undefined;
    var buffer_b: [32]u8 = undefined;
    const names = try collidingNames(&buffer_a, &buffer_b);
    try testing.expectEqual(custom.nameHash(names[0]), custom.nameHash(names[1]));
    var changes = [_]CustomProperties.Entry{
        try entry(names[0], "first"),
        try entry(names[1], "second"),
        try entry("--other", "x"),
    };
    defer releaseEntries(&changes);
    std.mem.sort(CustomProperties.Entry, &changes, {}, lessThan);
    const record = try CustomProperties.create(testing.allocator, null, &changes);
    defer record.release();
    try testing.expectEqualStrings("first", record.get(names[0]).?.bytes);
    try testing.expectEqualStrings("second", record.get(names[1]).?.bytes);
    try testing.expectEqualStrings("x", record.get("--other").?.bytes);
    try testing.expect(record.lookup("--absent") == .absent);
    // A child record overriding one of them: the other still comes from the
    // parent.
    var child_changes = [_]CustomProperties.Entry{try entry(names[1], "child")};
    defer releaseEntries(&child_changes);
    const child = try CustomProperties.create(testing.allocator, record, &child_changes);
    defer child.release();
    try testing.expectEqualStrings("first", child.get(names[0]).?.bytes);
    try testing.expectEqualStrings("child", child.get(names[1]).?.bytes);
}

test "lookups through the hash index agree with a scan of the chain for present and absent names, records of 1 to 600 entries" {
    var prng = std.Random.DefaultPrng.init(0x1d);
    const rand = prng.random();
    for ([_]usize{ 1, 2, 7, 16, 64, 529, 600 }) |size| {
        var changes: std.ArrayList(CustomProperties.Entry) = .empty;
        defer {
            releaseEntries(changes.items);
            changes.deinit(testing.allocator);
        }
        var buffer: [48]u8 = undefined;
        for (0..size) |i| {
            const name = try std.fmt.bufPrint(&buffer, "--color-content-primary-{d}", .{i * 3});
            try changes.append(testing.allocator, try entry(name, name[2..]));
        }
        std.mem.sort(CustomProperties.Entry, changes.items, {}, lessThan);
        const root = try CustomProperties.create(testing.allocator, null, changes.items);
        defer root.release();
        // A child changing a third of them (some to guaranteed-invalid).
        var child_changes: std.ArrayList(CustomProperties.Entry) = .empty;
        defer {
            releaseEntries(child_changes.items);
            child_changes.deinit(testing.allocator);
        }
        for (changes.items) |e| if (rand.uintLessThan(u8, 3) == 0) {
            const invalid = rand.boolean();
            try child_changes.append(testing.allocator, .{ .name = try custom.Text.create(testing.allocator, e.name.bytes), .value = if (invalid) null else try custom.Text.create(testing.allocator, "changed") });
        };
        const child = try CustomProperties.create(testing.allocator, root, child_changes.items);
        defer child.release();
        for (0..size * 3 + 3) |i| {
            const name = try std.fmt.bufPrint(&buffer, "--color-content-primary-{d}", .{i});
            // The reference: the nearest change by bytes, else the root's.
            var want: CustomProperties.Lookup = .absent;
            for (changes.items) |e| if (std.mem.eql(u8, e.name.bytes, name)) {
                want = .{ .value = e.value.? };
            };
            for (child_changes.items) |e| if (std.mem.eql(u8, e.name.bytes, name)) {
                want = if (e.value) |v| .{ .value = v } else .invalid;
            };
            const got = child.lookup(name);
            try testing.expectEqual(std.meta.activeTag(want), std.meta.activeTag(got));
            if (want == .value) try testing.expectEqualStrings(want.value.bytes, got.value.bytes);
        }
    }
}

test "a registration snapshot finds names by hash among few registrations and by bytes among many" {
    for ([_]usize{ 3, 40 }) |count| {
        var sources: std.ArrayList(css.registered_properties.Source) = .empty;
        defer sources.deinit(testing.allocator);
        var names: std.ArrayList([]u8) = .empty;
        defer {
            for (names.items) |n| testing.allocator.free(n);
            names.deinit(testing.allocator);
        }
        for (0..count) |i| {
            const name = try std.fmt.allocPrint(testing.allocator, "--reg-{d:0>3}", .{i});
            try names.append(testing.allocator, name);
            try sources.append(testing.allocator, .{ .name = name, .syntax_text = "*", .inherits = i % 2 == 0, .initial_value = null });
        }
        const snapshot = try css.registered_properties.Snapshot.create(testing.allocator, .{}, sources.items);
        defer snapshot.release();
        for (names.items, 0..) |name, i| {
            const found = snapshot.find(name) orelse return error.NotFound;
            try testing.expectEqualStrings(name, found.name);
            try testing.expectEqual(i % 2 == 0, found.inherits);
        }
        try testing.expect(snapshot.find("--reg-999") == null);
        try testing.expect(snapshot.find("--unregistered") == null);
    }
}
