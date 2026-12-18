//! A request its client made while handling user input takes the urgent
//! connection class (GitHub #560, lane net10, [ruling net10-3]): "populate
//! request from client" carries the client's word (RequestClient.
//! handling_user_input, a Window dispatching a trusted user-input event)
//! into the request, and the request the network is handed asks for an
//! urgent slot (NetworkRequest.urgent_start), as a top-level navigation's
//! has since #523. Keepalive requests and child navigations do not; a
//! CORS preflight for an urgent request is urgent too.
//!
//! Driven in the fetch job by hand: the `.network` step's request is read,
//! never sent.
const std = @import("std");
const testing = std.testing;
const fetch = @import("fetch");
const FetchJob = fetch.algorithms.FetchJob;
const InternalRequest = fetch.internal.InternalRequest;
const populateRequestFromClient = fetch.internal.populateRequestFromClient;

const allocator = testing.allocator;

fn request(url: []const u8) !*InternalRequest {
    const r = try InternalRequest.init(allocator, url);
    errdefer r.deinit();
    try r.setOrigin("http://a.test");
    return r;
}

/// Whether the request `r`'s first network step hands the network asks for
/// an urgent slot.
fn urgentOnTheWire(r: *InternalRequest) !bool {
    const job = try FetchJob.create(allocator, r, false, .{});
    defer job.destroy();
    const step = try job.start();
    return switch (step) {
        .network => |needed| needed.request.urgent_start,
        else => error.TestExpectedANetworkStep,
    };
}

test "net10 user input: a request whose client is handling user input asks for an urgent slot; one whose client is not, does not" {
    {
        const r = try request("http://a.test/clicked");
        defer r.deinit();
        try populateRequestFromClient(r, .{ .handling_user_input = true });
        try testing.expect(r.urgent_start);
        try testing.expect(try urgentOnTheWire(r));
    }
    {
        const r = try request("http://a.test/timer");
        defer r.deinit();
        try populateRequestFromClient(r, .{});
        try testing.expect(!r.urgent_start);
        try testing.expect(!try urgentOnTheWire(r));
    }
}

test "net10 user input: a keepalive request stays ordinary though its client handles user input" {
    const r = try request("http://a.test/beacon");
    defer r.deinit();
    r.keepalive = true;
    try populateRequestFromClient(r, .{ .handling_user_input = true });
    // sendBeacon, a ping, a report: nobody waits for their answers.
    try testing.expect(!try urgentOnTheWire(r));
}

test "net10 user input: a child navigable's navigation stays within the six; a top-level one is urgent as #523 made it" {
    {
        const r = try request("http://a.test/frame.html");
        defer r.deinit();
        r.mode = .navigate;
        r.destination = .iframe;
        try populateRequestFromClient(r, .{ .handling_user_input = true });
        try testing.expect(!try urgentOnTheWire(r));
    }
    {
        const r = try request("http://a.test/next.html");
        defer r.deinit();
        r.mode = .navigate;
        r.destination = .document;
        try testing.expect(try urgentOnTheWire(r));
    }
}

test "net10 user input: the flag survives a clone (a Request's clone, a redirect's request)" {
    const r = try request("http://a.test/clicked");
    defer r.deinit();
    try populateRequestFromClient(r, .{ .handling_user_input = true });
    const copy = try r.clone();
    defer copy.deinit();
    try testing.expect(copy.urgent_start);
}

test "net10 user input: the CORS preflight of an urgent request is urgent too - it is the request's first round trip" {
    const r = try request("http://b.test/api");
    defer r.deinit();
    r.mode = .cors;
    try r.setMethod("PUT");
    r.use_cors_preflight = true;
    try populateRequestFromClient(r, .{ .handling_user_input = true });
    const job = try FetchJob.create(allocator, r, false, .{});
    defer job.destroy();
    const step = try job.start();
    switch (step) {
        .network => |needed| {
            try testing.expectEqualStrings("OPTIONS", needed.request.method);
            try testing.expect(needed.request.urgent_start);
        },
        else => return error.TestExpectedAPreflight,
    }
}
