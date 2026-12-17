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

// ---- the section ------------------------------------------------------

fn short(sha: []const u8) []const u8 {
    return sha[0..@min(sha.len, 9)];
}

fn plural(n: usize) []const u8 {
    return if (n == 1) "change" else "changes";
}

/// The "## Changes since <prev>" section, ending in a blank line so the
/// notes' own text follows it unchanged. The seam's prose, when it has any,
/// goes above "### Issues closed".
pub fn section(a: Allocator, repo_slug: []const u8, facts: Facts) ![]u8 {
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(a);
    try out.print(a, "## Changes since {s}\n\n", .{facts.prev_tag});
    if (facts.prose) |text| try out.print(a, "{s}\n\n", .{std.mem.trim(u8, text, "\n")});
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
    try out.print(a, "\n**Full diff:** https://github.com/{s}/compare/{s}...{s}\n\n", .{ repo_slug, short(facts.prev_sha), short(facts.this_sha) });
    return out.toOwnedSlice(a);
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
