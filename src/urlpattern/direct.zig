//! A URL pattern component's regular expression matched with no engine: the
//! "test" half of RegExpBuiltinExec (is the result null?) for the regular
//! expressions "generate a regular expression and name list" makes from a
//! part list WITHOUT a custom regexp group (URLPattern 1.5). The spec's note
//! after "compile a component" lets an implementation match such a part
//! list directly; Chrome does where it has no engine -
//! url_pattern::SimpleUrlPatternMatcher (components/url_pattern/
//! simple_url_pattern_matcher.h, Chromium 157.0.8103.78, BSD-3-Clause;
//! design reproduced, no code copied) runs in the network service for CDP
//! Network.emulateNetworkConditionsByRule's urlPattern, refuses regexp
//! groups and ignoreCase, and matches with `test` only. Lane mcp4 batch F1
//! ([ruling mcp4-16]).
//!
//! The grammar those expressions use, and the only one accepted here:
//! `^` and `$`; a literal code point, or one of `.+*?^${}()[]|\/` escaped
//! with a backslash ("escape a regexp string"); `.` (any code point but a
//! line terminator, no "s" flag); `[^]` and `[^d]` (the segment wildcard,
//! `d` the delimiter, escaped or not); `(` and `(?:` groups; and `?`, `*`,
//! `+`, each optionally lazy. Anything else - an alternation, a class, a
//! `\d` - is error.NotSupported: a custom regexp group made it, and only an
//! engine can run it.
//!
//! Matching is a Thompson NFA run over the input's code points (a Pike VM
//! without captures): linear in the input times the program, never
//! exponential, and with no recursion on the input. Greedy and lazy
//! quantifiers accept the same strings, so laziness is read and ignored;
//! an empty iteration of a loop adds no state, as ECMAScript's
//! RepeatMatcher refuses it.

const std = @import("std");
const invariant = @import("invariant");
const Allocator = std.mem.Allocator;

pub const Error = error{
    /// The expression uses more than the generated grammar: a custom regexp
    /// group's text, which only an engine can run.
    NotSupported,
    OutOfMemory,
};

const Inst = union(enum) {
    /// One code point equal to this.
    char: u21,
    /// `.`: any code point but a line terminator.
    any_but_line_terminator,
    /// `[^d]` (null: `[^]`, any code point).
    any_but: ?u21,
    /// Go on at both.
    split: struct { a: u32, b: u32 },
    jump: u32,
    /// `^`: only at the input's start.
    begin,
    /// `$`: only at the input's end.
    end,
    match,
};

/// Whether `source` is in the grammar above: what RegExpCreate with no
/// engine accepts. Allocates nothing.
pub fn check(source: []const u8) Error!void {
    var p: Parser = .{ .source = source, .code = null, .allocator = undefined };
    try p.parseSequence();
    if (p.pos != source.len) return error.NotSupported;
}

/// Whether the regular expression `source` (in the grammar above) matches
/// `input` (RegExpBuiltinExec's result is not null). Temporaries are made
/// with `allocator` and freed.
pub fn matches(allocator: Allocator, source: []const u8, input: []const u8) Error!bool {
    var code: std.ArrayList(Inst) = .empty;
    defer code.deinit(allocator);
    var p: Parser = .{ .source = source, .code = &code, .allocator = allocator };
    try p.parseSequence();
    if (p.pos != source.len) return error.NotSupported;
    try code.append(allocator, .match);
    return run(allocator, code.items, input);
}

const Parser = struct {
    source: []const u8,
    pos: usize = 0,
    /// Null: check only, emit nothing.
    code: ?*std.ArrayList(Inst),
    allocator: Allocator,
    depth: usize = 0,

    fn here(self: *const Parser) u32 {
        return if (self.code) |c| @intCast(c.items.len) else 0;
    }

    fn emit(self: *Parser, inst: Inst) Error!void {
        if (self.code) |c| try c.append(self.allocator, inst);
    }

    fn peek(self: *const Parser) ?u8 {
        return if (self.pos < self.source.len) self.source[self.pos] else null;
    }

    /// A code point of the source, UTF-8 decoded.
    fn codePoint(self: *Parser) Error!u21 {
        const len = std.unicode.utf8ByteSequenceLength(self.source[self.pos]) catch return error.NotSupported;
        if (self.pos + len > self.source.len) return error.NotSupported;
        const cp = std.unicode.utf8Decode(self.source[self.pos..][0..len]) catch return error.NotSupported;
        self.pos += len;
        return cp;
    }

    /// The character after a backslash: one "escape a regexp string"
    /// escapes. A letter or digit would be a class escape or a
    /// backreference: not the generated grammar.
    fn escaped(self: *Parser) Error!u21 {
        self.pos += 1;
        const c = self.peek() orelse return error.NotSupported;
        if (std.mem.indexOfScalar(u8, ".+*?^${}()[]|\\/", c) == null) return error.NotSupported;
        self.pos += 1;
        return c;
    }

    fn parseSequence(self: *Parser) Error!void {
        while (self.peek()) |c| {
            if (c == ')') return;
            try self.parseItem();
        }
    }

    fn parseItem(self: *Parser) Error!void {
        const start = self.here();
        const c = self.peek().?;
        switch (c) {
            '^' => {
                self.pos += 1;
                return self.emit(.begin);
            },
            '$' => {
                self.pos += 1;
                return self.emit(.end);
            },
            '.' => {
                self.pos += 1;
                try self.emit(.any_but_line_terminator);
            },
            '[' => {
                // Only `[^]` and `[^d]`.
                self.pos += 1;
                if (self.peek() != '^') return error.NotSupported;
                self.pos += 1;
                var except: ?u21 = null;
                const next = self.peek() orelse return error.NotSupported;
                if (next != ']') {
                    except = if (next == '\\') try self.escaped() else try self.codePoint();
                }
                if (self.peek() != ']') return error.NotSupported;
                self.pos += 1;
                try self.emit(.{ .any_but = except });
            },
            '(' => {
                self.pos += 1;
                if (self.peek() == '?') {
                    if (self.pos + 1 >= self.source.len or self.source[self.pos + 1] != ':') return error.NotSupported;
                    self.pos += 2;
                }
                self.depth += 1;
                if (self.depth > 64) return error.NotSupported;
                try self.parseSequence();
                self.depth -= 1;
                if (self.peek() != ')') return error.NotSupported;
                self.pos += 1;
            },
            '\\' => try self.emit(.{ .char = try self.escaped() }),
            '+', '*', '?', '{', '}', ']', '|', ')' => return error.NotSupported,
            else => try self.emit(.{ .char = try self.codePoint() }),
        }
        // A quantifier, optionally lazy.
        const q = self.peek() orelse return;
        if (q != '?' and q != '*' and q != '+') return;
        self.pos += 1;
        if (self.peek() == '?') self.pos += 1;
        const code = self.code orelse return;
        const body_end: u32 = @intCast(code.items.len);
        switch (q) {
            // L0: split L1, L2; L1: body; L2:
            '?' => {
                try insertAt(self.allocator, code, start);
                code.items[start] = .{ .split = .{ .a = start + 1, .b = body_end + 1 } };
            },
            // L0: split L1, L3; L1: body; jump L0; L3:
            '*' => {
                try insertAt(self.allocator, code, start);
                try code.append(self.allocator, .{ .jump = start });
                code.items[start] = .{ .split = .{ .a = start + 1, .b = body_end + 2 } };
            },
            // L1: body; split L1, L3; L3:
            '+' => {
                try code.append(self.allocator, .{ .split = .{ .a = start, .b = body_end + 1 } });
            },
            else => invariant.fail(@src(), "q is ?, * or +, checked above"),
        }
    }
};

/// Insert a placeholder at `at`, before the body that starts there. The
/// body moves one on, and so does every target into it; a target of the
/// code before `at` that is `at` itself meant "what follows", which is now
/// the placeholder, and stays.
fn insertAt(allocator: Allocator, code: *std.ArrayList(Inst), at: u32) Error!void {
    try code.insert(allocator, at, .match);
    for (code.items, 0..) |*inst, i| {
        if (i == at) continue;
        const moved = i > at;
        switch (inst.*) {
            .split => |*s| {
                if (s.a > at or (moved and s.a == at)) s.a += 1;
                if (s.b > at or (moved and s.b == at)) s.b += 1;
            },
            .jump => |*t| if (t.* > at or (moved and t.* == at)) {
                t.* += 1;
            },
            else => {},
        }
    }
}

fn isLineTerminator(cp: u21) bool {
    return cp == '\n' or cp == '\r' or cp == 0x2028 or cp == 0x2029;
}

/// The Pike VM: the set of program counters alive before each code point.
fn run(allocator: Allocator, code: []const Inst, input: []const u8) Error!bool {
    const view = std.unicode.Utf8View.init(input) catch return false;
    var current: std.ArrayList(u32) = .empty;
    defer current.deinit(allocator);
    var next: std.ArrayList(u32) = .empty;
    defer next.deinit(allocator);
    // The step each pc was last added at: a pc is added once per step.
    const seen = try allocator.alloc(usize, code.len);
    defer allocator.free(seen);
    @memset(seen, std.math.maxInt(usize));

    var step: usize = 0;
    try addState(allocator, code, &current, seen, step, 0, true, input.len == 0);
    var it = view.iterator();
    var offset: usize = 0;
    while (it.nextCodepointSlice()) |slice| {
        const cp = std.unicode.utf8Decode(slice) catch return false;
        offset += slice.len;
        step += 1;
        next.clearRetainingCapacity();
        for (current.items) |pc| {
            const accepted = switch (code[pc]) {
                .char => |c| c == cp,
                .any_but_line_terminator => !isLineTerminator(cp),
                .any_but => |except| if (except) |e| e != cp else true,
                else => false,
            };
            if (accepted) try addState(allocator, code, &next, seen, step, pc + 1, false, offset == input.len);
        }
        std.mem.swap(std.ArrayList(u32), &current, &next);
        if (current.items.len == 0) return false;
    }
    for (current.items) |pc| if (code[pc] == .match) return true;
    return false;
}

/// Add `pc` and what it reaches without a code point (splits, jumps, the
/// anchors that hold here).
fn addState(allocator: Allocator, code: []const Inst, list: *std.ArrayList(u32), seen: []usize, step: usize, pc: u32, at_start: bool, at_end: bool) Error!void {
    var stack: std.ArrayList(u32) = .empty;
    defer stack.deinit(allocator);
    try stack.append(allocator, pc);
    while (stack.pop()) |top| {
        if (seen[top] == step) continue;
        seen[top] = step;
        switch (code[top]) {
            .split => |s| {
                try stack.append(allocator, s.b);
                try stack.append(allocator, s.a);
            },
            .jump => |t| try stack.append(allocator, t),
            .begin => if (at_start) try stack.append(allocator, top + 1),
            .end => if (at_end) try stack.append(allocator, top + 1),
            else => try list.append(allocator, top),
        }
    }
}

test "the generated grammar: segment and full wildcards, groups, modifiers" {
    const A = std.testing.allocator;
    try std.testing.expect(try matches(A, "^\\/a\\/([^\\/]+?)$", "/a/x"));
    try std.testing.expect(!try matches(A, "^\\/a\\/([^\\/]+?)$", "/a/x/y"));
    try std.testing.expect(!try matches(A, "^\\/a\\/([^\\/]+?)$", "/a/"));
    try std.testing.expect(try matches(A, "^(.*)$", ""));
    try std.testing.expect(try matches(A, "^((?:.*)*)$", "abc"));
    try std.testing.expect(try matches(A, "^\\/files(?:\\/((?:[^\\/]+?)(?:\\/(?:[^\\/]+?))*))?$", "/files"));
    try std.testing.expect(try matches(A, "^\\/files(?:\\/((?:[^\\/]+?)(?:\\/(?:[^\\/]+?))*))?$", "/files/a/b"));
    try std.testing.expect(!try matches(A, "^\\/files(?:\\/((?:[^\\/]+?)(?:\\/(?:[^\\/]+?))*))?$", "/filesx"));
    try std.testing.expect(try matches(A, "^caf\u{e9}$", "caf\u{e9}"));
    try std.testing.expect(!try matches(A, "^(.*)$", "a\nb"));
    try std.testing.expect(try matches(A, "^([^]+?)$", "a\nb"));
    try std.testing.expect(try matches(A, "^(?:a)?b$", "b"));
    try std.testing.expect(!try matches(A, "^(?:a)?b$", "aab"));
    // A quantified item right after another: the first one's exit is the
    // second one's split.
    for ([_][]const u8{ "c", "ac", "abbc", "bc" }) |s| try std.testing.expect(try matches(A, "^(?:a)?(?:b)*c$", s));
    try std.testing.expect(!try matches(A, "^(?:a)?(?:b)*c$", "aac"));
    try std.testing.expect(try matches(A, "^((?:(?:x)+)*)$", "xxx"));
}

test "a custom regexp group's text is not the generated grammar" {
    try std.testing.expectError(error.NotSupported, check("^(a|b)$"));
    try std.testing.expectError(error.NotSupported, check("^(\\d+)$"));
    try std.testing.expectError(error.NotSupported, check("^([a-z]+)$"));
    try std.testing.expectError(error.NotSupported, check("^(a{2})$"));
    try std.testing.expectError(error.NotSupported, check("^(?=a)$"));
    try check("^\\/a\\/([^\\/]+?)$");
    try check("^([^\\.]+?)\\.example\\.com$");
}
