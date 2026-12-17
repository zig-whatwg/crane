//! Reading a test framework's result from its own page, through the
//! DevTools console - what a person does in DevTools: wait until the
//! framework's report says the run ended, then read the report the page
//! shows. Nothing is injected into the page and no upstream file is edited
//! (the integrator, 2026-11-11: "drive pages only through what it offers a
//! user").
//!
//! Each reader is two expressions (`expressions`), evaluated in the page one
//! after the other as Chrome DevTools' console evaluates a typed line (CDP
//! Runtime.evaluate in REPL mode, its promise awaited: tools/crane_cdp.zig):
//! the first awaits the framework's FINAL summary - QUnit's
//! "N tests completed in M milliseconds" (its progress line, "N / M tests
//! completed.", never matches), Mocha's tests all reported against the
//! number its own progress divides by (Runner#grepTotal) - or the page's
//! budget; the second prints one line, `marker` and a JSON object, built
//! from the HTML report:
//!
//!   QUnit 2 (qunit.js, html reporter): `#qunit-tests > li` per test - its
//!   `.module-name` and `.test-name`, its class (pass / fail / skipped /
//!   "pass todo" / "fail todo"; "" or "running" while unfinished), its
//!   `.counts` "(failed, passed, total)" or "(total)", its own `.runtime`, the
//!   first `.qunit-assert-list > li.fail` with its expected and actual; a
//!   `#qunit-tests > li` without a test id is a global failure. The run's
//!   own totals are the `#qunit-testresult-display` text.
//!   Mocha (mocha.js, reporters/html): `#mocha-report li.test` per test, its
//!   suites the enclosing `li.suite > h1`, its title the h2's first text, its
//!   class (pass / fail / "pass pending"), `.duration`, and `pre.error` (or
//!   `.html-error`); a failed hook is reported as a test whose title is
//!   `"before each" hook for ...`. The run's own totals are `#mocha-stats`'
//!   passes and failures.
//!
//! The page also tells, for the exclusion check, every test the framework
//! registered whether it ran or not (QUnit.config.modules[].tests, Mocha's
//! suite tree), and the resources it loaded from other origins (ruling R6).
//!
//! The timers in the waits are the page's own: jQuery's tests install
//! Sinon's fake timers, which replace setTimeout and Date while a test runs,
//! so the wait takes one setInterval and the real Date.now before any test
//! runs (an interval already registered keeps firing; a new setTimeout made
//! under fake timers would never fire).

const std = @import("std");
const Allocator = std.mem.Allocator;
const journal = @import("journal.zig");

pub const marker = "CRANE-FW-RESULT ";

pub const Reader = @import("exclusions.zig").Reader;

const qunit_wait =
    \\await new Promise((resolve) => {
    \\  const now = Date.now.bind(Date), t0 = now();
    \\  let last = -1, changed = t0;
    \\  const id = setInterval(() => {
    \\    const d = document.getElementById("qunit-testresult-display");
    \\    const text = d ? d.textContent : "";
    \\    if (/\d+ tests completed in \d+ milliseconds|Tests aborted after/.test(text)) { clearInterval(id); resolve("done"); return; }
    \\    const n = document.querySelectorAll("#qunit-tests > li.pass, #qunit-tests > li.fail, #qunit-tests > li.skipped").length;
    \\    if (n !== last) { last = n; changed = now(); }
    \\    if (now() - t0 > __BUDGET__) { clearInterval(id); resolve("budget"); return; }
    \\    if (now() - changed > __STALL__) { clearInterval(id); resolve("stalled"); }
    \\  }, 500);
    \\})
;

const qunit_read =
    \\(() => {
    \\  const tx = (e) => (e ? e.textContent : null);
    \\  const q = (e, s) => e.querySelector(s);
    \\  const cut = (s) => (s == null ? null : s.length > 2000 ? s.slice(0, 2000) : s);
    \\  const disp = document.getElementById("qunit-testresult-display");
    \\  const tests = [], errors = [];
    \\  for (const li of document.querySelectorAll("#qunit-tests > li")) {
    \\    if (!li.id || li.id.indexOf("qunit-test-output-") !== 0) { errors.push(cut(tx(li))); continue; }
    \\    const fa = q(li, ".qunit-assert-list > li.fail");
    \\    let f = null;
    \\    if (fa) {
    \\      f = tx(q(fa, ".test-message")) || "";
    \\      const ex = q(fa, "tr.test-expected pre"), ac = q(fa, "tr.test-actual pre");
    \\      if (ex) f += "\nExpected: " + tx(ex);
    \\      if (ac) f += "\nResult: " + tx(ac);
    \\    }
    \\    const rt = Array.prototype.find.call(li.children, (c) => c.className === "runtime");
    \\    tests.push({ m: tx(q(li, ".module-name")), n: tx(q(li, ".test-name")), c: li.className, counts: tx(q(li, ".counts")), ms: rt ? tx(rt) : null, f: cut(f) });
    \\  }
    \\  const defined = [];
    \\  if (window.QUnit && QUnit.config && QUnit.config.modules) for (const m of QUnit.config.modules) for (const t of m.tests) defined.push(m.name + ": " + t.name);
    \\  const out = new Set();
    \\  try { for (const e of performance.getEntriesByType("resource")) out.add(e.name); } catch (e) {}
    \\  for (const e of document.querySelectorAll("script[src], link[href]")) out.add(e.src || e.href);
    \\  const resources = [...out].filter((u) => typeof u === "string" && /^https?:/.test(u) && new URL(u).origin !== location.origin);
    \\  console.log("CRANE-FW-RESULT " + JSON.stringify({ summary: tx(disp), tests, errors, defined, resources, userAgent: navigator.userAgent }));
    \\})()
;

const mocha_wait =
    \\await new Promise((resolve) => {
    \\  const now = Date.now.bind(Date), t0 = now();
    \\  let last = -1, changed = t0, settled = 0;
    \\  const expected = () => {
    \\    if (!window.mocha || !mocha.suite) return -1;
    \\    const g = mocha.options.grep, inv = !!mocha.options.invert;
    \\    let n = 0;
    \\    const walk = (s) => { for (const t of s.tests) { let m = g ? g.test(t.fullTitle()) : true; if (inv) m = !m; if (m) n++; } s.suites.forEach(walk); };
    \\    walk(mocha.suite);
    \\    return n;
    \\  };
    \\  const hook = /^"(before|after) (all|each)" hook/;
    \\  const id = setInterval(() => {
    \\    let n = 0;
    \\    for (const li of document.querySelectorAll("#mocha-report li.test")) { const h = li.querySelector("h2"); if (!(h && h.firstChild && hook.test(h.firstChild.textContent))) n++; }
    \\    const e = expected();
    \\    if (e >= 0 && n >= e) { if (++settled >= 3) { clearInterval(id); resolve("done"); } return; }
    \\    if (n !== last) { last = n; changed = now(); }
    \\    if (now() - t0 > __BUDGET__) { clearInterval(id); resolve("budget"); return; }
    \\    if (now() - changed > __STALL__) { clearInterval(id); resolve("stalled"); }
    \\  }, 500);
    \\})
;

const mocha_read =
    \\(() => {
    \\  const tx = (e) => (e ? e.textContent : null);
    \\  const cut = (s) => (s == null ? null : s.length > 2000 ? s.slice(0, 2000) : s);
    \\  const hook = /^"(before|after) (all|each)" hook/;
    \\  const tests = [], hooks = [];
    \\  for (const li of document.querySelectorAll("#mocha-report li.test")) {
    \\    const h2 = li.querySelector("h2");
    \\    let title = h2 && h2.firstChild && h2.firstChild.nodeType === 3 ? h2.firstChild.textContent : "";
    \\    if (li.classList.contains("fail") && title.endsWith(" ")) title = title.slice(0, -1);
    \\    const path = [];
    \\    for (let s = li.parentElement ? li.parentElement.closest("li.suite") : null; s; s = s.parentElement ? s.parentElement.closest("li.suite") : null) {
    \\      const h1 = Array.prototype.find.call(s.children, (c) => c.tagName === "H1");
    \\      path.unshift(tx(h1));
    \\    }
    \\    const err = li.querySelector("pre.error") || li.querySelector(".html-error");
    \\    const d = li.querySelector("span.duration");
    \\    const rec = { p: path, n: title, c: li.className, ms: d ? tx(d) : null, f: err ? cut(tx(err)) : null };
    \\    (hook.test(title) ? hooks : tests).push(rec);
    \\  }
    \\  const defined = [];
    \\  let expected = null;
    \\  if (window.mocha && mocha.suite) {
    \\    const g = mocha.options.grep, inv = !!mocha.options.invert;
    \\    expected = 0;
    \\    const walk = (s) => { for (const t of s.tests) { defined.push(t.fullTitle()); let m = g ? g.test(t.fullTitle()) : true; if (inv) m = !m; if (m) expected++; } s.suites.forEach(walk); };
    \\    walk(mocha.suite);
    \\  }
    \\  const num = (s) => { const e = document.querySelector(s); return e ? Number(e.textContent) : null; };
    \\  const out = new Set();
    \\  try { for (const e of performance.getEntriesByType("resource")) out.add(e.name); } catch (e) {}
    \\  for (const e of document.querySelectorAll("script[src], link[href]")) out.add(e.src || e.href);
    \\  const resources = [...out].filter((u) => typeof u === "string" && /^https?:/.test(u) && new URL(u).origin !== location.origin);
    \\  console.log("CRANE-FW-RESULT " + JSON.stringify({ passes: num("#mocha-stats .passes em"), failures: num("#mocha-stats .failures em"), expected, tests, hooks, defined, resources, userAgent: navigator.userAgent }));
    \\})()
;

/// A page's two expressions: the wait, then the read (null: the page's
/// report is its console output, which the harness reads as it comes).
pub const Expressions = struct {
    wait: []const u8,
    read: ?[]const u8,
};

/// The expressions for one page, the page's budget and stall time filled
/// in.
pub fn expressions(arena: Allocator, reader: Reader, budget_ms: u64, stall_ms: u64) !Expressions {
    // Jasmine's report is its console output: the wait only keeps the page
    // open for its budget, and the harness ends the crane once the report
    // is printed (jasmineEnded).
    if (reader == .jasmine_console) return .{ .wait = try std.fmt.allocPrint(arena, "await new Promise((resolve) => setTimeout(resolve, {d}))", .{budget_ms}), .read = null };
    // A runner_report suite has no page of its own for the harness to open.
    if (reader == .runner_report) return error.NoConsolePage;
    const wait_src = switch (reader) {
        .qunit => qunit_wait,
        .mocha => mocha_wait,
        .jasmine_console, .runner_report => unreachable,
    };
    const read_src = switch (reader) {
        .qunit => qunit_read,
        .mocha => mocha_read,
        .jasmine_console, .runner_report => unreachable,
    };
    const b = try std.fmt.allocPrint(arena, "{d}", .{budget_ms});
    const s = try std.fmt.allocPrint(arena, "{d}", .{stall_ms});
    const w1 = try std.mem.replaceOwned(u8, arena, wait_src, "__BUDGET__", b);
    return .{ .wait = try std.mem.replaceOwned(u8, arena, w1, "__STALL__", s), .read = read_src };
}

/// The JSON after the last `marker` in the page's output, to its line's
/// end; null when the page never printed one.
pub fn findResult(output: []const u8) ?[]const u8 {
    const at = std.mem.lastIndexOf(u8, output, marker) orelse return null;
    const start = at + marker.len;
    const end = std.mem.indexOfScalarPos(u8, output, start, '\n') orelse output.len;
    return std.mem.trimEnd(u8, output[start..end], "\r");
}

/// One test as the framework reported it.
pub const Reported = struct {
    module: []const u8,
    name: []const u8,
    id: []const u8,
    status: journal.Status,
    project_skip: bool = false,
    assertions_passed: ?u32 = null,
    assertions_total: ?u32 = null,
    message: ?[]const u8 = null,
    duration_ms: ?u64 = null,
};

/// What one page's report says.
pub const PageResult = struct {
    tests: []const Reported,
    /// Every test id the framework registered on the page, run or not.
    defined: []const []const u8,
    /// The framework's own count of the tests it ran (QUnit: the summary's
    /// N; Mocha: the tests its grep selects, Runner#grepTotal's count).
    reported_total: ?u32,
    /// The framework's own count of failures (QUnit: the summary's "F
    /// failed"; Mocha: #mocha-stats failures, failed hooks included).
    reported_failed: ?u32,
    /// Mocha's #mocha-stats passes (null for QUnit).
    reported_passed: ?u32 = null,
    /// QUnit's final summary was shown (Mocha: every selected test reported).
    finished: bool,
    errors: []const []const u8,
    resources: []const []const u8,
    user_agent: []const u8,
    /// Tests the framework counted but did not name (Jasmine's console
    /// reporter prints a dot per passed spec, a star per pending one).
    unnamed_passed: u32 = 0,
    unnamed_pending: u32 = 0,
};

pub const ParseError = error{ OutOfMemory, BadReport };

const QUnitJson = struct {
    summary: ?[]const u8,
    tests: []const struct { m: ?[]const u8, n: ?[]const u8, c: []const u8, counts: ?[]const u8, ms: ?[]const u8, f: ?[]const u8 },
    errors: []const ?[]const u8,
    defined: []const []const u8,
    resources: []const []const u8,
    userAgent: []const u8,
};

const MochaJson = struct {
    passes: ?f64,
    failures: ?f64,
    expected: ?u32,
    tests: []const MochaTest,
    hooks: []const MochaTest,
    defined: []const []const u8,
    resources: []const []const u8,
    userAgent: []const u8,

    const MochaTest = struct { p: []const ?[]const u8, n: []const u8, c: []const u8, ms: ?[]const u8, f: ?[]const u8 };
};

/// The leading decimal number of `s` (after spaces), or null.
fn leadingNumber(s: []const u8) ?u64 {
    const t = std.mem.trimStart(u8, s, " \t\n");
    var end: usize = 0;
    while (end < t.len and std.ascii.isDigit(t[end])) end += 1;
    if (end == 0) return null;
    return std.fmt.parseInt(u64, t[0..end], 10) catch null;
}

/// The number just before `word` in `text` ("12 failed" -> 12).
fn numberBefore(text: []const u8, word: []const u8) ?u32 {
    const at = std.mem.indexOf(u8, text, word) orelse return null;
    var start = at;
    while (start > 0 and std.ascii.isDigit(text[start - 1])) start -= 1;
    if (start == at) return null;
    return std.fmt.parseInt(u32, text[start..at], 10) catch null;
}

/// QUnit's final summary: "N tests completed in R milliseconds, with F
/// failed, S skipped, and T todo." (qunit.js html reporter, runEnd).
pub const QUnitSummary = struct { total: u32, failed: u32, skipped: u32, todo: u32 };

pub fn parseQUnitSummary(text: []const u8) ?QUnitSummary {
    const total = numberBefore(text, " tests completed in ") orelse return null;
    return .{
        .total = total,
        .failed = numberBefore(text, " failed, ") orelse return null,
        .skipped = numberBefore(text, " skipped, ") orelse return null,
        .todo = numberBefore(text, " todo.") orelse return null,
    };
}

/// A QUnit test's ".counts": "(F, P, T)" when an assertion failed, "(T)"
/// otherwise (qunit.js testDone).
fn qunitCounts(s: ?[]const u8) struct { passed: ?u32, total: ?u32 } {
    const text = s orelse return .{ .passed = null, .total = null };
    var nums: [3]u32 = undefined;
    var n: usize = 0;
    var it = std.mem.tokenizeAny(u8, text, "(), ");
    while (it.next()) |tok| {
        if (n == 3) break;
        nums[n] = std.fmt.parseInt(u32, tok, 10) catch return .{ .passed = null, .total = null };
        n += 1;
    }
    return switch (n) {
        1 => .{ .passed = nums[0], .total = nums[0] },
        3 => .{ .passed = nums[1], .total = nums[2] },
        else => .{ .passed = null, .total = null },
    };
}

fn hasClass(class_name: []const u8, class: []const u8) bool {
    var it = std.mem.tokenizeScalar(u8, class_name, ' ');
    while (it.next()) |c| if (std.mem.eql(u8, c, class)) return true;
    return false;
}

pub fn parseQUnit(arena: Allocator, json: []const u8) ParseError!PageResult {
    const r = std.json.parseFromSliceLeaky(QUnitJson, arena, json, .{}) catch return error.BadReport;
    var tests: std.ArrayList(Reported) = .empty;
    for (r.tests) |t| {
        const module = t.m orelse "";
        const name = t.n orelse "";
        const counts = qunitCounts(t.counts);
        // "pass todo" / "fail todo" carry pass or fail; unfinished tests
        // ("" / "running" / "aborted") were not reported.
        const skip = hasClass(t.c, "skipped");
        const status: journal.Status = if (skip)
            .NOTRUN
        else if (hasClass(t.c, "fail"))
            .FAIL
        else if (hasClass(t.c, "pass"))
            .PASS
        else
            continue;
        try tests.append(arena, .{
            .module = module,
            .name = name,
            .id = try std.fmt.allocPrint(arena, "{s}: {s}", .{ module, name }),
            .status = status,
            .project_skip = skip,
            .assertions_passed = counts.passed,
            .assertions_total = counts.total,
            .message = if (status == .FAIL) (t.f orelse "(no failed assertion shown)") else null,
            .duration_ms = if (t.ms) |ms| leadingNumber(ms) else null,
        });
    }
    var errors: std.ArrayList([]const u8) = .empty;
    for (r.errors) |e| if (e) |text| try errors.append(arena, text);
    const summary = if (r.summary) |s| parseQUnitSummary(s) else null;
    return .{
        .tests = tests.items,
        .defined = r.defined,
        .reported_total = if (summary) |s| s.total else null,
        .reported_failed = if (summary) |s| s.failed else null,
        .finished = summary != null,
        .errors = errors.items,
        .resources = r.resources,
        .user_agent = r.userAgent,
    };
}

pub fn parseMocha(arena: Allocator, json: []const u8) ParseError!PageResult {
    const r = std.json.parseFromSliceLeaky(MochaJson, arena, json, .{}) catch return error.BadReport;
    var tests: std.ArrayList(Reported) = .empty;
    for (r.tests) |t| {
        var path: std.ArrayList([]const u8) = .empty;
        for (t.p) |p| try path.append(arena, p orelse "");
        const module = try std.mem.join(arena, " > ", path.items);
        try path.append(arena, t.n);
        // Runnable#fullTitle: titlePath().join(' '), the root suite's empty
        // title left out (Suite#titlePath).
        const id = try std.mem.join(arena, " ", path.items);
        const pending = hasClass(t.c, "pending");
        const status: journal.Status = if (pending) .NOTRUN else if (hasClass(t.c, "fail")) .FAIL else .PASS;
        try tests.append(arena, .{
            .module = module,
            .name = t.n,
            .id = id,
            .status = status,
            .project_skip = pending,
            .message = if (status == .FAIL) (t.f orelse "(no error shown)") else null,
            .duration_ms = if (t.ms) |ms| leadingNumber(ms) else null,
        });
    }
    var errors: std.ArrayList([]const u8) = .empty;
    for (r.hooks) |h| try errors.append(arena, try std.fmt.allocPrint(arena, "{s}: {s}", .{ h.n, h.f orelse "" }));
    const finished = if (r.expected) |e| tests.items.len >= e else false;
    return .{
        .tests = tests.items,
        .defined = r.defined,
        .reported_total = r.expected,
        .reported_failed = if (r.failures) |f| @intFromFloat(f) else null,
        .reported_passed = if (r.passes) |p| @intFromFloat(p) else null,
        .finished = finished,
        .errors = errors.items,
        .resources = r.resources,
        .user_agent = r.userAgent,
    };
}

pub fn parse(arena: Allocator, reader: Reader, json: []const u8) ParseError!PageResult {
    return switch (reader) {
        .qunit => parseQUnit(arena, json),
        .mocha => parseMocha(arena, json),
        .jasmine_console => parseJasmineConsole(arena, json),
        // Read from the project's runner's report (`fw_matrix import`).
        .runner_report => error.BadReport,
    };
}

/// Where the framework's own counts disagree with the tests read from its
/// list, one line each (empty: they agree). The counts come from the
/// summary display, the tests from the per-test list: two reads of the
/// page, neither derived from the other.
pub fn countProblems(arena: Allocator, reader: Reader, r: PageResult) ![]const []const u8 {
    var out: std.ArrayList([]const u8) = .empty;
    var pass: u32 = 0;
    var fail: u32 = 0;
    var skip: u32 = 0;
    for (r.tests) |t| switch (t.status) {
        .PASS => pass += 1,
        .FAIL => fail += 1,
        else => skip += 1,
    };
    const all: u32 = pass + fail + skip;
    switch (reader) {
        .qunit => {
            if (r.reported_total) |n| if (n != all) try out.append(arena, try std.fmt.allocPrint(arena, "QUnit's summary says {d} tests completed; its list shows {d}", .{ n, all }));
            if (r.reported_failed) |n| if (n != fail) try out.append(arena, try std.fmt.allocPrint(arena, "QUnit's summary says {d} failed; its list shows {d}", .{ n, fail }));
        },
        .jasmine_console => {
            if (r.reported_failed) |n| if (n != fail) try out.append(arena, try std.fmt.allocPrint(arena, "Jasmine's summary says {d} failures; its report names {d}", .{ n, fail }));
        },
        .runner_report => {},
        .mocha => {
            if (r.reported_total) |n| if (n != all) try out.append(arena, try std.fmt.allocPrint(arena, "Mocha selects {d} tests; its report lists {d}", .{ n, all }));
            if (r.reported_passed) |n| if (n != pass) try out.append(arena, try std.fmt.allocPrint(arena, "Mocha's stats say {d} passes; its report lists {d}", .{ n, pass }));
            const hooks: u32 = @intCast(r.errors.len);
            if (r.reported_failed) |n| if (n != fail + hooks) try out.append(arena, try std.fmt.allocPrint(arena, "Mocha's stats say {d} failures; its report lists {d} tests and {d} hooks", .{ n, fail, hooks }));
        },
    }
    return out.items;
}

const testing = std.testing;

test "a page's two expressions: the wait with the budget and stall filled in, then the read; Jasmine's wait alone" {
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const a = arena_state.allocator();
    for ([_]Reader{ .qunit, .mocha }) |reader| {
        const e = try expressions(a, reader, 900000, 150000);
        try testing.expect(std.mem.startsWith(u8, e.wait, "await new Promise("));
        try testing.expect(std.mem.indexOf(u8, e.wait, "__") == null);
        try testing.expect(std.mem.indexOf(u8, e.wait, "> 900000") != null);
        try testing.expect(std.mem.indexOf(u8, e.wait, "> 150000") != null);
        try testing.expect(std.mem.indexOf(u8, e.wait, marker) == null);
        // The read logs the marker and the report, one line.
        try testing.expect(std.mem.indexOf(u8, e.read.?, "console.log(\"CRANE-FW-RESULT \" + JSON.stringify(") != null);
        try testing.expect(std.mem.indexOf(u8, e.read.?, ".exit") == null);
    }
    // QUnit's wait matches only the final summary, never its progress line.
    const q = try expressions(a, .qunit, 1, 1);
    try testing.expect(std.mem.indexOf(u8, q.wait, "tests completed in \\d+ milliseconds") != null);
    // Jasmine: the page is kept open for its budget; nothing is read.
    const j = try expressions(a, .jasmine_console, 900000, 1);
    try testing.expectEqualStrings("await new Promise((resolve) => setTimeout(resolve, 900000))", j.wait);
    try testing.expectEqual(@as(?[]const u8, null), j.read);
    // A suite read from its project's runner has no page for the harness.
    try testing.expectError(error.NoConsolePage, expressions(a, .runner_report, 1, 1));
}

test "findResult: the last marker's line, or null" {
    try testing.expectEqualStrings("{\"b\":2}", findResult("x\nCRANE-FW-RESULT {\"a\":1}\nlog\n> CRANE-FW-RESULT {\"b\":2}\r\nundefined\n").?);
    try testing.expectEqual(@as(?[]const u8, null), findResult("nothing here\n"));
}

test "QUnit's final summary, and its progress line refused" {
    const s = parseQUnitSummary("14 tests completed in 61234 milliseconds, with 2 failed, 1 skipped, and 0 todo.60 assertions of 65 passed, 5 failed.").?;
    try testing.expectEqual(@as(u32, 14), s.total);
    try testing.expectEqual(@as(u32, 2), s.failed);
    try testing.expectEqual(@as(u32, 1), s.skipped);
    try testing.expectEqual(@as(?QUnitSummary, null), parseQUnitSummary("3 / 14 tests completed.Running: basic: ajax"));
}

// A report as the console printed it on server1 (fw1 b1's probe of jQuery
// 4.0.0's `basic` module, cut to three tests and one global failure).
const qunit_report =
    \\{"summary":"3 tests completed in 61021 milliseconds, with 1 failed, 1 skipped, and 0 todo.5 assertions of 7 passed, 2 failed.","tests":[{"m":"basic","n":"ajax","c":"fail","counts":"(2, 1, 3)","ms":"60002 ms","f":"Test took longer than 60000ms; test timed out.\nExpected: 1"},{"m":"basic","n":"attributes","c":"pass","counts":"(4)","ms":"3 ms","f":null},{"m":"basic","n":"skipped one","c":"skipped","counts":"(0)","ms":null,"f":null},{"m":"basic","n":"running","c":"running","counts":null,"ms":null,"f":null}],"errors":["global failure: Uncaught TypeError"],"defined":["basic: ajax","basic: attributes","basic: skipped one","basic: running","core: other"],"resources":[],"userAgent":"Mozilla/5.0 (X11; Linux x86_64) WhatWG-Zig/1.0"}
;

test "QUnit: per-test records from the list, counts from the summary; unfinished tests not reported" {
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const a = arena_state.allocator();
    const r = try parseQUnit(a, qunit_report);
    try testing.expect(r.finished);
    try testing.expectEqual(@as(usize, 3), r.tests.len);
    try testing.expectEqualStrings("basic: ajax", r.tests[0].id);
    try testing.expectEqual(journal.Status.FAIL, r.tests[0].status);
    try testing.expectEqual(@as(?u32, 1), r.tests[0].assertions_passed);
    try testing.expectEqual(@as(?u32, 3), r.tests[0].assertions_total);
    try testing.expectEqual(@as(?u64, 60002), r.tests[0].duration_ms);
    try testing.expectEqual(@as(?u32, 4), r.tests[1].assertions_passed);
    try testing.expect(r.tests[2].project_skip);
    try testing.expectEqual(journal.Status.NOTRUN, r.tests[2].status);
    try testing.expectEqual(@as(?u32, 3), r.reported_total);
    try testing.expectEqual(@as(usize, 1), r.errors.len);
    try testing.expectEqual(@as(usize, 5), r.defined.len);
    try testing.expectEqual(@as(usize, 0), (try countProblems(a, .qunit, r)).len);
}

test "QUnit: a summary that disagrees with the list is a problem, and no summary is unfinished" {
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const a = arena_state.allocator();
    const wrong = try std.mem.replaceOwned(u8, a, qunit_report, "3 tests completed", "4 tests completed");
    try testing.expectEqual(@as(usize, 1), (try countProblems(a, .qunit, try parseQUnit(a, wrong))).len);
    const running = try std.mem.replaceOwned(u8, a, qunit_report, "3 tests completed in 61021 milliseconds, with 1 failed, 1 skipped, and 0 todo.5 assertions of 7 passed, 2 failed.", "3 / 4 tests completed.");
    const r = try parseQUnit(a, running);
    try testing.expect(!r.finished);
    try testing.expectEqual(@as(?u32, null), r.reported_total);
    try testing.expectError(error.BadReport, parseQUnit(a, "{\"tests\":1}"));
}

const mocha_report =
    \\{"passes":2,"failures":2,"expected":4,"tests":[{"p":["swap() unit tests"],"n":"triggers view transition events with transition:true","c":"test fail","ms":null,"f":"AssertionError: expected false to be true\n    at Context.<anonymous> (http://127.0.0.1:1/test/tests/unit/swap.js:400:34)"},{"p":["hx-swap modifiers","nested"],"n":"swaps","c":"test pass fast","ms":"3ms","f":null},{"p":["hx-get"],"n":"gets","c":"test pass medium","ms":"40ms","f":null},{"p":["hx-get"],"n":"later","c":"test pass pending","ms":null,"f":null}],"hooks":[{"p":["hx-sse"],"n":"\"before each\" hook for \"x\"","c":"test fail","ms":null,"f":"Error: boom"}],"defined":["swap() unit tests triggers view transition events with transition:true","hx-swap modifiers nested swaps","hx-get gets","hx-get later","hx-sse x"],"resources":["https://unpkg.com/chai@4.5.0/chai.js","https://unpkg.com/mocha@11.7.5/mocha.js"],"userAgent":"UA"}
;

test "Mocha: full titles from the suite path, pending as the project's skip, hooks apart" {
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const a = arena_state.allocator();
    const r = try parseMocha(a, mocha_report);
    try testing.expectEqual(@as(usize, 4), r.tests.len);
    try testing.expectEqualStrings("hx-swap modifiers nested swaps", r.tests[1].id);
    try testing.expectEqualStrings("hx-swap modifiers > nested", r.tests[1].module);
    try testing.expectEqual(@as(?u64, 3), r.tests[1].duration_ms);
    try testing.expectEqual(journal.Status.FAIL, r.tests[0].status);
    try testing.expect(r.tests[3].project_skip);
    try testing.expectEqual(@as(usize, 1), r.errors.len);
    try testing.expect(r.finished);
    try testing.expectEqual(@as(usize, 2), r.resources.len);
    // stats: 2 passes = 2 PASS (pending is not a pass); 2 failures = 1 test + 1 hook.
    try testing.expectEqual(@as(usize, 0), (try countProblems(a, .mocha, r)).len);
    const wrong = try std.mem.replaceOwned(u8, a, mocha_report, "\"passes\":2", "\"passes\":3");
    try testing.expectEqual(@as(usize, 1), (try countProblems(a, .mocha, try parseMocha(a, wrong))).len);
}

// ---------------------------------------------------------------------------
// Chrome, for the comparison column: an in-page QUnit suite with QUnit's own
// TAP reporter on (the TodoMVC port sets QUnit.config.reporters.tap) prints
// its run on the console, and headless Chrome started with
// `--enable-logging=stderr --log-level=0` writes each console message to its
// stderr as `[...:INFO:CONSOLE:<n>] "<message>", source: <url> (<n>)`, a
// message's own newlines kept (lesson workflow-headless-chromes-console-log-
// carries-a-pages-tap.md). QUnit 2.24's TapReporter: "ok N <full name>",
// "ok N <full name> # SKIP", "not ok N <full name> # TODO", "not ok N <full
// name>" then a YAML block per failed assertion ("  message: ..."), and at
// the end "1..T", "# pass P", "# skip S", "# todo D", "# fail F" - some
// parts coloured with ANSI escapes. A full name is the module path and the
// test's name joined by " > ".

/// The console messages of a Chrome stderr log, in order, ANSI escapes
/// removed (arena-owned).
pub fn chromeConsoleMessages(arena: Allocator, log: []const u8) ![]const []const u8 {
    var out: std.ArrayList([]const u8) = .empty;
    var current: ?std.ArrayList(u8) = null;
    var it = std.mem.splitScalar(u8, log, '\n');
    while (it.next()) |raw| {
        const line = std.mem.trimEnd(u8, raw, "\r");
        var text: []const u8 = line;
        if (current == null) {
            const tag = std.mem.indexOf(u8, line, ":CONSOLE") orelse continue;
            const open = std.mem.indexOfPos(u8, line, tag, "] \"") orelse continue;
            current = .empty;
            text = line[open + 3 ..];
        } else try current.?.append(arena, '\n');
        if (std.mem.lastIndexOf(u8, text, "\", source: ")) |end| {
            try current.?.appendSlice(arena, text[0..end]);
            try out.append(arena, try stripAnsi(arena, current.?.items));
            current = null;
        } else try current.?.appendSlice(arena, text);
    }
    return out.items;
}

fn stripAnsi(arena: Allocator, s: []const u8) ![]const u8 {
    var out: std.ArrayList(u8) = .empty;
    var i: usize = 0;
    while (i < s.len) {
        if (s[i] == 0x1b and i + 1 < s.len and s[i + 1] == '[') {
            var j = i + 2;
            while (j < s.len and (std.ascii.isDigit(s[j]) or s[j] == ';')) j += 1;
            i = if (j < s.len) j + 1 else j;
            continue;
        }
        try out.append(arena, s[i]);
        i += 1;
    }
    return out.items;
}

/// The run's last line has been printed: "# fail F" after the plan.
pub fn tapEnded(arena: Allocator, log: []const u8) !bool {
    var plan = false;
    for (try chromeConsoleMessages(arena, log)) |m| {
        if (std.mem.startsWith(u8, m, "1..")) plan = true;
        if (plan and std.mem.startsWith(u8, m, "# fail ")) return true;
    }
    return false;
}

/// "Module > name": the module path before the last " > " (a nested
/// module's name is its path joined by " > " in QUnit too), as QUnit's id
/// "<module>: <name>".
fn tapTest(arena: Allocator, full: []const u8, status: journal.Status, skip: bool) !Reported {
    const cut = std.mem.lastIndexOf(u8, full, " > ");
    const module = if (cut) |c| full[0..c] else "";
    const name = if (cut) |c| full[c + 3 ..] else full;
    return .{ .module = module, .name = name, .id = try std.fmt.allocPrint(arena, "{s}: {s}", .{ module, name }), .status = status, .project_skip = skip };
}

/// A page's result from QUnit's TAP in a Chrome stderr log.
pub fn parseChromeTap(arena: Allocator, log: []const u8) ParseError!PageResult {
    var tests: std.ArrayList(Reported) = .empty;
    var defined: std.ArrayList([]const u8) = .empty;
    var errors: std.ArrayList([]const u8) = .empty;
    var total: ?u32 = null;
    var failed: ?u32 = null;
    // The test a following YAML block belongs to.
    var last_fail: ?usize = null;
    var global = false;
    for (try chromeConsoleMessages(arena, log)) |m| {
        if (std.mem.startsWith(u8, m, "ok ") or std.mem.startsWith(u8, m, "not ok ")) {
            const ok = m[0] == 'o';
            const prefix: []const u8 = if (ok) "ok " else "not ok ";
            var rest = m[prefix.len..];
            // The test's number.
            while (rest.len > 0 and std.ascii.isDigit(rest[0])) rest = rest[1..];
            rest = std.mem.trimStart(u8, rest, " ");
            last_fail = null;
            global = false;
            if (!ok and std.mem.eql(u8, rest, "global failure")) {
                global = true;
                continue;
            }
            var status: journal.Status = if (ok) .PASS else .FAIL;
            var skip = false;
            if (std.mem.endsWith(u8, rest, " # SKIP")) {
                rest = rest[0 .. rest.len - " # SKIP".len];
                status = .NOTRUN;
                skip = true;
            } else if (std.mem.endsWith(u8, rest, " # TODO")) {
                // A todo test failing as it is expected to: QUnit does not
                // count it failed.
                rest = rest[0 .. rest.len - " # TODO".len];
                status = .PASS;
            }
            const t = try tapTest(arena, rest, status, skip);
            try defined.append(arena, t.id);
            try tests.append(arena, t);
            if (status == .FAIL) last_fail = tests.items.len - 1;
            continue;
        }
        if (std.mem.indexOf(u8, m, "  message: ")) |at| {
            const value_end = std.mem.indexOfScalarPos(u8, m, at, '\n') orelse m.len;
            const value = std.mem.trim(u8, m[at + "  message: ".len .. value_end], " \"");
            if (global) {
                if (errors.items.len < journal.max_errors) try errors.append(arena, value);
            } else if (last_fail) |i| {
                if (tests.items[i].message == null) tests.items[i].message = value;
            }
            continue;
        }
        if (std.mem.startsWith(u8, m, "1..")) total = std.fmt.parseInt(u32, m[3..], 10) catch null;
        if (std.mem.startsWith(u8, m, "# fail ")) failed = std.fmt.parseInt(u32, std.mem.trim(u8, m["# fail ".len..], " "), 10) catch null;
    }
    for (tests.items) |*t| if (t.status == .FAIL and t.message == null) {
        t.message = "(no failed assertion shown)";
    };
    return .{
        .tests = tests.items,
        .defined = defined.items,
        .reported_total = total,
        .reported_failed = failed,
        .finished = total != null and failed != null,
        .errors = errors.items,
        .resources = &.{},
        .user_agent = "",
    };
}

const chrome_log =
    "[1:2:1114/130000.000:INFO:CONSOLE:23] \"TAP version 13\", source: http://127.0.0.1:1/external/qunit/qunit.js (23)\n" ++
    "[1:2:1114/130000.000:INFO:CONSOLE:23] \"ok 1 When page is initially opened > should focus on the todo input field\", source: http://127.0.0.1:1/external/qunit/qunit.js (23)\n" ++
    "some other line\n" ++
    "[1:2:1114/130000.000:INFO:CONSOLE:23] \"not ok 2 \x1b[31mNew Todo > should allow me to add todo items\x1b[39m\", source: http://127.0.0.1:1/external/qunit/qunit.js (23)\n" ++
    "[1:2:1114/130000.000:INFO:CONSOLE:23] \"  ---\n  message: \"expected 2 items\"\n  severity: failed\n  actual  : 1\n  ...\", source: http://127.0.0.1:1/external/qunit/qunit.js (23)\n" ++
    "[1:2:1114/130000.000:INFO:CONSOLE:23] \"ok 3 \x1b[33mPersistence > should persist its data\x1b[39m # SKIP\", source: http://127.0.0.1:1/external/qunit/qunit.js (23)\n" ++
    "[1:2:1114/130000.000:INFO:CONSOLE:23] \"1..3\", source: http://127.0.0.1:1/external/qunit/qunit.js (23)\n" ++
    "[1:2:1114/130000.000:INFO:CONSOLE:23] \"# pass 1\", source: http://127.0.0.1:1/external/qunit/qunit.js (23)\n" ++
    "[1:2:1114/130000.000:INFO:CONSOLE:23] \"# \x1b[33mskip 1\x1b[39m\", source: http://127.0.0.1:1/external/qunit/qunit.js (23)\n";
const chrome_log_end =
    "[1:2:1114/130000.000:INFO:CONSOLE:23] \"# \x1b[31mfail 1\x1b[39m\", source: http://127.0.0.1:1/external/qunit/qunit.js (23)\n";

test "Chrome's stderr: QUnit's TAP read back as QUnit's ids, a failure's first message, skips, the plan and the end" {
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const a = arena_state.allocator();
    // Not ended until "# fail" follows the plan.
    try testing.expect(!try tapEnded(a, chrome_log));
    try testing.expect(try tapEnded(a, chrome_log ++ chrome_log_end));

    const msgs = try chromeConsoleMessages(a, chrome_log);
    try testing.expectEqual(@as(usize, 8), msgs.len);
    // A message's own newlines are kept; the colour is gone.
    try testing.expect(std.mem.indexOf(u8, msgs[3], "\n  severity: failed\n") != null);
    try testing.expectEqualStrings("not ok 2 New Todo > should allow me to add todo items", msgs[2]);

    const r = try parseChromeTap(a, chrome_log ++ chrome_log_end);
    try testing.expectEqual(@as(usize, 3), r.tests.len);
    try testing.expectEqualStrings("When page is initially opened: should focus on the todo input field", r.tests[0].id);
    try testing.expectEqualStrings("When page is initially opened", r.tests[0].module);
    try testing.expectEqual(journal.Status.FAIL, r.tests[1].status);
    try testing.expectEqualStrings("expected 2 items", r.tests[1].message.?);
    try testing.expect(r.tests[2].project_skip);
    try testing.expectEqualStrings("Persistence: should persist its data", r.tests[2].id);
    try testing.expect(r.finished);
    try testing.expectEqual(@as(?u32, 3), r.reported_total);
    try testing.expectEqual(@as(?u32, 1), r.reported_failed);
    try testing.expectEqual(@as(usize, 3), r.defined.len);
    try testing.expectEqual(@as(usize, 0), (try countProblems(a, .qunit, r)).len);
    // Cut before its end: not finished.
    try testing.expect(!(try parseChromeTap(a, chrome_log)).finished);
}

// ---------------------------------------------------------------------------
// Jasmine as web-test-runner runs it in its manual mode (Angular's own
// `<target>_debug` targets; rules_browsers wtr/wtr.config.mjs): with no
// session the page is a debug page, and web-test-runner-jasmine (0.2.x) adds
// its console reporter, which prints the whole run in one console.log at
// the end - a character per spec ("." passed, "F" failed, "*" pending), then
// "Failures:" with "N) <full name>" and each failed expectation's message
// and stack indented by three spaces, then "N specs, M failures[, K
// pending]" - coloured with ANSI escapes. Passed specs are counted, not
// named: the project's own output names only failures.

const JasmineSummary = struct { specs: u32, failures: u32, pending: u32, end: usize };

/// The last "N spec(s), M failure(s)[, K pending]" in `text`.
fn jasmineSummary(text: []const u8) ?JasmineSummary {
    var pos: usize = text.len;
    while (std.mem.lastIndexOf(u8, text[0..pos], " spec")) |at| : (pos = at) {
        var start = at;
        while (start > 0 and std.ascii.isDigit(text[start - 1])) start -= 1;
        if (start == at) continue;
        const specs = std.fmt.parseInt(u32, text[start..at], 10) catch continue;
        var rest = text[at + " spec".len ..];
        if (std.mem.startsWith(u8, rest, "s")) rest = rest[1..];
        if (!std.mem.startsWith(u8, rest, ", ")) continue;
        rest = rest[2..];
        const failures = leadingNumber(rest) orelse continue;
        var n: usize = 0;
        while (n < rest.len and std.ascii.isDigit(rest[n])) n += 1;
        rest = rest[n..];
        if (!std.mem.startsWith(u8, rest, " failure")) continue;
        rest = rest[" failure".len..];
        if (std.mem.startsWith(u8, rest, "s")) rest = rest[1..];
        var pending: u32 = 0;
        if (std.mem.startsWith(u8, rest, ", ")) if (leadingNumber(rest[2..])) |p| {
            pending = @intCast(p);
        };
        const end = (text.len - rest.len);
        return .{ .specs = specs, .failures = @intCast(failures), .pending = pending, .end = end };
    }
    return null;
}

/// The run has ended: its summary is in the page's output.
pub fn jasmineEnded(arena: Allocator, output: []const u8) !bool {
    return jasmineSummary(try stripAnsi(arena, output)) != null;
}

/// A page's result from the Jasmine console reporter's output: the failed
/// specs by name with their first message; the passed and pending ones as
/// counts.
pub fn parseJasmineConsole(arena: Allocator, output: []const u8) ParseError!PageResult {
    const text = try stripAnsi(arena, output);
    const summary = jasmineSummary(text) orelse return error.BadReport;
    var tests: std.ArrayList(Reported) = .empty;
    // The failures block of the same report: after the last "Failures:"
    // line before the summary. A console may indent a message's lines after
    // its first (Crane's prints each continuation line indented by two
    // spaces), so lines are read with their leading spaces trimmed: a
    // failure is "N) <full name>", numbered from 1 in order; its message is
    // the first non-empty line after it.
    const head = text[0..summary.end];
    var block_start: ?usize = null;
    {
        var pos: usize = 0;
        var it = std.mem.splitScalar(u8, head, '\n');
        while (it.next()) |line| : (pos += line.len + 1) {
            if (std.mem.eql(u8, std.mem.trim(u8, line, " \t\r"), "Failures:")) block_start = pos + line.len + 1;
        }
    }
    if (block_start) |at| if (at <= head.len) {
        var it = std.mem.splitScalar(u8, head[at..], '\n');
        var current: ?usize = null;
        var expected: u32 = 1;
        while (it.next()) |line| {
            const t = std.mem.trim(u8, line, " \t\r");
            const num = std.fmt.allocPrint(arena, "{d}) ", .{expected}) catch return error.OutOfMemory;
            if (std.mem.startsWith(u8, t, num)) {
                const name = t[num.len..];
                try tests.append(arena, .{ .module = "", .name = name, .id = name, .status = .FAIL });
                current = tests.items.len - 1;
                expected += 1;
                continue;
            }
            if (current) |i| if (tests.items[i].message == null and t.len > 0) {
                tests.items[i].message = t;
            };
        }
    };
    for (tests.items) |*t| if (t.message == null) {
        t.message = "(no failed expectation shown)";
    };
    const passed = summary.specs -| summary.failures -| summary.pending;
    return .{
        .tests = tests.items,
        .defined = &.{},
        .reported_total = summary.specs,
        .reported_failed = summary.failures,
        .finished = true,
        .errors = &.{},
        .resources = &.{},
        .user_agent = "",
        .unnamed_passed = passed,
        .unnamed_pending = summary.pending,
    };
}

const jasmine_output =
    "Jasmine randomize seed: 41\n" ++
    "\x1b[32m.\x1b[39m\x1b[32m.\x1b[39m\x1b[31mF\x1b[39m\x1b[33m*\x1b[39m\x1b[32m.\x1b[39m\n\n" ++
    "Failures:\n" ++
    "1) HttpClient should send a request\n" ++
    "\x1b[31m   Expected 1 to be 2.\n\x1b[39m   Error: Expected 1 to be 2.\n    at <Jasmine>\n\n" ++
    "5 specs, 1 failure, 1 pending\n";

test "Jasmine's console reporter: the failures by name with their message, the passes and pending as counts" {
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const a = arena_state.allocator();
    try testing.expect(try jasmineEnded(a, jasmine_output));
    try testing.expect(!try jasmineEnded(a, jasmine_output[0..60]));
    const r = try parseJasmineConsole(a, jasmine_output);
    try testing.expectEqual(@as(usize, 1), r.tests.len);
    try testing.expectEqualStrings("HttpClient should send a request", r.tests[0].id);
    try testing.expectEqualStrings("Expected 1 to be 2.", r.tests[0].message.?);
    try testing.expectEqual(@as(?u32, 5), r.reported_total);
    try testing.expectEqual(@as(?u32, 1), r.reported_failed);
    try testing.expectEqual(@as(u32, 3), r.unnamed_passed);
    try testing.expectEqual(@as(u32, 1), r.unnamed_pending);
    // As Crane's console prints a multi-line message: every line after the
    // first indented by two spaces.
    const indented = try std.mem.replaceOwned(u8, a, jasmine_output, "\n", "\n  ");
    const ri = try parseJasmineConsole(a, indented);
    try testing.expectEqual(@as(usize, 1), ri.tests.len);
    try testing.expectEqualStrings("HttpClient should send a request", ri.tests[0].id);
    try testing.expectEqualStrings("Expected 1 to be 2.", ri.tests[0].message.?);
    try testing.expectEqual(@as(usize, 0), (try countProblems(a, .jasmine_console, ri)).len);
    // Singular and plural, no pending.
    const one = try parseJasmineConsole(a, "1 spec, 0 failures\n");
    try testing.expectEqual(@as(u32, 1), one.unnamed_passed);
    try testing.expectEqual(@as(usize, 0), one.tests.len);
    try testing.expectError(error.BadReport, parseJasmineConsole(a, "no summary here"));
}

// ============================================================================
// A browser's run by the project's own runner, read from that runner's log
// (`fw_matrix import`; the integrator, 2026-11-14: every name the report
// shows comes from a run). Two runners:
//
//   jquery-test-runner (jtr, jQuery's CI: `jtr -b chrome --headless`): a dot
//   per passed test; per run "Tests finished in <time> at <url> in <browser>
//   (<id>)..." and "[F failed. ]T passed. S skipped." - reporter.js
//   reportEnd prints QUnit's testCounts.total as "passed", so the passes are
//   T - F - S; at the end "N test(s) failed." and the failures numbered from
//   1, each "<i>. <module>: <name>", "Test failed on <browser> (<id>).", a
//   blank line, then its assertions (run.js, reporter.js reportTest).
//
//   Bazel running web-test-runner (Angular's `bazel test <name>_chromium`):
//   per target "<label>  PASSED|FAILED in <s>s" and, read from each target's
//   test.log, "<label>\t<P> passed, <F> failed[, <S> skipped]" - counts
//   only, no name.
// ============================================================================

/// One page (jtr: one test URL; Bazel: one target) of a runner's log.
pub const LogPage = struct {
    /// jtr: the URL it opened; Bazel: the target's label.
    where: []const u8,
    /// The runner's own word for the page's end, when it gives one apart
    /// from the counts (Bazel: "PASSED", "FAILED").
    runner_status: ?[]const u8 = null,
    passed: u32,
    failed: u32,
    skipped: u32,
    /// The failures it names, with their first assertion.
    failures: []const Reported = &.{},
    wall_ms: u64 = 0,
};

/// "25s 87ms", "1m 2s 3ms", "950ms" (jtr's lib/prettyMs.js) in milliseconds.
fn prettyMsValue(s: []const u8) ?u64 {
    var total: u64 = 0;
    var any = false;
    var it = std.mem.tokenizeScalar(u8, s, ' ');
    while (it.next()) |part| {
        var n: usize = 0;
        while (n < part.len and std.ascii.isDigit(part[n])) n += 1;
        if (n == 0) return null;
        const v = std.fmt.parseInt(u64, part[0..n], 10) catch return null;
        const unit = part[n..];
        const ms: u64 = if (std.mem.eql(u8, unit, "ms")) 1 else if (std.mem.eql(u8, unit, "s")) 1000 else if (std.mem.eql(u8, unit, "m")) 60_000 else if (std.mem.eql(u8, unit, "h")) 3_600_000 else return null;
        total += v * ms;
        any = true;
    }
    return if (any) total else null;
}

/// "[F failed. ]T passed. S skipped." as failed, total, skipped.
fn jtrCounts(line: []const u8) ?struct { failed: u32, total: u32, skipped: u32 } {
    var rest = line;
    var failed: u32 = 0;
    if (std.mem.indexOf(u8, rest, " failed. ")) |at| {
        failed = std.fmt.parseInt(u32, rest[0..at], 10) catch return null;
        rest = rest[at + " failed. ".len ..];
    }
    const p = std.mem.indexOf(u8, rest, " passed. ") orelse return null;
    const total = std.fmt.parseInt(u32, rest[0..p], 10) catch return null;
    rest = rest[p + " passed. ".len ..];
    if (!std.mem.endsWith(u8, rest, " skipped.")) return null;
    const skipped = std.fmt.parseInt(u32, rest[0 .. rest.len - " skipped.".len], 10) catch return null;
    if (failed + skipped > total) return null;
    return .{ .failed = failed, .total = total, .skipped = skipped };
}

/// A failure's first assertion: the lines after "Test failed on ..." up to
/// the first blank line after some text, stack lines ("    at ...") left out.
fn jtrMessage(arena: Allocator, body: []const []const u8) ![]const u8 {
    var out: std.ArrayList(u8) = .empty;
    for (body) |line| {
        const t = std.mem.trimEnd(u8, line, " \r");
        if (t.len == 0) {
            if (out.items.len > 0) break;
            continue;
        }
        if (std.mem.startsWith(u8, std.mem.trimStart(u8, t, " "), "at ")) continue;
        if (out.items.len > 0) try out.append(arena, '\n');
        try out.appendSlice(arena, t);
    }
    return if (out.items.len == 0) "(no failed assertion shown)" else out.items;
}

/// jquery-test-runner's log of one run: its page, its counts and its named
/// failures. Several "Tests finished" runs in one log are added up, at the
/// first one's URL. Refused: no summary, or a failure count its list does
/// not match.
pub fn parseJtrLog(arena: Allocator, log: []const u8) ParseError!LogPage {
    const text = try stripAnsi(arena, log);
    var lines: std.ArrayList([]const u8) = .empty;
    var it = std.mem.splitScalar(u8, text, '\n');
    while (it.next()) |l| try lines.append(arena, std.mem.trimEnd(u8, l, "\r"));
    var page: LogPage = .{ .where = "", .passed = 0, .failed = 0, .skipped = 0 };
    var runs: u32 = 0;
    var listed: ?usize = null;
    for (lines.items, 0..) |line, i| {
        if (std.mem.startsWith(u8, line, "Tests finished in ")) {
            const at = std.mem.indexOf(u8, line, " at ") orelse return error.BadReport;
            const in = std.mem.indexOfPos(u8, line, at, " in ") orelse return error.BadReport;
            const ms = prettyMsValue(line["Tests finished in ".len..at]) orelse return error.BadReport;
            var j = i + 1;
            while (j < lines.items.len and lines.items[j].len == 0) j += 1;
            if (j == lines.items.len) return error.BadReport;
            const c = jtrCounts(lines.items[j]) orelse return error.BadReport;
            if (runs == 0) page.where = line[at + " at ".len .. in];
            runs += 1;
            page.failed += c.failed;
            page.skipped += c.skipped;
            page.passed += c.total - c.failed - c.skipped;
            page.wall_ms += ms;
            continue;
        }
        if (runs > 0 and listed == null and std.mem.endsWith(u8, line, " failed.") and (std.mem.indexOf(u8, line, " tests failed.") != null or std.mem.indexOf(u8, line, " test failed.") != null)) listed = i + 1;
    }
    if (runs == 0) return error.BadReport;
    var failures: std.ArrayList(Reported) = .empty;
    if (listed) |start| {
        // "<i>. <module>: <name>" followed by "Test failed on ...".
        var starts: std.ArrayList(usize) = .empty;
        var next: u32 = 1;
        var i = start;
        while (i + 1 < lines.items.len) : (i += 1) {
            const prefix = try std.fmt.allocPrint(arena, "{d}. ", .{next});
            if (std.mem.startsWith(u8, lines.items[i], prefix) and std.mem.startsWith(u8, lines.items[i + 1], "Test failed on ")) {
                try starts.append(arena, i);
                next += 1;
            }
        }
        for (starts.items, 0..) |s, k| {
            var end = if (k + 1 < starts.items.len) starts.items[k + 1] else lines.items.len;
            // The run's end lines after the last failure.
            if (k + 1 == starts.items.len) {
                var e = s + 2;
                while (e < end) : (e += 1) {
                    const l = lines.items[e];
                    if (std.mem.eql(u8, l, "Cleaning up...") or std.mem.startsWith(u8, l, "Leaving browsers") or std.mem.eql(u8, l, "All tests passed!")) {
                        end = e;
                        break;
                    }
                }
            }
            const head = lines.items[s];
            const full = head[std.mem.indexOfScalar(u8, head, ' ').? + 1 ..];
            const cut = std.mem.indexOf(u8, full, ": ");
            try failures.append(arena, .{
                .module = if (cut) |c| full[0..c] else "",
                .name = if (cut) |c| full[c + 2 ..] else full,
                .id = full,
                .status = .FAIL,
                .message = try jtrMessage(arena, lines.items[s + 2 .. end]),
            });
        }
    }
    if (failures.items.len != page.failed) return error.BadReport;
    page.failures = failures.items;
    return page;
}

/// Bazel's per-target lines for a web-test-runner suite: each target's word
/// and its counts, and the failures its own test log names, one line each:
/// "FAIL<tab><label><tab><name><tab><first message line>" - the name as
/// web-test-runner prints it after its cross mark, Jasmine's suites and spec
/// joined by " > " (the lines a scratch script collects from each target's
/// test.log beside Bazel's own). Refused: a target with a word and no
/// counts or the reverse, none at all, a failure of no target, a failure
/// with no message, or more failures named than the target counts.
pub fn parseWtrSummary(arena: Allocator, log: []const u8) ParseError![]const LogPage {
    const text = try stripAnsi(arena, log);
    var pages: std.ArrayList(LogPage) = .empty;
    var statuses: std.ArrayList(struct { []const u8, []const u8, u64 }) = .empty;
    var named: std.ArrayList(struct { []const u8, Reported }) = .empty;
    var it = std.mem.splitScalar(u8, text, '\n');
    while (it.next()) |raw| {
        const line = std.mem.trimEnd(u8, raw, " \r");
        if (std.mem.startsWith(u8, line, "FAIL\t")) {
            var fields = std.mem.splitScalar(u8, line["FAIL\t".len..], '\t');
            const label = fields.next() orelse return error.BadReport;
            const full = fields.next() orelse return error.BadReport;
            const message = fields.next() orelse return error.BadReport;
            if (label.len == 0 or full.len == 0 or message.len == 0 or fields.next() != null) return error.BadReport;
            const cut = std.mem.lastIndexOf(u8, full, " > ");
            try named.append(arena, .{
                label,
                .{
                    .module = if (cut) |c| full[0..c] else "",
                    .name = if (cut) |c| full[c + " > ".len ..] else full,
                    // Jasmine's fullName: its suites and spec joined by spaces,
                    // as the jasmine_console reader and the exclusion list name it.
                    .id = try std.mem.replaceOwned(u8, arena, full, " > ", " "),
                    .status = .FAIL,
                    .message = message,
                },
            });
            continue;
        }
        if (!std.mem.startsWith(u8, line, "//")) continue;
        if (std.mem.indexOfScalar(u8, line, '\t')) |tab| {
            // "<label>\t<P> passed, <F> failed[, <S> skipped]"
            const label = line[0..tab];
            var parts = std.mem.splitSequence(u8, line[tab + 1 ..], ", ");
            var counts: [3]?u32 = .{ null, null, 0 };
            while (parts.next()) |part| {
                const sp = std.mem.indexOfScalar(u8, part, ' ') orelse return error.BadReport;
                const n = std.fmt.parseInt(u32, part[0..sp], 10) catch return error.BadReport;
                const word = part[sp + 1 ..];
                if (std.mem.eql(u8, word, "passed")) counts[0] = n else if (std.mem.eql(u8, word, "failed")) counts[1] = n else if (std.mem.eql(u8, word, "skipped")) counts[2] = n else return error.BadReport;
            }
            for (pages.items) |p| if (std.mem.eql(u8, p.where, label)) return error.BadReport;
            try pages.append(arena, .{ .where = label, .passed = counts[0] orelse return error.BadReport, .failed = counts[1] orelse return error.BadReport, .skipped = counts[2].? });
            continue;
        }
        // "<label>   PASSED in 1.3s"
        var words = std.mem.tokenizeScalar(u8, line, ' ');
        const label = words.next() orelse continue;
        const word = words.next() orelse continue;
        if (!std.mem.eql(u8, word, "PASSED") and !std.mem.eql(u8, word, "FAILED")) continue;
        var ms: u64 = 0;
        if (words.next()) |in| if (std.mem.eql(u8, in, "in")) if (words.next()) |secs| {
            if (std.mem.endsWith(u8, secs, "s")) {
                const v = std.fmt.parseFloat(f64, secs[0 .. secs.len - 1]) catch return error.BadReport;
                ms = @intFromFloat(@round(v * 1000));
            }
        };
        try statuses.append(arena, .{ label, word, ms });
    }
    if (pages.items.len == 0 or pages.items.len != statuses.items.len) return error.BadReport;
    for (pages.items) |*p| {
        for (statuses.items) |s| {
            if (std.mem.eql(u8, s[0], p.where)) {
                p.runner_status = s[1];
                p.wall_ms = s[2];
                break;
            }
        } else return error.BadReport;
    }
    for (named.items) |n| {
        for (pages.items) |p| {
            if (std.mem.eql(u8, p.where, n[0])) break;
        } else return error.BadReport;
    }
    for (pages.items) |*p| {
        var failures: std.ArrayList(Reported) = .empty;
        for (named.items) |n| if (std.mem.eql(u8, n[0], p.where)) try failures.append(arena, n[1]);
        if (failures.items.len > p.failed) return error.BadReport;
        p.failures = failures.items;
    }
    return pages.items;
}

const jtr_log =
    "Server started on port 59941.\n" ++
    "Driver created for chrome 157.0.8103.78\n" ++
    ".......\n\n" ++
    "core: jQuery.parseXML - error reporting\n" ++
    "Test failed on Chrome (headless) (bf208f3fb9).\n\n" ++
    "reports error column\n    at Object.<anonymous> (http://localhost:59941/test/unit/core.js:1475:9)\nexpected: \"11\"\nactual: \"10\"\n110\n" ++
    "......\n\n" ++
    "Tests finished in 25s 87ms at http://localhost:59941/test/ in Chrome (headless) (bf208f3fb9)...\n" ++
    "\x1b[31m2\x1b[39m failed. \x1b[32m1147\x1b[39m passed. \x1b[90m1\x1b[39m skipped.\n\n" ++
    "2 tests failed.\n\n" ++
    "1. core: jQuery.parseXML - error reporting\n" ++
    "Test failed on Chrome (headless) (bf208f3fb9).\n\n" ++
    "reports error column\n    at Object.<anonymous> (http://localhost:59941/test/unit/core.js:1475:9)\nexpected: \"11\"\nactual: \"10\"\n110\n\n" ++
    "2. selector: pseudo - :(dis|en)abled, optgroup and option\n" ++
    "Test failed on Chrome (headless) (bf208f3fb9).\n\n" ++
    ":disabled (#disabled-select-inherit :disabled)\n    at match (http://localhost:59941/test/data/testinit.js:57:9)\nexpected: [\"a\"]\nactual: [\"a\",\"b\"]\n\n" ++
    ":enabled (#disabled-select-inherit :enabled)\nexpected: [\"c\"]\n" ++
    "Cleaning up...\nStopped 1 browser.\nServer stopped.\nExited with signal: 1\n";

test "jquery-test-runner's log: the URL, the counts (its 'passed' is QUnit's total), each failure by QUnit's id with its first assertion" {
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const a = arena_state.allocator();
    const p = try parseJtrLog(a, jtr_log);
    try testing.expectEqualStrings("http://localhost:59941/test/", p.where);
    try testing.expectEqual(@as(u32, 2), p.failed);
    try testing.expectEqual(@as(u32, 1), p.skipped);
    try testing.expectEqual(@as(u32, 1144), p.passed);
    try testing.expectEqual(@as(u64, 25_087), p.wall_ms);
    try testing.expectEqual(@as(usize, 2), p.failures.len);
    try testing.expectEqualStrings("core: jQuery.parseXML - error reporting", p.failures[0].id);
    try testing.expectEqualStrings("core", p.failures[0].module);
    try testing.expectEqualStrings("jQuery.parseXML - error reporting", p.failures[0].name);
    try testing.expectEqualStrings("reports error column\nexpected: \"11\"\nactual: \"10\"\n110", p.failures[0].message.?);
    // The last failure ends at the runner's own end lines.
    try testing.expectEqualStrings("selector: pseudo - :(dis|en)abled, optgroup and option", p.failures[1].id);
    try testing.expectEqualStrings(":disabled (#disabled-select-inherit :disabled)\nexpected: [\"a\"]\nactual: [\"a\",\"b\"]", p.failures[1].message.?);
    // A run that passed prints no failed count and no list.
    const clean = try parseJtrLog(a, "Tests finished in 950ms at http://localhost:1/test/ in Chrome (headless) (x)...\n5 passed. 0 skipped.\n\nAll tests passed!\n");
    try testing.expectEqual(@as(u32, 5), clean.passed);
    try testing.expectEqual(@as(usize, 0), clean.failures.len);
    // A list that does not match the count, and no summary, are refused.
    try testing.expectError(error.BadReport, parseJtrLog(a, try std.mem.replaceOwned(u8, a, jtr_log, "\x1b[31m2\x1b[39m failed.", "3 failed.")));
    try testing.expectError(error.BadReport, parseJtrLog(a, "Server started on port 1.\n"));
}

const wtr_log =
    "crane-remote: job pid 68085 on chat2.local\n" ++
    "INFO: Build completed, 1 test FAILED, 182 total actions\n" ++
    "//packages/common/test:test_web_chromium                               PASSED in 8.3s\n" ++
    "//packages/core/test/acceptance:acceptance_web_chromium                FAILED in 15.2s\n" ++
    "//packages/zone.js/test:browser_test_chromium                          FAILED in 5.6s\n" ++
    "Executed 3 out of 3 tests: 1 test passes and 2 fail locally.\n" ++
    "//packages/common/test:test_web_chromium\t681 passed, 0 failed\n\n" ++
    "//packages/core/test/acceptance:acceptance_web_chromium\t2777 passed, 1 failed, 4 skipped\n\n" ++
    "//packages/zone.js/test:browser_test_chromium\t513 passed, 0 failed, 24 skipped\n";

test "Bazel's web-test-runner lines: each target's word and counts, no names" {
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const a = arena_state.allocator();
    const pages = try parseWtrSummary(a, wtr_log);
    try testing.expectEqual(@as(usize, 3), pages.len);
    try testing.expectEqualStrings("//packages/common/test:test_web_chromium", pages[0].where);
    try testing.expectEqualStrings("PASSED", pages[0].runner_status.?);
    try testing.expectEqual(@as(u32, 681), pages[0].passed);
    try testing.expectEqual(@as(u32, 0), pages[0].skipped);
    try testing.expectEqual(@as(u64, 8_300), pages[0].wall_ms);
    try testing.expectEqual(@as(u32, 1), pages[1].failed);
    try testing.expectEqual(@as(u32, 4), pages[1].skipped);
    try testing.expectEqual(@as(usize, 0), pages[1].failures.len);
    try testing.expectEqualStrings("FAILED", pages[2].runner_status.?);
    try testing.expectEqual(@as(u32, 0), pages[2].failed);
    // A target with counts and no word, or the reverse, is refused.
    try testing.expectError(error.BadReport, parseWtrSummary(a, wtr_log[0..std.mem.lastIndexOf(u8, wtr_log, "//packages/zone.js/test:browser_test_chromium\t").?]));
    try testing.expectError(error.BadReport, parseWtrSummary(a, "nothing\n"));
}

test "Bazel's web-test-runner lines with the failures each target's log names: module, name and first message" {
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const a = arena_state.allocator();
    const named = wtr_log ++
        "FAIL\t//packages/core/test/acceptance:acceptance_web_chromium\tacceptance > console > should call console.timeStamp\tTypeError: console.timeStamp is not a function\n";
    const pages = try parseWtrSummary(a, named);
    try testing.expectEqual(@as(usize, 1), pages[1].failures.len);
    const f = pages[1].failures[0];
    try testing.expectEqualStrings("acceptance > console", f.module);
    try testing.expectEqualStrings("should call console.timeStamp", f.name);
    // The id is Jasmine's fullName - its suites and spec joined by spaces - as
    // the jasmine_console reader and the suite's exclusion list name it.
    try testing.expectEqualStrings("acceptance console should call console.timeStamp", f.id);
    try testing.expectEqualStrings("TypeError: console.timeStamp is not a function", f.message.?);
    try testing.expectEqual(journal.Status.FAIL, f.status);
    try testing.expectEqual(@as(usize, 0), pages[0].failures.len);
    // A failure of a target with no counts, more named failures than the
    // target counts, or a failure with no message, is refused.
    try testing.expectError(error.BadReport, parseWtrSummary(a, wtr_log ++ "FAIL\t//packages/x:y_chromium\tn\tm\n"));
    try testing.expectError(error.BadReport, parseWtrSummary(a, named ++ "FAIL\t//packages/core/test/acceptance:acceptance_web_chromium\tsecond\tm\n"));
    try testing.expectError(error.BadReport, parseWtrSummary(a, wtr_log ++ "FAIL\t//packages/core/test/acceptance:acceptance_web_chromium\tno message\n"));
}

// ============================================================================
// Cypress's own results (`fw_matrix import --reader=cypress`): the object its
// Module API's `cypress.run()` resolves with - how TodoMVC's own runner
// (tests/cya.js) runs each app - written as JSON per app, optionally wrapped
// as {"framework": <the --env framework value>, "result": <that object>}.
// Per test: `title` [the spec's describe ("TodoMVC - <framework>"), its
// context, its name], `state` passed / failed / pending (`this.skip()`: the
// spec's known issues and skips) / skipped (Mocha ran it not at all: a hook
// failed earlier in its suite), `displayError` for a failure. The run: its
// browserName / browserVersion / cypressVersion / startedTestsAt; a run that
// never started its spec has no tests and, wrapped, a `message`.
// ============================================================================

pub const CypressState = enum { passed, failed, pending, skipped };

pub const CypressTest = struct {
    /// The spec's context ("Routing").
    module: []const u8,
    name: []const u8,
    state: CypressState,
    /// A failure's error, its first line.
    message: ?[]const u8 = null,
};

pub const CypressRun = struct {
    /// The `--env framework=` value: the describe's "TodoMVC - <framework>",
    /// else the wrapper's.
    framework: []const u8,
    browser: []const u8,
    browser_version: []const u8,
    cypress_version: []const u8,
    /// YYYY-MM-DD of startedTestsAt.
    date: []const u8,
    tests: []const CypressTest,
    wall_ms: u64,
    /// Why the run has no tests (the wrapper's `message`, or Cypress's
    /// run `error`).
    run_error: ?[]const u8 = null,
};

const describe_prefix = "TodoMVC - ";

pub fn parseCypressResults(arena: Allocator, text: []const u8) error{ BadReport, OutOfMemory }!CypressRun {
    const root = std.json.parseFromSliceLeaky(std.json.Value, arena, text, .{}) catch return error.BadReport;
    if (root != .object) return error.BadReport;
    var wrapper_framework: ?[]const u8 = null;
    var result = root;
    if (root.object.get("result")) |r| {
        result = r;
        if (root.object.get("framework")) |f| if (f == .string) {
            wrapper_framework = f.string;
        };
    }
    if (result != .object) return error.BadReport;
    const str = struct {
        fn get(o: std.json.ObjectMap, k: []const u8) ?[]const u8 {
            const v = o.get(k) orelse return null;
            return if (v == .string) v.string else null;
        }
    }.get;
    var tests: std.ArrayList(CypressTest) = .empty;
    var framework: ?[]const u8 = null;
    var run_error: ?[]const u8 = if (root.object.get("result") != null) str(result.object, "message") else null;
    if (result.object.get("runs")) |runs| {
        if (runs != .array) return error.BadReport;
        for (runs.array.items) |run| {
            if (run != .object) return error.BadReport;
            if (str(run.object, "error")) |e| run_error = e;
            const ts = run.object.get("tests") orelse continue;
            if (ts == .null) continue;
            if (ts != .array) return error.BadReport;
            for (ts.array.items) |t| {
                if (t != .object) return error.BadReport;
                const title = t.object.get("title") orelse return error.BadReport;
                if (title != .array or title.array.items.len != 3) return error.BadReport;
                for (title.array.items) |part| if (part != .string) return error.BadReport;
                const describe = title.array.items[0].string;
                if (!std.mem.startsWith(u8, describe, describe_prefix)) return error.BadReport;
                const fw = describe[describe_prefix.len..];
                if (framework) |f| {
                    if (!std.mem.eql(u8, f, fw)) return error.BadReport;
                } else framework = fw;
                const state = std.meta.stringToEnum(CypressState, str(t.object, "state") orelse return error.BadReport) orelse return error.BadReport;
                var message: ?[]const u8 = null;
                if (str(t.object, "displayError")) |e| {
                    const line = std.mem.trim(u8, e[0 .. std.mem.indexOfScalar(u8, e, '\n') orelse e.len], " \r\t");
                    message = line;
                }
                if (state == .failed and message == null) return error.BadReport;
                try tests.append(arena, .{ .module = title.array.items[1].string, .name = title.array.items[2].string, .state = state, .message = message });
            }
        }
    }
    if (framework != null and wrapper_framework != null and !std.mem.eql(u8, framework.?, wrapper_framework.?)) return error.BadReport;
    if (tests.items.len == 0 and run_error == null) return error.BadReport;
    const started = str(result.object, "startedTestsAt") orelse "";
    const wall: u64 = if (result.object.get("totalDuration")) |d| switch (d) {
        .integer => |i| if (i >= 0) @intCast(i) else 0,
        .float => |f| if (f >= 0) @intFromFloat(f) else 0,
        else => 0,
    } else 0;
    const date = if (started.len >= 10 and journal.isDate(started[0..10])) started[0..10] else if (tests.items.len == 0) "" else return error.BadReport;
    return .{
        .framework = framework orelse wrapper_framework orelse return error.BadReport,
        .browser = str(result.object, "browserName") orelse "",
        .browser_version = str(result.object, "browserVersion") orelse "",
        .cypress_version = str(result.object, "cypressVersion") orelse "",
        .date = date,
        .tests = tests.items,
        .wall_ms = wall,
        .run_error = run_error,
    };
}

const cypress_results =
    \\{"framework":"jquery/dist","started":"2026-11-14T21:45:00.000Z","result":{
    \\ "browserName":"chrome-for-testing","browserVersion":"157.0.8103.78","cypressVersion":"15.14.2",
    \\ "startedTestsAt":"2026-11-14T21:45:01.123Z","totalDuration":27012,"totalTests":4,
    \\ "runs":[{"error":null,"tests":[
    \\  {"attempts":[{"state":"passed"}],"displayError":null,"duration":138,"state":"passed","title":["TodoMVC - jquery/dist","When page is initially opened","should focus on the todo input field"]},
    \\  {"attempts":[{"state":"failed"}],"displayError":"AssertionError: Timed out retrying after 4000ms: expected '<label>' to contain 'feed the cat'\n    at Context.eval (webpack://todomvc/./cypress/e2e/spec.cy.js:568:7)","duration":4100,"state":"failed","title":["TodoMVC - jquery/dist","New Todo","should allow me to add todo items"]},
    \\  {"attempts":[{"state":"skipped"}],"displayError":null,"duration":0,"state":"skipped","title":["TodoMVC - jquery/dist","New Todo","should clear text input field when an item is added"]},
    \\  {"attempts":[{"state":"pending"}],"displayError":null,"duration":5,"state":"pending","title":["TodoMVC - jquery/dist","Persistence","should persist its data"]}
    \\ ]}]}}
;

test "Cypress's results: every test with its context, state and first error line; the framework from the spec's describe" {
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const a = arena_state.allocator();
    const r = try parseCypressResults(a, cypress_results);
    try testing.expectEqualStrings("jquery/dist", r.framework);
    try testing.expectEqualStrings("chrome-for-testing", r.browser);
    try testing.expectEqualStrings("157.0.8103.78", r.browser_version);
    try testing.expectEqualStrings("15.14.2", r.cypress_version);
    try testing.expectEqualStrings("2026-11-14", r.date);
    try testing.expectEqual(@as(u64, 27012), r.wall_ms);
    try testing.expectEqual(@as(usize, 4), r.tests.len);
    try testing.expectEqualStrings("When page is initially opened", r.tests[0].module);
    try testing.expectEqualStrings("should focus on the todo input field", r.tests[0].name);
    try testing.expectEqual(CypressState.passed, r.tests[0].state);
    try testing.expectEqual(CypressState.failed, r.tests[1].state);
    try testing.expectEqualStrings("AssertionError: Timed out retrying after 4000ms: expected '<label>' to contain 'feed the cat'", r.tests[1].message.?);
    try testing.expectEqual(CypressState.skipped, r.tests[2].state);
    try testing.expectEqual(CypressState.pending, r.tests[3].state);
    // Unwrapped, the same object reads the same.
    const inner = cypress_results[std.mem.indexOf(u8, cypress_results, "\"result\":").? + 9 .. cypress_results.len - 1];
    try testing.expectEqual(@as(usize, 4), (try parseCypressResults(a, inner)).tests.len);
    // A run that never started its spec: no tests, the wrapper's message.
    const failed_run = try parseCypressResults(a, "{\"framework\":\"gwt\",\"result\":{\"failures\":1,\"message\":\"Could not find Cypress test run results\"}}");
    try testing.expectEqualStrings("gwt", failed_run.framework);
    try testing.expectEqual(@as(usize, 0), failed_run.tests.len);
    try testing.expectEqualStrings("Could not find Cypress test run results", failed_run.run_error.?);
    // Refused: a test of another framework than the wrapper's, a failure
    // with no error, an unknown state, nothing at all.
    try testing.expectError(error.BadReport, parseCypressResults(a, try std.mem.replaceOwned(u8, a, cypress_results, "\"framework\":\"jquery/dist\"", "\"framework\":\"jquery\"")));
    try testing.expectError(error.BadReport, parseCypressResults(a, try std.mem.replaceOwned(u8, a, cypress_results, "\"displayError\":\"AssertionError", "\"displayError\":null,\"x\":\"")));
    try testing.expectError(error.BadReport, parseCypressResults(a, try std.mem.replaceOwned(u8, a, cypress_results, "\"state\":\"pending\",", "\"state\":\"retried\",")));
    try testing.expectError(error.BadReport, parseCypressResults(a, "{}"));
}

// ============================================================================
// web-test-runner's own report of a run (htmx's `npm run test:chrome`:
// `web-test-runner --browsers chromium --config test/web-test-runner.config.mjs
// --playwright`, its defaultReporter with reportTestResults): per test file
// its path ("test/tests/attributes/hx-action.js:"), then each Mocha suite as
// "<title> [<Browser>]", indented one space per level, and under it each test
// two spaces further in, marked "✓" passed, "-" skipped, anything else failed;
// "🚧 Browser logs:" opens a block of the page's console output, which runs
// to the next file or suite. ANSI colour codes are ignored.
// ============================================================================

pub const WtrState = enum { passed, failed, skipped };

pub const WtrTest = struct {
    file: []const u8,
    /// The suite titles, joined by " > " (as Crane's Mocha reader names a
    /// test's module).
    module: []const u8,
    name: []const u8,
    /// Mocha's full title: the suite titles and the test's, joined by spaces.
    id: []const u8,
    state: WtrState,
    /// A failure's first line, when the runner's report gives one (Vitest's
    /// and Playwright's JSON reports do; web-test-runner's tree does not).
    message: ?[]const u8 = null,
};

fn isWord(s: []const u8) bool {
    if (s.len == 0) return false;
    for (s) |c| if (!std.ascii.isAlphabetic(c)) return false;
    return true;
}

pub fn parseWtrTree(arena: Allocator, raw: []const u8) error{ BadReport, OutOfMemory }![]const WtrTest {
    const text = try stripAnsi(arena, raw);
    var out: std.ArrayList(WtrTest) = .empty;
    var file: ?[]const u8 = null;
    var suites: std.ArrayList([]const u8) = .empty;
    var suite_indent: usize = 0;
    var in_logs = false;
    var lines = std.mem.splitScalar(u8, text, '\n');
    while (lines.next()) |line_raw| {
        const line = std.mem.trimEnd(u8, line_raw, " \r\t");
        if (line.len == 0) continue;
        // A test file's section.
        if (line[0] != ' ' and std.mem.endsWith(u8, line, ".js:") and std.mem.indexOfScalar(u8, line, ' ') == null) {
            file = line[0 .. line.len - 1];
            suites.clearRetainingCapacity();
            in_logs = false;
            continue;
        }
        if (file == null) continue;
        const indent = line.len - std.mem.trimStart(u8, line, " ").len;
        const body = line[indent..];
        // "🚧 Browser logs:", "🚧 404 network requests:": the page's own
        // output, up to the next suite or file.
        if (std.mem.startsWith(u8, body, "\u{1F6A7}")) {
            in_logs = true;
            continue;
        }
        // A suite: "<title> [Browser]", at most one level below the last.
        if (indent >= 1 and indent <= suites.items.len + 1 and std.mem.endsWith(u8, body, "]")) {
            if (std.mem.lastIndexOf(u8, body, " [")) |b| if (b > 0 and isWord(body[b + 2 .. body.len - 1])) {
                const depth = indent;
                suites.shrinkRetainingCapacity(depth - 1);
                try suites.append(arena, body[0..b]);
                suite_indent = indent;
                in_logs = false;
                continue;
            };
        }
        if (in_logs or suites.items.len == 0 or indent != suite_indent + 2) continue;
        // A test: its mark, a space, its title.
        const sp = std.mem.indexOfScalar(u8, body, ' ') orelse continue;
        const mark = body[0..sp];
        const name = body[sp + 1 ..];
        if (name.len == 0) continue;
        const state: WtrState = if (std.mem.eql(u8, mark, "\u{2713}")) .passed else if (std.mem.eql(u8, mark, "-")) .skipped else if (mark.len <= 4 and !std.ascii.isAlphanumeric(mark[0])) .failed else continue;
        const module = try std.mem.join(arena, " > ", suites.items);
        const titles = try std.mem.join(arena, " ", suites.items);
        try out.append(arena, .{ .file = file.?, .module = module, .name = name, .id = try std.fmt.allocPrint(arena, "{s} {s}", .{ titles, name }), .state = state });
    }
    if (out.items.len == 0) return error.BadReport;
    return out.items;
}

const wtr_tree =
    "Running 3 test files...\n\n" ++
    "\x1b[2K\x1b[1A\x1b[2K\x1b[Gtest/tests/attributes/hx-action.js:\n\n" ++
    " hx-action attribute \x1b[2m[Chromium]\x1b[0m\x1b[0m\x1b[0m\n" ++
    "   \x1b[32m\u{2713}\x1b[89m\x1b[0m\x1b[0m hx-action alone defaults to GET\n" ++
    "   - hx-action skipped one\n\n" ++
    " \u{1F6A7} Browser logs:\n" ++
    "      Form submission prevented: SubmitEvent { isTrusted: true } Error\n" ++
    "    - test-styles.css\n\n" ++
    " \u{1F6A7} 404 network requests:\n" ++
    "   - avatar/alice\n\n" ++
    "test/tests/unit/__initializeTriggers.js:\n\n" ++
    " __initializeTriggers unit tests [Chromium]\n" ++
    "   \u{2713} every trigger polls at interval\n" ++
    "  intersect modifiers [Chromium]\n" ++
    "    \u{2713} passes threshold modifier to IntersectionObserver\n" ++
    "    \u{274C} passes root modifier to IntersectionObserver\n\n" ++
    "Chromium: |\u{2588}\u{2588}| 3/3 test files | 3 passed, 1 failed, 1 skipped\n";

test "web-test-runner's report: each test under its file and suites, its mark, Mocha's full title; console logs ignored" {
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const a = arena_state.allocator();
    const t = try parseWtrTree(a, wtr_tree);
    try testing.expectEqual(@as(usize, 5), t.len);
    try testing.expectEqualStrings("test/tests/attributes/hx-action.js", t[0].file);
    try testing.expectEqualStrings("hx-action attribute", t[0].module);
    try testing.expectEqualStrings("hx-action attribute hx-action alone defaults to GET", t[0].id);
    try testing.expectEqual(WtrState.passed, t[0].state);
    try testing.expectEqual(WtrState.skipped, t[1].state);
    // The log block's "- test-styles.css" is no test.
    try testing.expectEqualStrings("__initializeTriggers unit tests", t[2].module);
    try testing.expectEqualStrings("__initializeTriggers unit tests > intersect modifiers", t[3].module);
    try testing.expectEqualStrings("__initializeTriggers unit tests intersect modifiers passes threshold modifier to IntersectionObserver", t[3].id);
    try testing.expectEqual(WtrState.failed, t[4].state);
    try testing.expectError(error.BadReport, parseWtrTree(a, "nothing here\n"));
}

// ============================================================================
// Vitest's JSON reporter (`--reporter=json --outputFile=<f>`: Svelte's
// runtime-browser suite, Vue's e2e and e2e-browser projects). Per test file
// (`testResults[]`, `name` its absolute path) every test (`assertionResults[]`):
// `ancestorTitles` (its describe blocks), `title`, `status` (passed, failed,
// skipped, pending, todo) and `failureMessages`. A file that failed before any
// of its tests ran has `status` "failed", a `message` and no tests.
// ============================================================================

pub const RunnerReportError = error{ BadReport, OutOfMemory };

/// The first line of a runner's failure text, ANSI colours removed; null
/// for none.
fn firstLine(arena: Allocator, text: []const u8) !?[]const u8 {
    const plain = try stripAnsi(arena, text);
    var it = std.mem.splitScalar(u8, plain, '\n');
    while (it.next()) |l| {
        const t = std.mem.trim(u8, l, " \r\t");
        if (t.len > 0) return t;
    }
    return null;
}

/// `path` below `root` (a directory, with or without its slash); null when
/// it is not below it.
fn below(root: []const u8, path: []const u8) ?[]const u8 {
    const r = std.mem.trimEnd(u8, root, "/");
    if (r.len == 0 or path.len <= r.len + 1) return null;
    if (!std.mem.startsWith(u8, path, r) or path[r.len] != '/') return null;
    return path[r.len + 1 ..];
}

fn jsonStr(o: std.json.ObjectMap, k: []const u8) ?[]const u8 {
    const v = o.get(k) orelse return null;
    return if (v == .string) v.string else null;
}

fn jsonArray(o: std.json.ObjectMap, k: []const u8) RunnerReportError![]const std.json.Value {
    const v = o.get(k) orelse return &.{};
    if (v != .array) return error.BadReport;
    return v.array.items;
}

/// Titles joined by " > " (the ids of tests a runner's JSON report names).
fn joinTitles(arena: Allocator, titles: []const []const u8, last: []const u8) ![]const u8 {
    var out: std.ArrayList(u8) = .empty;
    for (titles) |t| {
        try out.appendSlice(arena, t);
        try out.appendSlice(arena, " > ");
    }
    try out.appendSlice(arena, last);
    return out.items;
}

/// Each test of a Vitest JSON report, its file named below `root` (the
/// project's directory: a path outside it is refused, so no run host's path
/// reaches a journal).
pub fn parseVitestJson(arena: Allocator, text: []const u8, root: []const u8) RunnerReportError![]const WtrTest {
    return parseTestResultsJson(arena, text, root, .vitest);
}

/// Jest's own `--json` report (the section below the Vitest reader's test).
pub fn parseJestJson(arena: Allocator, text: []const u8, root: []const u8) RunnerReportError![]const WtrTest {
    return parseTestResultsJson(arena, text, root, .jest);
}

/// Vitest's JSON report is modelled on Jest's; the two differ in Jest's
/// `disabled` status and in the heading Jest puts on a suite that failed to run.
const TestResultsDialect = enum { vitest, jest };

fn parseTestResultsJson(arena: Allocator, text: []const u8, root: []const u8, dialect: TestResultsDialect) RunnerReportError![]const WtrTest {
    const doc = std.json.parseFromSliceLeaky(std.json.Value, arena, text, .{}) catch return error.BadReport;
    if (doc != .object) return error.BadReport;
    var out: std.ArrayList(WtrTest) = .empty;
    for (try jsonArray(doc.object, "testResults")) |f| {
        if (f != .object) return error.BadReport;
        const file = below(root, jsonStr(f.object, "name") orelse return error.BadReport) orelse return error.BadReport;
        const tests = try jsonArray(f.object, "assertionResults");
        if (tests.len == 0) {
            // A file that failed before any test ran is one failure, named
            // by the file; a file with nothing in it is nothing.
            const status = jsonStr(f.object, "status") orelse return error.BadReport;
            if (!std.mem.eql(u8, status, "failed")) continue;
            var message_text = jsonStr(f.object, "message") orelse "";
            if (dialect == .jest) {
                // Jest heads the message "● Test suite failed to run"; the cause is under it.
                const heading = "Test suite failed to run";
                const plain = try stripAnsi(arena, message_text);
                if (std.mem.indexOf(u8, plain, heading)) |at| message_text = plain[at + heading.len ..];
            }
            const msg = try firstLine(arena, message_text);
            try out.append(arena, .{ .file = file, .module = file, .name = file, .id = file, .state = .failed, .message = msg orelse "the file failed before its tests ran" });
            continue;
        }
        for (tests) |t| {
            if (t != .object) return error.BadReport;
            var titles: std.ArrayList([]const u8) = .empty;
            for (try jsonArray(t.object, "ancestorTitles")) |at| {
                if (at != .string) return error.BadReport;
                try titles.append(arena, at.string);
            }
            const name = jsonStr(t.object, "title") orelse return error.BadReport;
            const status = jsonStr(t.object, "status") orelse return error.BadReport;
            const state: WtrState = if (std.mem.eql(u8, status, "passed"))
                .passed
            else if (std.mem.eql(u8, status, "failed"))
                .failed
            else if (std.mem.eql(u8, status, "skipped") or std.mem.eql(u8, status, "pending") or std.mem.eql(u8, status, "todo"))
                .skipped
            else if (dialect == .jest and std.mem.eql(u8, status, "disabled"))
                .skipped
            else
                return error.BadReport;
            var message: ?[]const u8 = null;
            if (state == .failed) {
                const msgs = try jsonArray(t.object, "failureMessages");
                if (msgs.len > 0 and msgs[0] == .string) message = try firstLine(arena, msgs[0].string);
            }
            try out.append(arena, .{
                .file = file,
                .module = if (titles.items.len > 0) try std.mem.join(arena, " > ", titles.items) else file,
                .name = name,
                .id = try joinTitles(arena, titles.items, name),
                .state = state,
                .message = message,
            });
        }
    }
    if (out.items.len == 0) return error.BadReport;
    return out.items;
}

const vitest_json =
    \\{"numTotalTestSuites":3,"numTotalTests":4,"success":false,"testResults":[
    \\ {"assertionResults":[
    \\   {"ancestorTitles":["e2e: commits"],"fullName":"e2e: commits classic","status":"passed","title":"classic","failureMessages":[]},
    \\   {"ancestorTitles":["e2e: commits"],"fullName":"e2e: commits composition","status":"failed","title":"composition","failureMessages":["\u001b[31mError: expected 'a' to be 'b'\u001b[39m\n    at commits.spec.ts:10:3"]}
    \\  ],"status":"failed","message":"","name":"/work/vue/packages/vue/__tests__/e2e/commits.spec.ts"},
    \\ {"assertionResults":[
    \\   {"ancestorTitles":[],"fullName":"todo one","status":"todo","title":"todo one","failureMessages":[]},
    \\   {"ancestorTitles":["a","b"],"fullName":"a b skipped one","status":"skipped","title":"skipped one","failureMessages":[]}
    \\  ],"status":"passed","message":"","name":"/work/vue/packages/vue/__tests__/e2e/tree.spec.ts"},
    \\ {"assertionResults":[],"status":"failed","message":"Failed to load url ./missing.js\nmore","name":"/work/vue/packages/vue/__tests__/e2e/broken.spec.ts"}
    \\]}
;

test "Vitest's JSON report: each test under its file below the root, its describes, its state and first failure line; a file that never ran its tests is one failure" {
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const a = arena_state.allocator();
    const t = try parseVitestJson(a, vitest_json, "/work/vue/");
    try testing.expectEqual(@as(usize, 5), t.len);
    try testing.expectEqualStrings("packages/vue/__tests__/e2e/commits.spec.ts", t[0].file);
    try testing.expectEqualStrings("e2e: commits", t[0].module);
    try testing.expectEqualStrings("classic", t[0].name);
    try testing.expectEqualStrings("e2e: commits > classic", t[0].id);
    try testing.expectEqual(WtrState.passed, t[0].state);
    try testing.expectEqual(@as(?[]const u8, null), t[0].message);
    try testing.expectEqual(WtrState.failed, t[1].state);
    try testing.expectEqualStrings("Error: expected 'a' to be 'b'", t[1].message.?);
    // No describe: the file is the module; todo and skipped are skips.
    try testing.expectEqualStrings("packages/vue/__tests__/e2e/tree.spec.ts", t[2].module);
    try testing.expectEqualStrings("todo one", t[2].id);
    try testing.expectEqual(WtrState.skipped, t[2].state);
    try testing.expectEqualStrings("a > b > skipped one", t[3].id);
    try testing.expectEqual(WtrState.skipped, t[3].state);
    // The file that failed to load.
    try testing.expectEqualStrings("packages/vue/__tests__/e2e/broken.spec.ts", t[4].id);
    try testing.expectEqual(WtrState.failed, t[4].state);
    try testing.expectEqualStrings("Failed to load url ./missing.js", t[4].message.?);
    // Refused: a file outside the root (its path would be published), an
    // unknown status, no tests at all.
    try testing.expectError(error.BadReport, parseVitestJson(a, vitest_json, "/elsewhere"));
    try testing.expectError(error.BadReport, parseVitestJson(a, try std.mem.replaceOwned(u8, a, vitest_json, "\"status\":\"todo\"", "\"status\":\"maybe\""), "/work/vue"));
    try testing.expectError(error.BadReport, parseVitestJson(a, "{\"testResults\":[]}", "/work/vue"));
    try testing.expectError(error.BadReport, parseVitestJson(a, "[]", "/work/vue"));
}

// ============================================================================
// Jest's JSON report (`jest --json`, @jest/test-result's formatTestResults):
// React's own Jest suite, both under React's `yarn test` (jsdom) and in a
// browser page through tests/frameworks/react-jest, which writes the same
// shape. Vitest's is modelled on it: `testResults[]` per file (`name` the
// absolute path), `assertionResults[]` per test with its describes
// (`ancestorTitles`), `title`, `status` and `failureMessages`. Jest's statuses
// beyond Vitest's: `pending` (test.skip, and a test a gate or an `.only`
// elsewhere leaves out), `disabled`; a file whose suite failed to run has no
// tests and Jest's "● Test suite failed to run" heading before its message.
// ============================================================================

const jest_json =
    \\{"numFailedTestSuites":2,"numTotalTests":6,"success":false,"testResults":[
    \\ {"assertionResults":[
    \\   {"ancestorTitles":["ReactDOMInput","controlled"],"duration":12,"failureMessages":[],"fullName":"ReactDOMInput controlled keeps the value","status":"passed","title":"keeps the value"},
    \\   {"ancestorTitles":["ReactDOMInput"],"duration":3,"failureMessages":["Error: \u001b[2mexpect(\u001b[22m\u001b[31mreceived\u001b[39m\u001b[2m).\u001b[22mtoBe\u001b[2m(\u001b[22m\u001b[32mexpected\u001b[39m\u001b[2m)\u001b[22m\n\nExpected: \u001b[32m\"a\"\u001b[39m\n    at Object.<anonymous> (/work/react/packages/react-dom/src/__tests__/ReactDOMInput-test.js:10:3)"],"fullName":"ReactDOMInput sets the value","status":"failed","title":"sets the value"},
    \\   {"ancestorTitles":["ReactDOMInput"],"duration":null,"failureMessages":[],"fullName":"ReactDOMInput skipped one","status":"pending","title":"skipped one"},
    \\   {"ancestorTitles":[],"duration":null,"failureMessages":[],"fullName":"later","status":"todo","title":"later"},
    \\   {"ancestorTitles":[],"duration":null,"failureMessages":[],"fullName":"off","status":"disabled","title":"off"}
    \\  ],"endTime":2,"message":"","name":"/work/react/packages/react-dom/src/__tests__/ReactDOMInput-test.js","startTime":1,"status":"failed","summary":""},
    \\ {"assertionResults":[
    \\   {"ancestorTitles":["ReactDOMFloat"],"failureMessages":[],"fullName":"ReactDOMFloat renders","status":"passed","title":"renders"}
    \\  ],"message":"","name":"/work/react/packages/react-dom/src/__tests__/ReactDOMFloat-test.js","status":"focused","summary":""},
    \\ {"assertionResults":[],"message":"\u001b[1m\u001b[31m  \u001b[1m● \u001b[22m\u001b[1mTest suite failed to run\u001b[39m\u001b[22m\n\n    Cannot find module 'x' from 'packages/shared/a.js'\n\n      at Resolver._throwModNotFoundError","name":"/work/react/packages/shared/__tests__/a-test.js","status":"failed","summary":""}
    \\]}
;

test "Jest's JSON report: each test below the root with its describes, Jest's skips as skips, a file whose suite failed to run as one failure with its message" {
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const a = arena_state.allocator();
    const t = try parseJestJson(a, jest_json, "/work/react");
    try testing.expectEqual(@as(usize, 7), t.len);
    try testing.expectEqualStrings("packages/react-dom/src/__tests__/ReactDOMInput-test.js", t[0].file);
    try testing.expectEqualStrings("ReactDOMInput > controlled", t[0].module);
    try testing.expectEqualStrings("ReactDOMInput > controlled > keeps the value", t[0].id);
    try testing.expectEqual(WtrState.passed, t[0].state);
    try testing.expectEqual(WtrState.failed, t[1].state);
    try testing.expectEqualStrings("Error: expect(received).toBe(expected)", t[1].message.?);
    // pending, todo and disabled are Jest's skips.
    try testing.expectEqual(WtrState.skipped, t[2].state);
    try testing.expectEqual(WtrState.skipped, t[3].state);
    try testing.expectEqualStrings("later", t[3].id);
    try testing.expectEqual(WtrState.skipped, t[4].state);
    // A file's own status (focused here) does not change its tests'.
    try testing.expectEqual(WtrState.passed, t[5].state);
    // The suite that failed to run: one failure named by its file, its message the line under Jest's heading.
    try testing.expectEqualStrings("packages/shared/__tests__/a-test.js", t[6].id);
    try testing.expectEqual(WtrState.failed, t[6].state);
    try testing.expectEqualStrings("Cannot find module 'x' from 'packages/shared/a.js'", t[6].message.?);
    // Refused: a file outside the root, a status Jest does not write, no tests at all.
    try testing.expectError(error.BadReport, parseJestJson(a, jest_json, "/elsewhere"));
    try testing.expectError(error.BadReport, parseJestJson(a, try std.mem.replaceOwned(u8, a, jest_json, "\"status\":\"todo\"", "\"status\":\"maybe\""), "/work/react"));
    try testing.expectError(error.BadReport, parseJestJson(a, "{\"testResults\":[]}", "/work/react"));
}

// ============================================================================
// Playwright's JSON reporter (`--reporter=json`, PLAYWRIGHT_JSON_OUTPUT_NAME:
// React's fixtures/flight, react-devtools-inline and compiler playground
// suites). `suites[]` is a tree: a file's suite (`file` relative to the
// config's testDir), its describe blocks as child suites, `specs[]` in each;
// a spec's `tests[]` has one entry per project, with `status` expected,
// unexpected, flaky (failed, then passed on a retry) or skipped, and its
// attempts in `results[]` (`status`, `errors[].message`).
// ============================================================================

pub fn parsePlaywrightJson(arena: Allocator, text: []const u8) RunnerReportError![]const WtrTest {
    const doc = std.json.parseFromSliceLeaky(std.json.Value, arena, text, .{}) catch return error.BadReport;
    if (doc != .object) return error.BadReport;
    var out: std.ArrayList(WtrTest) = .empty;
    var titles: std.ArrayList([]const u8) = .empty;
    for (try jsonArray(doc.object, "suites")) |file_suite| {
        if (file_suite != .object) return error.BadReport;
        const file = jsonStr(file_suite.object, "file") orelse return error.BadReport;
        titles.clearRetainingCapacity();
        try playwrightSuite(arena, &out, &titles, file, file_suite.object);
    }
    if (out.items.len == 0) return error.BadReport;
    return out.items;
}

/// One suite's specs, then its child suites (describe blocks), depth first.
fn playwrightSuite(arena: Allocator, out: *std.ArrayList(WtrTest), titles: *std.ArrayList([]const u8), file: []const u8, suite: std.json.ObjectMap) RunnerReportError!void {
    for (try jsonArray(suite, "specs")) |spec| {
        if (spec != .object) return error.BadReport;
        const name = jsonStr(spec.object, "title") orelse return error.BadReport;
        for (try jsonArray(spec.object, "tests")) |t| {
            if (t != .object) return error.BadReport;
            const status = jsonStr(t.object, "status") orelse return error.BadReport;
            const results = try jsonArray(t.object, "results");
            // The last attempt that failed, and its first error's first line.
            var failed_msg: ?[]const u8 = null;
            for (results) |r| {
                if (r != .object) return error.BadReport;
                const errors = try jsonArray(r.object, "errors");
                if (errors.len > 0 and errors[0] == .object) if (jsonStr(errors[0].object, "message")) |m| {
                    failed_msg = try firstLine(arena, m);
                };
            }
            const state: WtrState, const message: ?[]const u8 = if (std.mem.eql(u8, status, "expected"))
                .{ .passed, null }
            else if (std.mem.eql(u8, status, "skipped"))
                .{ .skipped, null }
            else if (std.mem.eql(u8, status, "unexpected"))
                .{ .failed, failed_msg orelse "failed in the runner's report" }
            else if (std.mem.eql(u8, status, "flaky"))
                // A flake is a bug (AGENTS.md "Flakes are bugs"): counted as
                // a failure, saying what it was.
                .{ .failed, try std.fmt.allocPrint(arena, "flaky: passed only on a retry, after: {s}", .{failed_msg orelse "a failed attempt"}) }
            else
                return error.BadReport;
            try out.append(arena, .{
                .file = file,
                .module = if (titles.items.len > 0) try std.mem.join(arena, " > ", titles.items) else file,
                .name = name,
                .id = try joinTitles(arena, titles.items, name),
                .state = state,
                .message = message,
            });
        }
    }
    for (try jsonArray(suite, "suites")) |child| {
        if (child != .object) return error.BadReport;
        const title = jsonStr(child.object, "title") orelse return error.BadReport;
        try titles.append(arena, title);
        try playwrightSuite(arena, out, titles, file, child.object);
        titles.items.len -= 1;
    }
}

const playwright_json =
    \\{"config":{"version":"1.51.1"},"suites":[
    \\ {"title":"smoke.test.js","file":"smoke.test.js","specs":[
    \\   {"title":"smoke test","file":"smoke.test.js","tests":[{"expectedStatus":"passed","projectName":"chromium","status":"unexpected","results":[
    \\     {"status":"failed","retry":0,"errors":[{"message":"Error: \u001b[2mexpect(\u001b[22mreceived).toEqual(expected)\n\n- Expected"}]},
    \\     {"status":"failed","retry":1,"errors":[{"message":"Error: second attempt\nmore"}]}]}]}
    \\  ],"suites":[
    \\   {"title":"Components","file":"smoke.test.js","specs":[
    \\     {"title":"shows","file":"smoke.test.js","tests":[{"expectedStatus":"passed","status":"expected","results":[{"status":"passed","errors":[]}]}]},
    \\     {"title":"flaky one","file":"smoke.test.js","tests":[{"expectedStatus":"passed","status":"flaky","results":[{"status":"failed","errors":[{"message":"Timeout 30000ms exceeded."}]},{"status":"passed","errors":[]}]}]},
    \\     {"title":"skipped one","file":"smoke.test.js","tests":[{"expectedStatus":"skipped","status":"skipped","results":[{"status":"skipped","errors":[]}]}]}
    \\    ],"suites":[]}
    \\  ]}
    \\],"errors":[],"stats":{"expected":1,"skipped":1,"unexpected":1,"flaky":1}}
;

test "Playwright's JSON report: each test under its file and describes, flaky as a failure, the last failing attempt's first line" {
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const a = arena_state.allocator();
    const t = try parsePlaywrightJson(a, playwright_json);
    try testing.expectEqual(@as(usize, 4), t.len);
    try testing.expectEqualStrings("smoke.test.js", t[0].file);
    try testing.expectEqualStrings("smoke.test.js", t[0].module);
    try testing.expectEqualStrings("smoke test", t[0].name);
    try testing.expectEqualStrings("smoke test", t[0].id);
    try testing.expectEqual(WtrState.failed, t[0].state);
    try testing.expectEqualStrings("Error: second attempt", t[0].message.?);
    try testing.expectEqualStrings("Components", t[1].module);
    try testing.expectEqualStrings("Components > shows", t[1].id);
    try testing.expectEqual(WtrState.passed, t[1].state);
    // A flake is a bug (AGENTS.md): it counts as a failure, and says so.
    try testing.expectEqual(WtrState.failed, t[2].state);
    try testing.expectEqualStrings("flaky: passed only on a retry, after: Timeout 30000ms exceeded.", t[2].message.?);
    try testing.expectEqual(WtrState.skipped, t[3].state);
    // Refused: an unknown status; a report with no test.
    try testing.expectError(error.BadReport, parsePlaywrightJson(a, try std.mem.replaceOwned(u8, a, playwright_json, "\"status\":\"expected\"", "\"status\":\"odd\"")));
    try testing.expectError(error.BadReport, parsePlaywrightJson(a, "{\"suites\":[],\"errors\":[]}"));
}
