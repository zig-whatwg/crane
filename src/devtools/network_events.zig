//! The Network domain's event builders (lane cdpworker1, F3c; GH #87):
//! what a request, its response head and its headers look like in
//! Network.requestWillBeSent, responseReceived and their ExtraInfo
//! events, built from fetch's records alone - no session, no Browser, no
//! thread. The page sessions' observer (fetch_observer.zig) and the worker
//! sessions' (worker_fetch_observer.zig) both build their events with them,
//! so a worker's request reads exactly as a page's does. Moved here from
//! fetch_observer.zig unchanged.

const std = @import("std");
const Allocator = std.mem.Allocator;
const fetch = @import("fetch");
const platform = @import("platform");
const protocol = @import("protocol/root.zig");
const network_resources = @import("network_resources.zig");

const InternalRequest = fetch.internal.InternalRequest;
const InternalResponse = fetch.internal.InternalResponse;
const N = protocol.Network;

/// A response's head, OWNED copies.
pub const Head = struct {
    url: []u8,
    status: u16,
    status_text: []u8,
    headers: std.json.ObjectMap,
    mime_type: []u8,
    charset: []u8,
    /// The HTTP version it came over; null for a response that did not.
    http_version: ?fetch.network.HttpVersion = null,

    pub fn of(allocator: Allocator, response: *const InternalResponse) !Head {
        var headers: std.json.ObjectMap = .empty;
        errdefer freeHeaders(allocator, &headers);
        for (response.header_list.entries.items) |h| try putHeader(allocator, &headers, h.name, h.value);
        sortHeaders(&headers);
        const url = try allocator.dupe(u8, if (response.url_list.items.len > 0) response.url_list.items[response.url_list.items.len - 1] else "");
        errdefer allocator.free(url);
        const status_text = try allocator.dupe(u8, response.status_message);
        errdefer allocator.free(status_text);
        const content_type = headerOf(&headers, "content-type");
        const mime = try allocator.dupe(u8, if (content_type) |v| essence(v) else "");
        errdefer allocator.free(mime);
        const charset = try allocator.dupe(u8, if (content_type) |v| charsetOf(v) else "");
        return .{ .url = url, .status = response.status, .status_text = status_text, .headers = headers, .mime_type = mime, .charset = charset, .http_version = response.http_version };
    }

    pub fn deinit(self: *Head, allocator: Allocator) void {
        allocator.free(self.url);
        allocator.free(self.status_text);
        allocator.free(self.mime_type);
        allocator.free(self.charset);
        freeHeaders(allocator, &self.headers);
    }

    pub fn toResponse(self: *const Head, encoded_length: f64) N.Response {
        return .{
            .url = self.url,
            .status = self.status,
            .statusText = self.status_text,
            .headers = .{ .object = self.headers },
            .mimeType = self.mime_type,
            .charset = self.charset,
            .connectionReused = false,
            .connectionId = 0,
            .encodedDataLength = encoded_length,
            .securityState = securityStateOf(self.url),
            .protocol = protocolOf(self.url, self.http_version),
        };
    }
};

/// Network.Response.protocol. A response that came over HTTP names the
/// version it came over - its ALPN protocol or its connection's version
/// (net::HttpConnectionInfoToString: "http/1.0", "http/1.1", "h2", "h3";
/// Chrome 157 says "http/1.0" for an HTTP/1.0 server, lane tpw's probe,
/// tmp/plans/tpw-evidence/netprobe-chrome157.txt). One that did not names
/// its URL's scheme: Blink's InspectorNetworkAgent (BuildObjectForResource
/// Response) takes response.CurrentRequestUrl().Protocol() when there is no
/// ALPN protocol and the response is not HTTP - Chrome 157 (CDP probe, lane
/// tpg): "data" for a data: document, script, image, fetch() and XHR,
/// "file" for a file: document and its subresources, "blob" for a blob:
/// fetch.
pub fn protocolOf(url: []const u8, http_version: ?fetch.network.HttpVersion) []const u8 {
    if (http_version) |version| return switch (version) {
        .http_1_0 => "http/1.0",
        .http_1_1 => "http/1.1",
        .http_2 => "h2",
        .http_3 => "h3",
    };
    const colon = std.mem.indexOfScalar(u8, url, ':') orelse return "http/1.1";
    const scheme = url[0..colon];
    // An HTTP(S) response with no version told (made here: the HTTP cache's,
    // a fulfilled one) keeps HTTP/1.1.
    if (std.ascii.eqlIgnoreCase(scheme, "http") or std.ascii.eqlIgnoreCase(scheme, "https")) return "http/1.1";
    return scheme;
}

/// Whether Blink would serve `request` as static data from its memory
/// cache: a data: URL of a resource its ResourceFetcher loads - a script, a
/// stylesheet, an image, a font - never a raw one (fetch(), XHR) or a
/// navigation. ResourceFetcher::ResourceForStaticData makes the resource
/// from the URL itself and the load reports probe::MarkResourceAsCached, so
/// DevTools hears Network.requestServedFromCache before responseReceived,
/// and loadingFinished's encodedDataLength is 0 (Chrome 157, CDP probe, lane
/// tpg: a data: script, stylesheet and image - parser-inserted or not - do;
/// fetch() and XHR of a data: URL, and a data: document, do not).
pub fn isStaticData(request: *const InternalRequest) bool {
    if (request.mode == .navigate) return false;
    if (!std.ascii.startsWithIgnoreCase(request.currentUrl(), "data:")) return false;
    return switch (request.destination) {
        .script, .style, .image, .font => true,
        else => false,
    };
}

pub fn freeHeaders(allocator: Allocator, headers: *std.json.ObjectMap) void {
    var it = headers.iterator();
    while (it.next()) |e| {
        allocator.free(e.key_ptr.*);
        allocator.free(e.value_ptr.string);
    }
    headers.deinit(allocator);
}

/// A header of a Network.Headers object, by name in any case.
pub fn headerOf(headers: *const std.json.ObjectMap, name: []const u8) ?[]const u8 {
    var it = headers.iterator();
    while (it.next()) |e| if (std.ascii.eqlIgnoreCase(e.key_ptr.*, name)) return e.value_ptr.string;
    return null;
}

/// A response's (and an ExtraInfo event's) Headers object in Chrome's
/// order: by name, byte by byte - Chrome builds them as a base::Value::Dict,
/// a flat_map sorted by key (content/browser/devtools/protocol/
/// network_handler.cc BuildResponseHeaders / GetRawHeaders; BSD-3 -
/// reproduced, not copied). requestWillBeSent's request headers keep their
/// order (Blink's HTTPHeaderMap, which no client can rely on either).
pub fn sortHeaders(headers: *std.json.ObjectMap) void {
    const ByName = struct {
        keys: []const []const u8,
        pub fn lessThan(ctx: @This(), a: usize, b: usize) bool {
            return std.mem.lessThan(u8, ctx.keys[a], ctx.keys[b]);
        }
    };
    headers.sort(ByName{ .keys = headers.keys() });
}

/// Headers as CDP's Network.Headers object: a name seen twice is joined
/// with "\n", as Chrome's HeadersToDictionary joins them.
pub fn putHeader(allocator: Allocator, headers: *std.json.ObjectMap, name: []const u8, value: []const u8) !void {
    if (headers.getPtr(name)) |existing| {
        const joined = try std.mem.concat(allocator, u8, &.{ existing.string, "\n", value });
        allocator.free(existing.string);
        existing.* = .{ .string = joined };
        return;
    }
    const key = try allocator.dupe(u8, name);
    errdefer allocator.free(key);
    const copy = try allocator.dupe(u8, value);
    errdefer allocator.free(copy);
    try headers.put(allocator, key, .{ .string = copy });
}

pub fn essence(content_type: []const u8) []const u8 {
    const end = std.mem.indexOfScalar(u8, content_type, ';') orelse content_type.len;
    return std.mem.trim(u8, content_type[0..end], " \t");
}

/// A Content-Type's charset parameter, unquoted ("" for none).
pub fn charsetOf(content_type: []const u8) []const u8 {
    var it = std.mem.splitScalar(u8, content_type, ';');
    _ = it.next();
    while (it.next()) |param| {
        const p = std.mem.trim(u8, param, " \t");
        const eq = std.mem.indexOfScalar(u8, p, '=') orelse continue;
        if (!std.ascii.eqlIgnoreCase(std.mem.trim(u8, p[0..eq], " \t"), "charset")) continue;
        return std.mem.trim(u8, p[eq + 1 ..], " \t\"");
    }
    return "";
}

pub fn securityStateOf(url: []const u8) protocol.Security.SecurityState {
    if (std.mem.startsWith(u8, url, "https:") or std.mem.startsWith(u8, url, "wss:")) return .secure;
    if (std.mem.startsWith(u8, url, "http:") or std.mem.startsWith(u8, url, "ws:")) return .insecure;
    return .neutral;
}

pub fn monotonicSeconds() f64 {
    return @as(f64, @floatFromInt(platform.monotonicNow().ns)) / std.time.ns_per_s;
}

pub fn wallSeconds() f64 {
    return @as(f64, @floatFromInt(platform.wallNow().ns_since_epoch)) / std.time.ns_per_s;
}

pub fn resourceTypeOf(request: *const InternalRequest) N.ResourceType {
    if (request.mode == .navigate) return .Document;
    // Chrome 157 reports both <link rel="icon"> and default /favicon.ico as
    // ResourceType "Other" (Blink RequestContextType::FAVICON -> InspectorPageAgent).
    if (request.is_favicon) return .Other;
    if (request.initiator_type) |t| switch (t) {
        .xmlhttprequest => return .XHR,
        // fetch() of a data: URL is "Other" in Chrome 157, an XHR of one
        // "XHR" (lane tpw's CDP probe, tmp/plans/tpw-evidence/
        // netprobe-chrome157.txt: requestWillBeSent and responseReceived
        // both).
        .fetch => return if (isDataUrl(request)) .Other else .Fetch,
        .beacon, .ping => return .Ping,
        else => {},
    };
    return switch (request.destination) {
        .document, .iframe, .frame => .Document,
        .style => .Stylesheet,
        .image => .Image,
        .audio, .video => .Media,
        .font => .Font,
        .script, .worker, .sharedworker, .serviceworker, .audioworklet, .paintworklet => .Script,
        .track => .TextTrack,
        .manifest => .Manifest,
        .report => .CSPViolationReport,
        .empty => .Fetch,
        else => .Other,
    };
}

pub fn isDataUrl(request: *const InternalRequest) bool {
    const url = request.getUrl();
    return url.len >= 5 and std.ascii.eqlIgnoreCase(url[0..5], "data:");
}

pub fn referrerPolicyOf(request: *const InternalRequest) @FieldType(N.Request, "referrerPolicy") {
    return switch (request.referrer_policy) {
        .no_referrer => .@"no-referrer",
        .no_referrer_when_downgrade => .@"no-referrer-when-downgrade",
        .same_origin => .@"same-origin",
        .origin => .origin,
        .strict_origin => .@"strict-origin",
        .origin_when_cross_origin => .@"origin-when-cross-origin",
        .unsafe_url => .@"unsafe-url",
        // The empty policy is the default: strict-origin-when-cross-origin.
        .empty, .strict_origin_when_cross_origin => .@"strict-origin-when-cross-origin",
    };
}

/// The bytes of the request's body, when it has them (a stream body has
/// none to report).
pub fn postBytesOf(request: *const InternalRequest) ?[]const u8 {
    const body = request.body orelse return null;
    return switch (body) {
        .body => |b| b.getBytes(),
        else => null,
    };
}

/// The Network.Request of `request`, its strings in `arena`. Its post data
/// as Blink's BuildObjectForResourceRequest gives it: hasPostData for any
/// body, postData (UTF-8, Latin-1 fallback) and postDataEntries for a body
/// of bytes no longer than `max_post_data` (0: any).
pub fn requestOf(arena: Allocator, request: *const InternalRequest, max_post_data: u64) !N.Request {
    var headers: std.json.ObjectMap = .empty;
    for (request.header_list.entries.items) |h| try putHeader(arena, &headers, h.name, h.value);
    const url = request.currentUrl();
    const hash = std.mem.indexOfScalar(u8, url, '#');
    var result: N.Request = .{
        .url = if (hash) |at| url[0..at] else url,
        .urlFragment = if (hash) |at| url[at..] else null,
        .method = request.method,
        .headers = .{ .object = headers },
        .initialPriority = if (request.mode == .navigate or request.destination == .style) .VeryHigh else if (request.destination == .script) .High else .Low,
        .referrerPolicy = referrerPolicyOf(request),
        .hasPostData = if (request.body != null) true else null,
    };
    if (postBytesOf(request)) |bytes| if (bytes.len > 0 and (max_post_data == 0 or bytes.len <= max_post_data)) {
        const text = try network_resources.reportedBody(arena, bytes, "text/plain", "");
        result.postData = text.text;
        const entries = try arena.alloc(N.PostDataEntry, 1);
        entries[0] = .{ .bytes = try network_resources.base64(arena, bytes) };
        result.postDataEntries = entries;
    };
    return result;
}

/// A URL's host and port, as the Host header names them (RFC 9110 7.2).
pub fn hostOf(url: []const u8) ?[]const u8 {
    const scheme_end = std.mem.indexOf(u8, url, "://") orelse return null;
    const rest = url[scheme_end + 3 ..];
    const end = std.mem.indexOfAny(u8, rest, "/?#") orelse rest.len;
    const authority = rest[0..end];
    const at = std.mem.lastIndexOfScalar(u8, authority, '@');
    const host = if (at) |i| authority[i + 1 ..] else authority;
    return if (host.len > 0) host else null;
}

/// The IP address space of the server's address (Private Network Access:
/// loopback, private ranges, the rest public).
pub fn addressSpaceOf(ip: ?[]const u8) N.IPAddressSpace {
    const address = ip orelse return .Unknown;
    if (std.mem.startsWith(u8, address, "127.") or std.mem.eql(u8, address, "::1")) return .Loopback;
    if (std.mem.startsWith(u8, address, "10.") or std.mem.startsWith(u8, address, "192.168.") or std.mem.startsWith(u8, address, "169.254.") or
        std.mem.startsWith(u8, address, "fc") or std.mem.startsWith(u8, address, "fd") or std.mem.startsWith(u8, address, "fe80:"))
    {
        return .Local;
    }
    if (std.mem.startsWith(u8, address, "172.")) {
        const second = std.fmt.parseInt(u8, std.mem.sliceTo(address[4..], '.'), 10) catch return .Public;
        if (second >= 16 and second <= 31) return .Local;
    }
    return .Public;
}
