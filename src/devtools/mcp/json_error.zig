//! JSON.parse's SyntaxError messages, as V8 writes them (lane mcp4, queue
//! item 37). chrome-devtools-mcp v1.13.0 parses two of its tools' string
//! parameters with JSON.parse under Node - execute_3p_developer_tool's
//! `params` (jsonObjectTransform, src/tools/ToolDefinition.ts) and emulate's
//! `extraHttpHeaders` (headerStringTransform, src/tools/emulation.ts) - and
//! answers a malformed one with the SyntaxError's message. Crane's MCP
//! server parses with std.json, so this module finds the first error the way
//! V8's JsonParser does and writes V8's message for it.
//!
//! Translated from V8 14.1.146.11 (the V8 of Node v25.2.1, which runs the
//! reference server on the differential's host: `node -p
//! process.versions.v8` printed 14.1.146.11-node.14 on chat.local,
//! 2026-12-01; 13.6.233.10's error path is the same): src/json/json-parser.cc - JsonParser's
//! ParseJson, ParseJsonValueRecursive, ParseJsonObject, ParseJsonArray,
//! ScanLiteral, ParseJsonNumberAsDoubleOrSmi, ScanJsonString,
//! ScanUnicodeCharacter, ReportUnexpectedCharacter, ReportUnexpectedToken,
//! LookUpErrorMessageForJsonToken, GetErrorMessageWithEllipses,
//! IsSpecialString, CalculateFileLocation, and the one-character token and
//! scan-flag tables - and src/common/message-template.h (the JsonParse*
//! templates). Copyright 2016 the V8 project authors; BSD-3-Clause, notice
//! in THIRD_PARTY_NOTICES.md. https://github.com/v8/v8/blob/14.1.146.11/src/json/json-parser.cc
//!
//! Only the error path is kept: values are checked, never built. V8 parses
//! deep nesting iteratively once its stack check trips (ParseJsonValue);
//! this translation is iterative throughout, with the same error points.
//! Positions, columns and the context excerpt count UTF-16 code units, as
//! the JavaScript string V8 parses does.

const std = @import("std");
const Allocator = std.mem.Allocator;

/// V8's JSON.parse(text) SyntaxError message for `text` (UTF-8, as the
/// MCP argument arrived), or null when JSON.parse would accept it.
pub fn parseError(arena: Allocator, text: []const u8) Allocator.Error!?[]const u8 {
    const units = try toUtf16(arena, text);
    var parser: Parser = .{ .arena = arena, .source = units };
    parser.parseJson() catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        error.Syntax => return parser.message,
    };
    return null;
}

/// `text` as the UTF-16 code units of the JavaScript string the client's
/// JSON string decoded to (WTF-8 keeps a lone surrogate an escape made);
/// bytes that are not WTF-8 count one unit each, as U+FFFD would.
fn toUtf16(arena: Allocator, text: []const u8) Allocator.Error![]const u16 {
    const units = std.unicode.wtf8ToWtf16LeAlloc(arena, text) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        error.InvalidWtf8 => blk: {
            var list: std.ArrayList(u16) = .empty;
            var i: usize = 0;
            while (i < text.len) {
                const len: usize = std.unicode.utf8ByteSequenceLength(text[i]) catch 0;
                const cp: ?u21 = if (len != 0 and i + len <= text.len) std.unicode.utf8Decode(text[i .. i + len]) catch null else null;
                if (cp) |code_point| {
                    if (code_point >= 0x10000) {
                        const v = code_point - 0x10000;
                        try list.append(arena, @intCast(0xd800 + (v >> 10)));
                        try list.append(arena, @intCast(0xdc00 + (v & 0x3ff)));
                    } else {
                        try list.append(arena, @intCast(code_point));
                    }
                    i += len;
                } else {
                    try list.append(arena, 0xfffd);
                    i += 1;
                }
            }
            for (list.items) |*u| u.* = std.mem.nativeToLittle(u16, u.*);
            break :blk try list.toOwnedSlice(arena);
        },
    };
    for (units) |*u| u.* = std.mem.littleToNative(u16, u.*);
    return units;
}

/// JsonToken (json-parser.h).
const Token = enum { number, string, lbrace, rbrace, lbrack, rbrack, true_literal, false_literal, null_literal, whitespace, colon, comma, illegal, eos };

/// The JsonParse* message templates (message-template.h); `%` is filled by
/// position, line and column in that order.
const Template = enum {
    unexpected_eos,
    unexpected_token_number,
    unexpected_token_string,
    unterminated_string,
    expected_prop_name_or_rbrace,
    expected_comma_or_rbrack,
    expected_comma_or_rbrace,
    expected_double_quoted_property_name,
    exponent_part_missing_number,
    expected_colon_after_property_name,
    unterminated_fractional_number,
    unexpected_non_white_space_character,
    bad_escaped_character,
    bad_control_character,
    bad_unicode_escape,
    no_number_after_minus_sign,

    /// The template's text before " in JSON at position ..." (" at
    /// position ..." for the non-whitespace one; kJsonParseUnexpectedEOS
    /// has no position).
    fn lead(self: Template) []const u8 {
        return switch (self) {
            .unexpected_eos => "Unexpected end of JSON input",
            .unexpected_token_number => "Unexpected number",
            .unexpected_token_string => "Unexpected string",
            .unterminated_string => "Unterminated string",
            .expected_prop_name_or_rbrace => "Expected property name or '}'",
            .expected_comma_or_rbrack => "Expected ',' or ']' after array element",
            .expected_comma_or_rbrace => "Expected ',' or '}' after property value",
            .expected_double_quoted_property_name => "Expected double-quoted property name",
            .exponent_part_missing_number => "Exponent part is missing a number",
            .expected_colon_after_property_name => "Expected ':' after property name",
            .unterminated_fractional_number => "Unterminated fractional number",
            .unexpected_non_white_space_character => "Unexpected non-whitespace character after JSON",
            .bad_escaped_character => "Bad escaped character",
            .bad_control_character => "Bad control character in string literal",
            .bad_unicode_escape => "Bad Unicode escape",
            .no_number_after_minus_sign => "No number after minus sign",
        };
    }
};

/// kEndOfString: what CurrentCharacter answers past the end.
const end_of_string: i32 = -1;

/// kMaxContextCharacters, kMinOriginalSourceLengthForContext.
const max_context_characters = 10;
const min_original_source_length_for_context = max_context_characters * 2 + 1;

/// GetOneCharJsonToken: the token a character starts (0x00..0xFF; any
/// other character is ILLEGAL, GetTokenForCharacter).
fn oneCharToken(c: i32) Token {
    if (c < 0 or c > 0xff) return .illegal;
    return switch (@as(u8, @intCast(c))) {
        '"' => .string,
        '0'...'9', '-' => .number,
        '[' => .lbrack,
        '{' => .lbrace,
        ']' => .rbrack,
        '}' => .rbrace,
        't' => .true_literal,
        'f' => .false_literal,
        'n' => .null_literal,
        ' ', '\t', '\r', '\n' => .whitespace,
        ':' => .colon,
        ',' => .comma,
        else => .illegal,
    };
}

fn isDecimalDigit(c: i32) bool {
    return c >= '0' and c <= '9';
}

/// GetJsonScanFlags' NumberPartField.
fn isNumberPart(c: i32) bool {
    return isDecimalDigit(c) or c == '.' or c == 'e' or c == 'E' or c == '-' or c == '+';
}

/// GetJsonScanFlags' MayTerminateStringField (two-byte characters above
/// 0xFF never terminate).
fn mayTerminateString(c: u16) bool {
    return c < 0x20 or c == '"' or c == '\\';
}

/// base::HexValue.
fn hexValue(c: i32) i32 {
    return switch (c) {
        '0'...'9' => c - '0',
        'a'...'f' => c - 'a' + 10,
        'A'...'F' => c - 'A' + 10,
        else => -1,
    };
}

const Container = enum { object, array };

const Parser = struct {
    arena: Allocator,
    source: []const u16,
    cursor: usize = 0,
    /// next_: the token SkipWhitespace found.
    next: Token = .eos,
    message: []const u8 = "",

    const Error = error{ Syntax, OutOfMemory };

    fn isAtEnd(self: *const Parser) bool {
        return self.cursor >= self.source.len;
    }

    fn advance(self: *Parser) void {
        self.cursor += 1;
    }

    fn currentCharacter(self: *const Parser) i32 {
        if (self.isAtEnd()) return end_of_string;
        return self.source[self.cursor];
    }

    fn nextCharacter(self: *Parser) i32 {
        self.advance();
        return self.currentCharacter();
    }

    fn skipWhitespace(self: *Parser) void {
        while (self.cursor < self.source.len) : (self.cursor += 1) {
            const token = oneCharToken(self.source[self.cursor]);
            if (token != .whitespace) {
                self.next = token;
                return;
            }
        }
        self.next = .eos;
    }

    fn expect(self: *Parser, token: Token, message: Template) Error!void {
        if (self.next == token) return self.advance();
        return self.reportUnexpectedToken(self.next, message);
    }

    fn expectNext(self: *Parser, token: Token, message: Template) Error!void {
        self.skipWhitespace();
        return self.expect(token, message);
    }

    fn check(self: *Parser, token: Token) bool {
        self.skipWhitespace();
        if (self.next != token) return false;
        self.advance();
        return true;
    }

    /// ParseJson: one value, then only whitespace.
    fn parseJson(self: *Parser) Error!void {
        try self.parseJsonValue();
        if (!self.check(.eos)) return self.reportUnexpectedToken(self.next, .unexpected_non_white_space_character);
    }

    /// ParseJsonValueRecursive, ParseJsonObject and ParseJsonArray with an
    /// explicit stack of the open containers.
    fn parseJsonValue(self: *Parser) Error!void {
        var stack: std.ArrayList(Container) = .empty;
        value: while (true) {
            // A value.
            self.skipWhitespace();
            switch (self.next) {
                .number => try self.parseJsonNumber(),
                .string => {
                    self.advance();
                    try self.scanJsonString();
                },
                .true_literal => try self.scanLiteral("true"),
                .false_literal => try self.scanLiteral("false"),
                .null_literal => try self.scanLiteral("null"),
                .lbrace => {
                    self.advance();
                    if (!self.check(.rbrace)) {
                        try self.expectNext(.string, .expected_prop_name_or_rbrace);
                        try self.scanJsonString();
                        try self.expectNext(.colon, .expected_colon_after_property_name);
                        try stack.append(self.arena, .object);
                        continue :value;
                    }
                },
                .lbrack => {
                    self.advance();
                    if (!self.check(.rbrack)) {
                        try stack.append(self.arena, .array);
                        continue :value;
                    }
                },
                .colon, .comma, .illegal, .rbrace, .rbrack, .eos => return self.reportUnexpectedCharacter(self.currentCharacter()),
                .whitespace => unreachable,
            }
            // The value is complete: close what it completes.
            while (stack.items.len > 0) {
                switch (stack.items[stack.items.len - 1]) {
                    .object => {
                        if (self.check(.comma)) {
                            try self.expectNext(.string, .expected_double_quoted_property_name);
                            try self.scanJsonString();
                            try self.expectNext(.colon, .expected_colon_after_property_name);
                            continue :value;
                        }
                        try self.expect(.rbrace, .expected_comma_or_rbrace);
                    },
                    .array => {
                        if (self.check(.comma)) continue :value;
                        try self.expect(.rbrack, .expected_comma_or_rbrack);
                    },
                }
                _ = stack.pop();
            }
            return;
        }
    }

    /// ScanLiteral: `literal`'s first character matched.
    fn scanLiteral(self: *Parser, comptime literal: []const u8) Error!void {
        const remaining = self.source.len - self.cursor;
        if (remaining >= literal.len) {
            var same = true;
            for (literal[1..], 1..) |c, i| {
                if (self.source[self.cursor + i] != c) same = false;
            }
            if (same) {
                self.cursor += literal.len;
                return;
            }
        }
        self.cursor += 1;
        var i: usize = 0;
        while (i < @min(literal.len - 1, remaining - 1)) : (i += 1) {
            if (literal[1 + i] != self.source[self.cursor]) return self.reportUnexpectedCharacter(self.source[self.cursor]);
            self.cursor += 1;
        }
        return self.reportUnexpectedToken(.eos, null);
    }

    /// ParseJsonNumberAsDoubleOrSmi's checks.
    fn parseJsonNumber(self: *Parser) Error!void {
        var sign: i32 = 1;
        var c = self.currentCharacter();
        if (c == '-') {
            sign = -1;
            c = self.nextCharacter();
        }
        if (c == '0') {
            // A leading zero is the only digit before a point or an exponent.
            c = self.nextCharacter();
            if (c >= 0 and c <= 0xff and isNumberPart(c)) {
                if (isDecimalDigit(c)) return self.reportUnexpectedToken(.number, null);
            } else if (sign > 0) {
                return;
            }
        } else {
            const smi_start = self.cursor;
            const max_smi_length = 9;
            const stop = @min(self.cursor + max_smi_length, self.source.len);
            while (self.cursor < stop and isDecimalDigit(self.source[self.cursor])) self.cursor += 1;
            if (smi_start == self.cursor) return self.reportUnexpectedToken(.illegal, .no_number_after_minus_sign);
            c = self.currentCharacter();
            if (c < 0 or c > 0xff or !isNumberPart(c)) return;
            self.advanceToNonDecimal();
        }
        if (self.currentCharacter() == '.') {
            c = self.nextCharacter();
            if (!isDecimalDigit(c)) return self.reportUnexpectedToken(.illegal, .unterminated_fractional_number);
            self.advanceToNonDecimal();
        }
        const e = self.currentCharacter();
        if (e == 'e' or e == 'E') {
            c = self.nextCharacter();
            if (c == '-' or c == '+') c = self.nextCharacter();
            if (!isDecimalDigit(c)) return self.reportUnexpectedToken(.illegal, .exponent_part_missing_number);
            self.advanceToNonDecimal();
        }
    }

    fn advanceToNonDecimal(self: *Parser) void {
        while (self.cursor < self.source.len and isDecimalDigit(self.source[self.cursor])) self.cursor += 1;
    }

    /// ScanJsonString, from the character after the opening quote (a
    /// property key too: ScanJsonPropertyKey's index fast path ends in the
    /// same scan whenever the key is not a plain index).
    fn scanJsonString(self: *Parser) Error!void {
        while (true) {
            while (self.cursor < self.source.len and !mayTerminateString(self.source[self.cursor])) self.cursor += 1;
            if (self.isAtEnd()) return self.reportUnexpectedToken(.illegal, .unterminated_string);
            const ch = self.source[self.cursor];
            if (ch == '"') {
                self.advance();
                return;
            }
            if (ch == '\\') {
                const c = self.nextCharacter();
                if (c < 0 or c > 0xff) return self.reportUnexpectedCharacter(c);
                switch (c) {
                    '"', '\\', '/', 'b', 't', 'n', 'f', 'r' => {},
                    'u' => if (!self.scanUnicodeCharacter()) return self.reportUnexpectedToken(.illegal, .bad_unicode_escape),
                    else => return self.reportUnexpectedToken(.illegal, .bad_escaped_character),
                }
                self.advance();
                continue;
            }
            return self.reportUnexpectedToken(.illegal, .bad_control_character);
        }
    }

    /// ScanUnicodeCharacter: four hex digits; false at the first that is
    /// not one (the cursor on it).
    fn scanUnicodeCharacter(self: *Parser) bool {
        for (0..4) |_| {
            if (hexValue(self.nextCharacter()) < 0) return false;
        }
        return true;
    }

    /// ReportUnexpectedCharacter.
    fn reportUnexpectedCharacter(self: *Parser, c: i32) Error {
        const token: Token = if (c == end_of_string) .eos else oneCharToken(c);
        return self.reportUnexpectedToken(token, null);
    }

    /// ReportUnexpectedToken: the message for an error at the cursor.
    fn reportUnexpectedToken(self: *Parser, token: Token, message: ?Template) Error {
        self.writeMessage(token, message) catch return error.OutOfMemory;
        return error.Syntax;
    }

    fn writeMessage(self: *Parser, token: Token, message: ?Template) Allocator.Error!void {
        const pos = self.cursor;
        const location = self.fileLocation();
        const template = message orelse switch (token) {
            .eos => Template.unexpected_eos,
            .number => Template.unexpected_token_number,
            .string => Template.unexpected_token_string,
            else => {
                self.message = try self.unexpectedTokenMessage(pos);
                return;
            },
        };
        self.message = if (template == .unexpected_eos)
            template.lead()
        else
            try std.fmt.allocPrint(self.arena, "{s}{s} at position {d} (line {d} column {d})", .{
                template.lead(),
                // kJsonParseUnexpectedNonWhiteSpaceCharacter alone ends
                // "after JSON at position %".
                if (template == .unexpected_non_white_space_character) "" else " in JSON",
                pos,
                location.line,
                location.column,
            });
    }

    /// LookUpErrorMessageForJsonToken's default case: IsSpecialString, else
    /// GetErrorMessageWithEllipses.
    fn unexpectedTokenMessage(self: *Parser, pos: usize) Allocator.Error![]const u8 {
        const source = self.source;
        if (self.isSpecialString()) return std.fmt.allocPrint(self.arena, "\"{s}\" is not valid JSON", .{try self.utf8(source)});
        const token = try self.utf8(source[self.cursor .. self.cursor + 1]);
        if (source.len < min_original_source_length_for_context) {
            return std.fmt.allocPrint(self.arena, "Unexpected token '{s}', \"{s}\" is not valid JSON", .{ token, try self.utf8(source) });
        }
        if (pos < max_context_characters) {
            return std.fmt.allocPrint(self.arena, "Unexpected token '{s}', \"{s}\"... is not valid JSON", .{ token, try self.utf8(source[0 .. pos + max_context_characters]) });
        }
        if (pos < source.len - max_context_characters) {
            return std.fmt.allocPrint(self.arena, "Unexpected token '{s}', ...\"{s}\"... is not valid JSON", .{ token, try self.utf8(source[pos - max_context_characters .. pos + max_context_characters]) });
        }
        return std.fmt.allocPrint(self.arena, "Unexpected token '{s}', ...\"{s}\" is not valid JSON", .{ token, try self.utf8(source[pos - max_context_characters ..]) });
    }

    /// IsSpecialString: the strings String(value) makes of a non-JSON value.
    fn isSpecialString(self: *const Parser) bool {
        for ([_][]const u8{ "[object Object]", "undefined", "Infinity", "NaN" }) |special| {
            if (special.len != self.source.len) continue;
            for (special, self.source) |a, b| {
                if (a != b) break;
            } else return true;
        }
        return false;
    }

    /// CalculateFileLocation: JSON's line terminators are \r and \n, and
    /// \r\n is one.
    fn fileLocation(self: *const Parser) struct { line: usize, column: usize } {
        var line: usize = 1;
        var last_line_break: usize = 0;
        var i: usize = 0;
        const end = self.cursor;
        while (i < end) : (i += 1) {
            if (self.source[i] == '\r' and i + 1 < end and self.source[i + 1] == '\n') i += 1;
            if (self.source[i] == '\r' or self.source[i] == '\n') {
                line += 1;
                last_line_break = i + 1;
            }
        }
        return .{ .line = line, .column = 1 + i - last_line_break };
    }

    /// UTF-16 code units as the message's UTF-8 (a lone surrogate as WTF-8).
    fn utf8(self: *Parser, units: []const u16) Allocator.Error![]const u8 {
        const le = try self.arena.alloc(u16, units.len);
        for (units, le) |u, *out| out.* = std.mem.nativeToLittle(u16, u);
        return std.unicode.wtf16LeToWtf8Alloc(self.arena, le);
    }
};
