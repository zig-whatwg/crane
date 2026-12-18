//! tools/release/changes.zig: the "Changes since nightly-<prev>" section of
//! a nightly's release notes - the FACTS of the window between two nightlies,
//! computed from git and GitHub at publish time (lane notes1, the user,
//! 2026-12-13 4:15 AM ET). Pure functions over text the caller read (a git
//! log, `gh` JSON), std only, so every rule is a test.
//!
//! The notes are public: the subject lines of this repository's merge commits
//! carry internal names (lane names, ruling ids, host names, local paths,
//! queue numbers). `cleanSubject` keeps only what it can prove clean and
//! falls back to the commit's issue references when it cannot.

const std = @import("std");
const Allocator = std.mem.Allocator;

/// One first-parent commit of the window.
pub const Commit = struct {
    sha: []const u8,
    subject: []const u8,
    body: []const u8,
};

/// A GitHub issue (never a pull request) and when it closed (unix seconds;
/// null while open).
pub const Issue = struct {
    number: u32,
    closed_at: ?i64,
    title: []const u8 = "",
};

/// The written part (tools/release/prose.zig).
pub const prose = @import("prose.zig");

/// The window's facts, in the form the prose seam reads.
pub const Facts = struct {
    prev_tag: []const u8,
    prev_sha: []const u8,
    this_sha: []const u8,
    /// Oldest first.
    commits: []const Commit,
    /// Sorted, unique.
    issues_closed: []const u32,
    /// Sorted, unique: the `PR #N` references of the commits.
    prs: []const u32,
    /// The written summary (prose.generate), which `section` puts above "###
    /// Issues closed"; null publishes the facts alone.
    prose: ?[]const u8 = null,
};

// ---- time -------------------------------------------------------------

fn daysFromCivil(year: i64, month: i64, day: i64) i64 {
    const y = if (month <= 2) year - 1 else year;
    const era = @divFloor(y, 400);
    const yoe = y - era * 400;
    const mp = @mod(month + 9, 12);
    const doy = @divFloor(153 * mp + 2, 5) + day - 1;
    const doe = yoe * 365 + @divFloor(yoe, 4) - @divFloor(yoe, 100) + doy;
    return era * 146097 + doe - 719468;
}

/// `2026-12-12T01:07:36-05:00`, `2026-12-12T06:07:36Z` (git's %cI, GitHub's
/// closedAt) to unix seconds.
pub fn parseIso(s: []const u8) !i64 {
    if (s.len < 20 or s[4] != '-' or s[7] != '-' or (s[10] != 'T' and s[10] != ' ') or s[13] != ':' or s[16] != ':') return error.BadTime;
    const year = try std.fmt.parseInt(i64, s[0..4], 10);
    const month = try std.fmt.parseInt(i64, s[5..7], 10);
    const day = try std.fmt.parseInt(i64, s[8..10], 10);
    const hour = try std.fmt.parseInt(i64, s[11..13], 10);
    const minute = try std.fmt.parseInt(i64, s[14..16], 10);
    const second = try std.fmt.parseInt(i64, s[17..19], 10);
    var offset: i64 = 0;
    const tail = s[19..];
    if (tail.len == 1 and tail[0] == 'Z') {} else if (tail.len == 6 and (tail[0] == '+' or tail[0] == '-') and tail[3] == ':') {
        const oh = try std.fmt.parseInt(i64, tail[1..3], 10);
        const om = try std.fmt.parseInt(i64, tail[4..6], 10);
        offset = (oh * 3600 + om * 60) * if (tail[0] == '-') @as(i64, -1) else 1;
    } else return error.BadTime;
    return daysFromCivil(year, month, day) * 86400 + hour * 3600 + minute * 60 + second - offset;
}

/// Unix seconds to `YYYY-MM-DDTHH:MM:SSZ` (a `git fetch --shallow-since` date).
pub fn formatIso(a: Allocator, epoch: i64) ![]u8 {
    const secs: u64 = @intCast(@max(epoch, 0));
    const es: std.time.epoch.EpochSeconds = .{ .secs = secs };
    const yd = es.getEpochDay().calculateYearDay();
    const md = yd.calculateMonthDay();
    const ds = es.getDaySeconds();
    return std.fmt.allocPrint(a, "{d:0>4}-{d:0>2}-{d:0>2}T{d:0>2}:{d:0>2}:{d:0>2}Z", .{ yd.year, md.month.numeric(), md.day_index + 1, ds.getHoursIntoDay(), ds.getMinutesIntoHour(), ds.getSecondsIntoMinute() });
}

// ---- inputs -----------------------------------------------------------

/// The format `git log` is asked for: sha, subject and body, fields split by
/// 0x1f and records ended by 0x1e.
pub const log_format = "--format=%H%x1f%s%x1f%b%x1e";

/// Parse `git log --first-parent --reverse` output in `log_format`.
pub fn parseLog(a: Allocator, raw: []const u8) ![]Commit {
    var commits: std.ArrayList(Commit) = .empty;
    var records = std.mem.splitScalar(u8, raw, 0x1e);
    while (records.next()) |record| {
        const trimmed = std.mem.trim(u8, record, "\r\n");
        if (trimmed.len == 0) continue;
        var fields = std.mem.splitScalar(u8, trimmed, 0x1f);
        const sha = fields.next() orelse continue;
        const subject = fields.next() orelse "";
        const body = fields.next() orelse "";
        try commits.append(a, .{ .sha = sha, .subject = subject, .body = body });
    }
    return commits.toOwnedSlice(a);
}

/// `gh issue list --state all --json number,closedAt` (pull requests are not
/// issues there). An open issue's closedAt is null or year 1.
pub fn parseIssues(a: Allocator, json: []const u8) ![]Issue {
    const Row = struct { number: u32, closedAt: ?[]const u8 = null, title: []const u8 = "" };
    const rows = try std.json.parseFromSliceLeaky([]const Row, a, json, .{ .ignore_unknown_fields = true });
    var out: std.ArrayList(Issue) = .empty;
    for (rows) |row| {
        const closed: ?i64 = if (row.closedAt) |text| (parseIso(text) catch null) else null;
        try out.append(a, .{ .number = row.number, .closed_at = if (closed) |t| (if (t > 0) t else null) else null, .title = row.title });
    }
    return out.toOwnedSlice(a);
}

/// The newest `nightly-YYYY-MM-DD` tag before `this_tag` among `tags`
/// (`libcrane-` tags and anything else are not nightlies), or null.
pub fn previousNightly(tags: []const []const u8, this_tag: []const u8) ?[]const u8 {
    var best: ?[]const u8 = null;
    for (tags) |tag| {
        if (!isNightlyTag(tag)) continue;
        if (std.mem.order(u8, tag, this_tag) != .lt) continue;
        if (best == null or std.mem.order(u8, tag, best.?) == .gt) best = tag;
    }
    return best;
}

/// The newest release (`vX.Y.Z`, no pre-release) before `this_tag` among
/// `tags`, by semantic version: a release's "Changes since" window. Null
/// before the first release (`firstRelease` then stands in its place).
pub fn previousRelease(tags: []const []const u8, this_tag: []const u8) ?[]const u8 {
    const this = releaseVersion(this_tag) orelse return null;
    var best: ?[]const u8 = null;
    var best_version: std.SemanticVersion = undefined;
    for (tags) |tag| {
        const v = releaseVersion(tag) orelse continue;
        if (v.pre != null) continue;
        if (v.order(this) != .lt) continue;
        if (best == null or v.order(best_version) == .gt) {
            best = tag;
            best_version = v;
        }
    }
    return best;
}

fn releaseVersion(tag: []const u8) ?std.SemanticVersion {
    if (tag.len < 2 or tag[0] != 'v' or !std.ascii.isDigit(tag[1])) return null;
    return std.SemanticVersion.parse(tag[1..]) catch null;
}

/// The first release's notes, in place of a "Changes since" section: what
/// it delivers is its CHANGELOG.md section, at its own tag.
pub fn firstRelease(a: Allocator, repo_slug: []const u8, tag: []const u8) ![]u8 {
    return std.fmt.allocPrint(a, "## What Crane {s} delivers\n\nCrane's first release. What it delivers and its known limits are in [CHANGELOG.md](https://github.com/{s}/blob/{s}/CHANGELOG.md).\n\n", .{ tag[1..], repo_slug, tag });
}

fn isNightlyTag(tag: []const u8) bool {
    const prefix = "nightly-";
    if (!std.mem.startsWith(u8, tag, prefix) or tag.len != prefix.len + 10) return false;
    const d = tag[prefix.len..];
    for (d, 0..) |ch, i| {
        if (i == 4 or i == 7) {
            if (ch != '-') return false;
        } else if (!std.ascii.isDigit(ch)) return false;
    }
    return true;
}

// ---- the window's issues and PRs --------------------------------------

fn lessU32(_: void, x: u32, y: u32) bool {
    return x < y;
}

fn sortedUnique(a: Allocator, list: *std.ArrayList(u32)) ![]const u32 {
    std.mem.sort(u32, list.items, {}, lessU32);
    var n: usize = 0;
    for (list.items) |v| {
        if (n > 0 and list.items[n - 1] == v) continue;
        list.items[n] = v;
        n += 1;
    }
    list.shrinkRetainingCapacity(n);
    return list.toOwnedSlice(a);
}

/// The numbers a message closes: every `Fixes #N` / `Closes #N` (also
/// Fixed, Closed, Resolves, Resolved; any case), in the order written.
pub fn closingRefs(a: Allocator, message: []const u8) ![]u32 {
    var out: std.ArrayList(u32) = .empty;
    const keywords = [_][]const u8{ "fixes", "fixed", "fix", "closes", "closed", "close", "resolves", "resolved", "resolve" };
    var i: usize = 0;
    while (i < message.len) : (i += 1) {
        if (message[i] != '#') continue;
        // A word right before " #".
        if (i < 2 or message[i - 1] != ' ') continue;
        var start = i - 1;
        while (start > 0 and std.ascii.isAlphabetic(message[start - 1])) start -= 1;
        const word = message[start .. i - 1];
        if (start > 0 and (std.ascii.isAlphanumeric(message[start - 1]) or message[start - 1] == '_')) continue;
        var hit = false;
        for (keywords) |k| if (std.ascii.eqlIgnoreCase(word, k)) {
            hit = true;
        };
        if (!hit) continue;
        var end = i + 1;
        while (end < message.len and std.ascii.isDigit(message[end])) end += 1;
        if (end == i + 1) continue;
        try out.append(a, std.fmt.parseInt(u32, message[i + 1 .. end], 10) catch continue);
    }
    return out.toOwnedSlice(a);
}

/// The `PR #N` references of a message.
pub fn prRefs(a: Allocator, message: []const u8) ![]u32 {
    var out: std.ArrayList(u32) = .empty;
    var from: usize = 0;
    while (std.mem.indexOfPos(u8, message, from, "PR #")) |at| {
        var end = at + 4;
        while (end < message.len and std.ascii.isDigit(message[end])) end += 1;
        if (end > at + 4) try out.append(a, std.fmt.parseInt(u32, message[at + 4 .. end], 10) catch 0);
        from = end;
    }
    return out.toOwnedSlice(a);
}

/// The issues closed in a window: the issues (`all`: every issue of the
/// repository, so a pull request is never one) whose closedAt falls in
/// (from, to], plus every number a commit's message closes that is an issue.
/// Sorted numerically, each once.
pub fn issuesClosed(a: Allocator, commits: []const Commit, all: []const Issue, from: i64, to: i64) ![]const u32 {
    var out: std.ArrayList(u32) = .empty;
    for (all) |issue| {
        if (issue.closed_at) |t| if (t > from and t <= to) try out.append(a, issue.number);
    }
    for (commits) |commit| {
        const message = try std.fmt.allocPrint(a, "{s}\n{s}", .{ commit.subject, commit.body });
        for (try closingRefs(a, message)) |n| {
            var is_issue = false;
            for (all) |issue| if (issue.number == n) {
                is_issue = true;
            };
            if (is_issue) try out.append(a, n);
        }
    }
    return sortedUnique(a, &out);
}

pub fn prsReferenced(a: Allocator, commits: []const Commit) ![]const u32 {
    var out: std.ArrayList(u32) = .empty;
    for (commits) |commit| {
        const message = try std.fmt.allocPrint(a, "{s}\n{s}", .{ commit.subject, commit.body });
        for (try prRefs(a, message)) |n| if (n != 0) try out.append(a, n);
    }
    return sortedUnique(a, &out);
}

// ---- cleaning a subject -----------------------------------------------

pub const Kind = enum {
    /// A line for "### Merged".
    line,
    /// Counted under "Tooling and tests".
    tooling,
    /// Could not be cleaned with confidence: its issue references only.
    refs_only,
    /// Nothing to say and no reference.
    other,
};

pub const Cleaned = struct {
    kind: Kind,
    /// The line's text (without the "- "), for `line` and `refs_only`.
    text: []const u8 = "",
};

/// The longest description kept; a longer one is cut at its last clause.
const max_description = 260;

/// Subjects of work that is not the engine: the merge gate, remote tooling,
/// worklists, lessons, docs, test-only changes, performance reports.
const tooling_marks = [_][]const u8{
    "merge_gate",   "merge-gate",   "tmp/remote",  "worklist",          "docs only",
    "docs/",        "lesson",       "readme",      "wpt_ab",            "perf_bench",
    "cost pair",    "cost base",    "cost check",  "performance round", "performance report",
    "linux report", "window queue", "wpt fork",    "(docs only)",       "generation ",
    "hosts line",   "a/b",          "bug-finding", "tests/wpt",
};

fn startsWithIgnoreCase(s: []const u8, prefix: []const u8) bool {
    return s.len >= prefix.len and std.ascii.eqlIgnoreCase(s[0..prefix.len], prefix);
}

fn containsIgnoreCase(hay: []const u8, needle: []const u8) bool {
    return std.ascii.findIgnoreCase(hay, needle) != null;
}

/// `rest` is the subject after a merge's prefix. A tooling word counts at the
/// start of the description (what the change is about), not anywhere in it:
/// a feature's line may mention perf_bench in passing.
fn isTooling(subject: []const u8, rest: []const u8) bool {
    const head = rest[0..@min(rest.len, 80)];
    for (tooling_marks) |mark| if (containsIgnoreCase(head, mark)) return true;
    if (containsIgnoreCase(subject[subject.len -| 48..], "docs only")) return true;
    const prefixes = [_][]const u8{ "tests:", "tests/", "test:", "docs:", "docs/", "WPT:", "lesson", "build:" };
    for (prefixes) |p| if (startsWithIgnoreCase(subject, p)) return true;
    return false;
}

/// Public technology names that look like lane names (letters then digits).
const tech_words = [_][]const u8{
    "utf8",   "utf16",    "utf32",     "sha1",    "sha256", "sha384",  "sha512", "base64", "base32",
    "ipv4",   "ipv6",     "http2",     "http3",   "webgl2", "wasm32",  "wasm64", "win32",  "crc32",
    "arm64",  "aarch64",  "amd64",     "int8",    "int16",  "int32",   "int64",  "uint8",  "uint16",
    "uint32", "uint64",   "float32",   "float64", "ucs2",   "iso8859", "x86",    "md5",    "sse2",
    "sha3",   "bigint64", "biguint64", "es2015",  "es2020", "es2021",  "es2022", "es2023", "es2024",
};

fn isTechWord(word: []const u8) bool {
    for (tech_words) |t| if (std.mem.eql(u8, word, t)) return true;
    return false;
}

/// A token of the forms lanes and rulings are named in: three or more
/// lowercase letters, digits, then optionally `-...` (`conc1`, `load119-p2`,
/// `vendor1-5`, `costbase1`).
fn isLaneShaped(word: []const u8) bool {
    var i: usize = 0;
    while (i < word.len and word[i] >= 'a' and word[i] <= 'z') i += 1;
    // "af2-autofocus-...": two letters count when a hyphen continues the name.
    if (i < 2) return false;
    const letters = i;
    const digits_start = i;
    while (i < word.len and std.ascii.isDigit(word[i])) i += 1;
    if (i == digits_start) return false;
    if (i == word.len) return letters >= 3;
    return word[i] == '-';
}

fn isWarmSlot(word: []const u8) bool {
    if (word.len < 2 or word[0] != 'w' or word[1] < '1' or word[1] > '8') return false;
    return word.len == 2 or (word.len == 4 and word[2] == '-' and std.ascii.isAlphabetic(word[3]));
}

/// The first thing in `text` that names something internal - a lane, a
/// ruling, a host, a local path, a queue number, a warm slot, or a process
/// word - as the text itself; null when there is none.
pub fn leakedToken(text: []const u8) ?[]const u8 {
    const substrings = [_][]const u8{ "/users/", "~/", "tmp/", "/tmp", ".claude", ".local", "crane-remote", "crane-pool", "main:", "post-audit", "author kept", "perf_bench", "merge_gate", "wpt_ab", "lane/", "ssh " };
    for (substrings) |s| if (std.ascii.findIgnoreCase(text, s)) |at| return text[at .. at + s.len];
    // "queue 321": the queue's numbers.
    var from: usize = 0;
    while (std.ascii.findIgnoreCasePos(text, from, "queue ")) |at| {
        const after = at + 6;
        if (after < text.len and std.ascii.isDigit(text[after])) return text[at .. after + 1];
        from = after;
    }
    var i: usize = 0;
    while (i < text.len) {
        while (i < text.len and !isWordChar(text[i])) i += 1;
        const start = i;
        while (i < text.len and isWordChar(text[i])) i += 1;
        if (start == i) break;
        const word = text[start..i];
        var lower_buffer: [64]u8 = undefined;
        if (word.len > lower_buffer.len) continue;
        const lower = std.ascii.lowerString(&lower_buffer, word);
        const names = [_][]const u8{ "lane", "lanes", "ruling", "rulings", "integrator", "chat", "chat2", "chat3", "server1", "server2", "server3", "linux-1", "linux-2", "macos-1", "macos-3", "macos-2", "wq", "pool-lane", "ruled" };
        for (names) |n| if (std.mem.eql(u8, lower, n)) return word;
        if (isWarmSlot(lower)) return word;
        if (std.mem.eql(u8, lower, "user") or std.mem.eql(u8, lower, "users")) {
            // "the user's", "(user, ..." name the person; "user activation", "user agent" are the platform's.
            var j = i;
            while (j < text.len and (text[j] == ' ' or text[j] == '\'')) j += 1;
            const next_start = j;
            while (j < text.len and std.ascii.isAlphabetic(text[j])) j += 1;
            const next = text[next_start..j];
            const platform = [_][]const u8{ "activation", "gesture", "timing", "interaction", "input", "agent", "select", "agents", "action", "actions", "defined", "visible", "scripts", "stylesheet", "style", "verification", "presence", "preferences", "preference" };
            var ok = false;
            for (platform) |p| if (std.ascii.eqlIgnoreCase(next, p)) {
                ok = true;
            };
            if (!ok) return word;
        }
        if (isLaneShaped(lower) and !isTechWord(lower)) return word;
    }
    return null;
}

/// True when `text` names something internal (`leakedToken`).
pub fn leaks(text: []const u8) bool {
    return leakedToken(text) != null;
}

fn isWordChar(ch: u8) bool {
    return std.ascii.isAlphanumeric(ch) or ch == '_' or ch == '-';
}

/// "(Fixes #411, Refs #409)" at `s[0]`: the group's text without the
/// parentheses, and its length; null when `s` does not start with a group of
/// issue references only.
fn refsGroup(s: []const u8) ?struct { text: []const u8, len: usize } {
    if (s.len < 3 or s[0] != '(') return null;
    const close = std.mem.indexOfScalar(u8, s, ')') orelse return null;
    const inner = s[1..close];
    var parts = std.mem.splitSequence(u8, inner, ", ");
    var any = false;
    while (parts.next()) |part| {
        const words = [_][]const u8{ "Fixes #", "Refs #", "Closes #", "GH #" };
        var ok = false;
        for (words) |w| if (std.mem.startsWith(u8, part, w)) {
            const digits = part[w.len..];
            if (digits.len > 0) {
                ok = true;
                for (digits) |ch| if (!std.ascii.isDigit(ch)) {
                    ok = false;
                };
            }
        };
        if (!ok) return null;
        any = true;
    }
    if (!any) return null;
    return .{ .text = inner, .len = close + 1 };
}

/// The parts of a parenthetical that are issue references ("Fixes #N",
/// "Refs #N", "Closes #N"), joined by ", ".
fn issueRefsOf(a: Allocator, inner: []const u8) ![]const u8 {
    var out: std.ArrayList(u8) = .empty;
    var parts = std.mem.splitSequence(u8, inner, ", ");
    while (parts.next()) |part| {
        const words = [_][]const u8{ "Fixes #", "Refs #", "Closes #" };
        for (words) |w| {
            if (!std.mem.startsWith(u8, part, w) or part.len == w.len) continue;
            var all_digits = true;
            for (part[w.len..]) |ch| if (!std.ascii.isDigit(ch)) {
                all_digits = false;
            };
            if (!all_digits) continue;
            if (out.items.len > 0) try out.appendSlice(a, ", ");
            try out.appendSlice(a, part);
        }
    }
    return out.toOwnedSlice(a);
}

/// "Batch A - ", "B5a - ", "batch 7 - ": a lane's batch label, not a change.
fn stripBatch(s: []const u8) []const u8 {
    const at = std.mem.indexOf(u8, s, " - ") orelse return s;
    const label = s[0..at];
    if (label.len > 9) return s;
    const batch = startsWithIgnoreCase(label, "batch ");
    const short_id = label.len >= 2 and (label[0] == 'B' or label[0] == 'b') and std.ascii.isDigit(label[1]);
    return if (batch or short_id) s[at + 3 ..] else s;
}

/// The first sentence of `s`: up to the first ". " before a capital letter
/// or digit, or the whole string; trailing punctuation dropped.
fn firstSentence(s: []const u8) []const u8 {
    var end = s.len;
    var i: usize = 0;
    while (i + 2 < s.len) : (i += 1) {
        if (s[i] == '.' and s[i + 1] == ' ' and (std.ascii.isUpper(s[i + 2]) or std.ascii.isDigit(s[i + 2]))) {
            end = i;
            break;
        }
    }
    return std.mem.trimEnd(u8, s[0..end], " .:;,-");
}

/// Parentheses and backticks of `s` all closed.
fn balanced(s: []const u8) bool {
    var depth: i32 = 0;
    var ticks: usize = 0;
    for (s) |ch| {
        if (ch == '(') depth += 1;
        if (ch == ')') depth -= 1;
        if (ch == '`') ticks += 1;
    }
    return depth == 0 and ticks % 2 == 0;
}

/// A cut that ends on a word that needs a next one.
fn dangling(cut: []const u8) bool {
    const at = std.mem.lastIndexOfScalar(u8, cut, ' ') orelse return false;
    const last = cut[at + 1 ..];
    const open = [_][]const u8{ "and", "or", "the", "a", "an", "of", "with", "to", "in", "on", "for", "by", "as", "from", "that", "which", "its", "their", "than", "but", "not", "no", "is", "are" };
    for (open) |w| if (std.ascii.eqlIgnoreCase(last, w)) return true;
    return false;
}

/// Cut `s` at its last clause boundary before `max_description` that closes
/// every parenthesis and backtick; null when it has none.
fn cutAtClause(s: []const u8) ?[]const u8 {
    if (s.len <= max_description) return s;
    // A clause of its own ends at "; ", " - " or ": "; a comma is the
    // second choice (it can split a list).
    const passes = [_][]const []const u8{ &.{ "; ", " - ", ": " }, &.{", "} };
    for (passes) |marks| {
        var end: usize = max_description;
        while (end >= 40) : (end -= 1) {
            for (marks) |m| {
                if (!std.mem.startsWith(u8, s[end..], m)) continue;
                const cut = std.mem.trimEnd(u8, s[0..end], " .:;,-");
                if (balanced(cut) and !dangling(cut)) return cut;
            }
        }
    }
    return null;
}

/// One commit subject for the public notes (rules in the file header).
pub fn cleanSubject(a: Allocator, subject: []const u8) !Cleaned {
    var rest: []const u8 = subject;
    var refs: []const u8 = "";
    var merge = false;
    if (std.mem.startsWith(u8, rest, "Merge ") and !std.mem.startsWith(u8, rest, "Merge branch") and !std.mem.startsWith(u8, rest, "Merge main") and !std.mem.startsWith(u8, rest, "Merge remote")) {
        merge = true;
        // "Merge <name> <sha>" (name: lane/<name> or a bare lane name) then
        // an optional " (group)" then ": description".
        const after_merge = rest["Merge ".len..];
        const sp1 = std.mem.indexOfScalar(u8, after_merge, ' ') orelse return refsOnly(a, subject);
        const after_name = after_merge[sp1 + 1 ..];
        const sp2 = std.mem.indexOfAny(u8, after_name, " :") orelse return refsOnly(a, subject);
        for (after_name[0..sp2]) |ch| if (!std.ascii.isHex(ch)) return refsOnly(a, subject);
        rest = after_name[sp2..];
        if (rest.len > 0 and rest[0] == ' ') rest = rest[1..];
        // The group may hold process words ("queue 314", "#87 F3c2a"); only
        // its issue references are kept.
        if (rest.len > 0 and rest[0] == '(') {
            if (std.mem.indexOfScalar(u8, rest, ')')) |close| {
                refs = try issueRefsOf(a, rest[1..close]);
                rest = rest[close + 1 ..];
            }
        }
        if (!std.mem.startsWith(u8, rest, ": ")) return refsOnlyWith(a, subject, refs);
        rest = rest[2..];
    } else if (std.mem.startsWith(u8, rest, "Merge ")) {
        return refsOnly(a, subject);
    }
    // A trailing "(Refs #404)" on a plain commit.
    if (!merge) {
        if (std.mem.lastIndexOfScalar(u8, rest, '(')) |open| {
            if (refsGroup(rest[open..])) |g| if (open + g.len == rest.len) {
                refs = g.text;
                rest = std.mem.trimEnd(u8, rest[0..open], " ");
            };
        }
    }
    if (isTooling(subject, rest)) return .{ .kind = .tooling };
    const sentence = firstSentence(stripBatch(rest));
    if (sentence.len < 8) return refsOnlyWith(a, subject, refs);
    const cut = cutAtClause(sentence) orelse return refsOnlyWith(a, subject, refs);
    if (leaks(cut)) return refsOnlyWith(a, subject, refs);
    var desc = try a.dupe(u8, cut);
    // A sentence starts with a capital, unless it starts with an identifier
    // (window.open, stop(), javascript:).
    const first_word = cut[0 .. std.mem.indexOfScalar(u8, cut, ' ') orelse cut.len];
    var interior_capital = false;
    for (first_word[1..]) |ch| if (std.ascii.isUpper(ch)) {
        interior_capital = true;
    };
    if (std.ascii.isLower(cut[0]) and !interior_capital and std.mem.indexOfAny(u8, first_word, ".()_:") == null) desc[0] = std.ascii.toUpper(cut[0]);
    const text = if (refs.len > 0) try std.fmt.allocPrint(a, "{s} ({s})", .{ desc, refs }) else desc;
    return .{ .kind = .line, .text = text };
}

fn refsOnly(a: Allocator, subject: []const u8) !Cleaned {
    return refsOnlyWith(a, subject, "");
}

/// "Changes for #119, #120" from the references in `refs` or, when there are
/// none, from the subject's own `#N` numbers.
fn refsOnlyWith(a: Allocator, subject: []const u8, refs: []const u8) !Cleaned {
    var numbers: std.ArrayList(u32) = .empty;
    const source = if (refs.len > 0) refs else subject;
    // Only numbers the subject itself calls issues: "Fixes #N", "Refs #N",
    // "Closes #N", "GH #N" (other #N are upstream pull requests).
    var i: usize = 0;
    while (i < source.len) : (i += 1) {
        if (source[i] != '#') continue;
        const before = source[0..i];
        const keyed = std.mem.endsWith(u8, before, "Fixes ") or std.mem.endsWith(u8, before, "Refs ") or std.mem.endsWith(u8, before, "Closes ") or std.mem.endsWith(u8, before, "GH ");
        var end = i + 1;
        while (end < source.len and std.ascii.isDigit(source[end])) end += 1;
        if (keyed and end > i + 1) try numbers.append(a, std.fmt.parseInt(u32, source[i + 1 .. end], 10) catch continue);
        i = end;
    }
    const sorted = try sortedUnique(a, &numbers);
    if (sorted.len == 0) return .{ .kind = .other };
    var out: std.ArrayList(u8) = .empty;
    try out.appendSlice(a, "Changes for ");
    for (sorted, 0..) |n, k| {
        if (k > 0) try out.appendSlice(a, ", ");
        try out.print(a, "#{d}", .{n});
    }
    return .{ .kind = .refs_only, .text = try out.toOwnedSlice(a) };
}

// ---- release notes from merge-commit trailers ---------------------------
//
// Lane notes2 (#589; the user, 2026-12-17: the notes must read in
// categories, with no hand rewrite). Each merge commit to main carries its
// public release note as trailers, written by the integrator at merge time:
//
//     Release-note-category: New|Breaking|Performance|Correctness|Fixes|Internal
//     Release-note: **Bold lead** (#123): one plain sentence.
//      - or sub-bullets, each on a line that starts with a space
//
// A Release-note belongs to the Release-note-category line before it, and a
// message may carry several of each (a merge that adds a feature and fixes a
// bug names both). `Internal` leaves the merge out of the notes (tooling,
// tests only, docs, process) and takes no note.

/// The categories, in the order the notes print them.
pub const Category = enum { New, Breaking, Performance, Correctness, Fixes, Internal };

/// The line that names the categories, for a refusal's "add this".
const category_choices = "New|Breaking|Performance|Correctness|Fixes|Internal";

/// One public note: its category and its Markdown, line by line - the first
/// line is the entry's text (the bullet's "- " is added when it prints), the
/// others its continuation, already de-indented.
pub const Note = struct { category: Category, text: []const u8 };

/// Why a message's trailers are not usable, and the line (or lines) that
/// would make them so.
pub const Bad = struct { reason: []const u8, add: []const u8 };

pub const Trailers = union(enum) {
    /// No trailer line at all.
    none,
    /// Every Release-note of the message; empty for a message that is only
    /// Internal.
    notes: []const Note,
    bad: Bad,
};

const add_both = "Release-note-category: " ++ category_choices ++ "\nRelease-note: **<short bold lead>** (#<issue>): <one plain public sentence, or - sub-bullets on lines that start with a space>";
const add_note = "Release-note: **<short bold lead>** (#<issue>): <one plain public sentence, or - sub-bullets on lines that start with a space>";

fn keyValue(line: []const u8, key: []const u8) ?[]const u8 {
    if (line.len < key.len or !std.ascii.eqlIgnoreCase(line[0..key.len], key)) return null;
    return line[key.len..];
}

fn leadingSpace(line: []const u8) usize {
    var n: usize = 0;
    while (n < line.len and (line[n] == ' ' or line[n] == '\t')) n += 1;
    return n;
}

/// The note the lines `first` (the trailer's own text, maybe empty) and
/// `rest` (its indented continuation lines) make: null when it is empty.
fn buildNote(a: Allocator, category: Category, first: []const u8, rest: []const []const u8) !?Note {
    var lines: std.ArrayList([]const u8) = .empty;
    var indent: usize = std.math.maxInt(usize);
    for (rest) |line| indent = @min(indent, leadingSpace(line));
    var lead = std.mem.trim(u8, first, " \t");
    var from: usize = 0;
    if (lead.len == 0) {
        // The note starts on the next line.
        if (rest.len == 0) return null;
        lead = std.mem.trim(u8, rest[0], " \t");
        from = 1;
        if (lead.len == 0) return null;
    }
    if (std.mem.startsWith(u8, lead, "- ")) lead = std.mem.trimStart(u8, lead[2..], " ");
    if (lead.len == 0) return null;
    try lines.append(a, lead);
    for (rest[from..]) |line| try lines.append(a, std.mem.trimEnd(u8, line[indent..], " \t"));
    return .{ .category = category, .text = try std.mem.join(a, "\n", lines.items) };
}

/// The trailers of a commit message (subject and body). A trailer line starts
/// at column 0 with its key (any case); its continuation lines start with a
/// space or tab; a blank line, or any other line, ends it.
pub fn parseTrailers(a: Allocator, message: []const u8) !Trailers {
    var notes: std.ArrayList(Note) = .empty;
    var saw = false;
    var category: ?Category = null;
    // The category line whose first Release-note has not come yet.
    var owes_note: ?Category = null;
    var open_first: ?[]const u8 = null;
    var open_rest: std.ArrayList([]const u8) = .empty;
    var lines = std.mem.splitScalar(u8, message, '\n');
    while (true) {
        const raw = lines.next();
        const line = if (raw) |r| std.mem.trimEnd(u8, r, " \t\r") else "";
        const continuation = raw != null and line.len > 0 and (raw.?[0] == ' ' or raw.?[0] == '\t');
        if (open_first != null and continuation) {
            try open_rest.append(a, line);
            continue;
        }
        // The line does not continue the open note: close it.
        if (open_first) |first| {
            const made = try buildNote(a, category.?, first, open_rest.items);
            if (made) |n| {
                try notes.append(a, n);
            } else return .{ .bad = .{ .reason = "an empty Release-note", .add = add_note } };
            open_first = null;
            open_rest.clearRetainingCapacity();
        }
        if (raw == null) break;
        if (keyValue(line, "Release-note-category:")) |value| {
            saw = true;
            if (owes_note) |c| return .{ .bad = .{ .reason = try std.fmt.allocPrint(a, "Release-note-category {s} has no Release-note", .{@tagName(c)}), .add = add_note } };
            const name = std.mem.trim(u8, value, " \t");
            category = std.meta.stringToEnum(Category, name) orelse return .{ .bad = .{ .reason = try std.fmt.allocPrint(a, "unknown category \"{s}\" (the categories are {s})", .{ name, category_choices }), .add = "Release-note-category: " ++ category_choices } };
            owes_note = if (category.? == .Internal) null else category;
        } else if (keyValue(line, "Release-note:")) |value| {
            saw = true;
            const c = category orelse return .{ .bad = .{ .reason = "a Release-note before any Release-note-category", .add = add_both } };
            if (c == .Internal) return .{ .bad = .{ .reason = "the category Internal takes no Release-note (it leaves the merge out of the notes)", .add = "Release-note-category: " ++ category_choices ++ "   (a public category in place of Internal), or drop the Release-note line" } };
            owes_note = null;
            open_first = value;
        }
    }
    if (owes_note) |c| return .{ .bad = .{ .reason = try std.fmt.allocPrint(a, "Release-note-category {s} has no Release-note", .{@tagName(c)}), .add = add_note } };
    if (!saw) return .none;
    return .{ .notes = try notes.toOwnedSlice(a) };
}

/// Why a note may not be published, as text for the log or the merge check;
/// null when it is public text.
fn noteProblem(a: Allocator, note: Note) !?Bad {
    if (leakedToken(note.text)) |word| {
        return .{
            .reason = try std.fmt.allocPrint(a, "the Release-note names \"{s}\", an internal name (a lane, ruling, host, path, queue or process word); the notes are public text - say what a user sees instead", .{word}),
            .add = "rewrite the Release-note line without it",
        };
    }
    var lines = std.mem.splitScalar(u8, note.text, '\n');
    while (lines.next()) |line| {
        if (line.len > 0 and line[0] == '#') return .{ .reason = "a Release-note line starts a Markdown heading (the notes' headings are the categories)", .add = "rewrite the Release-note line without a leading #" };
    }
    return null;
}

/// What is wrong with a merge message's release note, null when it is fine:
/// trailers present and valid, every note public text. The merge check
/// (tools/merge_gate.zig --check-message) prints it.
pub fn checkMessage(a: Allocator, message: []const u8) !?Bad {
    switch (try parseTrailers(a, message)) {
        .none => return .{ .reason = "the message has no Release-note-category trailer (the nightly's notes are grouped by it)", .add = add_both },
        .bad => |b| return b,
        .notes => |notes| {
            for (notes) |n| if (try noteProblem(a, n)) |bad| return bad;
            return null;
        },
    }
}

/// True when any of `commits` carries release-note trailers (valid or not).
pub fn anyTrailers(a: Allocator, commits: []const Commit) !bool {
    for (commits) |commit| {
        const message = try std.fmt.allocPrint(a, "{s}\n{s}", .{ commit.subject, commit.body });
        if ((try parseTrailers(a, message)) != .none) return true;
    }
    return false;
}

// ---- the section ------------------------------------------------------

fn short(sha: []const u8) []const u8 {
    return sha[0..@min(sha.len, 9)];
}

fn plural(n: usize) []const u8 {
    return if (n == 1) "change" else "changes";
}

pub const Rendered = struct {
    text: []u8,
    /// Lines for the publish log (each starts with "WARNING"): the merges
    /// whose note is missing, malformed or refused. Never part of the notes.
    warnings: []const []const u8,
};

/// The notes of one category, as the bullets they print: an entry whose first
/// line is the same as an earlier entry's of that category joins it (its
/// other lines follow the earlier ones), so a lane's batches that share a
/// lead are one entry.
fn entriesOf(a: Allocator, notes: []const Note, category: Category, out: *std.ArrayList(std.ArrayList(u8))) !void {
    var leads: std.ArrayList([]const u8) = .empty;
    for (notes) |note| {
        if (note.category != category) continue;
        const nl = std.mem.indexOfScalar(u8, note.text, '\n');
        const lead = note.text[0 .. nl orelse note.text.len];
        var target: ?usize = null;
        for (leads.items, 0..) |l, i| if (std.mem.eql(u8, l, lead)) {
            target = i;
        };
        if (target == null) {
            try leads.append(a, lead);
            var entry: std.ArrayList(u8) = .empty;
            try entry.print(a, "- {s}\n", .{lead});
            try out.append(a, entry);
            target = leads.items.len - 1;
        }
        if (nl) |at| {
            var rest = std.mem.splitScalar(u8, note.text[at + 1 ..], '\n');
            while (rest.next()) |line| try out.items[target.?].print(a, "  {s}\n", .{line});
        }
    }
}

fn isMerge(subject: []const u8) bool {
    return std.mem.startsWith(u8, subject, "Merge ");
}

/// The "## Changes since <prev>" section, ending in a blank line so the
/// notes' own text follows it unchanged, and the log's warnings.
///
/// Layout: a heading and its bullets per category, in the order of
/// `Category` (a category with no entry has no heading); "### Other changes"
/// for the merges with no usable trailer (their cleaned subjects); "### Issues
/// closed"; the Full diff line. When the written summary (prose.zig) is
/// present - the old path, for a window with no trailers - the section keeps
/// its older layout: the summary, "### Issues closed", the merged lines in a
/// details block.
pub fn render(a: Allocator, repo_slug: []const u8, facts: Facts) !Rendered {
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(a);
    var warnings: std.ArrayList([]const u8) = .empty;
    try out.print(a, "## Changes since {s}\n\n", .{facts.prev_tag});
    var notes: std.ArrayList(Note) = .empty;
    var fallback: std.ArrayList([]const u8) = .empty;
    for (facts.commits) |commit| {
        const message = try std.fmt.allocPrint(a, "{s}\n{s}", .{ commit.subject, commit.body });
        var problem: ?[]const u8 = null;
        switch (try parseTrailers(a, message)) {
            .notes => |found| {
                var refused: ?[]const u8 = null;
                for (found) |n| if (refused == null) {
                    if (try noteProblem(a, n)) |bad| refused = bad.reason;
                };
                if (refused) |why| {
                    problem = try std.fmt.allocPrint(a, "its Release-note was refused ({s}); the note is not printed", .{why});
                } else try notes.appendSlice(a, found);
            },
            .bad => |bad| problem = try std.fmt.allocPrint(a, "its release-note trailers are unusable ({s}); add: {s}", .{ bad.reason, bad.add }),
            .none => {
                // A direct commit that is tooling or nothing is not a change a user reads; a merge always is one.
                const kind = (try cleanSubject(a, commit.subject)).kind;
                if (!isMerge(commit.subject) and (kind == .tooling or kind == .other)) continue;
                problem = "it has no Release-note-category trailer";
            },
        }
        if (problem) |why| {
            const subject = commit.subject[0..@min(commit.subject.len, 100)];
            try warnings.append(a, try std.fmt.allocPrint(a, "WARNING release notes: commit {s} ({s}): {s}; its cleaned subject goes {s}", .{ short(commit.sha), subject, why, if (facts.prose == null) "under \"Other changes\"" else "in the merged lines" }));
            const cleaned = try cleanSubject(a, commit.subject);
            switch (cleaned.kind) {
                .line, .refs_only => try fallback.append(a, cleaned.text),
                .tooling, .other => {},
            }
        }
    }
    if (facts.prose) |text| {
        try out.print(a, "{s}\n\n", .{std.mem.trim(u8, text, "\n")});
        try issuesClosedBlock(a, &out, facts);
        // The raw lines stay one click away.
        var tooling: usize = 0;
        var other: usize = 0;
        var details: std.ArrayList(u8) = .empty;
        for (facts.commits) |commit| {
            const cleaned = try cleanSubject(a, commit.subject);
            switch (cleaned.kind) {
                .line, .refs_only => try details.print(a, "- {s}\n", .{cleaned.text}),
                .tooling => tooling += 1,
                .other => other += 1,
            }
        }
        if (tooling > 0) try details.print(a, "- Tooling and tests: {d} {s}\n", .{ tooling, plural(tooling) });
        if (other > 0) try details.print(a, "- Other: {d} {s}\n", .{ other, plural(other) });
        if (facts.commits.len > 0) try out.print(a, "\n<details><summary>Merged changes ({d})</summary>\n\n{s}\n</details>\n", .{ facts.commits.len, details.items });
        try fullDiff(a, &out, repo_slug, facts);
        return .{ .text = try out.toOwnedSlice(a), .warnings = try warnings.toOwnedSlice(a) };
    }

    const categories = [_]Category{ .New, .Breaking, .Performance, .Correctness, .Fixes };
    for (categories) |category| {
        var entries: std.ArrayList(std.ArrayList(u8)) = .empty;
        try entriesOf(a, notes.items, category, &entries);
        if (entries.items.len == 0) continue;
        try out.print(a, "### {s}\n", .{@tagName(category)});
        for (entries.items) |entry| try out.appendSlice(a, entry.items);
        try out.append(a, '\n');
    }
    if (fallback.items.len > 0) {
        try out.appendSlice(a, "### Other changes\n");
        for (fallback.items) |line| try out.print(a, "- {s}\n", .{line});
        try out.append(a, '\n');
    }
    try issuesClosedBlock(a, &out, facts);
    try fullDiff(a, &out, repo_slug, facts);
    return .{ .text = try out.toOwnedSlice(a), .warnings = try warnings.toOwnedSlice(a) };
}

fn issuesClosedBlock(a: Allocator, out: *std.ArrayList(u8), facts: Facts) !void {
    try out.appendSlice(a, "### Issues closed\n");
    if (facts.issues_closed.len == 0) {
        try out.appendSlice(a, "None.\n");
    } else {
        for (facts.issues_closed, 0..) |n, i| {
            if (i > 0) try out.appendSlice(a, ", ");
            try out.print(a, "#{d}", .{n});
        }
        try out.appendSlice(a, "\n");
    }
}

fn fullDiff(a: Allocator, out: *std.ArrayList(u8), repo_slug: []const u8, facts: Facts) !void {
    try out.print(a, "\n**Full diff:** https://github.com/{s}/compare/{s}...{s}\n\n", .{ repo_slug, short(facts.prev_sha), short(facts.this_sha) });
}

/// The section's text (`render` without its warnings).
pub fn section(a: Allocator, repo_slug: []const u8, facts: Facts) ![]u8 {
    return (try render(a, repo_slug, facts)).text;
}

/// The library release's one-line pointer to the program release's section.
pub fn libraryPointer(a: Allocator, repo_slug: []const u8, prev_tag: []const u8, program_tag: []const u8) ![]u8 {
    return std.fmt.allocPrint(a, "**Changes since {s}:** see the [program's release notes](https://github.com/{s}/releases/tag/{s}).\n\n", .{ prev_tag, repo_slug, program_tag });
}

/// The written part of a previous nightly's notes: what lies between its
/// "## Changes since" heading and its "### Issues closed", the style example
/// the next summary is asked to follow. Null when it had none.
pub fn previousProse(body: []const u8) ?[]const u8 {
    const head = std.mem.indexOf(u8, body, "## Changes since ") orelse return null;
    const line_end = std.mem.indexOfScalarPos(u8, body, head, '\n') orelse return null;
    const tail = std.mem.indexOfPos(u8, body, line_end, "### Issues closed") orelse return null;
    const text = std.mem.trim(u8, body[line_end..tail], "\n ");
    return if (text.len == 0) null else text;
}
