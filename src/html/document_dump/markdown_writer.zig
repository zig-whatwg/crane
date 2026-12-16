//! The text side of the HTML engine's Markdown dump (GitHub #465): the
//! buffers the DOM walk (markdown.zig) writes into - block boundaries, CSS
//! white space, CommonMark escaping - and the passes over the finished text
//! (post-processing, the byte cap, URL clean-up). Bytes only: nothing here
//! reads the DOM, so every rule is tested on strings below.
//!
//! The output is CommonMark plus GitHub Flavored Markdown's tables, task
//! items and strikethrough (https://spec.commonmark.org/0.31.2/,
//! https://github.github.com/gfm/). "Text is escaped only where CommonMark
//! would otherwise read it as markup" (#465): each escape below names the
//! construct it stops.

const std = @import("std");
const Allocator = std.mem.Allocator;

/// What a buffer holds, which decides how its boundaries, white space and
/// escapes are written.
pub const Context = enum {
    /// Blocks: the document, a list item, a block quote. A block boundary is
    /// a blank line; line-start constructs are escaped.
    block,
    /// Inline content the walk wraps when it ends - emphasis, a link's text -
    /// which may still hold blocks (a card link around a heading): written
    /// as `block` is, its edges' white space kept for the wrapper to move
    /// outside its markers.
    inline_,
    /// One line: a heading's text, a caption, a term. Boundaries and breaks
    /// become a space.
    line,
    /// A GFM table cell: one line, and `|` escaped.
    cell,
    /// Inline code: white space collapsed to single spaces, nothing escaped.
    code,
    /// A fenced code block's text: verbatim; a block boundary is a newline.
    verbatim,
};

/// How a text node's white space is processed: its parent's computed
/// `white-space-collapse` (CSS Text 4 section 4.1.1).
pub const WhiteSpace = enum {
    /// `collapse`: runs of white space are one space.
    collapse,
    /// `preserve`, `break-spaces`, `preserve-spaces`: spaces are kept and a
    /// segment break is a hard line break.
    preserve,
    /// `preserve-breaks` (pre-line): spaces collapse, segment breaks are kept.
    preserve_breaks,
};

/// One buffer of Markdown. The walk keeps a stack of them: an element whose
/// Markdown wraps or prefixes its content (a list item, a heading, a link)
/// writes into its own and hands the result to the one below.
pub const Sink = struct {
    bytes: std.ArrayList(u8) = .empty,
    context: Context,
    /// Newlines owed before the next content: 1 (a line) or 2 (a block).
    owed_breaks: u2 = 0,
    /// Spaces owed before the next content (collapsible: 1; preserved: each).
    owed_spaces: u16 = 0,
    /// A hard line break owed before the next content on the same block.
    owed_hard_break: bool = false,
    /// Newlines owed in code (`verbatim`): one per `br`.
    owed_lines: u16 = 0,
    /// White space came before any content: a wrapper moves it outside.
    leading_space: bool = false,
    /// A block boundary came before any content: the wrapper's own block
    /// sits on lines of its own in the buffer below.
    leading_breaks: u2 = 0,
    /// Escape `]` too: a link's text or an image's alt, where an unbalanced
    /// `]` would end the text early.
    escape_close_bracket: bool = false,

    pub fn init(context: Context) Sink {
        return .{ .context = context };
    }

    pub fn deinit(self: *Sink, allocator: Allocator) void {
        self.bytes.deinit(allocator);
    }

    pub fn isEmpty(self: *const Sink) bool {
        return self.bytes.items.len == 0;
    }

    /// A block boundary: `breaks` newlines (1: a new line, 2: a new block)
    /// before the next content. Owed spaces and breaks end at it.
    pub fn boundary(self: *Sink, breaks: u2) void {
        self.owed_spaces = 0;
        self.owed_hard_break = false;
        // In code a boundary is one newline, and none before the first line.
        if (self.context == .verbatim) {
            if (self.bytes.items.len > 0) self.owed_breaks = 1;
            return;
        }
        if (self.bytes.items.len == 0) {
            if (breaks > self.leading_breaks) self.leading_breaks = breaks;
            return;
        }
        if (breaks > self.owed_breaks) self.owed_breaks = breaks;
    }

    /// Collapsible white space.
    pub fn space(self: *Sink) void {
        if (self.bytes.items.len == 0) {
            self.leading_space = true;
            return;
        }
        if (self.owed_spaces == 0) self.owed_spaces = 1;
    }

    /// A preserved space (white-space: pre and its kin): kept, except at the
    /// start of a line, where CommonMark would strip it or read an indented
    /// code block.
    fn preservedSpace(self: *Sink) void {
        if (self.bytes.items.len == 0) {
            self.leading_space = true;
            return;
        }
        if (self.owed_breaks > 0 or self.owed_hard_break) return;
        self.owed_spaces +|= 1;
    }

    /// A hard line break (`br`, or a preserved segment break): owed, so a
    /// break at the end of a block is dropped rather than left dangling.
    pub fn hardBreak(self: *Sink) void {
        self.owed_spaces = 0;
        // In code each break is a newline of its own, the first line's too.
        if (self.context == .verbatim) {
            self.owed_lines +|= 1;
            return;
        }
        if (self.bytes.items.len == 0) return;
        if (self.owed_breaks == 0) self.owed_hard_break = true;
    }

    /// Write what is owed before the next content.
    fn prepare(self: *Sink, allocator: Allocator) Allocator.Error!void {
        defer {
            self.owed_breaks = 0;
            self.owed_spaces = 0;
            self.owed_hard_break = false;
            self.owed_lines = 0;
        }
        const out = &self.bytes;
        if (self.context == .verbatim and self.owed_lines > 0) {
            try out.appendNTimes(allocator, '\n', self.owed_lines);
            return;
        }
        if (out.items.len == 0) return;
        const last = out.items[out.items.len - 1];
        switch (self.context) {
            .line, .cell, .code => {
                if ((self.owed_breaks > 0 or self.owed_hard_break or self.owed_spaces > 0) and last != ' ') try out.append(allocator, ' ');
            },
            .verbatim => {
                if (self.owed_breaks > 0 and last != '\n') try out.append(allocator, '\n');
            },
            .block, .inline_ => {
                if (self.owed_breaks > 0) {
                    trimTrailingSpaces(out);
                    var have: usize = 0;
                    while (have < out.items.len and out.items[out.items.len - 1 - have] == '\n') have += 1;
                    if (have < self.owed_breaks) try out.appendNTimes(allocator, '\n', self.owed_breaks - have);
                } else if (self.owed_hard_break) {
                    trimTrailingSpaces(out);
                    // CommonMark 6.7: a backslash at the end of a line.
                    if (out.items.len > 0 and out.items[out.items.len - 1] != '\n') try out.appendSlice(allocator, "\\\n");
                } else if (self.owed_spaces > 0 and last != '\n') {
                    try out.appendNTimes(allocator, ' ', self.owed_spaces);
                }
            },
        }
    }

    /// Whether the next content starts a line of this buffer.
    fn atLineStart(self: *const Sink) bool {
        const items = self.bytes.items;
        return items.len == 0 or items[items.len - 1] == '\n';
    }

    /// Markup written as it is (markers, a link's destination, a block the
    /// walk formatted): what is owed first.
    pub fn markup(self: *Sink, allocator: Allocator, bytes: []const u8) Allocator.Error!void {
        if (bytes.len == 0) return;
        try self.prepare(allocator);
        try self.bytes.appendSlice(allocator, bytes);
    }

    /// Markup that starts a line: a block the walk formatted (a list item, a
    /// quote's lines, a fence) whose first line carries its own prefix.
    pub fn block(self: *Sink, allocator: Allocator, bytes: []const u8, breaks: u2) Allocator.Error!void {
        if (bytes.len == 0) return;
        self.boundary(breaks);
        try self.markup(allocator, bytes);
        self.boundary(breaks);
    }

    /// A text node's data, processed by `white_space` and escaped for this
    /// buffer's context. Returns how many bytes of text (not white space)
    /// it wrote: fit mode's measure of what a page keeps.
    pub fn text(self: *Sink, allocator: Allocator, data: []const u8, white_space: WhiteSpace) Allocator.Error!usize {
        if (self.context == .verbatim) return self.verbatimText(allocator, data);
        var written: usize = 0;
        var word: std.ArrayList(u8) = .empty;
        defer word.deinit(allocator);
        var i: usize = 0;
        while (i < data.len) {
            const step = codepointAt(data, i);
            const cp = step.cp;
            if (isDropped(cp)) {
                i += step.len;
                continue;
            }
            if (spaceKind(cp)) |kind| {
                if (word.items.len > 0) {
                    written += try self.writeWord(allocator, word.items);
                    word.clearRetainingCapacity();
                }
                if (kind == .segment_break and white_space != .collapse and self.context != .code) {
                    self.hardBreak();
                } else if (white_space == .preserve and self.context != .code) {
                    self.preservedSpace();
                } else {
                    self.space();
                }
                i += step.len;
                continue;
            }
            try word.appendSlice(allocator, data[i .. i + step.len]);
            i += step.len;
        }
        if (word.items.len > 0) written += try self.writeWord(allocator, word.items);
        return written;
    }

    fn verbatimText(self: *Sink, allocator: Allocator, data: []const u8) Allocator.Error!usize {
        if (data.len == 0) return 0;
        try self.prepare(allocator);
        var written: usize = 0;
        var i: usize = 0;
        while (i < data.len) {
            const step = codepointAt(data, i);
            // A CR LF pair or a lone CR is one line end (HTML normalizes the
            // parser's input, but script can insert either).
            if (data[i] == '\r') {
                try self.bytes.append(allocator, '\n');
                i += if (i + 1 < data.len and data[i + 1] == '\n') 2 else 1;
                continue;
            }
            if (!isSpaceByte(data[i])) written += step.len;
            try self.bytes.appendSlice(allocator, data[i .. i + step.len]);
            i += step.len;
        }
        return written;
    }

    fn writeWord(self: *Sink, allocator: Allocator, word: []const u8) Allocator.Error!usize {
        try self.prepare(allocator);
        if (self.context == .code) {
            try self.bytes.appendSlice(allocator, word);
            return word.len;
        }
        const line_start = self.atLineStart() and (self.context == .block or self.context == .inline_);
        try appendEscaped(allocator, &self.bytes, word, .{
            .line_start = line_start,
            .pipe = self.context == .cell,
            .close_bracket = self.escape_close_bracket,
        });
        return word.len;
    }
};

pub const EscapeOptions = struct {
    /// The word starts a line: escape what would open a block there.
    line_start: bool = false,
    /// Escape `|` (a GFM table cell).
    pipe: bool = false,
    /// Escape `]` (a link's text, an image's alt).
    close_bracket: bool = false,
};

/// `word` (no white space in it) appended with a backslash before each
/// character CommonMark would read as markup (CommonMark 2.4: any ASCII
/// punctuation may be backslash-escaped).
pub fn appendEscaped(allocator: Allocator, out: *std.ArrayList(u8), word: []const u8, options: EscapeOptions) Allocator.Error!void {
    const line_escape = if (options.line_start) lineStartEscape(word) else null;
    for (word, 0..) |c, j| {
        const escape = if (line_escape == j) true else switch (c) {
            // 2.4: a backslash before punctuation, or at a line's end (a hard
            // break, 6.7), is itself markup.
            '\\' => j + 1 == word.len or isAsciiPunctuation(word[j + 1]),
            // Code spans (6.1), link and image openers (6.3-6.4, and link
            // reference definitions, 4.7), GFM strikethrough (6.5, which
            // takes a single tilde too).
            '`', '[', '~' => true,
            ']' => options.close_bracket,
            '|' => options.pipe,
            // Emphasis (6.2): `*` opens or closes beside anything but white
            // space on both sides, intraword included.
            '*' => word.len != 1,
            // `_` never acts inside a word (6.2 rules 2 and 4): only at a
            // word's edge or beside punctuation.
            '_' => !(j > 0 and j + 1 < word.len and isWordByte(word[j - 1]) and isWordByte(word[j + 1])),
            // Raw HTML and autolinks (6.5-6.6).
            '<' => j + 1 < word.len and (std.ascii.isAlphabetic(word[j + 1]) or word[j + 1] == '/' or word[j + 1] == '!' or word[j + 1] == '?'),
            // Entity and numeric character references (2.5).
            '&' => looksLikeReference(word[j..]),
            else => false,
        };
        if (escape) try out.append(allocator, '\\');
        try out.append(allocator, c);
    }
}

/// The index of the character to escape so that `word`, starting a line,
/// opens no block: an ATX heading (4.2: one to six `#` then a space or the
/// end), a block quote (5.1), a bullet list item or thematic break (5.2,
/// 4.1), a setext underline (4.3), an ordered list item (5.2: one to nine
/// digits then `.` or `)`).
fn lineStartEscape(word: []const u8) ?usize {
    if (word.len == 0) return null;
    const first = word[0];
    if (first == '>') return 0;
    if (allBytes(word, '#')) return 0;
    if (word.len == 1 and (first == '-' or first == '+' or first == '*')) return 0;
    if (word.len >= 2 and (allBytes(word, '-') or allBytes(word, '=') or allBytes(word, '*') or allBytes(word, '_'))) return 0;
    if (word.len >= 2 and word.len <= 10 and (word[word.len - 1] == '.' or word[word.len - 1] == ')')) {
        for (word[0 .. word.len - 1]) |c| if (!std.ascii.isDigit(c)) return null;
        return word.len - 1;
    }
    return null;
}

fn allBytes(word: []const u8, byte: u8) bool {
    for (word) |c| if (c != byte) return false;
    return true;
}

fn isAsciiPunctuation(c: u8) bool {
    return switch (c) {
        '!'...'/', ':'...'@', '['...'`', '{'...'~' => true,
        else => false,
    };
}

/// A letter or digit for the intraword `_` rule: ASCII alphanumerics, and
/// every byte of a non-ASCII character (CommonMark's punctuation that is not
/// ASCII is rare enough to leave to the escape).
fn isWordByte(c: u8) bool {
    return std.ascii.isAlphanumeric(c) or c >= 0x80;
}

/// Whether `rest` (starting with `&`) reads as an entity or numeric
/// character reference: `&name;`, `&#123;`, `&#x1F;`.
fn looksLikeReference(rest: []const u8) bool {
    if (rest.len < 3) return false;
    var i: usize = 1;
    if (rest[i] == '#') {
        i += 1;
        if (i < rest.len and (rest[i] == 'x' or rest[i] == 'X')) i += 1;
    }
    const start = i;
    while (i < rest.len and std.ascii.isAlphanumeric(rest[i])) i += 1;
    return i > start and i < rest.len and rest[i] == ';';
}

const SpaceKind = enum { space, segment_break };

/// CSS document white space (space, tab, segment breaks), and the Unicode
/// spaces #465 normalizes to a space: no-break, the en/em family, narrow
/// no-break, medium mathematical, ideographic, Ogham.
fn spaceKind(cp: u21) ?SpaceKind {
    return switch (cp) {
        '\n' => .segment_break,
        ' ', '\t', '\r', 0x0c => .space,
        0xa0, 0x1680, 0x2000...0x200a, 0x202f, 0x205f, 0x3000 => .space,
        else => null,
    };
}

fn isSpaceByte(c: u8) bool {
    return c == ' ' or c == '\t' or c == '\n' or c == '\r' or c == 0x0c;
}

/// Characters #465 drops: zero-width space, word joiner, the byte order mark
/// (zero-width no-break space) and the soft hyphen. The zero-width joiner
/// and non-joiner are kept: they are part of emoji sequences and of how
/// Persian, Indic and other scripts are written, so dropping them changes
/// the text a reader sees.
fn isDropped(cp: u21) bool {
    return switch (cp) {
        0x200b, 0x2060, 0xfeff, 0xad => true,
        else => false,
    };
}

const Step = struct { cp: u21, len: usize };

/// The code point at `data[i]`. DOM strings are WTF-8 (a lone surrogate is
/// its 3-byte encoding): a sequence that does not decode is one byte,
/// copied through as it is.
fn codepointAt(data: []const u8, i: usize) Step {
    const len = std.unicode.utf8ByteSequenceLength(data[i]) catch return .{ .cp = 0xfffd, .len = 1 };
    if (i + len > data.len) return .{ .cp = 0xfffd, .len = 1 };
    if (len == 1) return .{ .cp = data[i], .len = 1 };
    const cp = std.unicode.utf8Decode(data[i .. i + len]) catch {
        // WTF-8's lone surrogates: ED A0..BF xx.
        if (len == 3 and data[i] == 0xed) return .{ .cp = 0xfffd, .len = 3 };
        return .{ .cp = 0xfffd, .len = 1 };
    };
    return .{ .cp = cp, .len = len };
}

fn trimTrailingSpaces(out: *std.ArrayList(u8)) void {
    while (out.items.len > 0 and (out.items[out.items.len - 1] == ' ' or out.items[out.items.len - 1] == '\t')) out.items.len -= 1;
}

// ============================================================================
// Formatting blocks
// ============================================================================

/// `content` (lines, no trailing newline) as a list item: `marker` before
/// its first line and the marker's width of spaces before each later
/// non-empty line (CommonMark 5.2: continuation lines are indented to the
/// item's content). `task` adds a GFM task box after the marker.
pub fn listItem(allocator: Allocator, out: *std.ArrayList(u8), marker: []const u8, task: ?bool, content: []const u8) Allocator.Error!void {
    try out.appendSlice(allocator, marker);
    if (task) |checked| try out.appendSlice(allocator, if (checked) "[x] " else "[ ] ");
    var lines = std.mem.splitScalar(u8, content, '\n');
    var first = true;
    while (lines.next()) |line| {
        if (!first) {
            try out.append(allocator, '\n');
            if (line.len > 0) try out.appendNTimes(allocator, ' ', marker.len);
        }
        first = false;
        try out.appendSlice(allocator, line);
    }
}

/// `content` as a block quote: `> ` before each line, `>` alone on a blank
/// one (CommonMark 5.1).
pub fn blockQuote(allocator: Allocator, out: *std.ArrayList(u8), content: []const u8) Allocator.Error!void {
    var lines = std.mem.splitScalar(u8, content, '\n');
    var first = true;
    while (lines.next()) |line| {
        if (!first) try out.append(allocator, '\n');
        first = false;
        if (line.len == 0) {
            try out.append(allocator, '>');
        } else {
            try out.appendSlice(allocator, "> ");
            try out.appendSlice(allocator, line);
        }
    }
}

/// A fenced code block (CommonMark 4.5): a backtick fence longer than any
/// backtick run at the start of a line of the code - at least three - and
/// the info string when a language was read from the markup.
pub fn codeFence(allocator: Allocator, out: *std.ArrayList(u8), language: ?[]const u8, code: []const u8) Allocator.Error!void {
    var longest: usize = 0;
    var run: usize = 0;
    for (code) |c| {
        if (c == '`') {
            run += 1;
            longest = @max(longest, run);
        } else run = 0;
    }
    const fence = @max(3, longest + 1);
    try out.appendNTimes(allocator, '`', fence);
    if (language) |lang| try out.appendSlice(allocator, lang);
    try out.append(allocator, '\n');
    try out.appendSlice(allocator, code);
    if (code.len > 0 and code[code.len - 1] != '\n') try out.append(allocator, '\n');
    try out.appendNTimes(allocator, '`', fence);
}

/// An inline code span (CommonMark 6.1): fenced by one more backtick than
/// the longest run inside, padded with a space when the code starts or ends
/// with a backtick (or is all spaces) so the padding is stripped back off.
pub fn codeSpan(allocator: Allocator, out: *std.ArrayList(u8), code: []const u8) Allocator.Error!void {
    var longest: usize = 0;
    var run: usize = 0;
    for (code) |c| {
        if (c == '`') {
            run += 1;
            longest = @max(longest, run);
        } else run = 0;
    }
    const fence = longest + 1;
    const pad = code.len > 0 and (code[0] == '`' or code[code.len - 1] == '`');
    try out.appendNTimes(allocator, '`', fence);
    if (pad) try out.append(allocator, ' ');
    try out.appendSlice(allocator, code);
    if (pad) try out.append(allocator, ' ');
    try out.appendNTimes(allocator, '`', fence);
}

/// A link destination (CommonMark 6.3): in angle brackets when the URL has
/// a space or a parenthesis (a serialized URL has no `<`, `>` or newline:
/// the URL Standard percent-encodes them).
pub fn appendDestination(allocator: Allocator, out: *std.ArrayList(u8), url: []const u8) Allocator.Error!void {
    const bracket = std.mem.indexOfAny(u8, url, " ()") != null;
    if (bracket) try out.append(allocator, '<');
    try out.appendSlice(allocator, url);
    if (bracket) try out.append(allocator, '>');
}

/// A link title (CommonMark 6.3): double-quoted, `"` and `\` escaped, white
/// space collapsed.
pub fn appendTitle(allocator: Allocator, out: *std.ArrayList(u8), title: []const u8) Allocator.Error!void {
    try out.appendSlice(allocator, " \"");
    var space = false;
    var any = false;
    for (title) |c| {
        if (isSpaceByte(c)) {
            space = any;
            continue;
        }
        if (space) try out.append(allocator, ' ');
        space = false;
        any = true;
        if (c == '"' or c == '\\') try out.append(allocator, '\\');
        try out.append(allocator, c);
    }
    try out.append(allocator, '"');
}

// ============================================================================
// URLs
// ============================================================================

/// Query parameters #465 strips: tracking added by ad and mail platforms.
const tracking_prefixes = [_][]const u8{ "utm_", "mc_" };
const tracking_names = [_][]const u8{ "fbclid", "gclid", "dclid", "gbraid", "wbraid", "msclkid", "yclid", "igshid", "twclid", "ttclid", "li_fat_id", "_hsenc", "_hsmi", "mkt_tok", "vero_id", "oly_anon_id", "oly_enc_id", "_ga", "_gl" };

fn isTrackingParameter(name: []const u8) bool {
    for (tracking_prefixes) |prefix| if (std.ascii.startsWithIgnoreCase(name, prefix)) return true;
    for (tracking_names) |n| if (std.ascii.eqlIgnoreCase(name, n)) return true;
    return false;
}

/// `url` without its tracking query parameters (the query's other
/// parameters keep their order and bytes; an emptied query is dropped with
/// its `?`). OWNED.
pub fn stripTracking(allocator: Allocator, url: []const u8) Allocator.Error![]u8 {
    const query_start = std.mem.indexOfScalar(u8, url, '?') orelse return allocator.dupe(u8, url);
    const fragment_start = std.mem.indexOfScalarPos(u8, url, query_start, '#') orelse url.len;
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(allocator);
    try out.appendSlice(allocator, url[0..query_start]);
    var kept: usize = 0;
    var params = std.mem.splitScalar(u8, url[query_start + 1 .. fragment_start], '&');
    while (params.next()) |param| {
        const name_end = std.mem.indexOfScalar(u8, param, '=') orelse param.len;
        if (param.len == 0 or isTrackingParameter(param[0..name_end])) continue;
        try out.append(allocator, if (kept == 0) '?' else '&');
        try out.appendSlice(allocator, param);
        kept += 1;
    }
    try out.appendSlice(allocator, url[fragment_start..]);
    return out.toOwnedSlice(allocator);
}

// ============================================================================
// Post-processing and the byte cap
// ============================================================================

/// Fence state across the lines of a finished document: whether a line is
/// inside a fenced code block, which post-processing never touches.
const Fences = struct {
    open: usize = 0,

    /// Feed `line`; true when it is a fence line or inside one.
    fn feed(self: *Fences, line: []const u8) bool {
        const run = fenceRun(line);
        if (self.open == 0) {
            if (run >= 3) {
                self.open = run;
                return true;
            }
            return false;
        }
        if (run >= self.open and onlyFence(line)) self.open = 0;
        return true;
    }

    /// The backtick run that starts `line` after its container prefixes
    /// (list indentation, `> `).
    fn fenceRun(line: []const u8) usize {
        var i: usize = 0;
        while (i < line.len) {
            if (line[i] == ' ') {
                i += 1;
            } else if (line[i] == '>') {
                i += 1;
            } else break;
        }
        var run: usize = 0;
        while (i + run < line.len and line[i + run] == '`') run += 1;
        return run;
    }

    fn onlyFence(line: []const u8) bool {
        for (line) |c| if (c != '`' and c != ' ' and c != '>') return false;
        return true;
    }
};

/// Whether `line` is one link and nothing else, after its container
/// prefixes: `[text](url ...)`, `[text][n]`, or an autolink `<url>`.
fn isLinkOnlyLine(line: []const u8) bool {
    var rest = std.mem.trim(u8, line, " ");
    while (rest.len > 0) {
        if (std.mem.startsWith(u8, rest, "> ")) {
            rest = rest[2..];
        } else if (std.mem.startsWith(u8, rest, "- ")) {
            rest = rest[2..];
        } else break;
    }
    if (rest.len > 2 and rest[0] == '<' and rest[rest.len - 1] == '>' and std.mem.indexOfScalar(u8, rest, ' ') == null) return true;
    if (rest.len < 4 or rest[0] != '[') return false;
    // The text's closing bracket: brackets balance, backslash escapes.
    var depth: usize = 0;
    var i: usize = 0;
    while (i < rest.len) : (i += 1) {
        switch (rest[i]) {
            '\\' => i += 1,
            '[' => depth += 1,
            ']' => {
                depth -= 1;
                if (depth == 0) break;
            },
            else => {},
        }
    } else return false;
    const after = rest[i + 1 ..];
    if (after.len >= 3 and after[0] == '(' and after[after.len - 1] == ')') return std.mem.indexOfScalar(u8, after[1 .. after.len - 1], ')') == null or std.mem.indexOf(u8, after, "\"") != null or after[1] == '<';
    if (after.len >= 3 and after[0] == '[' and after[after.len - 1] == ']') {
        for (after[1 .. after.len - 1]) |c| if (!std.ascii.isDigit(c)) return false;
        return true;
    }
    return false;
}

/// #465's post-processing, outside fenced code: trailing spaces off every
/// line, runs of blank lines collapsed to one, and a link-only line that
/// appears three or more times kept only where it first appears (a
/// repeated "Back to top", a share bar per section). OWNED.
pub fn postProcess(allocator: Allocator, text: []const u8) Allocator.Error![]u8 {
    var counts: std.StringHashMapUnmanaged(u32) = .empty;
    defer counts.deinit(allocator);
    {
        var fences: Fences = .{};
        var lines = std.mem.splitScalar(u8, text, '\n');
        while (lines.next()) |line| {
            if (fences.feed(line)) continue;
            const trimmed = std.mem.trimEnd(u8, line, " \t");
            if (!isLinkOnlyLine(trimmed)) continue;
            const entry = try counts.getOrPut(allocator, trimmed);
            if (!entry.found_existing) entry.value_ptr.* = 0;
            entry.value_ptr.* += 1;
        }
    }
    var seen: std.StringHashMapUnmanaged(void) = .empty;
    defer seen.deinit(allocator);
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(allocator);
    var fences: Fences = .{};
    var blank_run: usize = 0;
    var lines = std.mem.splitScalar(u8, text, '\n');
    var first = true;
    while (lines.next()) |line| {
        const in_fence = fences.feed(line);
        const trimmed = if (in_fence) line else std.mem.trimEnd(u8, line, " \t");
        if (!in_fence) {
            if ((counts.get(trimmed) orelse 0) >= 3) {
                const entry = try seen.getOrPut(allocator, trimmed);
                if (entry.found_existing) continue;
            }
            if (trimmed.len == 0) {
                blank_run += 1;
                if (blank_run > 1) continue;
            } else blank_run = 0;
        } else blank_run = 0;
        if (!first) try out.append(allocator, '\n');
        first = false;
        try out.appendSlice(allocator, trimmed);
    }
    // No blank line at either end.
    var result = try out.toOwnedSlice(allocator);
    const start = std.mem.indexOfNone(u8, result, "\n") orelse result.len;
    const end_trimmed = std.mem.trimEnd(u8, result[start..], "\n");
    if (start == 0 and end_trimmed.len == result.len) return result;
    const copy = try allocator.dupe(u8, end_trimmed);
    allocator.free(result);
    result = copy;
    return result;
}

/// The marker a capped dump ends with (#465: "a `[truncated]` line is
/// appended").
pub const truncated_marker = "[truncated]";

/// `text` cut to about `max_bytes` (a soft cap): at the last line end
/// within the cap when there is one, else at a UTF-8 boundary; a fence
/// opening is never left as the last line; a code block left open is
/// closed; then the `[truncated]` line. Null when `text` fits. OWNED.
pub fn truncate(allocator: Allocator, text: []const u8, max_bytes: usize, markdown: bool) Allocator.Error!?[]u8 {
    if (text.len <= max_bytes) return null;
    var cut = max_bytes;
    while (cut > 0 and (text[cut] & 0xc0) == 0x80) cut -= 1;
    if (std.mem.lastIndexOfScalar(u8, text[0..cut], '\n')) |nl| cut = nl + 1;
    var fences: Fences = .{};
    var open_line_start: usize = 0;
    if (markdown) {
        var pos: usize = 0;
        while (pos < cut) {
            const line_end = std.mem.indexOfScalarPos(u8, text, pos, '\n') orelse text.len;
            const line = text[pos..@min(line_end, cut)];
            const was_open = fences.open != 0;
            _ = fences.feed(line);
            if (!was_open and fences.open != 0) open_line_start = pos;
            pos = line_end + 1;
        }
        // A fence whose opening is the last line kept: cut before it.
        if (fences.open != 0 and std.mem.indexOfScalarPos(u8, text, open_line_start, '\n') != null and
            std.mem.indexOfScalarPos(u8, text, open_line_start, '\n').? + 1 >= cut)
        {
            cut = open_line_start;
            fences.open = 0;
        }
    }
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(allocator);
    try out.appendSlice(allocator, text[0..cut]);
    if (out.items.len > 0 and out.items[out.items.len - 1] != '\n') try out.append(allocator, '\n');
    if (fences.open != 0) {
        try out.appendNTimes(allocator, '`', fences.open);
        try out.append(allocator, '\n');
    }
    try out.appendSlice(allocator, truncated_marker);
    try out.append(allocator, '\n');
    return try out.toOwnedSlice(allocator);
}

// ============================================================================
// Tests
// ============================================================================

const testing = std.testing;

fn expectText(context: Context, data: []const u8, white_space: WhiteSpace, want: []const u8) !void {
    var sink: Sink = .init(context);
    defer sink.deinit(testing.allocator);
    _ = try sink.text(testing.allocator, data, white_space);
    try testing.expectEqualStrings(want, sink.bytes.items);
}

test "white space collapses to single spaces and the edges are left to the wrapper" {
    try expectText(.block, "  Hello \n\t world  ", .collapse, "Hello world");
    var sink: Sink = .init(.inline_);
    defer sink.deinit(testing.allocator);
    _ = try sink.text(testing.allocator, " bold ", .collapse);
    try testing.expect(sink.leading_space);
    try testing.expectEqual(@as(u16, 1), sink.owed_spaces);
    try testing.expectEqualStrings("bold", sink.bytes.items);
}

test "preserved white space keeps inner spaces and makes segment breaks hard breaks" {
    try expectText(.block, "a  b\nc", .preserve, "a  b\\\nc");
    try expectText(.block, "a  b\nc", .preserve_breaks, "a b\\\nc");
    // A hard break owed at the end of the text is dropped.
    try expectText(.block, "a\n", .preserve, "a");
}

test "the Unicode spaces are spaces; zero-width characters and soft hyphens are dropped" {
    try expectText(.block, "a\u{a0}\u{2003}b\u{200b}c\u{ad}d\u{feff}", .collapse, "a bcd");
    // The zero-width joiner of an emoji sequence is kept.
    try expectText(.block, "\u{1f468}\u{200d}\u{1f469}", .collapse, "\u{1f468}\u{200d}\u{1f469}");
}

test "escaping: only what CommonMark would read as markup" {
    try expectText(.block, "a*b c * d", .collapse, "a\\*b c * d");
    try expectText(.block, "snake_case _x_ __init__", .collapse, "snake_case \\_x\\_ \\_\\_init\\_\\_");
    try expectText(.block, "see [1] and a]b", .collapse, "see \\[1] and a]b");
    try expectText(.block, "use `x` ~5 <div> a<b 3<4 &amp; AT&T", .collapse, "use \\`x\\` \\~5 \\<div> a\\<b 3<4 \\&amp; AT&T");
    try expectText(.block, "C:\\ dir\\*", .collapse, "C:\\\\ dir\\\\\\*");
    try expectText(.cell, "a|b", .collapse, "a\\|b");
    try expectText(.code, "a*b  [c]", .collapse, "a*b [c]");
}

test "escaping at a line's start: headings, quotes, lists, rules, setext underlines" {
    try expectText(.block, "# not a heading", .collapse, "\\# not a heading");
    try expectText(.block, "#hashtag", .collapse, "#hashtag");
    try expectText(.block, "> not a quote", .collapse, "\\> not a quote");
    try expectText(.block, "- not an item", .collapse, "\\- not an item");
    try expectText(.block, "+ not an item", .collapse, "\\+ not an item");
    try expectText(.block, "1. not an item", .collapse, "1\\. not an item");
    try expectText(.block, "2) not an item", .collapse, "2\\) not an item");
    try expectText(.block, "1.5 is a number", .collapse, "1.5 is a number");
    try expectText(.block, "===", .collapse, "\\===");
    try expectText(.block, "-5 degrees", .collapse, "-5 degrees");
    // Not at a line's start, nothing.
    try expectText(.block, "a # b > c - d 1. e", .collapse, "a # b > c - d 1. e");
    // A heading's text is one line after its own marker.
    try expectText(.line, "1. Introduction", .collapse, "1. Introduction");
}

test "boundaries: a blank line between blocks, owed breaks dropped at the end" {
    var sink: Sink = .init(.block);
    defer sink.deinit(testing.allocator);
    sink.boundary(2);
    _ = try sink.text(testing.allocator, "one", .collapse);
    sink.boundary(2);
    _ = try sink.text(testing.allocator, " two ", .collapse);
    sink.hardBreak();
    _ = try sink.text(testing.allocator, "three", .collapse);
    sink.hardBreak();
    sink.boundary(2);
    try testing.expectEqualStrings("one\n\ntwo\\\nthree", sink.bytes.items);
    // The boundary before any content is the wrapper's to place.
    try testing.expectEqual(@as(u2, 2), sink.leading_breaks);
}

test "a line context turns boundaries and breaks into one space" {
    var sink: Sink = .init(.line);
    defer sink.deinit(testing.allocator);
    _ = try sink.text(testing.allocator, "Big", .collapse);
    sink.boundary(2);
    _ = try sink.text(testing.allocator, "title", .collapse);
    sink.hardBreak();
    _ = try sink.text(testing.allocator, "here", .collapse);
    try testing.expectEqualStrings("Big title here", sink.bytes.items);
}

test "verbatim text keeps everything; boundaries are newlines" {
    var sink: Sink = .init(.verbatim);
    defer sink.deinit(testing.allocator);
    _ = try sink.text(testing.allocator, "  if (a) {\r\n    b();\n", .preserve);
    sink.boundary(2);
    _ = try sink.text(testing.allocator, "}", .preserve);
    try testing.expectEqualStrings("  if (a) {\n    b();\n}", sink.bytes.items);
}

test "list items indent their continuation lines; quotes prefix every line" {
    var out: std.ArrayList(u8) = .empty;
    defer out.deinit(testing.allocator);
    try listItem(testing.allocator, &out, "10. ", null, "first\n\n- nested\n  more");
    try testing.expectEqualStrings("10. first\n\n    - nested\n      more", out.items);
    out.clearRetainingCapacity();
    try listItem(testing.allocator, &out, "- ", true, "done");
    try testing.expectEqualStrings("- [x] done", out.items);
    out.clearRetainingCapacity();
    try blockQuote(testing.allocator, &out, "a\n\nb");
    try testing.expectEqualStrings("> a\n>\n> b", out.items);
}

test "code fences and spans outrun the backticks inside" {
    var out: std.ArrayList(u8) = .empty;
    defer out.deinit(testing.allocator);
    try codeFence(testing.allocator, &out, "js", "let a = 1;");
    try testing.expectEqualStrings("```js\nlet a = 1;\n```", out.items);
    out.clearRetainingCapacity();
    try codeFence(testing.allocator, &out, null, "```\nx\n```\n");
    try testing.expectEqualStrings("````\n```\nx\n```\n````", out.items);
    out.clearRetainingCapacity();
    try codeSpan(testing.allocator, &out, "a `b` c");
    try testing.expectEqualStrings("``a `b` c``", out.items);
    out.clearRetainingCapacity();
    try codeSpan(testing.allocator, &out, "`");
    try testing.expectEqualStrings("`` ` ``", out.items);
}

test "destinations and titles" {
    var out: std.ArrayList(u8) = .empty;
    defer out.deinit(testing.allocator);
    try appendDestination(testing.allocator, &out, "https://e.test/a_(b)");
    try testing.expectEqualStrings("<https://e.test/a_(b)>", out.items);
    out.clearRetainingCapacity();
    try appendTitle(testing.allocator, &out, " say \"hi\"\n now ");
    try testing.expectEqualStrings(" \"say \\\"hi\\\" now\"", out.items);
}

test "tracking parameters are stripped, the rest of the URL kept" {
    const cases = [_][2][]const u8{
        .{ "https://e.test/a?utm_source=x&id=3&fbclid=y#top", "https://e.test/a?id=3#top" },
        .{ "https://e.test/a?utm_medium=m&gclid=1", "https://e.test/a" },
        .{ "https://e.test/a?mc_cid=1&q=utm_source", "https://e.test/a?q=utm_source" },
        .{ "https://e.test/a#utm_x=1", "https://e.test/a#utm_x=1" },
        .{ "https://e.test/a?", "https://e.test/a" },
    };
    for (cases) |c| {
        const got = try stripTracking(testing.allocator, c[0]);
        defer testing.allocator.free(got);
        try testing.expectEqualStrings(c[1], got);
    }
}

test "post-processing: trailing spaces, blank runs, repeated link-only lines, fences untouched" {
    const input =
        "# Title  \n\n\n\n[Top](https://e.test/#top)\ntext\n[Top](https://e.test/#top)\n\n- [Top](https://e.test/#top)\n" ++
        "[Top](https://e.test/#top)\n```\ncode  \n\n\n\n```\n\n";
    const got = try postProcess(testing.allocator, input);
    defer testing.allocator.free(got);
    try testing.expectEqualStrings("# Title\n\n[Top](https://e.test/#top)\ntext\n\n- [Top](https://e.test/#top)\n```\ncode  \n\n\n\n```", got);
}

test "the byte cap cuts at a line end, closes an open fence, never ends on a fence's opening" {
    {
        const got = (try truncate(testing.allocator, "one two\nthree four\nfive", 12, true)).?;
        defer testing.allocator.free(got);
        try testing.expectEqualStrings("one two\n[truncated]\n", got);
    }
    {
        const got = (try truncate(testing.allocator, "intro\n\n```js\nline 1\nline 2\n```\n", 22, true)).?;
        defer testing.allocator.free(got);
        try testing.expectEqualStrings("intro\n\n```js\nline 1\n```\n[truncated]\n", got);
    }
    {
        const got = (try truncate(testing.allocator, "intro\n\n```js\nline 1\n```\n", 16, true)).?;
        defer testing.allocator.free(got);
        try testing.expectEqualStrings("intro\n\n[truncated]\n", got);
    }
    {
        // No line end within the cap: a UTF-8 boundary.
        const got = (try truncate(testing.allocator, "\u{e9}\u{e9}\u{e9}", 3, true)).?;
        defer testing.allocator.free(got);
        try testing.expectEqualStrings("\u{e9}\n[truncated]\n", got);
    }
    try testing.expect((try truncate(testing.allocator, "short", 5, true)) == null);
}
