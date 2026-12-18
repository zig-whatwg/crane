//! An observer callback the host's abort ends logs no warning (GitHub #612,
//! lane abort1, [ruling abort1-1]): IntersectionObserver and
//! MutationObserver logged "invoking ... callback failed: OperationFailed"
//! at warn level whenever an abort ended their callback - a navigation away
//! from a hung page, DevTools Runtime.terminateExecution, a script deadline,
//! the Browser's own stop - as if the callback had failed. The engine now
//! answers such a call `error.ScriptAborted`, which they log at debug; a
//! real failure still warns.
//!
//! The abort here is `abortAgent()`, a builtin that asks
//! engine.abortRunningScript, called from inside the callback it ends (then
//! a loop the termination ends at its next interrupt check). The warnings
//! are the runner's count by scope (`@import("root").logs`).
//!
//! A callback that throws is reported, as before - HTML "report an
//! exception", here window.onerror - and logs nothing either: its exception
//! is the page's, not a failure of the observer.
//!
//! Each test runs on a thread of its own.
const std = @import("std");
const testing = std.testing;
const runtime = @import("runtime");
const engine = @import("engine");
const Browser = @import("browser").Browser;
const loop_settle = @import("loop_settle.zig");

const logs = @import("root").logs;

const page_url = "http://abort1.test/";

fn onThread(comptime body: fn () anyerror!void) !void {
    const Run = struct {
        fn run(result: *anyerror!void) void {
            result.* = body();
        }
    };
    var result: anyerror!void = {};
    const thread = try std.Thread.spawn(.{ .stack_size = 16 * 1024 * 1024 }, Run.run, .{&result});
    thread.join();
    try result;
}

fn openBrowser() !*Browser {
    const browser = try Browser.init(testing.allocator, .{ .snapshot_path = "" });
    errdefer browser.deinit();
    try browser.navigateWithOptions(page_url, .window, .{ .skip_load = true });
    const page = browser.current_context orelse return error.NoPage;
    try page.loadHTML("<!doctype html><body><div id=target style='width: 10px; height: 10px'></div>", .{ .base_url = page_url });
    try loop_settle.settle(browser);
    return browser;
}

fn ignoreReport(_: ?*anyopaque, _: *const engine.ErrorInfo) void {}

fn answer(realm: runtime.Context, source: []const u8) ![]u8 {
    return engine.evaluateClassicScriptToString(realm, .{ .utf8 = source }, "", null, testing.allocator, .{ .report = ignoreReport });
}

fn expectAnswer(realm: runtime.Context, source: []const u8, want: []const u8) !void {
    const got = try answer(realm, source);
    defer testing.allocator.free(got);
    if (!std.mem.eql(u8, want, got)) std.debug.print("{s}\n  answered {s}\n", .{ source, got });
    try testing.expectEqualStrings(want, got);
}

/// `abortAgent()`: engine.abortRunningScript on the agent - the abort a
/// script deadline and a worker's end ask.
fn abortSteps(data: ?*anyopaque, _: []const runtime.JSValue) runtime.EngineError!runtime.JSValue {
    engine.abortRunningScript(@ptrCast(@alignCast(data.?)));
    return .undefined;
}

/// `interruptAgent()`: the abort DevTools' Runtime.terminateExecution and a
/// navigation away from a hung page ask (BrowserHost): an interrupt
/// (engine.requestInterrupt), whose callback aborts the script it
/// interrupted (engine.abortInterruptedScript) at the script's next
/// interrupt check - the loop after the call.
fn interruptSteps(data: ?*anyopaque, _: []const runtime.JSValue) runtime.EngineError!runtime.JSValue {
    engine.requestInterrupt(@ptrCast(@alignCast(data.?)), abortInterrupted, null);
    return .undefined;
}

fn abortInterrupted(agent: *engine.Agent, _: ?*anyopaque) callconv(.c) void {
    engine.abortInterruptedScript(agent);
}

/// The two aborts a test's callbacks ask, defined on `realm`'s global. The
/// records are BORROWED by the realm: they live as long as the Browser.
const Aborts = struct {
    abort: runtime.BuiltinFunction,
    interrupt: runtime.BuiltinFunction,

    fn define(self: *Aborts, realm: runtime.Context, agent: *engine.Agent) !void {
        self.* = .{
            .abort = .{ .steps = abortSteps, .data = agent },
            .interrupt = .{ .steps = interruptSteps, .data = agent },
        };
        try engine.defineBuiltinFunction(realm, "abortAgent", 0, &self.abort);
        try engine.defineBuiltinFunction(realm, "interruptAgent", 0, &self.interrupt);
    }
};

/// The warnings logged so far by the two observers' scopes.
const Warnings = struct {
    intersection: usize,
    mutation: usize,

    fn now() Warnings {
        return .{ .intersection = logs.warnings(.intersection_observer), .mutation = logs.warnings(.mutation_observer) };
    }

    fn expectNoneSince(before: Warnings) !void {
        const after = now();
        if (after.intersection != before.intersection or after.mutation != before.mutation) {
            std.debug.print("warnings: intersection_observer {d} -> {d}, mutation_observer {d} -> {d}\n", .{ before.intersection, after.intersection, before.mutation, after.mutation });
        }
        try testing.expectEqual(before.intersection, after.intersection);
        try testing.expectEqual(before.mutation, after.mutation);
    }
};

/// The MutationObserver's callback, which `ask` ends: the notify microtask
/// the mutation queues runs at this script's checkpoint, and the abort ends
/// the callback there. Then the IntersectionObserver's: the rendering
/// update's notify task invokes it, and the abort ends it there. After
/// each, the page runs script.
fn abortObserverCallbacks(browser: *Browser, comptime ask: []const u8) !void {
    const realm = browser.getRealm() orelse return error.NoRealm;
    const agent = browser.getAgent() orelse return error.NoAgent;
    const ends = " " ++ ask ++ "(); for (;;) {} ";
    if (answer(realm, "globalThis.text = document.createTextNode('a');\n" ++
        "document.body.append(text);\n" ++
        "globalThis.mo = new MutationObserver(() => {" ++ ends ++ "});\n" ++
        "mo.observe(text, { characterData: true });\n" ++
        "text.data = 'b';\n" ++
        "'mutated'")) |got| testing.allocator.free(got) else |_| {}
    engine.resumeScripts(agent);
    try expectAnswer(realm, "mo.disconnect(); text.remove(); 'after the mutation observer ' + (6 * 7)", "after the mutation observer 42");

    try expectAnswer(realm, "globalThis.io = new IntersectionObserver(() => {" ++ ends ++ "});\n" ++
        "io.observe(document.getElementById('target'));\n" ++
        "'observing'", "observing");
    try loop_settle.settle(browser);
    engine.resumeScripts(agent);
    try expectAnswer(realm, "io.disconnect(); 'after the intersection observer ' + (6 * 7)", "after the intersection observer 42");
}

fn abortedCallbacksWarnNothing() !void {
    const browser = try openBrowser();
    defer browser.deinit();
    var aborts: Aborts = undefined;
    try aborts.define(browser.getRealm() orelse return error.NoRealm, browser.getAgent() orelse return error.NoAgent);
    const before = Warnings.now();
    // Runtime.terminateExecution's and a navigation's abort, then a script
    // deadline's.
    try abortObserverCallbacks(browser, "interruptAgent");
    try abortObserverCallbacks(browser, "abortAgent");
    try Warnings.expectNoneSince(before);
}

test "abort1: an IntersectionObserver or MutationObserver callback the host's abort ends logs no warning, and the page runs script after" {
    try onThread(abortedCallbacksWarnNothing);
}

fn throwingCallbacksReport() !void {
    const browser = try openBrowser();
    defer browser.deinit();
    const realm = browser.getRealm() orelse return error.NoRealm;
    const before = Warnings.now();

    try expectAnswer(realm,
        \\globalThis.reported = [];
        \\window.onerror = (message) => { reported.push(message); };
        \\globalThis.text = document.createTextNode('a');
        \\document.body.append(text);
        \\globalThis.mo = new MutationObserver(() => { throw new Error('from the mutation observer'); });
        \\mo.observe(text, { characterData: true });
        \\text.data = 'b';
        \\globalThis.io = new IntersectionObserver(() => { throw new Error('from the intersection observer'); });
        \\io.observe(document.getElementById('target'));
        \\'armed'
    , "armed");
    try loop_settle.settle(browser);
    try expectAnswer(realm, "mo.disconnect(); io.disconnect(); reported.length + ': ' + reported.map(m => m.includes('mutation') ? 'mutation' : m.includes('intersection') ? 'intersection' : m).join(', ')", "2: mutation, intersection");

    try Warnings.expectNoneSince(before);
}

test "abort1: an IntersectionObserver or MutationObserver callback that throws is still reported for its global, and logs no warning" {
    try onThread(throwingCallbacksReport);
}
