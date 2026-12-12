//! perf_bench load: concurrent page loads over the Chrome DevTools Protocol
//! (GH #208; lane conc1, tmp/plans/conc1-design.md section 1).
//!
//!   perf_bench load --engine=crane|chrome --bin=<path> --out=<dir>
//!                   [--ctx] [--concurrency=5] [--pages=40] [--timeout-ms=20000]
//!                   [--urls=<file>] [--net] [--port=9410] [--no-warmup]
//!                   [--renderer-process-limit=<n>]
//!
//! The external stress harness that found #208 (an automation client's: one
//! CDP daemon, a list of 12 sites, time to Page.loadEventFired), as a tool:
//! the browser started with its CDP port, one WebSocket to its browser
//! target, `concurrency` pages loading at once until `pages` have loaded -
//! each in the default browser context, or with --ctx in a context of its
//! own (Target.createBrowserContext, disposed 500 ms after its page closes,
//! as the harness did). A page is made, attached (flat session), told
//! Page.enable and navigated; then its readyState is read every 500 ms
//! until it is "complete" on a URL that is not about:blank (a tab whose
//! navigation has not committed yet answers "complete" from its initial
//! about:blank: the harness counted those as loads) or its timeout passes.
//! A page loaded when Page.loadEventFired came or that readyState was read.
//! --net enables the Network domain on each page and lists, for a page that
//! never loaded, the requests still open at its timeout.
//! --renderer-process-limit=<n> starts the browser with Chrome's switch of
//! that name: how many renderers a browser context's tabs may run on (Crane's
//! default, as Chrome's, is a figure for the machine: RendererPool.defaultCap,
//! GH #208 lane conc1 B6b).
//!
//! Out: <out>/results.jsonl (one row per page), <out>/summary.json, and one
//! summary line; the browser's output in <out>/browser.log; the process
//! tree's CPU, footprint and resident size each second in <out>/proc.jsonl
//! (proc.zig), and their peaks in the summary.
//! The figures are the harness's: the median is the sorted values' element
//! at index n/2, the p95 the one at n*0.95.

const std = @import("std");
const Allocator = std.mem.Allocator;
const Io = std.Io;
const cdp = @import("cdp.zig");
const proc = @import("proc.zig");

pub const Engine = enum { crane, chrome };

/// The harness's list: sites that load in under 10 s on a fresh daemon.
pub const default_urls = [_][]const u8{
    "https://bandcamp.com/",
    "https://old.reddit.com/r/gardening/",
    "https://www.goodreads.com/",
    "https://pixabay.com/",
    "https://caniuse.com/",
    "https://codepen.io/",
    "https://www.netlify.com/",
    "https://ghost.org/",
    "https://sentry.io/",
    "https://redis.io/",
    "https://store.steampowered.com/",
    "https://www.pexels.com/",
};

pub const Options = struct {
    engine: Engine = .crane,
    bin: []const u8 = "",
    /// --ctx: each page in a browser context of its own.
    contexts: bool = false,
    concurrency: u32 = 5,
    pages: u32 = 40,
    /// How long a page may take to load.
    timeout_ms: u32 = 20_000,
    /// How often a loading page's readyState is read.
    poll_ms: u32 = 500,
    /// How long a command may go unanswered.
    command_timeout_ms: u32 = 20_000,
    /// A page's context is disposed this long after the page closes.
    dispose_delay_ms: u32 = 500,
    net: bool = false,
    urls: []const []const u8 = &default_urls,
    /// Loaded alone before the timed pages, and not counted; null: none.
    warmup_url: ?[]const u8 = "https://example.com/",
    out: []const u8 = "",
    port: u16 = 9410,
    /// --renderer-process-limit: passed to the browser; null: none.
    renderer_limit: ?u32 = null,
};

/// What a page's steps took, ms; null for a step not taken.
pub const Steps = struct {
    create_context: ?i64 = null,
    create_target: ?i64 = null,
    attach: ?i64 = null,
    page_enable: ?i64 = null,
    navigate: ?i64 = null,
};

pub const OpenRequest = struct {
    url: []const u8,
    /// When it was sent, ms after the page started.
    at_ms: i64,
    type: []const u8,
};

/// One page's result: the harness's row.
pub const Row = struct {
    n: u32,
    url: []const u8,
    ok: bool = false,
    /// From the page's start to its end.
    ms: i64 = 0,
    load_ms: ?i64 = null,
    complete_ms: ?i64 = null,
    steps: Steps = .{},
    title: []const u8 = "",
    /// Readiness reads that were answered with an error or not at all.
    eval_fails: u32 = 0,
    /// The last readyState read and its URL, for a page that never loaded.
    last_state: []const u8 = "",
    /// --net: requests the page sent, and those still open at its end.
    requests: u32 = 0,
    open: []const OpenRequest = &.{},
    /// Readiness reads that ran outside the page's top frame (a
    /// Runtime.evaluate with no contextId runs in the main world).
    not_top: u32 = 0,
    err: ?[]const u8 = null,
};

/// Where the driver's commands go.
pub const Transport = struct {
    context: *anyopaque,
    send: *const fn (context: *anyopaque, text: []const u8) anyerror!void,
};

/// What a page is waiting for.
const Phase = enum { create_context, create_target, attach, enable_network, enable_page, navigate, polling };

/// The readiness read: what the harness read, and whether it ran in the
/// page's top frame.
const readiness_expression = "[document.readyState, document.title, location.href, window === window.top]";

/// One page's load.
const Page = struct {
    started: i64,
    phase: Phase,
    /// The command it waits for, and since when (a step's time).
    pending: ?u32 = null,
    pending_since: i64 = 0,
    context_id: ?[]const u8 = null,
    target_id: ?[]const u8 = null,
    session_id: ?[]const u8 = null,
    next_poll: i64 = 0,
    row: Row,
    /// --net: the requests sent and not yet finished, by requestId.
    open: std.StringArrayHashMapUnmanaged(OpenRequest) = .empty,
};

/// A command no page waits for: a closed page's target, its context.
const Detached = struct {
    kind: enum { close, dispose },
    sent: i64,
};

/// The load's state, driven by the messages the browser sends (`handle`)
/// and the clock (`tick`); every time is ms on the caller's clock.
pub const Driver = struct {
    /// What outlives a message: ids, URLs, rows. An arena: the tool's run.
    arena: Allocator,
    /// One message's parse, reset after each (`handle`).
    scratch: std.heap.ArenaAllocator,
    options: *const Options,
    transport: Transport,
    rows: std.ArrayList(Row) = .empty,
    /// Target.disposeBrowserContext and Target.closeTarget answers, ms.
    dispose_ms: std.ArrayList(i64) = .empty,
    close_ms: std.ArrayList(i64) = .empty,
    /// When the first timed page started (after the warm-up), and when the
    /// last one ended.
    timed_start: ?i64 = null,
    timed_end: i64 = 0,
    active: std.ArrayList(*Page) = .empty,
    next_id: u32 = 1,
    /// Timed pages started.
    started: u32 = 0,
    warming: bool = false,
    /// Contexts to dispose, and when.
    disposals: std.ArrayList(struct { at: i64, context_id: []const u8 }) = .empty,
    detached: std.AutoHashMapUnmanaged(u32, Detached) = .empty,

    pub fn init(arena: Allocator, options: *const Options, transport: Transport) Driver {
        return .{ .arena = arena, .scratch = .init(arena), .options = options, .transport = transport };
    }

    /// The first pages: the warm-up page alone, or the first `concurrency`.
    pub fn start(self: *Driver, now: i64) !void {
        if (self.options.warmup_url) |url| {
            self.warming = true;
            try self.startPage(0, url, now);
        } else try self.fill(now);
    }

    /// One message from the browser: a command's answer or an event.
    pub fn handle(self: *Driver, text: []const u8, now: i64) !void {
        defer _ = self.scratch.reset(.retain_capacity);
        const v = std.json.parseFromSliceLeaky(std.json.Value, self.scratch.allocator(), text, .{}) catch return;
        if (v != .object) return;
        if (v.object.get("id")) |id| {
            if (id != .integer or id.integer < 0 or id.integer > std.math.maxInt(u32)) return;
            return self.onAnswer(@intCast(id.integer), v.object, now);
        }
        const method = stringOf(v.object.get("method")) orelse return;
        const session = stringOf(v.object.get("sessionId")) orelse return;
        const page = self.pageOfSession(session) orelse return;
        return self.onEvent(page, method, v.object.get("params") orelse .null, now);
    }

    /// What the clock moves: disposals, readiness reads, timeouts.
    pub fn tick(self: *Driver, now: i64) !void {
        var i: usize = 0;
        while (i < self.disposals.items.len) {
            const later = self.disposals.items[i];
            if (now < later.at) {
                i += 1;
                continue;
            }
            _ = self.disposals.swapRemove(i);
            const params = try std.fmt.allocPrint(self.arena, "{{\"browserContextId\":{f}}}", .{std.json.fmt(later.context_id, .{})});
            const id = try self.command("Target.disposeBrowserContext", params, null);
            try self.detached.put(self.arena, id, .{ .kind = .dispose, .sent = now });
        }
        var j: usize = 0;
        while (j < self.active.items.len) {
            const page = self.active.items[j];
            if (try self.checkPage(page, now)) continue; // ended: out of the list
            j += 1;
        }
    }

    /// Every page has loaded or failed, and every disposal has been sent.
    pub fn done(self: *const Driver) bool {
        return !self.warming and self.started >= self.options.pages and self.active.items.len == 0 and self.disposals.items.len == 0;
    }

    /// Commands sent and not yet answered: pages' and closed pages'.
    pub fn outstanding(self: *const Driver) usize {
        var n: usize = self.detached.count();
        for (self.active.items) |p| {
            if (p.pending != null) n += 1;
        }
        return n;
    }

    fn fill(self: *Driver, now: i64) !void {
        if (self.timed_start == null) self.timed_start = now;
        while (self.active.items.len < self.options.concurrency and self.started < self.options.pages) {
            const url = self.options.urls[self.started % self.options.urls.len];
            self.started += 1;
            try self.startPage(self.started, url, now);
        }
    }

    fn startPage(self: *Driver, n: u32, url: []const u8, now: i64) !void {
        const page = try self.arena.create(Page);
        page.* = .{ .started = now, .phase = if (self.options.contexts) .create_context else .create_target, .row = .{ .n = n, .url = url } };
        try self.active.append(self.arena, page);
        try self.issue(page, now);
    }

    /// Send the command of `page`'s phase.
    fn issue(self: *Driver, page: *Page, now: i64) !void {
        const a = self.arena;
        const id = switch (page.phase) {
            .create_context => try self.command("Target.createBrowserContext", "{}", null),
            .create_target => try self.command("Target.createTarget", if (page.context_id) |c|
                try std.fmt.allocPrint(a, "{{\"url\":\"about:blank\",\"browserContextId\":{f}}}", .{std.json.fmt(c, .{})})
            else
                "{\"url\":\"about:blank\"}", null),
            .attach => try self.command("Target.attachToTarget", try std.fmt.allocPrint(a, "{{\"targetId\":{f},\"flatten\":true}}", .{std.json.fmt(page.target_id.?, .{})}), null),
            .enable_network => try self.command("Network.enable", "{}", page.session_id),
            .enable_page => try self.command("Page.enable", "{}", page.session_id),
            .navigate => try self.command("Page.navigate", try std.fmt.allocPrint(a, "{{\"url\":{f}}}", .{std.json.fmt(page.row.url, .{})}), page.session_id),
            .polling => try self.command("Runtime.evaluate", "{\"expression\":\"" ++ readiness_expression ++ "\",\"returnByValue\":true}", page.session_id),
        };
        page.pending = id;
        page.pending_since = now;
    }

    fn command(self: *Driver, method: []const u8, params: []const u8, session: ?[]const u8) !u32 {
        const id = self.next_id;
        self.next_id += 1;
        const a = self.scratch.allocator();
        const text = if (session) |s|
            try std.fmt.allocPrint(a, "{{\"id\":{d},\"method\":\"{s}\",\"params\":{s},\"sessionId\":{f}}}", .{ id, method, params, std.json.fmt(s, .{}) })
        else
            try std.fmt.allocPrint(a, "{{\"id\":{d},\"method\":\"{s}\",\"params\":{s}}}", .{ id, method, params });
        try self.transport.send(self.transport.context, text);
        return id;
    }

    fn onAnswer(self: *Driver, id: u32, answer: std.json.ObjectMap, now: i64) !void {
        if (self.detached.fetchRemove(id)) |kv| {
            const list = switch (kv.value.kind) {
                .close => &self.close_ms,
                .dispose => &self.dispose_ms,
            };
            try list.append(self.arena, now - kv.value.sent);
            return;
        }
        const page = for (self.active.items) |p| {
            if (p.pending == id) break p;
        } else return; // a read answered after its page ended
        const took = now - page.pending_since;
        page.pending = null;
        if (answer.get("error")) |err| {
            if (page.phase == .polling) {
                page.row.eval_fails += 1;
                page.next_poll = now + self.options.poll_ms;
                return;
            }
            const message = if (err == .object) stringOf(err.object.get("message")) orelse "error" else "error";
            page.row.err = try std.fmt.allocPrint(self.arena, "{t}: {s}", .{ page.phase, message });
            return self.finish(page, now);
        }
        const result: std.json.ObjectMap = if (answer.get("result")) |r| (if (r == .object) r.object else .empty) else .empty;
        switch (page.phase) {
            .create_context => {
                page.row.steps.create_context = took;
                page.context_id = try self.arena.dupe(u8, stringOf(result.get("browserContextId")) orelse return self.fail(page, "no browserContextId", now));
                page.phase = .create_target;
            },
            .create_target => {
                page.row.steps.create_target = took;
                page.target_id = try self.arena.dupe(u8, stringOf(result.get("targetId")) orelse return self.fail(page, "no targetId", now));
                page.phase = .attach;
            },
            .attach => {
                page.row.steps.attach = took;
                page.session_id = try self.arena.dupe(u8, stringOf(result.get("sessionId")) orelse return self.fail(page, "no sessionId", now));
                page.phase = if (self.options.net) .enable_network else .enable_page;
            },
            .enable_network => page.phase = .enable_page,
            .enable_page => {
                page.row.steps.page_enable = took;
                page.phase = .navigate;
            },
            .navigate => {
                page.row.steps.navigate = took;
                page.phase = .polling;
                page.next_poll = now + self.options.poll_ms;
                return;
            },
            .polling => return self.onReadiness(page, result, now),
        }
        try self.issue(page, now);
    }

    /// A readiness read's answer: [readyState, title, href, isTop].
    fn onReadiness(self: *Driver, page: *Page, result: std.json.ObjectMap, now: i64) !void {
        page.next_poll = now + self.options.poll_ms;
        const remote = result.get("result") orelse return;
        if (remote != .object) return;
        const value = remote.object.get("value") orelse return;
        if (value != .array or value.array.items.len < 4) return;
        const items = value.array.items;
        const state = stringOf(items[0]) orelse return;
        const href = stringOf(items[2]) orelse "";
        page.row.last_state = try std.fmt.allocPrint(self.arena, "{s} {s}", .{ state, href[0..@min(href.len, 60)] });
        if (items[3] == .bool and !items[3].bool) page.row.not_top += 1;
        // A "complete" about:blank is the tab before its navigation commits.
        if (std.mem.eql(u8, state, "complete") and !std.mem.eql(u8, href, "about:blank")) {
            page.row.complete_ms = now - page.started;
            const title = stringOf(items[1]) orelse "";
            page.row.title = try self.arena.dupe(u8, title[0..@min(title.len, 60)]);
            return self.finish(page, now);
        }
    }

    fn onEvent(self: *Driver, page: *Page, method: []const u8, params: std.json.Value, now: i64) !void {
        if (std.mem.eql(u8, method, "Page.loadEventFired")) {
            if (page.row.load_ms == null) page.row.load_ms = now - page.started;
            return;
        }
        if (!self.options.net or params != .object) return;
        const request_id = stringOf(params.object.get("requestId")) orelse return;
        if (std.mem.eql(u8, method, "Network.requestWillBeSent")) {
            page.row.requests += 1;
            const request = params.object.get("request") orelse return;
            const url = if (request == .object) stringOf(request.object.get("url")) orelse "" else "";
            const entry = try page.open.getOrPut(self.arena, request_id);
            if (!entry.found_existing) entry.key_ptr.* = try self.arena.dupe(u8, request_id);
            entry.value_ptr.* = .{
                .url = try self.arena.dupe(u8, url[0..@min(url.len, 120)]),
                .at_ms = now - page.started,
                .type = try self.arena.dupe(u8, stringOf(params.object.get("type")) orelse ""),
            };
        } else if (std.mem.eql(u8, method, "Network.loadingFinished") or std.mem.eql(u8, method, "Network.loadingFailed")) {
            _ = page.open.swapRemove(request_id);
        }
    }

    /// Whether `page` ended now: its timeout, a command unanswered too long.
    fn checkPage(self: *Driver, page: *Page, now: i64) !bool {
        const o = self.options;
        const elapsed = now - page.started;
        if (page.phase == .polling) {
            if (elapsed >= o.timeout_ms) {
                try self.finish(page, now);
                return true;
            }
            if (page.pending != null) {
                if (now - page.pending_since >= o.command_timeout_ms) {
                    page.pending = null;
                    page.row.eval_fails += 1;
                    page.next_poll = now + o.poll_ms;
                }
                return false;
            }
            if (now >= page.next_poll) try self.issue(page, now);
            return false;
        }
        // The harness's hard deadline, for a page whose steps never got it
        // to its readiness reads.
        if (elapsed >= @as(i64, o.timeout_ms) + 4_000) {
            try self.fail(page, "hard-deadline", now);
            return true;
        }
        if (page.pending != null and now - page.pending_since >= o.command_timeout_ms) {
            try self.fail(page, try std.fmt.allocPrint(self.arena, "{t}: CDP command timed out", .{page.phase}), now);
            return true;
        }
        return false;
    }

    fn fail(self: *Driver, page: *Page, why: []const u8, now: i64) !void {
        page.row.err = why;
        return self.finish(page, now);
    }

    /// `page` ended: its row, its target closed and its context disposed
    /// later (both answered to no page), the next page started.
    fn finish(self: *Driver, page: *Page, now: i64) !void {
        page.row.ms = now - page.started;
        page.row.ok = page.row.load_ms != null or page.row.complete_ms != null;
        if (!page.row.ok and self.options.net) {
            const open = try self.arena.dupe(OpenRequest, page.open.values());
            std.mem.sort(OpenRequest, open, {}, struct {
                fn lessThan(_: void, x: OpenRequest, y: OpenRequest) bool {
                    return x.at_ms < y.at_ms;
                }
            }.lessThan);
            page.row.open = open[0..@min(open.len, 8)];
        }
        if (page.target_id) |target| {
            const params = try std.fmt.allocPrint(self.arena, "{{\"targetId\":{f}}}", .{std.json.fmt(target, .{})});
            const id = try self.command("Target.closeTarget", params, null);
            try self.detached.put(self.arena, id, .{ .kind = .close, .sent = now });
        }
        if (page.context_id) |context| try self.disposals.append(self.arena, .{ .at = now + self.options.dispose_delay_ms, .context_id = context });
        for (self.active.items, 0..) |p, i| if (p == page) {
            _ = self.active.orderedRemove(i);
            break;
        };
        if (page.row.n == 0) {
            self.warming = false;
        } else {
            try self.rows.append(self.arena, page.row);
            self.timed_end = now;
        }
        if (!self.warming) try self.fill(now);
    }

    fn pageOfSession(self: *const Driver, session: []const u8) ?*Page {
        for (self.active.items) |p| if (p.session_id) |s| if (std.mem.eql(u8, s, session)) return p;
        return null;
    }
};

fn stringOf(v: ?std.json.Value) ?[]const u8 {
    const value = v orelse return null;
    return if (value == .string) value.string else null;
}

/// The load's figures over its rows (the harness's definitions).
pub const Summary = struct {
    pages: u32 = 0,
    ok: u32 = 0,
    failed: u32 = 0,
    load_median_ms: ?i64 = null,
    load_p95_ms: ?i64 = null,
    load_max_ms: ?i64 = null,
    sites: []const Site = &.{},

    pub const Site = struct {
        host: []const u8,
        ok: u32 = 0,
        failed: u32 = 0,
        median_ms: ?i64 = null,
    };
};

/// A page's load figure: when its load event came, else when its
/// readyState was read "complete".
fn loadFigure(row: Row) i64 {
    return row.load_ms orelse row.complete_ms orelse row.ms;
}

/// The harness's median: the sorted values' element at index n/2. Sorts.
fn harnessMedian(values: []i64) ?i64 {
    if (values.len == 0) return null;
    std.mem.sort(i64, values, {}, std.sort.asc(i64));
    return values[values.len / 2];
}

pub fn summarize(arena: Allocator, rows: []const Row) !Summary {
    var s: Summary = .{ .pages = @intCast(rows.len) };
    var loads: std.ArrayList(i64) = .empty;
    var sites: std.ArrayList(Summary.Site) = .empty;
    var site_loads: std.ArrayList(std.ArrayList(i64)) = .empty;
    for (rows) |row| {
        const host = hostOf(row.url);
        const k = for (sites.items, 0..) |site, i| {
            if (std.mem.eql(u8, site.host, host)) break i;
        } else blk: {
            try sites.append(arena, .{ .host = host });
            try site_loads.append(arena, .empty);
            break :blk sites.items.len - 1;
        };
        if (row.ok) {
            s.ok += 1;
            sites.items[k].ok += 1;
            try loads.append(arena, loadFigure(row));
            try site_loads.items[k].append(arena, loadFigure(row));
        } else {
            s.failed += 1;
            sites.items[k].failed += 1;
        }
    }
    s.load_median_ms = harnessMedian(loads.items);
    if (loads.items.len > 0) {
        const n = loads.items.len;
        s.load_p95_ms = loads.items[@min(n - 1, n * 95 / 100)];
        s.load_max_ms = loads.items[n - 1];
    }
    for (sites.items, site_loads.items) |*site, *list| site.median_ms = harnessMedian(list.items);
    s.sites = sites.items;
    return s;
}

/// The host of `url` ("https://a.test:8/x" -> "a.test:8").
fn hostOf(url: []const u8) []const u8 {
    const start = if (std.mem.indexOf(u8, url, "://")) |i| i + 3 else 0;
    const rest = url[start..];
    const end = std.mem.indexOfAny(u8, rest, "/?#") orelse rest.len;
    return rest[0..end];
}

/// The browser's command line: its CDP port, no first-run UI, and (Chrome)
/// a profile of its own at `profile_dir`.
pub fn launchArgv(arena: Allocator, engine: Engine, bin: []const u8, port: u16, profile_dir: []const u8, renderer_limit: ?u32) ![]const []const u8 {
    const port_flag = try std.fmt.allocPrint(arena, "--remote-debugging-port={d}", .{port});
    // Chrome's switch, which either engine takes.
    const limit_flag: []const []const u8 = if (renderer_limit) |n| &.{try std.fmt.allocPrint(arena, "--renderer-process-limit={d}", .{n})} else &.{};
    return switch (engine) {
        .crane => try std.mem.concat(arena, []const u8, &.{ &.{ bin, "--accept-insecure-certs", port_flag, "--mcp-port=off" }, limit_flag }),
        .chrome => try std.mem.concat(arena, []const u8, &.{ &.{
            bin,
            "--headless=new",
            port_flag,
            try std.fmt.allocPrint(arena, "--user-data-dir={s}", .{profile_dir}),
            "--no-first-run",
            "--no-default-browser-check",
            "--ignore-certificate-errors",
        }, limit_flag, &.{"about:blank"} }),
    };
}

/// The URLs of `path`, one per line; blank lines and `#` comments skipped.
pub fn readUrls(arena: Allocator, io: Io, path: []const u8) ![]const []const u8 {
    const text = try Io.Dir.cwd().readFileAlloc(io, path, arena, .limited(1 << 20));
    var urls: std.ArrayList([]const u8) = .empty;
    var lines = std.mem.splitScalar(u8, text, '\n');
    while (lines.next()) |line| {
        const url = std.mem.trim(u8, line, " \t\r");
        if (url.len == 0 or url[0] == '#') continue;
        try urls.append(arena, url);
    }
    return urls.items;
}

// ============================================================================
// The run: the browser, its WebSocket, the clock.
// ============================================================================

/// Messages the reader thread took off the WebSocket, for the driver.
const Inbox = struct {
    mutex: Io.Mutex = .init,
    cond: Io.Condition = .init,
    items: std.ArrayList([]u8) = .empty,
    /// The connection ended (its error).
    closed: ?anyerror = null,
    gpa: Allocator,
    io: Io,
    ws: *cdp.WebSocket,

    fn readerMain(self: *Inbox) void {
        while (true) {
            const text = self.ws.readText(self.gpa) catch |err| {
                self.mutex.lockUncancelable(self.io);
                defer self.mutex.unlock(self.io);
                self.closed = err;
                self.cond.signal(self.io);
                return;
            };
            self.mutex.lockUncancelable(self.io);
            defer self.mutex.unlock(self.io);
            self.items.append(self.gpa, text) catch self.gpa.free(text);
            self.cond.signal(self.io);
        }
    }

    const Batch = struct {
        /// Each text and the slice are the caller's to free (gpa).
        texts: [][]u8,
        /// The connection's end, once it ended.
        closed: ?anyerror,
    };

    /// What arrived, waiting at most `ms` for something.
    fn take(self: *Inbox, ms: i64) !Batch {
        self.mutex.lockUncancelable(self.io);
        defer self.mutex.unlock(self.io);
        if (self.items.items.len == 0 and self.closed == null) {
            self.cond.waitTimeout(self.io, &self.mutex, .{ .duration = .{ .raw = .fromMilliseconds(@max(ms, 1)), .clock = .awake } }) catch {};
        }
        return .{ .texts = try self.items.toOwnedSlice(self.gpa), .closed = self.closed };
    }
};

/// The browser's process tree in one second: its CPU, the memory it holds
/// (footprint) and its resident size, summed over its processes.
pub const ProcSample = struct { t_ms: i64, cpu_percent: f64, footprint_mb: f64, resident_mb: f64, processes: usize };

/// The process tree's figures over a run's timed samples.
pub const ProcessFigures = struct {
    cpu_percent_median: ?f64,
    cpu_percent_max: ?f64,
    footprint_peak_mb: f64,
    resident_peak_mb: f64,
};

/// The figures of the samples from `timed_start` on (the warm-up's are not
/// counted; null: every sample): the CPU's median (the harness's: the
/// sorted values' element at index n/2) and maximum, and the footprint's
/// and the resident size's peaks.
pub fn processFigures(arena: Allocator, samples: []const ProcSample, timed_start: ?i64) !ProcessFigures {
    var cpu: std.ArrayList(f64) = .empty;
    var footprint_peak: f64 = 0;
    var resident_peak: f64 = 0;
    for (samples) |s| {
        if (timed_start) |ts| if (s.t_ms < ts) continue;
        try cpu.append(arena, s.cpu_percent);
        footprint_peak = @max(footprint_peak, s.footprint_mb);
        resident_peak = @max(resident_peak, s.resident_mb);
    }
    std.mem.sort(f64, cpu.items, {}, std.sort.asc(f64));
    return .{
        .cpu_percent_median = if (cpu.items.len > 0) cpu.items[cpu.items.len / 2] else null,
        .cpu_percent_max = if (cpu.items.len > 0) cpu.items[cpu.items.len - 1] else null,
        .footprint_peak_mb = footprint_peak,
        .resident_peak_mb = resident_peak,
    };
}

/// The browser's process tree each second: CPU, footprint and resident size.
const Sampler = struct {
    io: Io,
    pid: i32,
    t0: Io.Timestamp,
    stop: std.atomic.Value(bool) = .init(false),
    mutex: Io.Mutex = .init,
    samples: std.ArrayList(ProcSample) = .empty,
    gpa: Allocator,
    first: proc.Reading = .{},
    last: proc.Reading = .{},

    fn main(self: *Sampler) void {
        var before = proc.Reading.take(.{ .root = self.pid });
        var before_ms = msSince(self.io, self.t0);
        self.first = before;
        while (!self.stop.load(.acquire)) {
            Io.sleep(self.io, .fromMilliseconds(1000), .awake) catch {};
            const now = proc.Reading.take(.{ .root = self.pid });
            const now_ms = msSince(self.io, self.t0);
            const delta = now.since(&before);
            const wall_ns: f64 = @floatFromInt(@max(1, now_ms - before_ms) * std.time.ns_per_ms);
            const sample: ProcSample = .{
                .t_ms = now_ms,
                .cpu_percent = @as(f64, @floatFromInt(delta.cpu_ns)) / wall_ns * 100.0,
                .footprint_mb = @as(f64, @floatFromInt(now.footprint())) / (1024.0 * 1024.0),
                .resident_mb = @as(f64, @floatFromInt(now.resident())) / (1024.0 * 1024.0),
                .processes = now.count,
            };
            self.mutex.lockUncancelable(self.io);
            self.samples.append(self.gpa, sample) catch {};
            self.last = now;
            self.mutex.unlock(self.io);
            before = now;
            before_ms = now_ms;
        }
    }
};

fn msSince(io: Io, t0: Io.Timestamp) i64 {
    return t0.untilNow(io, .awake).toMilliseconds();
}

const WsTransport = struct {
    fn send(context: *anyopaque, text: []const u8) anyerror!void {
        const ws: *cdp.WebSocket = @ptrCast(@alignCast(context));
        try ws.sendText(text);
    }
};

/// The browser process: ended by SIGTERM to its process group, then SIGKILL.
const Browser = struct {
    child: std.process.Child,
    pid: i32,
    io: Io,
    exited: std.atomic.Value(bool) = .init(false),

    fn wait(self: *Browser) void {
        _ = self.child.wait(self.io) catch {};
        self.exited.store(true, .release);
    }

    fn end(self: *Browser) void {
        // The tree before the signal: a helper the root started outlives it,
        // reparented, and is found only by its pid afterwards.
        var tree: [proc.max_processes]i32 = undefined;
        const n = proc.members(.{ .root = self.pid }, &tree);
        const waiter = std.Thread.spawn(.{}, wait, .{self}) catch null;
        for ([_]std.posix.SIG{ .TERM, .KILL }) |sig| {
            if (self.exited.load(.acquire)) break;
            std.posix.kill(-self.pid, sig) catch {};
            std.posix.kill(self.pid, sig) catch {};
            var waited: u32 = 0;
            while (!self.exited.load(.acquire) and waited < 5_000) : (waited += 20) Io.sleep(self.io, .fromMilliseconds(20), .awake) catch {};
        }
        if (waiter) |t| t.join();
        // Every helper gone too: given 5 s after the root's end, then killed.
        var waited: u32 = 0;
        while (anyAlive(tree[0..n], self.pid) and waited < 5_000) : (waited += 20) Io.sleep(self.io, .fromMilliseconds(20), .awake) catch {};
        for (tree[0..n]) |p| if (p != self.pid and proc.usageOf(p) != null) std.posix.kill(p, .KILL) catch {};
        waited = 0;
        while (anyAlive(tree[0..n], self.pid) and waited < 2_000) : (waited += 20) Io.sleep(self.io, .fromMilliseconds(20), .awake) catch {};
    }

    fn anyAlive(pids: []const i32, root: i32) bool {
        for (pids) |p| if (p != root and proc.usageOf(p) != null) return true;
        return false;
    }
};

/// The load: start the browser, drive it, write the results. Its exit code:
/// 0, or 1 when the connection to the browser ended before the load did.
pub fn run(gpa: Allocator, arena: Allocator, io: Io, options: *const Options) !u8 {
    const cwd = Io.Dir.cwd();
    try cwd.createDirPath(io, options.out);
    var out = try cwd.openDir(io, options.out, .{});
    defer out.close(io);
    const out_abs = try out.realPathFileAlloc(io, ".", arena);
    const profile = try std.fmt.allocPrint(arena, "{s}/chrome-profile", .{out_abs});
    out.deleteTree(io, "chrome-profile") catch {};
    defer if (options.engine == .chrome) out.deleteTree(io, "chrome-profile") catch {};
    const argv = try launchArgv(arena, options.engine, options.bin, options.port, profile, options.renderer_limit);
    var log_file = try out.createFile(io, "browser.log", .{});
    defer log_file.close(io);
    var browser: Browser = .{
        .child = try std.process.spawn(io, .{ .argv = argv, .stdin = .ignore, .stdout = .{ .file = log_file }, .stderr = .{ .file = log_file }, .pgid = 0 }),
        .pid = undefined,
        .io = io,
    };
    browser.pid = browser.child.id.?;
    defer browser.end();

    // The browser target's endpoint, as a CDP client finds it.
    const path = for (0..240) |_| {
        if (cdp.browserPath(arena, io, options.port)) |p| break p else |_| Io.sleep(io, .fromMilliseconds(250), .awake) catch {};
    } else {
        std.debug.print("perf_bench load: no CDP endpoint on port {d} after 60 s (see {s}/browser.log)\n", .{ options.port, options.out });
        return 1;
    };
    var ws: cdp.WebSocket = undefined;
    try ws.connect(io, options.port, path);
    var inbox: Inbox = .{ .gpa = gpa, .io = io, .ws = &ws };
    defer {
        for (inbox.items.items) |text| gpa.free(text);
        inbox.items.deinit(gpa);
    }
    const reader = std.Thread.spawn(.{}, Inbox.readerMain, .{&inbox}) catch |err| {
        ws.close();
        return err;
    };
    // The reader stops when the connection is shut down; then it closes.
    var reader_running = true;
    defer if (reader_running) {
        ws.stream.shutdown(io, .both) catch {};
        reader.join();
        ws.close();
    };
    const t0 = Io.Timestamp.now(io, .awake);
    // Its samples are appended on its own thread: the thread-safe allocator.
    var sampler: Sampler = .{ .io = io, .pid = browser.pid, .t0 = t0, .gpa = gpa };
    defer sampler.samples.deinit(gpa);
    const sampler_thread = try std.Thread.spawn(.{}, Sampler.main, .{&sampler});
    var sampler_running = true;
    defer if (sampler_running) {
        sampler.stop.store(true, .release);
        sampler_thread.join();
    };

    var driver = Driver.init(arena, options, .{ .context = &ws, .send = WsTransport.send });
    try driver.start(msSince(io, t0));
    var lost: ?anyerror = null;
    // The load, then up to 2 s for the last closes' and disposals' answers.
    var grace_until: ?i64 = null;
    while (true) {
        const batch = try inbox.take(20);
        defer {
            for (batch.texts) |text| gpa.free(text);
            gpa.free(batch.texts);
        }
        for (batch.texts) |text| try driver.handle(text, msSince(io, t0));
        const now = msSince(io, t0);
        if (batch.closed) |err| {
            lost = err;
            break;
        }
        try driver.tick(now);
        if (driver.done()) {
            if (grace_until == null) grace_until = now + 2_000;
            if (driver.outstanding() == 0 or now >= grace_until.?) break;
        }
    }
    sampler.stop.store(true, .release);
    sampler_thread.join();
    sampler_running = false;
    ws.stream.shutdown(io, .both) catch {};
    reader.join();
    ws.close();
    reader_running = false;

    // The results.
    const summary = try summarize(arena, driver.rows.items);
    var rows_text: Io.Writer.Allocating = .init(arena);
    for (driver.rows.items) |row| {
        try std.json.Stringify.value(row, .{}, &rows_text.writer);
        try rows_text.writer.writeByte('\n');
    }
    try out.writeFile(io, .{ .sub_path = "results.jsonl", .data = rows_text.written() });
    var proc_text: Io.Writer.Allocating = .init(arena);
    for (sampler.samples.items) |s| {
        try std.json.Stringify.value(s, .{}, &proc_text.writer);
        try proc_text.writer.writeByte('\n');
    }
    try out.writeFile(io, .{ .sub_path = "proc.jsonl", .data = proc_text.written() });

    const figures = try processFigures(arena, sampler.samples.items, driver.timed_start);
    const cpu_s: f64 = @as(f64, @floatFromInt(sampler.last.since(&sampler.first).cpu_ns)) / std.time.ns_per_s;
    const wall_s: f64 = @as(f64, @floatFromInt(driver.timed_end - (driver.timed_start orelse 0))) / 1000.0;
    const steps: Steps = .{
        .create_context = stepMedian(arena, driver.rows.items, "create_context"),
        .create_target = stepMedian(arena, driver.rows.items, "create_target"),
        .attach = stepMedian(arena, driver.rows.items, "attach"),
        .page_enable = stepMedian(arena, driver.rows.items, "page_enable"),
        .navigate = stepMedian(arena, driver.rows.items, "navigate"),
    };
    const dispose_max: ?i64 = if (driver.dispose_ms.items.len > 0) std.mem.max(i64, driver.dispose_ms.items) else null;
    const full = .{
        .engine = options.engine,
        .bin = options.bin,
        .contexts = options.contexts,
        .concurrency = options.concurrency,
        .timeout_ms = options.timeout_ms,
        .net = options.net,
        .wall_s = wall_s,
        .summary = summary,
        .step_median_ms = steps,
        .dispose_median_ms = harnessMedian(driver.dispose_ms.items),
        .dispose_max_ms = dispose_max,
        .process_cpu_s = cpu_s,
        .process_cpu_percent_median = figures.cpu_percent_median,
        .process_cpu_percent_max = figures.cpu_percent_max,
        .footprint_peak_mb = figures.footprint_peak_mb,
        .resident_peak_mb = figures.resident_peak_mb,
        .connection_lost = if (lost) |e| @errorName(e) else null,
    };
    const summary_text = try std.json.Stringify.valueAlloc(arena, full, .{ .whitespace = .indent_2 });
    try out.writeFile(io, .{ .sub_path = "summary.json", .data = summary_text });
    std.debug.print("perf_bench load: {t}, {s}, c={d}: {d} pages, {d} ok, {d} failed; load median {?d} ms, p95 {?d} ms, max {?d} ms; wall {d:.1} s; process CPU median {d:.0}% max {d:.0}%, footprint peak {d:.0} MB, resident peak {d:.0} MB; {s}/summary.json\n", .{
        options.engine,                      if (options.contexts) "a context per page" else "default context",
        options.concurrency,                 summary.pages,
        summary.ok,                          summary.failed,
        summary.load_median_ms,              summary.load_p95_ms,
        summary.load_max_ms,                 wall_s,
        figures.cpu_percent_median orelse 0, figures.cpu_percent_max orelse 0,
        figures.footprint_peak_mb,           figures.resident_peak_mb,
        options.out,
    });
    if (lost) |err| {
        std.debug.print("perf_bench load: the connection to the browser ended before the load did: {t}\n", .{err});
        return 1;
    }
    return 0;
}

fn stepMedian(arena: Allocator, rows: []const Row, comptime field: []const u8) ?i64 {
    var values: std.ArrayList(i64) = .empty;
    for (rows) |row| if (@field(row.steps, field)) |v| values.append(arena, v) catch return null;
    return harnessMedian(values.items);
}

// ============================================================================
// Tests: the driver against a scripted browser.
// ============================================================================

const testing = std.testing;

/// Records what the driver sends; answers nothing by itself.
const FakeBrowser = struct {
    arena: Allocator,
    sent: std.ArrayList([]const u8) = .empty,
    /// The ids of the commands answered so far.
    replied: std.AutoHashMapUnmanaged(u32, void) = .empty,

    fn transport(self: *FakeBrowser) Transport {
        return .{ .context = self, .send = send };
    }

    fn send(context: *anyopaque, text: []const u8) anyerror!void {
        const self: *FakeBrowser = @ptrCast(@alignCast(context));
        try self.sent.append(self.arena, try self.arena.dupe(u8, text));
    }

    const Sent = struct { id: u32, method: []const u8, params: std.json.Value, session: ?[]const u8 };

    fn at(self: *FakeBrowser, i: usize) !Sent {
        const v = try std.json.parseFromSliceLeaky(std.json.Value, self.arena, self.sent.items[i], .{});
        return .{
            .id = @intCast(v.object.get("id").?.integer),
            .method = v.object.get("method").?.string,
            .params = v.object.get("params") orelse .null,
            .session = if (v.object.get("sessionId")) |s| s.string else null,
        };
    }

    fn last(self: *FakeBrowser) !Sent {
        return self.at(self.sent.items.len - 1);
    }

    /// The sent commands' methods, in order, from index `from`.
    fn methods(self: *FakeBrowser, from: usize) ![]const []const u8 {
        var out: std.ArrayList([]const u8) = .empty;
        for (from..self.sent.items.len) |i| try out.append(self.arena, (try self.at(i)).method);
        return out.items;
    }

    /// The command with `method` sent last, or null.
    fn lastOf(self: *FakeBrowser, method: []const u8) !?Sent {
        var i = self.sent.items.len;
        while (i > 0) {
            i -= 1;
            const s = try self.at(i);
            if (std.mem.eql(u8, s.method, method)) return s;
        }
        return null;
    }

    fn reply(self: *FakeBrowser, d: *Driver, id: u32, result: []const u8, now: i64) !void {
        try self.replied.put(self.arena, id, {});
        try d.handle(try std.fmt.allocPrint(self.arena, "{{\"id\":{d},\"result\":{s}}}", .{ id, result }), now);
    }

    /// Answer the last command (it must be `method`) with `result`.
    fn answer(self: *FakeBrowser, d: *Driver, method: []const u8, result: []const u8, now: i64) !void {
        const s = try self.last();
        try testing.expectEqualStrings(method, s.method);
        try self.reply(d, s.id, result, now);
    }

    fn event(self: *FakeBrowser, d: *Driver, session: []const u8, method: []const u8, params: []const u8, now: i64) !void {
        try d.handle(try std.fmt.allocPrint(self.arena, "{{\"method\":\"{s}\",\"sessionId\":\"{s}\",\"params\":{s}}}", .{ method, session, params }), now);
    }

    /// Take a page from about:blank to its navigation's answer: targets T<k>,
    /// sessions S<k>.
    fn open(self: *FakeBrowser, d: *Driver, k: u32, now: i64) !void {
        try self.answer(d, "Target.createTarget", try std.fmt.allocPrint(self.arena, "{{\"targetId\":\"T{d}\"}}", .{k}), now);
        try self.answer(d, "Target.attachToTarget", try std.fmt.allocPrint(self.arena, "{{\"sessionId\":\"S{d}\"}}", .{k}), now);
        try self.answer(d, "Page.enable", "{}", now);
        try self.answer(d, "Page.navigate", "{\"frameId\":\"F\"}", now);
    }

    fn readiness(state: []const u8, title: []const u8, href: []const u8, top: bool) ![]const u8 {
        var buf: [512]u8 = undefined;
        const text = try std.fmt.bufPrint(&buf, "{{\"result\":{{\"type\":\"object\",\"value\":[\"{s}\",\"{s}\",\"{s}\",{}]}}}}", .{ state, title, href, top });
        return testing.allocator.dupe(u8, text);
    }
};

fn testOptions() Options {
    return .{ .warmup_url = null, .concurrency = 1, .pages = 1, .urls = &.{"https://a.test/"} };
}

test "a page in the default context: createTarget, a flat attach, Page.enable, navigate, then its readyState every poll" {
    var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var fake: FakeBrowser = .{ .arena = arena };
    const options = testOptions();
    var d = Driver.init(arena, &options, fake.transport());
    try d.start(0);
    const create = try fake.last();
    try testing.expectEqualStrings("Target.createTarget", create.method);
    try testing.expectEqualStrings("about:blank", create.params.object.get("url").?.string);
    try testing.expect(create.params.object.get("browserContextId") == null);
    try fake.answer(&d, "Target.createTarget", "{\"targetId\":\"T1\"}", 3);
    const attach = try fake.last();
    try testing.expectEqualStrings("Target.attachToTarget", attach.method);
    try testing.expectEqualStrings("T1", attach.params.object.get("targetId").?.string);
    try testing.expect(attach.params.object.get("flatten").?.bool);
    try fake.answer(&d, "Target.attachToTarget", "{\"sessionId\":\"S1\"}", 4);
    const enable = try fake.last();
    try testing.expectEqualStrings("Page.enable", enable.method);
    try testing.expectEqualStrings("S1", enable.session.?);
    try fake.answer(&d, "Page.enable", "{}", 5);
    const nav = try fake.last();
    try testing.expectEqualStrings("Page.navigate", nav.method);
    try testing.expectEqualStrings("https://a.test/", nav.params.object.get("url").?.string);
    try fake.answer(&d, "Page.navigate", "{\"frameId\":\"F\"}", 100);
    // No read before the poll interval has passed.
    const before = fake.sent.items.len;
    try d.tick(599);
    try testing.expectEqual(before, fake.sent.items.len);
    try d.tick(600);
    const read = try fake.last();
    try testing.expectEqualStrings("Runtime.evaluate", read.method);
    try testing.expectEqualStrings("S1", read.session.?);
    try testing.expect(read.params.object.get("contextId") == null);
    try testing.expect(read.params.object.get("returnByValue").?.bool);
    try testing.expectEqual(@as(usize, 5), fake.sent.items.len);
    try testing.expectEqual(@as(usize, 0), d.rows.items.len);
}

test "readyState complete on about:blank is the tab before its navigation commits, not a load" {
    var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var fake: FakeBrowser = .{ .arena = arena };
    const options = testOptions();
    var d = Driver.init(arena, &options, fake.transport());
    try d.start(0);
    try fake.open(&d, 1, 10);
    try d.tick(510);
    const blank = try FakeBrowser.readiness("complete", "", "about:blank", true);
    defer testing.allocator.free(blank);
    try fake.answer(&d, "Runtime.evaluate", blank, 520);
    try testing.expectEqual(@as(usize, 0), d.rows.items.len);
    try d.tick(1020);
    const page = try FakeBrowser.readiness("complete", "A page", "https://a.test/", true);
    defer testing.allocator.free(page);
    try fake.answer(&d, "Runtime.evaluate", page, 1030);
    try testing.expectEqual(@as(usize, 1), d.rows.items.len);
    const row = d.rows.items[0];
    try testing.expect(row.ok);
    try testing.expectEqual(@as(?i64, 1030), row.complete_ms);
    try testing.expectEqual(@as(?i64, null), row.load_ms);
    try testing.expectEqualStrings("A page", row.title);
    // The page's target is closed as it ends.
    const close = (try fake.lastOf("Target.closeTarget")).?;
    try testing.expectEqualStrings("T1", close.params.object.get("targetId").?.string);
    try testing.expect(d.done());
}

test "Page.loadEventFired on the page's own session is its load; another session's is not" {
    var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var fake: FakeBrowser = .{ .arena = arena };
    const options = testOptions();
    var d = Driver.init(arena, &options, fake.transport());
    try d.start(0);
    try fake.open(&d, 1, 10);
    try fake.event(&d, "S9", "Page.loadEventFired", "{\"timestamp\":1}", 200);
    try fake.event(&d, "S1", "Page.loadEventFired", "{\"timestamp\":1}", 300);
    try fake.event(&d, "S1", "Page.loadEventFired", "{\"timestamp\":2}", 400);
    try d.tick(510);
    const page = try FakeBrowser.readiness("complete", "A", "https://a.test/", true);
    defer testing.allocator.free(page);
    try fake.answer(&d, "Runtime.evaluate", page, 520);
    try testing.expectEqual(@as(?i64, 300), d.rows.items[0].load_ms);
}

test "a context per page: createBrowserContext first, the target made in it, disposed after the page closes" {
    var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var fake: FakeBrowser = .{ .arena = arena };
    var options = testOptions();
    options.contexts = true;
    var d = Driver.init(arena, &options, fake.transport());
    try d.start(0);
    try fake.answer(&d, "Target.createBrowserContext", "{\"browserContextId\":\"C1\"}", 2);
    const create = try fake.last();
    try testing.expectEqualStrings("Target.createTarget", create.method);
    try testing.expectEqualStrings("C1", create.params.object.get("browserContextId").?.string);
    try fake.open(&d, 1, 3);
    try d.tick(503);
    const page = try FakeBrowser.readiness("complete", "A", "https://a.test/", true);
    defer testing.allocator.free(page);
    try fake.answer(&d, "Runtime.evaluate", page, 510);
    try testing.expectEqual(@as(?i64, 2), d.rows.items[0].steps.create_context);
    // Disposed dispose_delay_ms after the page closed, not before.
    try testing.expect((try fake.lastOf("Target.disposeBrowserContext")) == null);
    try testing.expect(!d.done());
    try d.tick(1009);
    try testing.expect((try fake.lastOf("Target.disposeBrowserContext")) == null);
    try d.tick(1010);
    const dispose = (try fake.lastOf("Target.disposeBrowserContext")).?;
    try testing.expectEqualStrings("C1", dispose.params.object.get("browserContextId").?.string);
    try testing.expect(d.done());
    try fake.reply(&d, dispose.id, "{}", 1013);
    try testing.expectEqualSlices(i64, &.{3}, d.dispose_ms.items);
}

test "a page that never loads ends at its timeout, failed, with its last readyState and the requests still open" {
    var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var fake: FakeBrowser = .{ .arena = arena };
    var options = testOptions();
    options.net = true;
    options.timeout_ms = 2_000;
    var d = Driver.init(arena, &options, fake.transport());
    try d.start(0);
    try fake.answer(&d, "Target.createTarget", "{\"targetId\":\"T1\"}", 1);
    try fake.answer(&d, "Target.attachToTarget", "{\"sessionId\":\"S1\"}", 2);
    // --net: the Network domain before the page's.
    try fake.answer(&d, "Network.enable", "{}", 3);
    try fake.answer(&d, "Page.enable", "{}", 4);
    try fake.answer(&d, "Page.navigate", "{\"frameId\":\"F\"}", 5);
    try fake.event(&d, "S1", "Network.requestWillBeSent", "{\"requestId\":\"r1\",\"type\":\"Document\",\"request\":{\"url\":\"https://a.test/\"}}", 6);
    try fake.event(&d, "S1", "Network.requestWillBeSent", "{\"requestId\":\"r2\",\"type\":\"Image\",\"request\":{\"url\":\"https://ads.test/pixel\"}}", 300);
    try fake.event(&d, "S1", "Network.loadingFinished", "{\"requestId\":\"r1\"}", 310);
    var now: i64 = 505;
    while (d.rows.items.len == 0 and now < 5_000) : (now += 500) {
        try d.tick(now);
        const s = try fake.last();
        if (std.mem.eql(u8, s.method, "Runtime.evaluate") and !fake.replied.contains(s.id)) {
            const stuck = try FakeBrowser.readiness("interactive", "", "https://a.test/", true);
            defer testing.allocator.free(stuck);
            try fake.reply(&d, s.id, stuck, now + 1);
        }
    }
    try testing.expectEqual(@as(usize, 1), d.rows.items.len);
    const row = d.rows.items[0];
    try testing.expect(!row.ok);
    try testing.expect(row.ms >= 2_000 and row.ms < 2_500);
    try testing.expectEqualStrings("interactive https://a.test/", row.last_state);
    try testing.expectEqual(@as(u32, 2), row.requests);
    try testing.expectEqual(@as(usize, 1), row.open.len);
    try testing.expectEqualStrings("https://ads.test/pixel", row.open[0].url);
    try testing.expectEqualStrings("Image", row.open[0].type);
    try testing.expectEqual(@as(i64, 300), row.open[0].at_ms);
}

test "a readiness read that ran outside the top frame is counted" {
    var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var fake: FakeBrowser = .{ .arena = arena };
    const options = testOptions();
    var d = Driver.init(arena, &options, fake.transport());
    try d.start(0);
    try fake.open(&d, 1, 10);
    try d.tick(510);
    const frame = try FakeBrowser.readiness("interactive", "", "https://ads.test/frame", false);
    defer testing.allocator.free(frame);
    try fake.answer(&d, "Runtime.evaluate", frame, 515);
    try d.tick(1015);
    const page = try FakeBrowser.readiness("complete", "A", "https://a.test/", true);
    defer testing.allocator.free(page);
    try fake.answer(&d, "Runtime.evaluate", page, 1020);
    try testing.expectEqual(@as(u32, 1), d.rows.items[0].not_top);
}

test "a command answered with an error fails its page; an unanswered readiness read counts and the page goes on" {
    var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var fake: FakeBrowser = .{ .arena = arena };
    var options = testOptions();
    options.pages = 2;
    options.command_timeout_ms = 1_000;
    var d = Driver.init(arena, &options, fake.transport());
    try d.start(0);
    const create = try fake.last();
    try d.handle(try std.fmt.allocPrint(arena, "{{\"id\":{d},\"error\":{{\"code\":-32000,\"message\":\"Failed to open a new tab\"}}}}", .{create.id}), 5);
    try testing.expectEqual(@as(usize, 1), d.rows.items.len);
    try testing.expect(!d.rows.items[0].ok);
    try testing.expect(std.mem.indexOf(u8, d.rows.items[0].err.?, "Failed to open a new tab") != null);
    // The next page starts at once.
    try fake.open(&d, 2, 6);
    try d.tick(506);
    const read = try fake.last();
    try testing.expectEqualStrings("Runtime.evaluate", read.method);
    // Unanswered for command_timeout_ms: a failed read, and the next one follows.
    try d.tick(1506);
    try d.tick(2006);
    const again = try fake.last();
    try testing.expectEqualStrings("Runtime.evaluate", again.method);
    try testing.expect(again.id != read.id);
    const page = try FakeBrowser.readiness("complete", "B", "https://a.test/", true);
    defer testing.allocator.free(page);
    try fake.reply(&d, again.id, page, 2010);
    try testing.expectEqual(@as(usize, 2), d.rows.items.len);
    try testing.expectEqual(@as(u32, 1), d.rows.items[1].eval_fails);
    try testing.expect(d.rows.items[1].ok);
}

test "the warm-up page loads alone and is not counted; then C pages at once, N in all, the URLs in order" {
    var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var fake: FakeBrowser = .{ .arena = arena };
    const options: Options = .{ .concurrency = 2, .pages = 5, .urls = &.{ "https://a.test/", "https://b.test/", "https://c.test/" }, .warmup_url = "https://warm.test/" };
    var d = Driver.init(arena, &options, fake.transport());
    try d.start(0);
    try testing.expectEqual(@as(usize, 1), fake.sent.items.len);
    try fake.open(&d, 0, 1);
    try testing.expectEqualStrings("https://warm.test/", (try fake.lastOf("Page.navigate")).?.params.object.get("url").?.string);
    try fake.event(&d, "S0", "Page.loadEventFired", "{}", 50);
    try d.tick(501);
    const warm = try FakeBrowser.readiness("complete", "W", "https://warm.test/", true);
    defer testing.allocator.free(warm);
    try fake.answer(&d, "Runtime.evaluate", warm, 502);
    try testing.expectEqual(@as(usize, 0), d.rows.items.len);
    // The warm-up page's end starts two pages together.
    var created: usize = 0;
    for (try fake.methods(5)) |m| {
        if (std.mem.eql(u8, m, "Target.createTarget")) created += 1;
    }
    try testing.expectEqual(@as(usize, 2), created);
    // Answer every command as it is sent; note which URL each page navigated to.
    var navigated: std.ArrayList([]const u8) = .empty;
    var now: i64 = 600;
    while (!d.done() and now < 100_000) : (now += 10) {
        try d.tick(now);
        var i: usize = 0;
        while (i < fake.sent.items.len) : (i += 1) {
            const s = try fake.at(i);
            if (fake.replied.contains(s.id)) continue;
            if (std.mem.eql(u8, s.method, "Target.createTarget")) {
                try fake.reply(&d, s.id, try std.fmt.allocPrint(arena, "{{\"targetId\":\"T{d}\"}}", .{s.id}), now);
            } else if (std.mem.eql(u8, s.method, "Target.attachToTarget")) {
                try fake.reply(&d, s.id, try std.fmt.allocPrint(arena, "{{\"sessionId\":\"S{d}\"}}", .{s.id}), now);
            } else if (std.mem.eql(u8, s.method, "Page.navigate")) {
                try navigated.append(arena, s.params.object.get("url").?.string);
                try fake.reply(&d, s.id, "{}", now);
            } else if (std.mem.eql(u8, s.method, "Runtime.evaluate")) {
                const loaded = try FakeBrowser.readiness("complete", "P", "https://x.test/", true);
                defer testing.allocator.free(loaded);
                try fake.reply(&d, s.id, loaded, now);
            } else {
                try fake.reply(&d, s.id, "{}", now);
            }
        }
    }
    try testing.expectEqual(@as(usize, 5), d.rows.items.len);
    try testing.expect(navigated.items.len >= 5);
    try testing.expectEqualStrings("https://a.test/", navigated.items[0]);
    try testing.expectEqualStrings("https://b.test/", navigated.items[1]);
    try testing.expectEqualStrings("https://c.test/", navigated.items[2]);
    try testing.expectEqualStrings("https://a.test/", navigated.items[3]);
    for (d.rows.items) |row| try testing.expect(row.ok and row.n >= 1 and row.n <= 5);
}

test "the summary: the harness's median and p95 over loaded pages, failures apart, per site" {
    var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const rows = [_]Row{
        .{ .n = 1, .url = "https://a.test/", .ok = true, .load_ms = 100, .complete_ms = 150 },
        .{ .n = 2, .url = "https://b.test/x", .ok = true, .complete_ms = 400 },
        .{ .n = 3, .url = "https://a.test/", .ok = true, .load_ms = 300 },
        .{ .n = 4, .url = "https://b.test/x", .ok = false, .ms = 20_000 },
        .{ .n = 5, .url = "https://a.test/", .ok = true, .load_ms = 200 },
    };
    const s = try summarize(arena, &rows);
    try testing.expectEqual(@as(u32, 5), s.pages);
    try testing.expectEqual(@as(u32, 4), s.ok);
    try testing.expectEqual(@as(u32, 1), s.failed);
    // Loaded figures: the load event's time, else the readyState's: 100, 200, 300, 400.
    try testing.expectEqual(@as(?i64, 300), s.load_median_ms); // index 4/2 = 2 of the sorted four
    try testing.expectEqual(@as(?i64, 400), s.load_p95_ms); // index floor(4 * 0.95) = 3
    try testing.expectEqual(@as(?i64, 400), s.load_max_ms);
    try testing.expectEqual(@as(usize, 2), s.sites.len);
    try testing.expectEqualStrings("a.test", s.sites[0].host);
    try testing.expectEqual(@as(u32, 3), s.sites[0].ok);
    try testing.expectEqual(@as(?i64, 200), s.sites[0].median_ms);
    try testing.expectEqualStrings("b.test", s.sites[1].host);
    try testing.expectEqual(@as(u32, 1), s.sites[1].ok);
    try testing.expectEqual(@as(u32, 1), s.sites[1].failed);
}

test "the process tree's figures: CPU median and max, footprint and resident peaks, over the timed samples only" {
    var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const samples = [_]ProcSample{
        // The warm-up's: before the timed start, not counted.
        .{ .t_ms = 100, .cpu_percent = 900, .footprint_mb = 999, .resident_mb = 999, .processes = 1 },
        .{ .t_ms = 600, .cpu_percent = 100, .footprint_mb = 200, .resident_mb = 300, .processes = 1 },
        .{ .t_ms = 1600, .cpu_percent = 300, .footprint_mb = 250, .resident_mb = 280, .processes = 2 },
        .{ .t_ms = 2600, .cpu_percent = 200, .footprint_mb = 220, .resident_mb = 350, .processes = 2 },
    };
    const timed = try processFigures(arena, &samples, 500);
    try testing.expectEqual(@as(?f64, 200), timed.cpu_percent_median); // index 3/2 = 1 of 100, 200, 300
    try testing.expectEqual(@as(?f64, 300), timed.cpu_percent_max);
    try testing.expectEqual(@as(f64, 250), timed.footprint_peak_mb);
    // The resident size peaks apart from the footprint.
    try testing.expectEqual(@as(f64, 350), timed.resident_peak_mb);

    const all = try processFigures(arena, &samples, null);
    try testing.expectEqual(@as(?f64, 900), all.cpu_percent_max);
    try testing.expectEqual(@as(f64, 999), all.resident_peak_mb);

    const none = try processFigures(arena, &.{}, null);
    try testing.expectEqual(@as(?f64, null), none.cpu_percent_median);
    try testing.expectEqual(@as(f64, 0), none.resident_peak_mb);
}

test "the command lines: Crane's CDP port with MCP off; Chrome headless with a profile of its own" {
    var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const crane = try launchArgv(arena, .crane, "/x/crane", 9410, "/out/profile", null);
    try testing.expectEqual(@as(usize, 4), crane.len);
    try testing.expectEqualStrings("/x/crane", crane[0]);
    try testing.expectEqualStrings("--accept-insecure-certs", crane[1]);
    try testing.expectEqualStrings("--remote-debugging-port=9410", crane[2]);
    try testing.expectEqualStrings("--mcp-port=off", crane[3]);
    const chrome = try launchArgv(arena, .chrome, "/x/chrome", 9411, "/out/profile", null);
    try testing.expectEqualStrings("/x/chrome", chrome[0]);
    try testing.expectEqualStrings("--headless=new", chrome[1]);
    try testing.expectEqualStrings("--remote-debugging-port=9411", chrome[2]);
    try testing.expectEqualStrings("--user-data-dir=/out/profile", chrome[3]);
    try testing.expectEqualStrings("about:blank", chrome[chrome.len - 1]);
}

test "the command lines with --renderer-process-limit: Chrome's switch to either engine, before Chrome's first URL" {
    var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const crane = try launchArgv(arena, .crane, "/x/crane", 9410, "/out/profile", 5);
    try testing.expectEqual(@as(usize, 5), crane.len);
    try testing.expectEqualStrings("--renderer-process-limit=5", crane[4]);
    const chrome = try launchArgv(arena, .chrome, "/x/chrome", 9411, "/out/profile", 5);
    try testing.expectEqualStrings("--renderer-process-limit=5", chrome[chrome.len - 2]);
    try testing.expectEqualStrings("about:blank", chrome[chrome.len - 1]);
}

test "a URL list: one per line, blank lines and comments skipped" {
    var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    try tmp.dir.writeFile(testing.io, .{ .sub_path = "urls.txt", .data = "# the list\nhttps://a.test/\n\n  https://b.test/x  \r\n# done\n" });
    const path = try tmp.dir.realPathFileAlloc(testing.io, "urls.txt", arena);
    const urls = try readUrls(arena, testing.io, path);
    try testing.expectEqual(@as(usize, 2), urls.len);
    try testing.expectEqualStrings("https://a.test/", urls[0]);
    try testing.expectEqualStrings("https://b.test/x", urls[1]);
}

test "the browser's end leaves no process of its tree: a helper that outlives the root is ended too" {
    if (!proc.supported) return error.SkipZigTest;
    const io = testing.io;
    // A root that starts a helper and exits on SIGTERM at once, while its
    // helper ignores SIGTERM for a while: Chrome's renderers outlive its
    // browser process by a few hundred ms.
    var browser: Browser = .{
        .child = try std.process.spawn(io, .{
            .argv = &.{ "/bin/sh", "-c", "(trap '' TERM; sleep 2) & sleep 30" },
            .stdin = .ignore,
            .stdout = .ignore,
            .stderr = .ignore,
            .pgid = 0,
        }),
        .pid = undefined,
        .io = io,
    };
    browser.pid = browser.child.id.?;
    // The helper is up once the tree has three processes (sh, its subshell, the sleeps).
    var tree: [proc.max_processes]i32 = undefined;
    var n: usize = 0;
    for (0..250) |_| {
        n = proc.members(.{ .root = browser.pid }, &tree);
        if (n >= 3) break;
        Io.sleep(io, .fromMilliseconds(20), .awake) catch {};
    }
    try testing.expect(n >= 3);
    browser.end();
    for (tree[0..n]) |p| try testing.expect(proc.usageOf(p) == null);
}
