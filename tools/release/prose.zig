//! tools/release/prose.zig: the written part of a nightly's "Changes since"
//! section - New / Faster / Correctness / Fixes bullets an LLM writes from
//! the window's facts (lane notes1; the user, 2026-12-13: OpenRouter, with
//! the key already on the release host). Pure functions plus one transport
//! seam, so the request, the response, every fallback and the filters are
//! tests against a mock.
//!
//! The notes are public, so the model's text passes the same forbidden-token
//! filter as the merged lines (changes.leaks), may name only issue numbers the
//! facts contain, and may use only the four headings. Anything else, and any
//! transport, JSON or empty-answer failure, drops the prose: the section
//! publishes facts-only and the log says why. The API key is never logged,
//! never in a command line and never in a test.

const std = @import("std");
const Allocator = std.mem.Allocator;
const changes = @import("changes.zig");

/// The model: the newest `anthropic/claude-sonnet-*` of GET
/// https://openrouter.ai/api/v1/models on 2026-12-13 (claude-sonnet-5.5).
pub const model = "anthropic/claude-sonnet-5.5";

pub const endpoint = "https://openrouter.ai/api/v1/chat/completions";

/// The one retry the brief allows: a transport or parse failure is tried
/// again once.
pub const attempts = 2;

/// Seconds a request may take (curl's --max-time).
pub const timeout_seconds = 60;

/// The headings the prose may use, in this order.
pub const headings = [_][]const u8{ "### New", "### Faster", "### Correctness", "### Fixes" };

const max_body_bytes = 1500;
const max_input_bytes = 60 * 1024;

pub const system_prompt =
    \\You write the "what changed" part of the public release notes of Crane, a headless web browser engine, for the nightly build between two commits. Readers are users of the engine, not its developers.
    \\
    \\Output only markdown in exactly this form, omitting a heading that has no items:
    \\### New
    \\### Faster
    \\### Correctness
    \\### Fixes
    \\Under a heading, one bullet per change: "- **Bold lead** (#123, #124): one or two plain sentences on what a user sees." Put the issue numbers of the issues the change closes or advances in parentheses after the lead, and say "in progress" beside a number the change only advances ("Refs"). Group related commits into one bullet.
    \\
    \\Rules, all hard: use only issue numbers that appear in the facts. Never name internal things: no branch or lane names, no ruling or queue ids, no host names, no file paths on a machine, no mention of "the user", "main", "integrator" or "ruling". Name browsers and specs freely. Write no heading other than the four, no preamble, no closing remark. Leave out tooling, tests, gates and documentation changes. Match the style of the example if one is given.
    \\
    \\Describe what is true at this nightly's commit. An issue's title is the problem as it was filed, not the state now: never describe a problem as current when a later commit in the window addresses it. The commits are listed oldest first, and a later commit supersedes an earlier one. Every number you write (with its unit or x) must appear verbatim in the facts; if the facts do not give a number, leave it out. A bullet may have sub-bullets, one level deep and at most six.
;

// ---- the request ------------------------------------------------------

fn jsonString(out: *std.ArrayList(u8), a: Allocator, s: []const u8) !void {
    try out.append(a, '"');
    for (s) |ch| switch (ch) {
        '"' => try out.appendSlice(a, "\\\""),
        '\\' => try out.appendSlice(a, "\\\\"),
        '\n' => try out.appendSlice(a, "\\n"),
        '\r' => try out.appendSlice(a, "\\r"),
        '\t' => try out.appendSlice(a, "\\t"),
        0...8, 11, 12, 14...31 => try out.print(a, "\\u{x:0>4}", .{ch}),
        else => try out.append(a, ch),
    };
    try out.append(a, '"');
}

fn titleOf(issues: []const changes.Issue, n: u32) []const u8 {
    for (issues) |issue| if (issue.number == n) return issue.title;
    return "";
}

/// The facts as the user message: the issues closed with their titles, each
/// merged line cleaned for publication with the commit's message body
/// beneath it, and the previous section as a style example.
pub fn buildFacts(a: Allocator, facts: changes.Facts, issues: []const changes.Issue, style: ?[]const u8) ![]u8 {
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(a);
    try out.print(a, "Window: {s} to the commit {s}.\n\nIssues, with their state at this nightly. A title is the problem AS FILED, not the current state:\n", .{ facts.prev_tag, facts.this_sha[0..@min(facts.this_sha.len, 9)] });
    if (facts.issues_closed.len == 0) try out.appendSlice(a, "(none closed)\n");
    for (facts.issues_closed) |n| {
        try out.print(a, "#{d} [closed in this window] {s}\n", .{ n, titleOf(issues, n) });
    }
    // The issues the commits mention that stayed open (or closed earlier).
    var mentioned: std.ArrayList(u32) = .empty;
    for (facts.commits) |commit| {
        try numbersIn(a, commit.subject, &mentioned);
        try numbersIn(a, commit.body, &mentioned);
    }
    std.mem.sort(u32, mentioned.items, {}, struct {
        fn lessThan(_: void, x: u32, y: u32) bool {
            return x < y;
        }
    }.lessThan);
    var last: u32 = 0;
    for (mentioned.items) |n| {
        if (n == last) continue;
        last = n;
        var is_closed_now = false;
        for (facts.issues_closed) |k| if (k == n) {
            is_closed_now = true;
        };
        if (is_closed_now) continue;
        for (issues) |issue| if (issue.number == n) {
            try out.print(a, "#{d} [{s}] {s}\n", .{ n, if (issue.closed_at != null) "closed earlier" else "still open", issue.title });
        };
    }
    try out.appendSlice(a, "\nMerged changes, OLDEST FIRST: a later commit supersedes an earlier one (a public line, then the commit's message):\n");
    for (facts.commits) |commit| {
        if (out.items.len > max_input_bytes) break;
        const cleaned = try changes.cleanSubject(a, commit.subject);
        if (cleaned.kind == .tooling or cleaned.kind == .other) continue;
        // The whole subject has the description the line cut short.
        const body = std.mem.trim(u8, commit.body, " \r\n");
        try out.print(a, "\n- {s}\n  message: {s}", .{ cleaned.text, commit.subject });
        if (body.len > 0) try out.print(a, "\n  {s}", .{body[0..@min(body.len, max_body_bytes)]});
        try out.append(a, '\n');
    }
    if (style) |example| try out.print(a, "\nExample of the style (the previous nightly's section; do not repeat its items):\n{s}\n", .{example});
    return out.toOwnedSlice(a);
}

/// The chat-completions request body.
pub fn buildRequest(a: Allocator, facts_text: []const u8) ![]u8 {
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(a);
    try out.appendSlice(a, "{\"model\":");
    try jsonString(&out, a, model);
    try out.appendSlice(a, ",\"temperature\":0.2,\"max_tokens\":2500,\"messages\":[{\"role\":\"system\",\"content\":");
    try jsonString(&out, a, system_prompt);
    try out.appendSlice(a, "},{\"role\":\"user\",\"content\":");
    try jsonString(&out, a, facts_text);
    try out.appendSlice(a, "}]}");
    return out.toOwnedSlice(a);
}

// ---- the response -----------------------------------------------------

pub const ParseError = error{ BadJson, ApiError, NoChoice, Empty };

/// choices[0].message.content of a chat-completions answer.
pub fn parseResponse(a: Allocator, json: []const u8) ParseError![]const u8 {
    const Message = struct { content: ?[]const u8 = null };
    const Choice = struct { message: ?Message = null };
    const Answer = struct { choices: ?[]const Choice = null, @"error": ?std.json.Value = null };
    const answer = std.json.parseFromSliceLeaky(Answer, a, json, .{ .ignore_unknown_fields = true }) catch return error.BadJson;
    if (answer.@"error" != null) return error.ApiError;
    const choices = answer.choices orelse return error.NoChoice;
    if (choices.len == 0) return error.NoChoice;
    const message = choices[0].message orelse return error.NoChoice;
    const content = std.mem.trim(u8, message.content orelse return error.Empty, " \t\r\n");
    if (content.len == 0) return error.Empty;
    return content;
}

// ---- the guards -------------------------------------------------------

/// A bullet's sub-bullets at most.
pub const max_sub_bullets = 6;

/// Why a text is not published: null when it is fine. `facts` is the text the
/// model was given: every number of the prose must be in it.
pub fn reject(a: Allocator, prose: []const u8, allowed: []const u32, facts: []const u8) ?[]const u8 {
    var seen_heading = false;
    var in_bullet = false;
    var subs: usize = 0;
    var lines = std.mem.splitScalar(u8, prose, '\n');
    while (lines.next()) |raw| {
        const line = std.mem.trimEnd(u8, raw, " \t\r");
        if (line.len == 0) continue;
        if (line[0] == '#') {
            var ok = false;
            for (headings) |h| if (std.mem.eql(u8, line, h)) {
                ok = true;
            };
            if (!ok) return "a heading other than New, Faster, Correctness or Fixes";
            seen_heading = true;
            in_bullet = false;
            continue;
        }
        if (!seen_heading) return "text before the first heading";
        if (line[0] == '-') {
            in_bullet = true;
            subs = 0;
            continue;
        }
        if (line[0] != ' ' or !in_bullet) return "a line that is neither a bullet nor its continuation";
        const indent = line.len - std.mem.trimStart(u8, line, " ").len;
        if (indent > 4) return "a sub-bullet nested deeper than one level";
        if (std.mem.startsWith(u8, line[indent..], "- ")) {
            subs += 1;
            if (subs > max_sub_bullets) return "more than six sub-bullets under one item";
        }
    }
    if (!seen_heading) return "no heading";
    if (changes.leaks(prose)) return "an internal name (the forbidden-token filter)";
    if (unknownNumber(prose, facts)) |q| return std.fmt.allocPrint(a, "a number that is not in the facts: '{s}{s}'", .{ q.number, q.unit }) catch "a number that is not in the facts";
    var i: usize = 0;
    while (i < prose.len) : (i += 1) {
        if (prose[i] != '#' or i + 1 >= prose.len or !std.ascii.isDigit(prose[i + 1])) continue;
        var end = i + 1;
        while (end < prose.len and std.ascii.isDigit(prose[end])) end += 1;
        const n = std.fmt.parseInt(u32, prose[i + 1 .. end], 10) catch return "an unreadable issue number";
        var known = false;
        for (allowed) |k| if (k == n) {
            known = true;
        };
        if (!known) return "an issue number that is not in the facts";
        i = end;
    }
    return null;
}

/// One number of a text with its unit: digits (and dots), then the unit
/// that follows it - a '%', or a word of at most three letters (x, s, ms,
/// MB), directly or after one space.
const units = [_][]const u8{ "x", "s", "ms", "us", "ns", "kb", "mb", "gb", "kib", "mib", "gib", "b", "k", "m", "g" };

const Quantity = struct { number: []const u8, unit: []const u8 };

fn nextQuantity(text: []const u8, from: *usize) ?Quantity {
    var i = from.*;
    while (i < text.len and !std.ascii.isDigit(text[i])) i += 1;
    if (i >= text.len) return null;
    const start = i;
    while (i < text.len and (std.ascii.isDigit(text[i]) or (text[i] == '.' and i + 1 < text.len and std.ascii.isDigit(text[i + 1])))) i += 1;
    const number = text[start..i];
    var j = i;
    if (j < text.len and text[j] == ' ') j += 1;
    const unit_start = j;
    if (j < text.len and text[j] == '%') {
        j += 1;
    } else {
        while (j < text.len and std.ascii.isAlphabetic(text[j])) j += 1;
        // Only a unit counts as one: "78 to 80" has no unit after 78.
        var is_unit = false;
        for (units) |u| if (std.ascii.eqlIgnoreCase(text[unit_start..j], u)) {
            is_unit = true;
        };
        if (!is_unit) j = unit_start;
    }
    from.* = i;
    return .{ .number = number, .unit = text[unit_start..j] };
}

/// A prose number (or its unit) that the facts do not carry verbatim. Issue
/// numbers (#N) are the other guard's; digits glued to a '#' are skipped.
fn unknownNumber(prose: []const u8, facts: []const u8) ?Quantity {
    var at: usize = 0;
    while (nextQuantity(prose, &at)) |q| {
        const begin = at - q.number.len;
        if (begin > 0 and prose[begin - 1] == '#') continue;
        var found = false;
        var from: usize = 0;
        while (nextQuantity(facts, &from)) |f| {
            // A fact's number with no unit ("78 -> 14 ms") takes the unit written after the run of numbers.
            if (std.mem.eql(u8, f.number, q.number) and (std.mem.eql(u8, f.unit, q.unit) or f.unit.len == 0)) {
                found = true;
                break;
            }
        }
        if (!found) return q;
    }
    return null;
}

/// Every `#N` in `text`, for the allowed set.
pub fn numbersIn(a: Allocator, text: []const u8, out: *std.ArrayList(u32)) !void {
    var i: usize = 0;
    while (i < text.len) : (i += 1) {
        if (text[i] != '#' or i + 1 >= text.len or !std.ascii.isDigit(text[i + 1])) continue;
        var end = i + 1;
        while (end < text.len and std.ascii.isDigit(text[end])) end += 1;
        try out.append(a, std.fmt.parseInt(u32, text[i + 1 .. end], 10) catch continue);
        i = end;
    }
}

// ---- generating -------------------------------------------------------

/// Sends one request body, answers the response body. The real one is curl
/// (tools/release/main.zig); tests use a mock.
pub const Transport = struct {
    ctx: *anyopaque,
    post: *const fn (ctx: *anyopaque, a: Allocator, body: []const u8) anyerror![]const u8,
};

pub const Outcome = union(enum) {
    prose: []const u8,
    /// Facts-only; the reason is for the log.
    dropped: []const u8,
};

/// The prose for `facts`, or why there is none. Never an error: a failed
/// call, an unreadable or empty answer or a guard's refusal is `.dropped`.
pub fn generate(a: Allocator, transport: Transport, facts: changes.Facts, issues: []const changes.Issue, style: ?[]const u8) Outcome {
    const facts_text = buildFacts(a, facts, issues, style) catch return .{ .dropped = "out of memory" };
    const request = buildRequest(a, facts_text) catch return .{ .dropped = "out of memory" };
    var allowed: std.ArrayList(u32) = .empty;
    allowed.appendSlice(a, facts.issues_closed) catch return .{ .dropped = "out of memory" };
    allowed.appendSlice(a, facts.prs) catch return .{ .dropped = "out of memory" };
    // The numbers of the facts, not of the style example.
    const plain = buildFacts(a, facts, issues, null) catch return .{ .dropped = "out of memory" };
    numbersIn(a, plain, &allowed) catch return .{ .dropped = "out of memory" };
    var reason: []const u8 = "no attempt";
    var attempt: usize = 0;
    while (attempt < attempts) : (attempt += 1) {
        const answer = transport.post(transport.ctx, a, request) catch {
            reason = "the request failed (HTTP error, timeout or no connection)";
            continue;
        };
        const content = parseResponse(a, answer) catch |err| {
            reason = switch (err) {
                error.BadJson => "the answer was not JSON of the expected shape",
                error.ApiError => "the API answered with an error",
                error.NoChoice => "the answer had no choice",
                error.Empty => "the answer was empty",
            };
            continue;
        };
        if (reject(a, content, allowed.items, plain)) |why| return .{ .dropped = why };
        return .{ .prose = content };
    }
    return .{ .dropped = reason };
}
