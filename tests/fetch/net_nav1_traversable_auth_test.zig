//! Fetch HTTP-network-or-cache fetch steps 15.3 and 16: when a 401 or 407 is
//! prompted for, given the request's traversable for user prompts and its
//! use-URL-credentials flag.

const std = @import("std");
const testing = std.testing;
const fetch = @import("fetch");
const http_fetch = fetch.algorithms.http_fetch;
const InternalRequest = fetch.internal.InternalRequest;
const InternalResponse = fetch.internal.InternalResponse;
const FetchParams = fetch.internal.FetchParams;
const FetchController = fetch.internal.FetchController;
const FetchTimingInfo = fetch.internal.FetchTimingInfo;
const NetworkResponse = fetch.network.NetworkResponse;

test "step 15.3, the stated deviation (user ruling 2026-11-28): use-URL-credentials set and no credentials in the URL prompts at the first 401" {
    // The spec text would skip the prompt here and resend the same request
    // (15.4, with nothing to add at 8.21.2.3); Chrome, Firefox and Safari
    // prompt at once (http_fetch.zig, httpNetworkOrCacheFetchFinish, has the
    // evidence).
    const allocator = testing.allocator;
    var token: u8 = 0;

    const request = try InternalRequest.init(allocator, "http://example.test/protected");
    defer request.deinit();
    request.use_url_credentials = true;
    request.credentials_mode = .include;
    request.traversable_for_user_prompts = .{ .traversable = .{ .tab = 1, .window = &token } };

    const controller = try FetchController.init(allocator);
    defer controller.deinit();
    var timing = FetchTimingInfo.init(allocator);
    defer timing.deinit();
    const params = try FetchParams.init(allocator, request, controller, &timing);
    defer params.deinit();

    const raw_headers = [_]NetworkResponse.Header{
        .{ .name = "WWW-Authenticate", .value = "Basic realm=\"area\"" },
    };
    const pre = try http_fetch.wouldPrompt(allocator, params, .{}, 401, &raw_headers);
    try testing.expect(pre != null);
    defer allocator.free(pre.?.realm);
    try testing.expectEqualStrings("area", pre.?.realm);

    const unauthorized = try InternalResponse.init(allocator);
    unauthorized.status = 401;
    try unauthorized.header_list.append("WWW-Authenticate", "Basic realm=\"area\"");

    const finished = try http_fetch.httpNetworkOrCacheFetchFinish(allocator, params, .{}, unauthorized);
    switch (finished) {
        .prompt => |p| {
            defer p.deinit(allocator);
            try testing.expectEqualStrings("area", p.realm);
        },
        .response => |r| {
            r.deinit();
            return error.ExpectedPrompt;
        },
        .authentication_retry => |realm| {
            allocator.free(realm);
            return error.ExpectedPrompt;
        },
        .new_connection_retry => return error.ExpectedPrompt,
    }
}

test "step 15.3-15.4: use-URL-credentials set and credentials in the URL sends them before any prompt" {
    const allocator = testing.allocator;
    var token: u8 = 0;

    const request = try InternalRequest.init(allocator, "http://alice:secret@example.test/protected");
    defer request.deinit();
    request.use_url_credentials = true;
    request.credentials_mode = .include;
    request.traversable_for_user_prompts = .{ .traversable = .{ .tab = 1, .window = &token } };

    const controller = try FetchController.init(allocator);
    defer controller.deinit();
    var timing = FetchTimingInfo.init(allocator);
    defer timing.deinit();
    const params = try FetchParams.init(allocator, request, controller, &timing);
    defer params.deinit();

    const raw_headers = [_]NetworkResponse.Header{
        .{ .name = "WWW-Authenticate", .value = "Basic realm=\"area\"" },
    };
    const pre = try http_fetch.wouldPrompt(allocator, params, .{}, 401, &raw_headers);
    try testing.expect(pre == null);

    const unauthorized = try InternalResponse.init(allocator);
    unauthorized.status = 401;
    try unauthorized.header_list.append("WWW-Authenticate", "Basic realm=\"area\"");

    const finished = try http_fetch.httpNetworkOrCacheFetchFinish(allocator, params, .{}, unauthorized);
    switch (finished) {
        .authentication_retry => |realm| {
            defer allocator.free(realm);
            try testing.expectEqualStrings("area", realm);
        },
        .prompt => |p| {
            p.deinit(allocator);
            return error.ExpectedAuthRetry;
        },
        .response => |r| {
            r.deinit();
            return error.ExpectedAuthRetry;
        },
        .new_connection_retry => return error.ExpectedAuthRetry,
    }
}

test "step 16: a 407 prompts with a traversable, and is a network error with no-traversable (16.1)" {
    const allocator = testing.allocator;
    var token: u8 = 0;

    const request = try InternalRequest.init(allocator, "http://example.test/page");
    defer request.deinit();
    request.traversable_for_user_prompts = .{ .traversable = .{ .tab = 1, .window = &token } };

    const controller = try FetchController.init(allocator);
    defer controller.deinit();
    var timing = FetchTimingInfo.init(allocator);
    defer timing.deinit();
    const params = try FetchParams.init(allocator, request, controller, &timing);
    defer params.deinit();

    const resp407 = try InternalResponse.init(allocator);
    resp407.status = 407;
    try resp407.header_list.append("Proxy-Authenticate", "Basic realm=\"proxy\"");

    const finished = try http_fetch.httpNetworkOrCacheFetchFinish(allocator, params, .{}, resp407);
    switch (finished) {
        .prompt => |p| {
            defer p.deinit(allocator);
            try testing.expectEqualStrings("proxy", p.realm);
        },
        else => return error.ExpectedPrompt,
    }

    // With no_traversable, 407 is a network error.
    request.traversable_for_user_prompts = .no_traversable;
    const resp407_b = try InternalResponse.init(allocator);
    resp407_b.status = 407;
    try resp407_b.header_list.append("Proxy-Authenticate", "Basic realm=\"proxy\"");
    const finished_b = try http_fetch.httpNetworkOrCacheFetchFinish(allocator, params, .{}, resp407_b);
    switch (finished_b) {
        .response => |r| {
            defer r.deinit();
            try testing.expectEqual(fetch.internal.ResponseType.@"error", r.response_type);
        },
        else => return error.ExpectedNetworkError,
    }
}
