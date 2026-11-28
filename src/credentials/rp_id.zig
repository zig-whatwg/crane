//! RP IDs (WebAuthn 4, "RP ID": "a valid domain string identifying the
//! WebAuthn Relying Party"): the checks [[Create]] step 7-8 and
//! [[DiscoverFromExternalSource]] steps 6-7 make on the caller's effective
//! domain and the requested RP ID, and the WebDriver extension's "valid RP
//! ID" (11.5 step 7).
//!
//! HTML's "is a registrable domain suffix of or is equal to" is the same
//! algorithm Document.domain's setter runs (src/webidl/impls/Document.zig
//! keeps its own copy, private to that impl).

const std = @import("std");
const Allocator = std.mem.Allocator;
const url = @import("url");

/// URL "valid domain" (strict domain to ASCII, then to Unicode with no
/// errors) for a string that parses as a domain host - an IP address is a
/// host, never a domain (WebAuthn 5.1.3 step 7's note: "Only the domain
/// format of host is allowed here").
pub fn isValidDomain(allocator: Allocator, text: []const u8) Allocator.Error!bool {
    if (text.len == 0) return false;
    const host = url.host_parser.parseHost(allocator, text, false, null) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        else => return false,
    };
    defer host.deinit(allocator);
    if (host != .domain) return false;
    const ascii = url.idna.domainToASCII(allocator, text, true) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        else => return false,
    };
    allocator.free(ascii);
    return true;
}

/// HTML "is a registrable domain suffix of or is equal to":
/// `host_suffix_string` against `original_host` (a serialized host).
pub fn isRegistrableDomainSuffixOfOrEqualTo(allocator: Allocator, host_suffix_string: []const u8, original_host: []const u8) Allocator.Error!bool {
    // 1. "If hostSuffixString is the empty string, then return false."
    if (host_suffix_string.len == 0) return false;
    // 2-3. "Let hostSuffix be the result of parsing hostSuffixString. If
    // hostSuffix is failure, then return false."
    const host_suffix = url.host_parser.parseHost(allocator, host_suffix_string, false, null) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        else => return false,
    };
    defer host_suffix.deinit(allocator);
    const original = url.host_parser.parseHost(allocator, original_host, false, null) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        else => return false,
    };
    defer original.deinit(allocator);
    const suffix_serialized = try serialize(allocator, host_suffix);
    defer allocator.free(suffix_serialized);
    const original_serialized = try serialize(allocator, original);
    defer allocator.free(original_serialized);
    // 4. "If hostSuffix does not equal originalHost, then:"
    if (!std.mem.eql(u8, suffix_serialized, original_serialized)) {
        // 4.1. "If hostSuffix or originalHost is not a domain, then return
        // false."
        if (host_suffix != .domain or original != .domain) return false;
        // 4.2. "If hostSuffix, prefixed by U+002E (.), does not match the end
        // of originalHost, then return false."
        if (!endsWithDotted(original_serialized, suffix_serialized)) return false;
        // 4.3. "If any of the following are true: hostSuffix equals
        // hostSuffix's public suffix; hostSuffix, prefixed by U+002E (.),
        // matches the end of originalHost's public suffix - then return
        // false."
        // Its only failure is allocation.
        const suffix_public = url.public_suffix.getPublicSuffix(allocator, host_suffix) catch return error.OutOfMemory;
        defer if (suffix_public) |p| allocator.free(p);
        if (suffix_public) |p| if (std.mem.eql(u8, p, suffix_serialized)) return false;
        const original_public = url.public_suffix.getPublicSuffix(allocator, original) catch return error.OutOfMemory;
        defer if (original_public) |p| allocator.free(p);
        if (original_public) |p| if (endsWithDotted(p, suffix_serialized)) return false;
    }
    // 5. "Return true."
    return true;
}

fn serialize(allocator: Allocator, host: url.host.Host) Allocator.Error![]u8 {
    // Its only failure is allocation.
    return url.host_serializer.serializeHost(allocator, host) catch error.OutOfMemory;
}

fn endsWithDotted(host: []const u8, suffix: []const u8) bool {
    return host.len > suffix.len and std.mem.endsWith(u8, host, suffix) and host[host.len - suffix.len - 1] == '.';
}

test "valid domains exclude IP addresses and empty strings" {
    const a = std.testing.allocator;
    try std.testing.expect(try isValidDomain(a, "web-platform.test"));
    try std.testing.expect(try isValidDomain(a, "www1.web-platform.test"));
    try std.testing.expect(!try isValidDomain(a, ""));
    try std.testing.expect(!try isValidDomain(a, "127.0.0.1"));
    try std.testing.expect(!try isValidDomain(a, "[::1]"));
    try std.testing.expect(!try isValidDomain(a, "a b"));
}

test "registrable domain suffixes (HTML 7.1.1)" {
    const a = std.testing.allocator;
    try std.testing.expect(try isRegistrableDomainSuffixOfOrEqualTo(a, "web-platform.test", "web-platform.test"));
    try std.testing.expect(try isRegistrableDomainSuffixOfOrEqualTo(a, "web-platform.test", "www1.web-platform.test"));
    try std.testing.expect(!try isRegistrableDomainSuffixOfOrEqualTo(a, "www1.web-platform.test", "web-platform.test"));
    try std.testing.expect(!try isRegistrableDomainSuffixOfOrEqualTo(a, "test", "web-platform.test"));
    try std.testing.expect(!try isRegistrableDomainSuffixOfOrEqualTo(a, "com", "example.com"));
    try std.testing.expect(!try isRegistrableDomainSuffixOfOrEqualTo(a, "", "example.com"));
    try std.testing.expect(!try isRegistrableDomainSuffixOfOrEqualTo(a, "ample.com", "example.com"));
    try std.testing.expect(try isRegistrableDomainSuffixOfOrEqualTo(a, "example.com", "sub.example.com"));
}
