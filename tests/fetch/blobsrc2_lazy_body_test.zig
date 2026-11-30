//! A body made from a file-backed Blob has no bytes in `Body.data` - they
//! are read from its lazy source - so the Zig paths that take a whole body
//! must not read that empty `data` as the body (lane blobsrc2, finding 3c).
//! Here: the HTTP cache, which would store an empty body under the file's
//! length. (http_fetch.zig's own tests cover the 307/401/421 re-extraction
//! and the network request.)

const std = @import("std");
const fetch = @import("fetch");
const cache = fetch.cache;
const Transaction = cache.Transaction;
const HeaderView = cache.HeaderView;
const InternalRequest = fetch.internal.InternalRequest;
const InternalResponse = fetch.internal.InternalResponse;
const NetworkContext = fetch.network.NetworkContext;
const Body = fetch.internal.Body;

const t0: i64 = 1_800_000_000;

const LazyFile = struct {
    refs: u32 = 1,
    const ops: Body.LazySource.Ops = .{ .retain = &retain, .release = &release, .read = &read };

    fn retain(ctx: *anyopaque) void {
        const self: *LazyFile = @ptrCast(@alignCast(ctx));
        self.refs += 1;
    }
    fn release(ctx: *anyopaque) void {
        const self: *LazyFile = @ptrCast(@alignCast(ctx));
        self.refs -= 1;
    }
    fn read(_: *anyopaque, allocator: std.mem.Allocator) Body.LazySource.ReadError![]u8 {
        return allocator.dupe(u8, "file-bytes");
    }
};

test "the HTTP cache does not store a response whose body is a file-backed Blob's, unread" {
    var network = NetworkContext.init(std.testing.allocator);
    defer network.deinit();
    try network.configure(.{ .http_cache = .{} });
    const store = network.http_cache.?;

    const request = try InternalRequest.init(std.testing.allocator, "http://a.test/file");
    defer request.deinit();
    request.network = &network;
    request.network_partition_key = try std.testing.allocator.dupe(u8, "http://top.test");

    var file: LazyFile = .{};
    const answer = try InternalResponse.init(std.testing.allocator);
    answer.status = 200;
    try answer.header_list.append("Cache-Control", "max-age=60");
    answer.body = try Body.fromLazy(std.testing.allocator, .{ .blob = &file }, .{ .ctx = &file, .ops = &LazyFile.ops }, 10);

    const view: HeaderView = .{ .author = request.header_list.iterator() };
    var begun = switch (try Transaction.begin(std.testing.allocator, request, view, t0)) {
        .network => |n| n,
        else => return error.TestExpectedNetwork,
    };
    defer begun.transaction.deinit();
    const response = try begun.transaction.afterNetwork(std.testing.allocator, request, view, answer, t0);
    defer response.deinit();
    // Stored, it would have been an empty body under the file's length.
    try std.testing.expectEqual(@as(usize, 0), store.entryCount());
    try std.testing.expect(response.body.?.lazy != null);
}
