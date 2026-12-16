//! A raw-CDP differential against Chrome (lane cdp2a; GitHub #47's "each
//! domain has commands and events matching Chrome 157 in a raw-CDP
//! differential"): one page, one list of steps - CDP commands and page
//! script - run over a page target's WebSocket, each step's answer and the
//! events of the watched domains that came with it written RAW, one line
//! each, then put in one canonical form on both sides at compare time.
//!
//! The same steps drive Crane (a BrowserHost and a devtools Server in the
//! test process) and, in record mode, Chrome for Testing 157.0.8103.78:
//! run Chrome with `--headless=new --remote-debugging-port=<port>
//! --user-data-dir=<empty dir> about:blank`, and the test with
//! CRANE_CDP_TRACE_CHROME_PORT=<port> and CRANE_CDP2A_RECORD_DIR=<dir>: each
//! test drives that Chrome instead and writes its raw trace to
//! <dir>/<the fixture's file name>. CRANE_CDP2A_CANONICAL_DIR=<dir> on a
//! Crane run writes both canonical traces there, to diff whole.
//!
//! Raw trace lines: `step <label> <method> <answer>` ({"result":...} or
//! {"error":...}; a script step's answer is {"result":{}}) and
//! `event <message>` ({"method":...,"params":...}), in arrival order after
//! the step that caused them.
//!
//! Params may name what only the running browser knows, substituted before
//! the step is sent (each lookup is a CDP call of its own, the same in both
//! browsers, and not recorded): `$node(<selector>)` the nodeId
//! DOM.querySelector answers from the document (the test's steps must have
//! run DOM.getDocument), `$backend(<selector>)` its backendNodeId,
//! `$frame` the main frame's id, `$saved(<name>)` a string an earlier step
//! saved from its answer, `$sheetOf(<selector>)` the styleSheetId of the
//! CSS.styleSheetAdded header whose ownerNode is that element.

const std = @import("std");
const testing = std.testing;
const Allocator = std.mem.Allocator;
const browser_mod = @import("browser");
const devtools = @import("devtools");
const cdp = @import("cdp_client.zig");

pub const Step = struct {
    label: []const u8,
    /// A CDP method, or "script" for page script (run as an async
    /// function's body, awaited).
    method: []const u8,
    /// The command's params (with `$...` lookups), or the script.
    params: []const u8 = "{}",
    /// Save a string of the answer's result, at a dotted path, under a name
    /// for later `$saved(<name>)`.
    save: ?Save = null,
};

pub const Save = struct { name: []const u8, path: []const u8 };

/// An id renamed by first appearance in a kind of its own: the browsers
/// hand out their own numbers (Blink's DOMNodeIds go to other subsystems
/// too; frame, loader and style sheet ids are tokens).
pub const Rename = struct { key: []const u8, kind: []const u8 };

pub const Canon = struct {
    /// Steps left out of the comparison on both sides - each a command a
    /// later batch implements, named with its ruling where the test
    /// declares it (still run, and recorded, in both browsers).
    pending: []const []const u8 = &.{},
    renames: []const Rename = &.{},
    /// Object keys left out wherever they appear: geometry the layout
    /// protocol does not answer yet, Chrome-only state.
    dropped: []const []const u8 = &.{},
    /// Rewrites a step's answer (or an event's params) in place before the
    /// canonical form is written: `method` is the step's method or the
    /// event's. The arena outlives the call.
    rewrite: ?*const fn (arena: Allocator, method: []const u8, value: *std.json.Value) anyerror!void = null,
};

/// Where Crane's canonical trace differs from Chrome's by golden rule 2 or
/// a stated deviation: the canonical block of Chrome's (which must appear
/// exactly once) and Crane's in its place, with why at the declaration.
pub const Deviation = struct { chrome: []const u8, crane: []const u8 };

pub const Trace = struct {
    name: []const u8,
    /// The page's HTML, navigated to as a data URL.
    html: []const u8,
    steps: []const Step,
    /// Event method prefixes recorded ("CSS.").
    events: []const []const u8,
    /// tests/devtools/fixtures/<fixture>.
    fixture: []const u8,
    canon: Canon = .{},
    deviations: []const Deviation = &.{},
};

const LeakChecked = @import("root").poisoning.DebugAllocator(.{ .thread_safe = true });

/// CRANE_CDP_TRACE_VERBOSE set: each step's progress on stderr.
fn progress(comptime format: []const u8, args: anytype) void {
    if (std.c.getenv("CRANE_CDP_TRACE_VERBOSE") == null) return;
    std.debug.print("cdp2a trace: " ++ format ++ "\n", args);
}

/// Run `trace` on Crane and compare it with the recorded Chrome trace (or,
/// in record mode, record Chrome's).
pub fn run(trace: Trace) !void {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();

    var raw: std.ArrayList(u8) = .empty;
    defer raw.deinit(allocator);

    if (std.c.getenv("CRANE_CDP_TRACE_CHROME_PORT")) |port_text| {
        const port = try std.fmt.parseInt(u16, std.mem.span(port_text), 10);
        const path = try pagePath(allocator, port);
        defer allocator.free(path);
        progress("Chrome page target {s}", .{path});
        const client = try cdp.Client.openWebSocket(allocator, port, path, null);
        defer client.close();
        if (client.upgrade_status != 101) return error.UpgradeRefused;
        const dir = std.mem.span(std.c.getenv("CRANE_CDP2A_RECORD_DIR") orelse return error.NoRecordDir);
        const out = try std.fs.path.join(allocator, &.{ dir, trace.fixture });
        defer allocator.free(out);
        // Written after every step too, so a step Chrome never answers
        // leaves the trace up to it.
        try runSteps(allocator, client, trace, &raw, out);
        try writeFile(out, raw.items);
        return;
    }

    const host = try browser_mod.BrowserHost.start(allocator, .{});
    defer host.stop();
    _ = try host.createTab(.{});
    const server = try devtools.Server.start(allocator, .{ .port = 0, .default_host = host });
    defer server.stop();
    const path = try pagePath(allocator, server.port);
    defer allocator.free(path);
    const client = try cdp.Client.openWebSocket(allocator, server.port, path, null);
    defer client.close();
    try runSteps(allocator, client, trace, &raw, null);

    const fixture_path = try std.fs.path.join(allocator, &.{ "tests/devtools/fixtures", trace.fixture });
    defer allocator.free(fixture_path);
    const recorded = std.Io.Dir.cwd().readFileAlloc(testing.io, fixture_path, allocator, .limited(16 * 1024 * 1024)) catch |err| {
        std.debug.print("no Chrome fixture at {s} ({t}); Crane's raw trace:\n{s}\n", .{ fixture_path, err, raw.items });
        return err;
    };
    defer allocator.free(recorded);
    const chrome = try canonicalTrace(allocator, recorded, trace.canon);
    defer allocator.free(chrome);
    const expected = try applyDeviations(allocator, chrome, trace.deviations);
    defer allocator.free(expected);
    const crane = try canonicalTrace(allocator, raw.items, trace.canon);
    defer allocator.free(crane);
    if (std.c.getenv("CRANE_CDP2A_CANONICAL_DIR")) |dir_text| {
        const dir = std.mem.span(dir_text);
        const both = try std.fmt.allocPrint(allocator, "=== chrome (expected)\n{s}=== crane\n{s}", .{ expected, crane });
        defer allocator.free(both);
        const out = try std.fmt.allocPrint(allocator, "{s}/{s}.canonical.txt", .{ dir, trace.name });
        defer allocator.free(out);
        try writeFile(out, both);
        const raw_out = try std.fmt.allocPrint(allocator, "{s}/{s}.crane-raw.txt", .{ dir, trace.name });
        defer allocator.free(raw_out);
        try writeFile(raw_out, raw.items);
    }
    try testing.expect(try reportDifferences(allocator, expected, crane, 40));
}

// ---------------------------------------------------------------------------
// Driving a browser
// ---------------------------------------------------------------------------

const State = struct {
    allocator: Allocator,
    client: *cdp.Client,
    saved: std.StringHashMapUnmanaged([]u8) = .empty,
    /// Every CSS.styleSheetAdded header seen: (ownerNode, styleSheetId).
    sheets: std.ArrayList(struct { owner: i64, id: []u8 }) = .empty,

    fn deinit(self: *State) void {
        var it = self.saved.iterator();
        while (it.next()) |entry| {
            self.allocator.free(entry.key_ptr.*);
            self.allocator.free(entry.value_ptr.*);
        }
        self.saved.deinit(self.allocator);
        for (self.sheets.items) |s| self.allocator.free(s.id);
        self.sheets.deinit(self.allocator);
    }
};

fn runSteps(allocator: Allocator, client: *cdp.Client, trace: Trace, out: *std.ArrayList(u8), partial: ?[]const u8) !void {
    var state: State = .{ .allocator = allocator, .client = client };
    defer state.deinit();
    var page_enable = try client.call("Page.enable", "{}", "");
    page_enable.deinit();
    const url = try dataUrl(allocator, trace.html);
    defer allocator.free(url);
    var nav_params: std.ArrayList(u8) = .empty;
    defer nav_params.deinit(allocator);
    try nav_params.appendSlice(allocator, "{\"url\":");
    try jsonString(allocator, url, &nav_params);
    try nav_params.append(allocator, '}');
    var nav = try client.call("Page.navigate", nav_params.items, "");
    nav.deinit();
    progress("navigated; waiting for the load event", .{});
    var loaded = try client.waitEvent("Page.loadEventFired");
    loaded.deinit();
    try settle(allocator, client);
    dropAll(allocator, client);

    for (trace.steps) |step| {
        progress("step {s}", .{step.label});
        if (partial) |path| {
            const so_far = try std.fmt.allocPrint(allocator, "{s}# waiting for {s}\n", .{ out.items, step.label });
            defer allocator.free(so_far);
            try writeFile(path, so_far);
        }
        const params = try substitute(&state, step.params);
        defer allocator.free(params);
        try out.print(allocator, "step {s} {s} ", .{ step.label, step.method });
        if (std.mem.eql(u8, step.method, "script")) {
            const wrapped = try std.fmt.allocPrint(allocator, "(async () => {{ {s} }})()", .{params});
            defer allocator.free(wrapped);
            var got = try evaluate(allocator, client, wrapped);
            defer got.deinit();
            if (cdp.at(got.value, "result.exceptionDetails")) |_| {
                std.debug.print("cdp2a trace: step {s}: the script threw: {s}\n", .{ step.label, params });
                return error.ScriptThrew;
            }
            try out.appendSlice(allocator, "{\"result\":{}}\n");
        } else {
            var got = try client.call(step.method, params, "");
            defer got.deinit();
            const answer = try answerJson(allocator, got.value);
            defer allocator.free(answer);
            try out.appendSlice(allocator, answer);
            try out.append(allocator, '\n');
            if (step.save) |save| {
                if (got.value.object.get("result")) |result| {
                    if (cdp.stringAt(result, save.path)) |text| try putSaved(&state, save.name, text);
                }
            }
        }
        try settle(allocator, client);
        try takeEvents(&state, trace.events, out);
    }
}

fn putSaved(state: *State, name: []const u8, value: []const u8) !void {
    const copy = try state.allocator.dupe(u8, value);
    errdefer state.allocator.free(copy);
    if (state.saved.getPtr(name)) |slot| {
        state.allocator.free(slot.*);
        slot.* = copy;
        return;
    }
    const key = try state.allocator.dupe(u8, name);
    errdefer state.allocator.free(key);
    try state.saved.put(state.allocator, key, copy);
}

/// Drop every queued message (the navigation's events).
fn dropAll(allocator: Allocator, client: *cdp.Client) void {
    for (client.queued.items) |m| allocator.free(m);
    client.queued.clearRetainingCapacity();
}

/// Write the queued events of the watched domains, in order, and drop the
/// rest; remember style sheet headers for `$sheetOf`.
fn takeEvents(state: *State, prefixes: []const []const u8, out: *std.ArrayList(u8)) !void {
    const allocator = state.allocator;
    const client = state.client;
    for (client.queued.items) |message| {
        defer allocator.free(message);
        var parsed = std.json.parseFromSlice(std.json.Value, allocator, message, .{}) catch continue;
        defer parsed.deinit();
        const method = cdp.stringAt(parsed.value, "method") orelse continue;
        if (std.mem.eql(u8, method, "CSS.styleSheetAdded")) {
            if (cdp.at(parsed.value, "params.header")) |header| {
                const owner: i64 = if (header.object.get("ownerNode")) |o| (if (o == .integer) o.integer else 0) else 0;
                if (cdp.stringAt(header, "styleSheetId")) |id| {
                    const copy = try allocator.dupe(u8, id);
                    errdefer allocator.free(copy);
                    try state.sheets.append(allocator, .{ .owner = owner, .id = copy });
                }
            }
        }
        var watched = false;
        for (prefixes) |p| {
            if (std.mem.startsWith(u8, method, p)) watched = true;
        }
        if (!watched) continue;
        try out.appendSlice(allocator, "event {\"method\":");
        try jsonString(allocator, method, out);
        try out.appendSlice(allocator, ",\"params\":");
        var w: std.Io.Writer.Allocating = .init(allocator);
        defer w.deinit();
        std.json.Stringify.value(parsed.value.object.get("params") orelse .null, .{}, &w.writer) catch return error.OutOfMemory;
        try out.appendSlice(allocator, w.written());
        try out.appendSlice(allocator, "}\n");
    }
    client.queued.clearRetainingCapacity();
}

/// `params` with every `$...` lookup replaced, OWNED.
fn substitute(state: *State, params: []const u8) ![]u8 {
    const allocator = state.allocator;
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(allocator);
    var at: usize = 0;
    while (std.mem.indexOfScalarPos(u8, params, at, '$')) |dollar| {
        try out.appendSlice(allocator, params[at..dollar]);
        const rest = params[dollar..];
        if (std.mem.startsWith(u8, rest, "$frame")) {
            const id = try mainFrame(state);
            defer allocator.free(id);
            try out.appendSlice(allocator, id);
            at = dollar + "$frame".len;
            continue;
        }
        const open = std.mem.indexOfScalarPos(u8, params, dollar, '(') orelse return error.BadLookup;
        const close = std.mem.indexOfScalarPos(u8, params, open, ')') orelse return error.BadLookup;
        const kind = params[dollar + 1 .. open];
        const arg = params[open + 1 .. close];
        // A lookup the browser cannot answer (a command it refused earlier)
        // becomes a value no browser knows, so the step records its error
        // and the run goes on.
        if (std.mem.eql(u8, kind, "node")) {
            try out.print(allocator, "{d}", .{nodeIdOf(state, arg) catch 0});
        } else if (std.mem.eql(u8, kind, "backend")) {
            try out.print(allocator, "{d}", .{backendOf(state, arg) catch 0});
        } else if (std.mem.eql(u8, kind, "saved")) {
            try out.appendSlice(allocator, state.saved.get(arg) orelse "unsaved");
        } else if (std.mem.eql(u8, kind, "sheetOf")) {
            const backend = backendOf(state, arg) catch 0;
            var found: ?[]const u8 = null;
            for (state.sheets.items) |s| {
                if (s.owner == backend) found = s.id;
            }
            try out.appendSlice(allocator, found orelse "no-sheet");
        } else return error.BadLookup;
        at = close + 1;
    }
    try out.appendSlice(allocator, params[at..]);
    return out.toOwnedSlice(allocator);
}

fn documentId(state: *State) !i64 {
    var got = try state.client.call("DOM.getDocument", "{\"depth\":0}", "");
    defer got.deinit();
    const id = cdp.at(got.value, "result.root.nodeId") orelse return error.NoDocument;
    return id.integer;
}

fn nodeIdOf(state: *State, selector: []const u8) !i64 {
    const allocator = state.allocator;
    const document = try documentId(state);
    var params: std.ArrayList(u8) = .empty;
    defer params.deinit(allocator);
    try params.print(allocator, "{{\"nodeId\":{d},\"selector\":", .{document});
    try jsonString(allocator, selector, &params);
    try params.append(allocator, '}');
    var got = try state.client.call("DOM.querySelector", params.items, "");
    defer got.deinit();
    const id = cdp.at(got.value, "result.nodeId") orelse return error.NoNode;
    if (id.integer == 0) return error.NoNode;
    return id.integer;
}

fn backendOf(state: *State, selector: []const u8) !i64 {
    const node = try nodeIdOf(state, selector);
    const params = try std.fmt.allocPrint(state.allocator, "{{\"nodeId\":{d}}}", .{node});
    defer state.allocator.free(params);
    var got = try state.client.call("DOM.describeNode", params, "");
    defer got.deinit();
    const id = cdp.at(got.value, "result.node.backendNodeId") orelse return error.NoNode;
    return id.integer;
}

fn mainFrame(state: *State) ![]u8 {
    var got = try state.client.call("Page.getFrameTree", "{}", "");
    defer got.deinit();
    const id = cdp.stringAt(got.value, "result.frameTree.frame.id") orelse return error.NoFrame;
    return state.allocator.dupe(u8, id);
}

fn evaluate(allocator: Allocator, client: *cdp.Client, expression: []const u8) !std.json.Parsed(std.json.Value) {
    var params: std.ArrayList(u8) = .empty;
    defer params.deinit(allocator);
    try params.appendSlice(allocator, "{\"expression\":");
    try jsonString(allocator, expression, &params);
    try params.appendSlice(allocator, ",\"awaitPromise\":true,\"returnByValue\":true}");
    return client.call("Runtime.evaluate", params.items, "");
}

/// A rendering update and a task after it.
fn settle(allocator: Allocator, client: *cdp.Client) !void {
    var got = try evaluate(allocator, client, "new Promise((resolve) => requestAnimationFrame(() => setTimeout(resolve, 0)))");
    got.deinit();
}

/// The answer as raw JSON: `{"result":...}` or `{"error":...}`, OWNED.
fn answerJson(allocator: Allocator, got: std.json.Value) ![]u8 {
    var out: std.Io.Writer.Allocating = .init(allocator);
    errdefer out.deinit();
    const w = &out.writer;
    if (got.object.get("result")) |r| {
        w.writeAll("{\"result\":") catch return error.OutOfMemory;
        std.json.Stringify.value(r, .{}, w) catch return error.OutOfMemory;
    } else {
        w.writeAll("{\"error\":") catch return error.OutOfMemory;
        std.json.Stringify.value(got.object.get("error") orelse .null, .{}, w) catch return error.OutOfMemory;
    }
    w.writeAll("}") catch return error.OutOfMemory;
    return out.toOwnedSlice();
}

/// The page target's WebSocket path on a server at `port`, from /json/list.
fn pagePath(allocator: Allocator, port: u16) ![]u8 {
    var tries: usize = 0;
    while (true) : (tries += 1) {
        var list = try cdp.httpGet(allocator, port, "/json/list", &.{"Host: 127.0.0.1"});
        defer list.deinit();
        const parsed = std.json.parseFromSlice(std.json.Value, allocator, list.body, .{}) catch null;
        if (parsed) |p| {
            defer p.deinit();
            for (p.value.array.items) |entry| {
                if (!std.mem.eql(u8, entry.object.get("type").?.string, "page")) continue;
                return std.fmt.allocPrint(allocator, "/devtools/page/{s}", .{entry.object.get("id").?.string});
            }
        }
        if (tries == 100) return error.NoPage;
        @import("platform").sleepThread(20 * std.time.ns_per_ms);
    }
}

/// `html` as a data: URL that keeps its text: `%`, `#` and the characters
/// the URL parser strips (tab, newline) percent-encoded.
pub fn dataUrl(allocator: Allocator, html: []const u8) ![]u8 {
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(allocator);
    try out.appendSlice(allocator, "data:text/html,");
    for (html) |c| switch (c) {
        '%', '#', '\n', '\r', '\t' => try out.print(allocator, "%{X:0>2}", .{c}),
        else => try out.append(allocator, c),
    };
    return out.toOwnedSlice(allocator);
}

fn writeFile(path: []const u8, bytes: []const u8) !void {
    const io = testing.io;
    const file = try std.Io.Dir.cwd().createFile(io, path, .{});
    defer file.close(io);
    try file.writeStreamingAll(io, bytes);
}

// ---------------------------------------------------------------------------
// The canonical form
// ---------------------------------------------------------------------------

const Names = struct {
    map: std.StringHashMapUnmanaged([]const u8) = .empty,
    counts: std.StringHashMapUnmanaged(usize) = .empty,

    fn name(self: *Names, arena: Allocator, kind: []const u8, key: []const u8) ![]const u8 {
        const full = try std.fmt.allocPrint(arena, "{s}:{s}", .{ kind, key });
        if (self.map.get(full)) |n| return n;
        const count = (self.counts.get(kind) orelse 0) + 1;
        try self.counts.put(arena, kind, count);
        const n = try std.fmt.allocPrint(arena, "{s}{d}", .{ kind, count });
        try self.map.put(arena, full, n);
        return n;
    }
};

/// A raw trace in canonical form, OWNED: `step <label> <method>`, then
/// `  answer <value>` or `  error <code> <message>`, then
/// `  event <method> <params>` per event.
pub fn canonicalTrace(allocator: Allocator, raw: []const u8, canon: Canon) ![]u8 {
    var arena_state: std.heap.ArenaAllocator = .init(allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var names: Names = .{};
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(allocator);
    var lines = std.mem.splitScalar(u8, raw, '\n');
    var skipping = false;
    while (lines.next()) |line| {
        // "#" lines: a partial recording's notes.
        if (line.len == 0 or line[0] == '#') continue;
        if (std.mem.startsWith(u8, line, "step ")) {
            const rest = line["step ".len..];
            const label_end = std.mem.indexOfScalar(u8, rest, ' ') orelse return error.BadTrace;
            const method_end = std.mem.indexOfScalarPos(u8, rest, label_end + 1, ' ') orelse return error.BadTrace;
            const label = rest[0..label_end];
            const method = rest[label_end + 1 .. method_end];
            skipping = false;
            for (canon.pending) |p| if (std.mem.eql(u8, p, label)) {
                skipping = true;
            };
            if (skipping) continue;
            try out.print(allocator, "step {s} {s}\n", .{ label, method });
            var value = try std.json.parseFromSliceLeaky(std.json.Value, arena, rest[method_end + 1 ..], .{});
            if (value.object.get("error")) |e| {
                const code: i64 = if (e.object.get("code")) |c| c.integer else 0;
                const message = if (e.object.get("message")) |m| m.string else "";
                try out.print(allocator, "  error {d} {s}\n", .{ code, message });
                continue;
            }
            var result = value.object.get("result") orelse .null;
            if (canon.rewrite) |rewrite| try rewrite(arena, method, &result);
            value = result;
            try out.appendSlice(allocator, "  answer ");
            try writeCanonical(allocator, arena, &names, canon, value, &out);
            try out.append(allocator, '\n');
        } else if (std.mem.startsWith(u8, line, "event ")) {
            if (skipping) continue;
            const value = try std.json.parseFromSliceLeaky(std.json.Value, arena, line["event ".len..], .{});
            const method = value.object.get("method").?.string;
            var params = value.object.get("params") orelse .null;
            if (canon.rewrite) |rewrite| try rewrite(arena, method, &params);
            try out.print(allocator, "  event {s} ", .{method});
            try writeCanonical(allocator, arena, &names, canon, params, &out);
            try out.append(allocator, '\n');
        } else return error.BadTrace;
    }
    return out.toOwnedSlice(allocator);
}

fn renamedKind(canon: Canon, key: []const u8) ?[]const u8 {
    for (canon.renames) |r| if (std.mem.eql(u8, r.key, key)) return r.kind;
    return null;
}

fn isDropped(canon: Canon, key: []const u8) bool {
    for (canon.dropped) |d| if (std.mem.eql(u8, d, key)) return true;
    return false;
}

/// `value` as canonical text: object keys sorted, dropped keys left out,
/// renamed ids (a string or an integer, or an array of them) by kind.
fn writeCanonical(allocator: Allocator, arena: Allocator, names: *Names, canon: Canon, value: std.json.Value, out: *std.ArrayList(u8)) !void {
    switch (value) {
        .object => |object| {
            var keys: std.ArrayList([]const u8) = .empty;
            var it = object.iterator();
            while (it.next()) |entry| {
                if (isDropped(canon, entry.key_ptr.*)) continue;
                try keys.append(arena, entry.key_ptr.*);
            }
            std.mem.sort([]const u8, keys.items, {}, struct {
                fn less(_: void, a: []const u8, b: []const u8) bool {
                    return std.mem.lessThan(u8, a, b);
                }
            }.less);
            try out.append(allocator, '{');
            for (keys.items, 0..) |key, i| {
                if (i != 0) try out.append(allocator, ',');
                try out.print(allocator, "{s}:", .{key});
                const v = object.get(key).?;
                if (renamedKind(canon, key)) |kind| {
                    try writeRenamed(allocator, arena, names, kind, v, out);
                } else {
                    try writeCanonical(allocator, arena, names, canon, v, out);
                }
            }
            try out.append(allocator, '}');
        },
        .array => |array| {
            try out.append(allocator, '[');
            for (array.items, 0..) |item, i| {
                if (i != 0) try out.append(allocator, ',');
                try writeCanonical(allocator, arena, names, canon, item, out);
            }
            try out.append(allocator, ']');
        },
        .string => |s| try jsonString(allocator, s, out),
        .integer => |n| try out.print(allocator, "{d}", .{n}),
        .float => |f| try out.print(allocator, "{d}", .{f}),
        .bool => |b| try out.appendSlice(allocator, if (b) "true" else "false"),
        .null => try out.appendSlice(allocator, "null"),
        .number_string => |s| try out.appendSlice(allocator, s),
    }
}

fn writeRenamed(allocator: Allocator, arena: Allocator, names: *Names, kind: []const u8, value: std.json.Value, out: *std.ArrayList(u8)) !void {
    switch (value) {
        .integer => |n| try out.appendSlice(allocator, try names.name(arena, kind, try std.fmt.allocPrint(arena, "{d}", .{n}))),
        .string => |s| try out.appendSlice(allocator, try names.name(arena, kind, s)),
        .array => |array| {
            try out.append(allocator, '[');
            for (array.items, 0..) |item, i| {
                if (i != 0) try out.append(allocator, ',');
                try writeRenamed(allocator, arena, names, kind, item, out);
            }
            try out.append(allocator, ']');
        },
        else => try out.appendSlice(allocator, "?"),
    }
}

/// `s` as a JSON string.
pub fn jsonString(allocator: Allocator, s: []const u8, out: *std.ArrayList(u8)) error{OutOfMemory}!void {
    try out.append(allocator, '"');
    for (s) |c| switch (c) {
        '"' => try out.appendSlice(allocator, "\\\""),
        '\\' => try out.appendSlice(allocator, "\\\\"),
        '\n' => try out.appendSlice(allocator, "\\n"),
        '\r' => try out.appendSlice(allocator, "\\r"),
        '\t' => try out.appendSlice(allocator, "\\t"),
        0...8, 11, 12, 14...31 => try out.print(allocator, "\\u{x:0>4}", .{c}),
        else => try out.append(allocator, c),
    };
    try out.append(allocator, '"');
}

/// The canonical Chrome trace with `deviations` applied, OWNED;
/// error.DeviationNotFound when a block is not in it exactly once (a new
/// recording must be looked at).
fn applyDeviations(allocator: Allocator, recorded: []const u8, deviations: []const Deviation) ![]u8 {
    var text = try allocator.dupe(u8, recorded);
    errdefer allocator.free(text);
    for (deviations) |deviation| {
        if (std.mem.count(u8, text, deviation.chrome) != 1) {
            std.debug.print("cdp2a trace: deviation not found exactly once:\n{s}\n", .{deviation.chrome});
            return error.DeviationNotFound;
        }
        const next = try std.mem.replaceOwned(u8, allocator, text, deviation.chrome, deviation.crane);
        allocator.free(text);
        text = next;
    }
    return text;
}

const StepText = struct { key: []const u8, body: []const u8 };

fn stepsOf(allocator: Allocator, text: []const u8) !std.ArrayList(StepText) {
    var steps: std.ArrayList(StepText) = .empty;
    errdefer steps.deinit(allocator);
    var at: usize = 0;
    var current: ?StepText = null;
    var body_start: usize = 0;
    while (at < text.len) {
        const end = std.mem.indexOfScalarPos(u8, text, at, '\n') orelse text.len;
        const line = text[at..end];
        if (std.mem.startsWith(u8, line, "step ")) {
            if (current) |c| try steps.append(allocator, .{ .key = c.key, .body = text[body_start..at] });
            current = .{ .key = line, .body = "" };
            body_start = @min(end + 1, text.len);
        }
        at = end + 1;
    }
    if (current) |c| try steps.append(allocator, .{ .key = c.key, .body = text[body_start..] });
    return steps;
}

/// Print, for each step that differs (up to `limit`), its first differing
/// line on each side; true when none differs.
fn reportDifferences(allocator: Allocator, expected: []const u8, actual: []const u8, limit: usize) !bool {
    var expected_steps = try stepsOf(allocator, expected);
    defer expected_steps.deinit(allocator);
    var actual_steps = try stepsOf(allocator, actual);
    defer actual_steps.deinit(allocator);
    var shown: usize = 0;
    var differing: usize = 0;
    const count = @max(expected_steps.items.len, actual_steps.items.len);
    for (0..count) |i| {
        const e: StepText = if (i < expected_steps.items.len) expected_steps.items[i] else .{ .key = "(none)", .body = "" };
        const a: StepText = if (i < actual_steps.items.len) actual_steps.items[i] else .{ .key = "(none)", .body = "" };
        if (std.mem.eql(u8, e.key, a.key) and std.mem.eql(u8, e.body, a.body)) continue;
        differing += 1;
        if (shown >= limit) continue;
        shown += 1;
        var e_lines = std.mem.splitScalar(u8, e.body, '\n');
        var a_lines = std.mem.splitScalar(u8, a.body, '\n');
        var line: usize = 0;
        while (true) : (line += 1) {
            const el = e_lines.next();
            const al = a_lines.next();
            if (el == null and al == null) break;
            if (el != null and al != null and std.mem.eql(u8, el.?, al.?)) continue;
            std.debug.print("{s} (crane: {s}), line {d}:\n  chrome: {s}\n  crane:  {s}\n", .{ e.key, a.key, line, el orelse "(end)", al orelse "(end)" });
            break;
        }
    }
    if (differing > 0) std.debug.print("{d} of {d} steps differ\n", .{ differing, count });
    return differing == 0;
}

test "canonical form: keys sorted, ids renamed by kind in order of first appearance, dropped keys gone, errors by code and message" {
    const allocator = testing.allocator;
    const raw =
        \\step one CSS.getMatchedStylesForNode {"result":{"b":1,"a":{"styleSheetId":"style-sheet-9-4","ownerNode":77,"bounds":[1,2]}}}
        \\event {"method":"CSS.styleSheetAdded","params":{"header":{"styleSheetId":"style-sheet-9-4","frameId":"F1"}}}
        \\step two CSS.disable {"error":{"code":-32000,"message":"CSS agent was not enabled"}}
        \\step three DOMSnapshot.captureSnapshot {"result":{"ids":["style-sheet-9-5","style-sheet-9-4"]}}
        \\
    ;
    const got = try canonicalTrace(allocator, raw, .{
        .renames = &.{ .{ .key = "styleSheetId", .kind = "sheet" }, .{ .key = "ownerNode", .kind = "backend" }, .{ .key = "frameId", .kind = "frame" }, .{ .key = "ids", .kind = "sheet" } },
        .dropped = &.{"bounds"},
    });
    defer allocator.free(got);
    try testing.expectEqualStrings(
        \\step one CSS.getMatchedStylesForNode
        \\  answer {a:{ownerNode:backend1,styleSheetId:sheet1},b:1}
        \\  event CSS.styleSheetAdded {header:{frameId:frame1,styleSheetId:sheet1}}
        \\step two CSS.disable
        \\  error -32000 CSS agent was not enabled
        \\step three DOMSnapshot.captureSnapshot
        \\  answer {ids:[sheet2,sheet1]}
        \\
    , got);
}

test "a pending step is left out on both sides, its events with it" {
    const allocator = testing.allocator;
    const raw =
        \\step a X {"result":{}}
        \\step b Y {"error":{"code":-32601,"message":"'Y' wasn't found"}}
        \\event {"method":"Z","params":{}}
        \\step c X {"result":{}}
        \\
    ;
    const got = try canonicalTrace(allocator, raw, .{ .pending = &.{"b"} });
    defer allocator.free(got);
    try testing.expectEqualStrings("step a X\n  answer {}\nstep c X\n  answer {}\n", got);
}

test "data URLs keep the page's text and escape what would end or alter it" {
    const allocator = testing.allocator;
    const url = try dataUrl(allocator, "<p>a%b#c\nd</p>");
    defer allocator.free(url);
    try testing.expectEqualStrings("data:text/html,<p>a%25b%23c%0Ad</p>", url);
}

test "a deviation replaces the one Chrome block it names, and a block not found exactly once is an error" {
    const allocator = testing.allocator;
    const got = try applyDeviations(allocator, "step a X\n  answer 1\n", &.{.{ .chrome = "  answer 1\n", .crane = "  answer 2\n" }});
    defer allocator.free(got);
    try testing.expectEqualStrings("step a X\n  answer 2\n", got);
    try testing.expectError(error.DeviationNotFound, applyDeviations(allocator, "x", &.{.{ .chrome = "y", .crane = "z" }}));
}
