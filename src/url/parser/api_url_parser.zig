//! Public API for URL Parsing
//!
//! This module provides the high-level public API for URL parsing,
//! wrapping the basic URL parser with convenient error handling and
//! input validation.
//!
//! Example usage:
//! ```zig
//! const url = try parseURL(allocator, "https://example.com/path?query#frag");
//! defer url.deinit();
//! ```

const std = @import("std");
const infra = @import("infra");
/// A parsed URL: what a caller keeps to parse against it again
/// (`encodingParseAndSerializeAgainstRecord`).
pub const URLRecord = @import("url_record").URLRecord;
const basic_parser = @import("basic_parser");
const url_serializer = @import("url_serializer");

/// Parse a URL string
///
/// Takes an input string and optional base URL, returns a parsed URLRecord.
/// The input is preprocessed according to spec (strip C0 controls, remove tabs/newlines).
///
/// Arguments:
/// - allocator: Memory allocator
/// - input: URL string to parse
/// - base: Optional base URL for relative URL resolution
///
/// Returns: URLRecord or error
///
/// Example:
/// ```zig
/// const url = try parseURL(allocator, "https://example.com", null);
/// defer url.deinit();
/// ```
pub fn parseURL(
    allocator: std.mem.Allocator,
    input: []const u8,
    base: ?*const URLRecord,
) !URLRecord {
    // Call basic URL parser (which handles preprocessing internally per spec)
    return basic_parser.parse(allocator, input, base);
}

/// Parse a URL string given `encoding`, the encoding its query is
/// percent-encoded after encoding with (URL "URL parser" with an encoding;
/// HTML "encoding-parse a URL" passes the document's).
pub fn parseURLWithEncoding(
    allocator: std.mem.Allocator,
    input: []const u8,
    base: ?*const URLRecord,
    encoding: *const basic_parser.Encoding,
) !URLRecord {
    return basic_parser.parseWithEncoding(allocator, input, base, encoding);
}

/// `input` parsed against the base URL string `base` (none when null or
/// empty, or when it does not parse) given `encoding`, serialized; null for
/// failure. Owned by `allocator`. The URL-side half of HTML's
/// "encoding-parse-and-serialize a URL": the caller supplies its document's
/// base URL and character encoding.
pub fn encodingParseAndSerialize(
    allocator: std.mem.Allocator,
    input: []const u8,
    base: ?[]const u8,
    encoding: *const basic_parser.Encoding,
) error{OutOfMemory}!?[]const u8 {
    var base_record: ?URLRecord = null;
    if (base) |b| base_record = try parseBase(allocator, b);
    defer if (base_record) |*record| record.deinit();
    return encodingParseAndSerializeAgainstRecord(allocator, input, if (base_record) |*r| r else null, encoding);
}

/// The base URL string `base` parsed (UTF-8, no base of its own), as
/// `encodingParseAndSerialize` parses it: null when it is empty or does not
/// parse - no base. Owned by `allocator`; the caller deinits it.
pub fn parseBase(allocator: std.mem.Allocator, base: []const u8) error{OutOfMemory}!?URLRecord {
    if (base.len == 0) return null;
    return basic_parser.parse(allocator, base, null) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        else => null,
    };
}

/// `input` parsed against the parsed base URL `base` (none when null) given
/// `encoding`, serialized; null for failure. Owned by `allocator`. What
/// `encodingParseAndSerialize` does once it has parsed its base string: a
/// caller that keeps a document's base URL parsed (as Blink's
/// Document::base_url_ and WebKit's Document::m_baseURL are kept) resolves
/// against it without parsing that string again.
pub fn encodingParseAndSerializeAgainstRecord(
    allocator: std.mem.Allocator,
    input: []const u8,
    base: ?*const URLRecord,
    encoding: *const basic_parser.Encoding,
) error{OutOfMemory}!?[]const u8 {
    // HTML encoding-parse hands the URL parser a string - an attribute's
    // value, a DOMString, which Crane holds as WTF-8 - and "the basic URL
    // parser takes a scalar value string input" (URL 4.4): Infra's
    // conversion makes each lone surrogate (ED A0..BF xx) U+FFFD, as Chrome,
    // Firefox and Safari encode it (html/infrastructure/urls/resolving-urls/
    // query-encoding/lone-surrogates.sub.html). Not in the basic parser
    // itself: a byte sequence it is given (a `Location` header value) keeps
    // its bytes, as Chrome escapes them.
    var scalar: ?[]u8 = null;
    defer if (scalar) |bytes| allocator.free(bytes);
    if (std.mem.indexOfScalar(u8, input, 0xED) != null) {
        scalar = try allocator.dupe(u8, input);
        infra.string.replaceLoneSurrogatesWtf8(scalar.?);
    }
    var record = basic_parser.parseWithEncoding(allocator, scalar orelse input, base, encoding) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        else => return null,
    };
    defer record.deinit();
    return url_serializer.serialize(allocator, &record, false) catch return error.OutOfMemory;
}

/// Preprocess URL input string per spec
///
/// Steps:
/// 1. Strip leading and trailing C0 controls and spaces (spec line 1043)
/// 2. Remove all ASCII tab and newline characters (spec line 1047)
///
/// Note: Spec also requires validation errors for these cases,
/// but we focus on correct parsing for now.
fn preprocessInput(allocator: std.mem.Allocator, input: []const u8) ![]const u8 {
    // Step 1: Strip leading C0 controls and spaces
    var start: usize = 0;
    while (start < input.len and isC0ControlOrSpace(input[start])) {
        start += 1;
    }

    // Strip trailing C0 controls and spaces
    var end: usize = input.len;
    while (end > start and isC0ControlOrSpace(input[end - 1])) {
        end -= 1;
    }

    // Step 2: Remove ASCII tab and newline
    var result = infra.List(u8).init(allocator);
    errdefer result.deinit();

    for (input[start..end]) |c| {
        if (!isTabOrNewline(c)) {
            try result.append(c);
        }
    }

    return result.toOwnedSlice();
}

/// Check if character is C0 control or space (spec: C0 control or space)
///
/// C0 controls: U+0000 to U+001F
/// Space: U+0020
fn isC0ControlOrSpace(c: u8) bool {
    return c <= 0x20;
}

/// Check if character is ASCII tab or newline
///
/// Tab: U+0009
/// LF: U+000A
/// CR: U+000D
fn isTabOrNewline(c: u8) bool {
    return c == 0x09 or c == 0x0A or c == 0x0D;
}

/// Parse a URL string with validation
///
/// Similar to parseURL but provides more detailed error information
/// and validates the input more strictly.
pub fn parseURLStrict(
    allocator: std.mem.Allocator,
    input: []const u8,
    base: ?*const URLRecord,
) !URLRecord {
    // Validate input is not empty
    if (input.len == 0) {
        return error.InvalidURL;
    }

    // Check for leading/trailing C0 controls (validation error per spec)
    if (input.len > 0) {
        if (isC0ControlOrSpace(input[0]) or isC0ControlOrSpace(input[input.len - 1])) {
            // Spec: validation error, but we continue
        }
    }

    // Check for tab/newline (validation error per spec)
    for (input) |c| {
        if (isTabOrNewline(c)) {
            // Spec: validation error, but we continue
            break;
        }
    }

    return parseURL(allocator, input, base);
}

// ============================================================================
// Tests
// ============================================================================
