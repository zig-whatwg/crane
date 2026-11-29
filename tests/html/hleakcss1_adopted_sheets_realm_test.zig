//! A realm that adopted constructed style sheets dies with its page or frame
//! (lane hleakcss1).
//!
//! adoptedStyleSheets is an ObservableArray<CSSStyleSheet> (CSSOM 6.2.3),
//! whose backing list WebIDL keeps on the array's proxy handler
//! ([[ProxyHandler]].[[BackingList]], WebIDL 3.10 "create an observable array
//! exotic object"): it lives exactly as long as the array. The V8 adapter
//! kept it as native strong engine handles instead - each adopted sheet a
//! root - and a sheet's wrapper reaches its realm's native context through
//! its map. The array itself is weak and kept by its owner's wrapper (a
//! traced slot), which the realm reaches: the collection that would have
//! freed the list waited on the list. Every closed popup, removed frame or
//! navigated-away page that left a sheet adopted kept its realm for its
//! agent's life: WPT's bug-finding run read it as one object global per such
//! array (css/cssom/CSSStyleSheet-constructable*.html, adoptedstylesheets-*,
//! the css-module scripts that adopt their sheet, ...); a heap snapshot at a
//! trailer file showed every leaked native context reached only by
//! (Global handles) -> CSSStyleSheet.
//!
//! Each test counts, before and after its popups or frames, the Browser's
//! popup records and its agent's native contexts (engine.heapStatistics:
//! V8's number_of_native_contexts) - both this Browser's own, unlike the
//! process-wide live-handle counts. Controls make the arrays and leave them
//! empty, so a failing test shows the list's hold, not the collection. The
//! last tests pin that the list still keeps its sheets - the same wrappers -
//! for as long as the array is reachable.
//!
//! Each test runs on a thread of its own: it starts a Browser, and tests/html
//! is one process.
const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const engine = @import("engine");
const dom = @import("dom");
const runtime = @import("runtime");
const interfaces = @import("interfaces");

fn onFreshThread(comptime body: fn () anyerror!void) !void {
    const Run = struct {
        failure: ?anyerror = null,
        fn thread(self: *@This()) void {
            body() catch |err| {
                self.failure = err;
            };
        }
    };
    var run: Run = .{};
    const thread = try std.Thread.spawn(.{}, Run.thread, .{&run});
    thread.join();
    if (run.failure) |err| {
        std.debug.print("failed with {s}\n", .{@errorName(err)});
        return err;
    }
}

fn until(browser: *browser_mod.Browser, condition: []const u8) !void {
    var waited: usize = 0;
    while (waited < 5_000) : (waited += 10) {
        const page = browser.current_context orelse return error.NoPage;
        const result = try page.evaluateScriptToString(condition, testing.allocator);
        defer testing.allocator.free(result);
        if (std.mem.eql(u8, result, "true")) return;
        _ = try browser.runEventLoopBlocking(10);
    }
    std.debug.print("never true: {s}\n", .{condition});
    return error.ConditionNeverMet;
}

/// Collect, and let the tasks a collection queues run - a detached realm's
/// end (protocol_realms endCollectedRealm), then a popup record's end with
/// its last Window - a few times over.
fn collect(browser: *browser_mod.Browser) !void {
    for (0..6) |_| {
        const page = browser.current_context orelse return error.NoPage;
        try page.runScript("TestUtils.gc(); TestUtils.gc();");
        _ = try browser.runEventLoopBlocking(20);
    }
}

const Reading = struct {
    popups: usize,
    contexts: usize,

    fn take(browser: *browser_mod.Browser) !Reading {
        const agent = browser.getAgent() orelse return error.NoAgent;
        return .{
            .popups = dom.auxiliary_navigables.count(browser.scope),
            .contexts = engine.heapStatistics(agent).realm_count,
        };
    }
};

fn openHost() !*browser_mod.Browser {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    errdefer browser.deinit();
    try browser.navigate("about:blank", .window);
    const page = browser.current_context orelse return error.NoPage;
    try page.loadHTML("<!doctype html><title>host</title><body>", .{ .base_url = "http://example.test/host" });
    try until(browser, "document.readyState === 'complete'");
    return browser;
}

const n = 6;

/// What each popup's or frame's realm does with adoptedStyleSheets before
/// it goes. Each is evaluated in that realm, so its sheets' constructor
/// document is the realm's own document.
const Adoption = enum {
    /// Its document's and a shadow root's arrays made, and left empty: the
    /// control.
    empty_arrays,
    /// A constructed sheet adopted by its document through the attribute's
    /// setter (WebIDL's "set the length to 0, then set each indexed value").
    document_setter,
    /// A constructed sheet pushed onto a shadow root's array (the proxy's
    /// set trap).
    shadow_root_push,

    fn script(self: Adoption) []const u8 {
        return switch (self) {
            .empty_arrays => "document.adoptedStyleSheets; document.body.attachShadow({ mode: 'open' }).adoptedStyleSheets; 0",
            .document_setter => "document.adoptedStyleSheets = [new CSSStyleSheet()]; 0",
            .shadow_root_push => "document.body.attachShadow({ mode: 'open' }).adoptedStyleSheets.push(new CSSStyleSheet()); 0",
        };
    }
};

const Close = enum { by_script, by_host };

/// `n` popups, each adopting as `adoption` says, then closed - by its own
/// window.close() or by the host's Close Window - and every reference to it
/// dropped: the records and the native contexts go back to what they were
/// before.
fn closedPopups(comptime adoption: Adoption, comptime how: Close) !void {
    const browser = try openHost();
    defer browser.deinit();
    const page = browser.current_context orelse return error.NoPage;
    // A first round, so that what one popup makes once (tables, caches) is
    // made before the reading.
    try popupRound(browser, page, adoption, how, 1);
    try collect(browser);
    const before = try Reading.take(browser);
    try popupRound(browser, page, adoption, how, n);
    try collect(browser);
    const after = try Reading.take(browser);
    std.debug.print("{d} popups ({s}, closed {s}): popup records {d} -> {d}, native contexts {d} -> {d}\n", .{
        n,              @tagName(adoption), @tagName(how),
        before.popups,  after.popups,       before.contexts,
        after.contexts,
    });
    try testing.expectEqual(before.popups, after.popups);
    try testing.expectEqual(before.contexts, after.contexts);
}

fn popupRound(browser: *browser_mod.Browser, page: *browser_mod.Context, comptime adoption: Adoption, comptime how: Close, count: usize) !void {
    var script_buf: [512]u8 = undefined;
    const open = try std.fmt.bufPrint(&script_buf,
        \\globalThis.popups = [];
        \\for (let i = 0; i < {d}; i++) popups.push(window.open('about:blank', '_blank'));
        \\globalThis.adopted = popups.map(w => w.eval("{s}")).length;
    , .{ count, adoption.script() });
    try page.runScript(open);
    var cond_buf: [64]u8 = undefined;
    try until(browser, try std.fmt.bufPrint(&cond_buf, "globalThis.adopted === {d}", .{count}));
    switch (how) {
        .by_script => {
            try page.runScript("for (const w of popups) w.close();");
            try until(browser, "popups.every(w => w.closed)");
            // close() queues the definitely close; let it run.
            _ = try browser.runEventLoopBlocking(50);
        },
        .by_host => {
            // WebDriver's Close Window, as the WPT runner closes the windows
            // a file left open: HTML "close a top-level traversable".
            var ids: [n + 2]u64 = undefined;
            const open_count = browser.traversableIds(&ids);
            const host = browser.hostTraversableId();
            for (ids[0..@min(open_count, ids.len)]) |id| {
                if (host != null and id == host.?) continue;
                try browser.closeTraversable(id);
            }
            try until(browser, "popups.every(w => w.closed)");
        },
    }
    try page.runScript("globalThis.popups = null;");
}

/// `n` iframes, each adopting as `adoption` says in its own realm, then
/// removed (HTML "destroy a child navigable": the frame's realm is
/// detached) and every reference to it dropped: the native contexts go back
/// to what they were before.
fn removedFrames(comptime adoption: Adoption) !void {
    const browser = try openHost();
    defer browser.deinit();
    const page = browser.current_context orelse return error.NoPage;
    try frameRound(page, adoption, 1);
    try collect(browser);
    const before = try Reading.take(browser);
    try frameRound(page, adoption, n);
    try collect(browser);
    const after = try Reading.take(browser);
    std.debug.print("{d} frames ({s}, removed): native contexts {d} -> {d}\n", .{ n, @tagName(adoption), before.contexts, after.contexts });
    try testing.expectEqual(before.contexts, after.contexts);
}

fn frameRound(page: *browser_mod.Context, comptime adoption: Adoption, count: usize) !void {
    var script_buf: [512]u8 = undefined;
    const run = try std.fmt.bufPrint(&script_buf,
        \\(() => {{
        \\  for (let i = 0; i < {d}; i++) {{
        \\    const f = document.createElement('iframe');
        \\    document.body.append(f);
        \\    f.contentWindow.eval("{s}");
        \\    f.remove();
        \\  }}
        \\}})();
    , .{ count, adoption.script() });
    try page.runScript(run);
}

fn closedPopupsTest(comptime adoption: Adoption, comptime how: Close) fn () anyerror!void {
    return struct {
        fn body() !void {
            try closedPopups(adoption, how);
        }
    }.body;
}

fn removedFramesTest(comptime adoption: Adoption) fn () anyerror!void {
    return struct {
        fn body() !void {
            try removedFrames(adoption);
        }
    }.body;
}

test "closed popups whose adoptedStyleSheets arrays stayed empty leave no record and no native context (the control)" {
    try onFreshThread(closedPopupsTest(.empty_arrays, .by_script));
}

test "popups whose document adopted a constructed sheet, closed by their own window.close(), leave no record and no native context" {
    try onFreshThread(closedPopupsTest(.document_setter, .by_script));
}

test "popups whose document adopted a constructed sheet, closed by the host's Close Window, leave no record and no native context" {
    try onFreshThread(closedPopupsTest(.document_setter, .by_host));
}

test "popups whose shadow root adopted a constructed sheet, closed by their own window.close(), leave no record and no native context" {
    try onFreshThread(closedPopupsTest(.shadow_root_push, .by_script));
}

test "popups whose shadow root adopted a constructed sheet, closed by the host's Close Window, leave no record and no native context" {
    try onFreshThread(closedPopupsTest(.shadow_root_push, .by_host));
}

test "removed frames whose adoptedStyleSheets arrays stayed empty leave no native context (the control)" {
    try onFreshThread(removedFramesTest(.empty_arrays));
}

test "removed frames whose document adopted a constructed sheet leave no native context" {
    try onFreshThread(removedFramesTest(.document_setter));
}

test "removed frames whose shadow root adopted a constructed sheet leave no native context" {
    try onFreshThread(removedFramesTest(.shadow_root_push));
}

// ============================================================================
// While the array is reachable, its backing list keeps its sheets
// ============================================================================
//
// The backing list is the array's own: it keeps each sheet - the very
// wrapper script adopted, expandos and all - for as long as anything reaches
// the array, whatever else script drops. These pin that through collections.

fn keptThroughCollections(comptime setup: []const u8, comptime check: []const u8) !void {
    const browser = try openHost();
    defer browser.deinit();
    const page = browser.current_context orelse return error.NoPage;
    try page.runScript(setup ++ " TestUtils.gc(); TestUtils.gc();");
    try collect(browser);
    try until(browser, check);
}

test "a document's adopted sheet nothing else references keeps its wrapper through collections" {
    try onFreshThread(struct {
        fn body() !void {
            try keptThroughCollections(
                \\(() => { const s = new CSSStyleSheet(); s.replaceSync('#x { color: green }'); s.expando = 'kept'; document.adoptedStyleSheets = [s]; })();
            , "document.adoptedStyleSheets.length === 1 && document.adoptedStyleSheets[0].expando === 'kept' && document.adoptedStyleSheets[0].cssRules.length === 1");
        }
    }.body);
}

test "an adoptedStyleSheets array script keeps after its shadow root is dropped keeps its sheets' wrappers through collections" {
    try onFreshThread(struct {
        fn body() !void {
            try keptThroughCollections(
                \\(() => {
                \\  const host = document.createElement('div');
                \\  document.body.append(host);
                \\  const root = host.attachShadow({ mode: 'open' });
                \\  const a = new CSSStyleSheet(); a.expando = 'a';
                \\  const b = new CSSStyleSheet(); b.expando = 'b';
                \\  root.adoptedStyleSheets = [a];
                \\  root.adoptedStyleSheets.push(b);
                \\  globalThis.kept = root.adoptedStyleSheets;
                \\  host.remove();
                \\})();
            , "kept.length === 2 && kept[0].expando === 'a' && kept[1].expando === 'b' && kept[1] instanceof CSSStyleSheet");
        }
    }.body);
}

// ============================================================================
// The backing list's two halves agree after every operation
// ============================================================================
//
// An ObservableArray<CSSStyleSheet>'s backing list is kept twice by the V8
// adapter: its JavaScript values in a V8 Array (the edge that keeps each
// wrapper), and its platform objects natively, which the owner's `changed`
// hook (the style engine's records) and engine.observableArrayItems (CDP's
// DOM agents) read. Random operations through every trap path - an index
// set or append, push, pop, a length write, delete of the last index, the
// attribute's setter, and the Array.prototype methods built on them (splice,
// unshift, reverse, sort, fill, copyWithin), with a foreign sheet now and
// then whose set steps throw NotAllowedError partway - on a document's array
// and a shadow root's; after each, script's view of each array, its native
// platform objects and the style engine's records must be the same list.
// (media2's method: a seeded generator, a check after every step.)

fn randomArrayOperations(seed: u32) !void {
    const browser = try openHost();
    defer browser.deinit();
    const page = browser.current_context orelse return error.NoPage;
    var setup_buf: [3072]u8 = undefined;
    const setup = try std.fmt.bufPrint(&setup_buf,
        \\let seed = {d};
        \\const random = n => {{ seed = (Math.imul(seed, 1103515245) + 12345) >>> 0; return (seed >>> 8) % n; }};
        \\const sheets = [0, 1, 2, 3, 4].map(k => new CSSStyleSheet({{ media: 'm' + k }}));
        \\const frame = document.createElement('iframe');
        \\document.body.append(frame);
        \\const foreign = new frame.contentWindow.CSSStyleSheet({{ media: 'foreign' }});
        \\const host = document.createElement('div');
        \\host.id = 'host';
        \\document.body.append(host);
        \\const owners = [document, host.attachShadow({{ mode: 'open' }})];
        \\const pick = () => random(12) === 0 ? foreign : sheets[random(sheets.length)];
        \\const ops = [
        \\  a => {{ a[random(a.length + 1)] = pick(); }},
        \\  a => {{ a.push(pick()); }},
        \\  a => {{ a.pop(); }},
        \\  a => {{ a.length = random(a.length + 1); }},
        \\  a => {{ if (a.length) delete a[a.length - 1]; }},
        \\  (a, o) => {{ const v = []; for (let i = random(5); i > 0; i--) v.push(pick()); o.adoptedStyleSheets = v; }},
        \\  a => {{ a.splice(random(a.length + 1), random(3), ...(random(2) ? [pick()] : [])); }},
        \\  a => {{ a.unshift(pick()); }},
        \\  a => {{ a.reverse(); }},
        \\  a => {{ a.sort((x, y) => x.media.mediaText < y.media.mediaText ? -1 : x.media.mediaText > y.media.mediaText ? 1 : 0); }},
        \\  a => {{ a.length = a.length; }},
        \\  a => {{ a.fill(pick()); }},
        \\  a => {{ a.copyWithin(0, random(a.length + 1)); }},
        \\  a => {{ if (a.length > 6) a.length = 2; }},
        \\];
        \\// By index: Array.prototype.map asks HasProperty first, and the array
        \\// has no `has` trap yet (WebIDL 3.10.5; queued separately), so map
        \\// skips every element.
        \\globalThis.view = which => {{ const a = owners[which].adoptedStyleSheets; const out = []; for (let i = 0; i < a.length; i++) out.push(a[i].media.mediaText); return out.join(','); }};
        \\globalThis.step = () => {{
        \\  const which = random(2);
        \\  const o = owners[which];
        \\  const op = random(ops.length);
        \\  try {{ ops[op](o.adoptedStyleSheets, o); }} catch (e) {{
        \\    if (e.name !== 'NotAllowedError' && e.name !== 'TypeError') throw e;
        \\  }}
        \\  return which + ':' + op;
        \\}};
        \\view(0) + view(1);
    , .{seed});
    try page.runScript(setup);
    const document = page.document_instance.?;
    const host = (try interfaces.Document.call_getElementById(document, runtime.DOMString.initInterned("host"))).?;
    const root = (try interfaces.Element.get_shadowRoot(host)).?;
    const owner_instances = [_]*runtime.Instance{ document, root };
    for (0..300) |step| {
        const done = try page.evaluateScriptToString("step()", testing.allocator);
        defer testing.allocator.free(done);
        for (owner_instances, 0..) |owner, which| {
            var view_buf: [16]u8 = undefined;
            const script_view = try page.evaluateScriptToString(try std.fmt.bufPrint(&view_buf, "view({d})", .{which}), testing.allocator);
            defer testing.allocator.free(script_view);
            // The native platform objects (engine.observableArrayItems).
            var items: std.ArrayList(*runtime.Instance) = .empty;
            defer items.deinit(testing.allocator);
            try dom.style.adopted.sheetsOf(owner, testing.allocator, &items);
            var native: std.ArrayList(u8) = .empty;
            defer native.deinit(testing.allocator);
            for (items.items, 0..) |item, i| {
                if (i != 0) try native.append(testing.allocator, ',');
                try native.appendSlice(testing.allocator, dom.style.hooks.sheetRecordOf(item).?.media_text);
            }
            // The style engine's records (the `changed` hook's view).
            var records: std.ArrayList(u8) = .empty;
            defer records.deinit(testing.allocator);
            if (dom.style.hooks.adoptedSheetsOf(owner)) |adopted| for (adopted.records.items, 0..) |record, i| {
                if (i != 0) try records.append(testing.allocator, ',');
                try records.appendSlice(testing.allocator, record.media_text);
            };
            if (!std.mem.eql(u8, script_view, native.items) or !std.mem.eql(u8, script_view, records.items)) {
                std.debug.print("seed {d} step {d} ({s}) owner {d}: script [{s}] native [{s}] records [{s}]\n", .{ seed, step, done, which, script_view, native.items, records.items });
                return error.HalvesDisagree;
            }
        }
    }
}

fn randomArrayOperationsTest(comptime seed: u32) fn () anyerror!void {
    return struct {
        fn body() !void {
            try randomArrayOperations(seed);
        }
    }.body;
}

test "random adoptedStyleSheets operations leave script's view, the native platform objects and the style engine's records one list (seed 1)" {
    try onFreshThread(randomArrayOperationsTest(1));
}

test "random adoptedStyleSheets operations leave script's view, the native platform objects and the style engine's records one list (seed 20261129)" {
    try onFreshThread(randomArrayOperationsTest(20261129));
}

test "random adoptedStyleSheets operations leave script's view, the native platform objects and the style engine's records one list (seed 424242)" {
    try onFreshThread(randomArrayOperationsTest(424242));
}
