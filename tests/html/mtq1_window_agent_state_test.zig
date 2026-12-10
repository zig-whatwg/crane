//! A Browser's tabs, popups and frames take the similar-origin window agent
//! HTML gives them (GH #162, lane mtq1): one microtask queue per window agent
//! ("obtain a similar-origin window agent": the browsing context group's
//! agent cluster for the document's site), and the window agent's own
//! mutation observer state (DOM 4.3: "each similar-origin window agent has a
//! mutation observer microtask queued ... pending mutation observers ...
//! signal slots"; Blink's MutationObserverAgentData, a Supplement<Agent>).
//!
//! Before, every Window realm of a Browser shared the engine agent's one
//! queue and one mutation observer state: a checkpoint a termination ended
//! discarded every tab's jobs, and one tab's notify microtask, queued and
//! then discarded, kept every other tab's observers from being notified.
//!
//! The tabs (lane inst2's fixture): the host page at http://localhost/host.html;
//! a popup it opens (same origin, same browsing context group: its window
//! agent); a same-site frame (its window agent) and a cross-site frame (a
//! window agent of its own); a tab the host opens at the same origin (a new
//! browsing context group: a window agent of its own). The checkpoint is
//! aborted from inside itself (a builtin the microtask calls), so nothing
//! here depends on timing.
const std = @import("std");
const testing = std.testing;
const runtime = @import("runtime");
const engine = @import("engine");
const interfaces = @import("interfaces");
const dom = @import("dom");
const fixture_mod = @import("inst2_tabs_fixture.zig");

const Fixture = fixture_mod.Fixture;
const BrowsingContext = fixture_mod.BrowsingContext;

/// `abortAgent()`: engine.abortRunningScript on the agent, as a script
/// deadline does.
fn abortSteps(data: ?*anyopaque, _: []const runtime.JSValue) runtime.EngineError!runtime.JSValue {
    engine.abortRunningScript(@ptrCast(@alignCast(data.?)));
    return .undefined;
}

fn realmOf(bc: *BrowsingContext) !runtime.Context {
    return fixture_mod.activeRealm(bc) orelse error.NoRealm;
}

/// Run `source` in `realm`; what it throws (a termination included) is
/// ignored.
fn run(realm: runtime.Context, source: []const u8) void {
    const answer = fixture_mod.evaluateIn(realm, source) catch return;
    testing.allocator.free(answer);
}

fn expectIn(realm: runtime.Context, source: []const u8, expected: []const u8) !void {
    const answer = try fixture_mod.evaluateIn(realm, source);
    defer testing.allocator.free(answer);
    if (!std.mem.eql(u8, answer, expected)) std.debug.print("{s}\n  expected: {s}\n  got:      {s}\n", .{ source, expected, answer });
    try testing.expectEqualStrings(expected, answer);
}

/// The host page's frame that shows a loaded document at `url`.
fn loadedFrame(fixture: *Fixture, host: *BrowsingContext, comptime url: []const u8) !*BrowsingContext {
    var turns: usize = 0;
    while (turns < 500) : (turns += 1) {
        for (host.children.items) |frame| {
            const realm = fixture_mod.activeRealm(frame) orelse continue;
            if (try fixture_mod.isTrue(realm, "document.readyState === 'complete' && location.href === '" ++ url ++ "'")) return frame;
        }
        try fixture.turn(10);
    }
    return error.TimedOut;
}

/// A tab the host opens at `url`, loaded.
fn hostOpenedTab(fixture: *Fixture, comptime url: []const u8, comptime path: []const u8) !*BrowsingContext {
    const id = try fixture.browser.createTab(.{ .url = url });
    var turns: usize = 0;
    while (turns < 500) : (turns += 1) {
        if (fixture.tab(id)) |bc| if (try fixture.shows(bc, path)) return bc;
        try fixture.turn(10);
    }
    return error.TimedOut;
}

test "a checkpoint a termination ends discards only its window agent's jobs: a host-opened tab's and a cross-site frame's run after, a popup's and a same-site frame's went with it" {
    const fixture = try Fixture.start(testing.allocator);
    defer fixture.stop();
    const host = try fixture.hostTab();
    const popup = try realmOf(try fixture.openTab("globalThis.p = window.open('/page.html', 'p1'); true", "/page.html"));
    try fixture.run(host, "globalThis.same = document.createElement('iframe'); same.src = '/page.html'; document.body.appendChild(same); true");
    const same_site = try realmOf(try loadedFrame(fixture, host, "http://localhost/page.html"));
    // Another site, and a potentially trustworthy one (a loopback address),
    // so that the secure host page may frame it (no mixed content).
    try fixture.run(host, "globalThis.cross = document.createElement('iframe'); cross.src = 'http://127.0.0.1/page.html'; document.body.appendChild(cross); true");
    const cross_site = try realmOf(try loadedFrame(fixture, host, "http://127.0.0.1/page.html"));
    const other_tab = try realmOf(try hostOpenedTab(fixture, "http://localhost/other.html", "/other.html"));
    const host_realm = try realmOf(host);
    const agent = fixture.browser.getAgent() orelse return error.NoAgent;

    var abort_function: runtime.BuiltinFunction = .{ .steps = abortSteps, .data = agent };
    try engine.defineBuiltinFunction(host_realm, "abortAgent", 0, &abort_function);
    // A script of the host page stays open, so nothing checkpoints until its
    // clean up: the job that aborts is queued first, then a job of each.
    const scope = try engine.prepareToRunScript(host_realm);
    run(host_realm, "queueMicrotask(() => { abortAgent(); for (;;) {} });");
    for ([_]runtime.Context{ popup, same_site, cross_site, other_tab }) |realm| {
        run(realm, "queueMicrotask(() => { globalThis.ran = 'yes'; });");
    }
    // The host page's clean up runs its window agent's checkpoint, which the
    // abort ends.
    engine.cleanUpAfterRunningScript(scope);
    engine.resumeScripts(agent);
    // The event loop's checkpoint, at its task's end: every window agent's.
    try engine.performMicrotaskCheckpoint(agent);

    try expectIn(other_tab, "String(globalThis.ran)", "yes");
    try expectIn(cross_site, "String(globalThis.ran)", "yes");
    // The host page's window agent's - as Chrome loses them.
    try expectIn(popup, "String(globalThis.ran)", "undefined");
    try expectIn(same_site, "String(globalThis.ran)", "undefined");
}

test "an opener and its popup are one window agent: their jobs run in one queue, in the order they were queued" {
    const fixture = try Fixture.start(testing.allocator);
    defer fixture.stop();
    const host = try fixture.hostTab();
    _ = try fixture.openTab("globalThis.p = window.open('/page.html', 'p1'); true", "/page.html");
    // The script's clean up runs its window agent's queue: the popup's job
    // between the opener's two.
    try fixture.run(host,
        \\globalThis.log = [];
        \\Promise.resolve().then(() => log.push('1'));
        \\p.Promise.resolve().then(new p.Function('opener.log.push("p")'));
        \\Promise.resolve().then(() => log.push('2'));
        \\true
    );
    try fixture.expect(host, "log.join()", "1,p,2");
}

test "a window agent's mutation observers are notified though another window agent's notify was discarded with its aborted checkpoint" {
    const fixture = try Fixture.start(testing.allocator);
    defer fixture.stop();
    const host = try fixture.hostTab();
    const other_tab = try realmOf(try hostOpenedTab(fixture, "http://localhost/other.html", "/other.html"));
    const host_realm = try realmOf(host);
    const agent = fixture.browser.getAgent() orelse return error.NoAgent;

    var abort_function: runtime.BuiltinFunction = .{ .steps = abortSteps, .data = agent };
    try engine.defineBuiltinFunction(host_realm, "abortAgent", 0, &abort_function);
    const scope = try engine.prepareToRunScript(host_realm);
    // The host page's notify microtask is queued behind the job that aborts.
    run(host_realm,
        \\globalThis.seen = 0;
        \\globalThis.node = document.createTextNode('a');
        \\new MutationObserver(() => { seen++; }).observe(node, { characterData: true });
        \\queueMicrotask(() => { abortAgent(); for (;;) {} });
        \\node.data = 'b';
    );
    // The other tab's mutation, while that notify is still queued: its own
    // window agent queues its own.
    run(other_tab,
        \\globalThis.seen = 0;
        \\globalThis.node = document.createTextNode('a');
        \\new MutationObserver(() => { seen++; }).observe(node, { characterData: true });
        \\node.data = 'b';
    );
    engine.cleanUpAfterRunningScript(scope);
    engine.resumeScripts(agent);
    try engine.performMicrotaskCheckpoint(agent);
    try expectIn(other_tab, "String(seen)", "1");
    // And it is notified of its next mutation too.
    run(other_tab, "node.data = 'c';");
    try expectIn(other_tab, "String(seen)", "2");
}

test "native code with one tab's realm current queues another tab's mutation observer notify in that other tab's window agent: it runs at that agent's checkpoint though the first's was aborted" {
    const fixture = try Fixture.start(testing.allocator);
    defer fixture.stop();
    const host = try fixture.hostTab();
    const other = try hostOpenedTab(fixture, "http://localhost/other.html", "/other.html");
    const other_tab = try realmOf(other);
    const host_realm = try realmOf(host);
    const agent = fixture.browser.getAgent() orelse return error.NoAgent;

    try fixture.run(other, "globalThis.seen = 0; new MutationObserver(() => { seen++; }).observe(document.body, { attributes: true }); true");
    var abort_function: runtime.BuiltinFunction = .{ .steps = abortSteps, .data = agent };
    try engine.defineBuiltinFunction(host_realm, "abortAgent", 0, &abort_function);
    // The host page's realm is current - a script of it stays open - and
    // its job that aborts is queued first.
    const scope = try engine.prepareToRunScript(host_realm);
    run(host_realm, "queueMicrotask(() => { abortAgent(); for (;;) {} });");
    // Native code mutates the other tab's document meanwhile: its record's
    // notify is the other tab's window agent's, wherever the current realm is.
    const document: *runtime.Instance = @ptrCast(@alignCast(other.getActiveDocument() orelse return error.NoDocument));
    const body = (try interfaces.Document.get_body(document)) orelse return error.NoBody;
    try interfaces.Element.call_setAttribute(body, runtime.DOMString.initInterned("data-mutated"), .{ .domstring = runtime.DOMString.initInterned("1") });
    // The host page's window agent's checkpoint, aborted.
    engine.cleanUpAfterRunningScript(scope);
    engine.resumeScripts(agent);
    // The other tab's own checkpoint (its script's clean up) notifies it.
    run(other_tab, "0");
    try expectIn(other_tab, "String(seen)", "1");
}

/// The one listed script of type `invoker_type` in `document`'s frames since
/// `before`; null when there is none yet.
fn onlyScriptSince(document: *runtime.Instance, before: usize, invoker_type: dom.frame_timing.InvokerType) !?dom.frame_timing.ScriptTimingInfo {
    const frames = dom.frame_timing.completedFrames(document);
    var found: ?dom.frame_timing.ScriptTimingInfo = null;
    for (frames[@min(before, frames.len)..]) |frame| {
        for (frame.scripts) |script| {
            if (script.invoker_type != invoker_type) continue;
            if (found != null) return error.MoreThanOneScript;
            found = script;
        }
    }
    return found;
}

test "the event loop's checkpoint runs the host's after-checkpoint steps once, after every window agent's queue: a second window agent's resolve-promise script closes after its reaction ran" {
    const fixture = try Fixture.start(testing.allocator);
    defer fixture.stop();
    _ = try fixture.hostTab();
    // A window agent of its own, listed after the host page's: its queue
    // runs after the default one and the host page's at a task's end.
    const other = try hostOpenedTab(fixture, "http://localhost/other.html", "/other.html");
    const document: *runtime.Instance = @ptrCast(@alignCast(other.getActiveDocument() orelse return error.NoDocument));
    const before = dom.frame_timing.completedFrames(document).len;
    // Long Animation Frames: a WebIDL promise resolved from a task opens a
    // resolve-promise script, which "perform a microtask checkpoint" step 8
    // finishes - after the reaction (busy 60 ms) ran in this window agent's
    // queue, not at the end of an earlier queue's checkpoint.
    try fixture.run(other,
        \\globalThis.done = false;
        \\globalThis.busy = (ms) => { const t = performance.now(); while (performance.now() - t < ms) {} };
        \\navigator.permissions.query({ name: 'geolocation' }).then(() => { busy(60); done = true; });
        \\true
    );
    try fixture.waitFor(other, "done === true");
    var turns: usize = 0;
    const script = while (turns < 200) : (turns += 1) {
        if (try onlyScriptSince(document, before, .resolve_promise)) |found| break found;
        try fixture.turn(10);
    } else return error.NoScript;
    const span_ms = @as(f64, @floatFromInt(script.end_ns - script.start_ns)) / std.time.ns_per_ms;
    if (span_ms < 59) std.debug.print("the resolve-promise script closed after {d:.1} ms\n", .{span_ms});
    try testing.expect(span_ms >= 59);
}
