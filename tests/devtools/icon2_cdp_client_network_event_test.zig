//! Lane icon2: the CDP test client's `waitNetworkEventFor` and
//! `requestIdFor` read ONE request's Network events. A page on HTTP(S)
//! fetches its default /favicon.ico at the first idle point after load (the
//! user's ruling icon2-8, as Chrome's FaviconHandler starts after load), so
//! the first Network event after a fetch can be the favicon's: cdpt2's
//! "gap 2" and G16 and net_nav1's Item 1 and continueRequest tests took the
//! first one and read the favicon's (main's grant, 2026-11-29). Over the
//! pipe transport, the server's side written by the test: no Browser.

const std = @import("std");
const testing = std.testing;
const cdp = @import("cdp_client.zig");

/// What a page's session sends when the favicon's request starts before the
/// page's fetch of /data.json, the two interleaved; NUL-delimited, as the
/// pipe transport frames messages (--remote-debugging-pipe).
const favicon_first =
    "{\"method\":\"Network.requestWillBeSent\",\"params\":{\"requestId\":\"7.2\",\"request\":{\"url\":\"http://127.0.0.1:8000/favicon.ico\",\"method\":\"GET\"}},\"sessionId\":\"S\"}\x00" ++
    "{\"method\":\"Network.requestWillBeSentExtraInfo\",\"params\":{\"requestId\":\"7.2\",\"headers\":{\"Accept\":\"image/*\"}},\"sessionId\":\"S\"}\x00" ++
    "{\"method\":\"Network.requestWillBeSent\",\"params\":{\"requestId\":\"7.3\",\"request\":{\"url\":\"http://127.0.0.1:8000/data.json\",\"method\":\"GET\"}},\"sessionId\":\"S\"}\x00" ++
    "{\"method\":\"Network.loadingFinished\",\"params\":{\"requestId\":\"7.2\"},\"sessionId\":\"S\"}\x00" ++
    "{\"method\":\"Network.requestWillBeSentExtraInfo\",\"params\":{\"requestId\":\"7.3\",\"headers\":{\"Host\":\"127.0.0.1:8000\"}},\"sessionId\":\"S\"}\x00" ++
    "{\"method\":\"Network.responseReceived\",\"params\":{\"requestId\":\"7.3\",\"response\":{\"url\":\"http://127.0.0.1:8000/data.json\"}},\"sessionId\":\"S\"}\x00" ++
    "{\"method\":\"Network.loadingFinished\",\"params\":{\"requestId\":\"7.3\"},\"sessionId\":\"S\"}\x00";

/// A pipe client whose server side has written `messages` and closed: the
/// client reads them, then the end of the connection.
const Fixture = struct {
    client: *cdp.Client,
    /// The read end of the client's requests, which nothing reads.
    requests_read_fd: std.c.fd_t,

    fn init(messages: []const u8) !Fixture {
        var to_server: [2]std.c.fd_t = undefined;
        var from_server: [2]std.c.fd_t = undefined;
        if (std.c.pipe(&to_server) != 0) return error.PipeFailed;
        errdefer {
            _ = std.c.close(to_server[0]);
            _ = std.c.close(to_server[1]);
        }
        if (std.c.pipe(&from_server) != 0) return error.PipeFailed;
        errdefer _ = std.c.close(from_server[0]);
        {
            defer _ = std.c.close(from_server[1]);
            var written: usize = 0;
            while (written < messages.len) {
                const n = std.c.write(from_server[1], messages[written..].ptr, messages.len - written);
                if (n <= 0) return error.WriteFailed;
                written += @intCast(n);
            }
        }
        const client = try cdp.Client.openPipe(testing.allocator, from_server[0], to_server[1]);
        return .{ .client = client, .requests_read_fd = to_server[0] };
    }

    fn deinit(self: *Fixture) void {
        self.client.close();
        _ = std.c.close(self.requests_read_fd);
    }
};

test "requestIdFor names the request whose URL ends in the path, past another request's events" {
    var fixture = try Fixture.init(favicon_first);
    defer fixture.deinit();
    var id_buffer: [16]u8 = undefined;
    try testing.expectEqualStrings("7.3", try fixture.client.requestIdFor("/data.json", &id_buffer));
}

test "waitNetworkEventFor reads the request's own events by requestId; the other request's stay queued, in order" {
    var fixture = try Fixture.init(favicon_first);
    defer fixture.deinit();
    const client = fixture.client;
    var id_buffer: [16]u8 = undefined;
    const id = try client.requestIdFor("/data.json", &id_buffer);

    const finished = try client.waitNetworkEventFor("Network.loadingFinished", .{ .request_id = id });
    defer finished.deinit();
    try testing.expectEqualStrings("7.3", cdp.stringAt(finished.value, "params.requestId").?);
    const extra = try client.waitNetworkEventFor("Network.requestWillBeSentExtraInfo", .{ .request_id = id });
    defer extra.deinit();
    try testing.expectEqualStrings("127.0.0.1:8000", cdp.stringAt(extra.value, "params.headers.Host").?);

    // The favicon's three events were passed by, not dropped.
    inline for (.{ "Network.requestWillBeSent", "Network.requestWillBeSentExtraInfo", "Network.loadingFinished" }) |method| {
        const passed = try client.waitEvent(method);
        defer passed.deinit();
        try testing.expectEqualStrings("7.2", cdp.stringAt(passed.value, "params.requestId").?);
    }
}

test "waitNetworkEventFor's url_suffix matches a request's URL and a response's" {
    var fixture = try Fixture.init(favicon_first);
    defer fixture.deinit();
    const client = fixture.client;
    const received = try client.waitNetworkEventFor("Network.responseReceived", .{ .url_suffix = "/data.json" });
    defer received.deinit();
    try testing.expectEqualStrings("7.3", cdp.stringAt(received.value, "params.requestId").?);
    // Read from the queue: the favicon's requestWillBeSent came first.
    const favicon = try client.waitNetworkEventFor("Network.requestWillBeSent", .{ .url_suffix = "/favicon.ico" });
    defer favicon.deinit();
    try testing.expectEqualStrings("7.2", cdp.stringAt(favicon.value, "params.requestId").?);
}

test "waitNetworkEventFor never answers with another request's event: no match before the connection ends is ConnectionClosed" {
    var fixture = try Fixture.init(favicon_first);
    defer fixture.deinit();
    try testing.expectError(error.ConnectionClosed, fixture.client.waitNetworkEventFor("Network.loadingFinished", .{ .request_id = "9.9" }));
}
