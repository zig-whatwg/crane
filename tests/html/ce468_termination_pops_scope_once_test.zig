//! A [CEReactions] scope whose reactions a termination stops is popped once
//! (GH #468). HTML 4.13.7 [CEReactions]: "3. Let queue be the result of
//! popping from this object's relevant agent's custom element reactions
//! stack. 4. Invoke custom element reactions in queue." - one pop per scope,
//! whatever the reactions do; Blink's ~CEReactionsScope calls
//! CustomElementReactionStack::PopInvokingReactions once, then rethrows what
//! its v8::TryCatch holds (ce_reactions_scope.cc).
//!
//! The crash: on real sites a script was terminated (a navigation's abort, an
//! agent's memory limit) while the reactions of a [CEReactions] member ran -
//! Document.importNode called from an accessor setter, its clone's upgrade
//! running the element's constructor. The scope's end runs the reactions
//! under engine.withPendingExceptionSetAside, and the V8 adapter reported the
//! termination that began inside them as error.ExceptionPending, which the
//! driver read as "the steps did not run": it popped the scope a second time
//! (Reactions.deferCurrent), and the assertion that a scope is open failed.
//! Nested one level deeper, the second pop took the enclosing scope's queue.
//!
//! `abortAgent()` is engine.abortRunningScript on the agent, as a navigation's
//! abort or a script deadline asks it; the reaction then spins, so the
//! termination always lands inside the reaction - nothing here depends on
//! timing.
const std = @import("std");
const testing = std.testing;
const runtime = @import("runtime");
const engine = @import("engine");
const html = @import("html");
const Browser = @import("browser").Browser;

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

fn abortSteps(data: ?*anyopaque, _: []const runtime.JSValue) runtime.EngineError!runtime.JSValue {
    engine.abortRunningScript(@ptrCast(@alignCast(data.?)));
    return .undefined;
}

/// A Browser at `url` with an empty document, `abortAgent()` defined on its
/// global (`function` must outlive the Browser's realm).
fn openBrowser(url: []const u8, function: *runtime.BuiltinFunction) !*Browser {
    const browser = try Browser.init(testing.allocator, .{ .snapshot_path = "" });
    errdefer browser.deinit();
    try browser.navigateWithOptions(url, .window, .{ .skip_load = true });
    const page = browser.current_context orelse return error.NoPage;
    try page.loadHTML("<!doctype html><body>", .{ .base_url = url });
    function.* = .{ .steps = abortSteps, .data = browser.getAgent() orelse return error.NoAgent };
    try engine.defineBuiltinFunction(browser.getRealm().?, "abortAgent", 0, function);
    return browser;
}

fn truthy(browser: *Browser, source: []const u8) !bool {
    const held = try browser.evaluateScript(source);
    defer held.release();
    return engine.toBoolean(browser.getRealm().?, held.borrow());
}

/// Run `source`, which a termination ends: it completes with no value.
fn runTerminated(browser: *Browser, source: []const u8) !void {
    if (browser.evaluateScript(source)) |held| {
        held.release();
        return error.ScriptWasNotTerminated;
    } else |_| {}
    engine.resumeScripts(browser.getAgent().?);
}

/// The page's custom element reactions stack is empty again: every scope
/// the terminated script opened was popped, and nothing else was.
fn expectStackEmpty(browser: *Browser) !void {
    const state = html.custom_elements.stateForRealm(browser.getRealm().?) orelse return error.NoAgentState;
    try testing.expectEqual(@as(usize, 0), state.queues.depth);
    try testing.expectEqual(@as(usize, 0), state.queues.frames.len);
}

/// After the termination the page's [CEReactions] members work as before:
/// a reaction a new scope queues runs before that member returns.
fn expectReactionsRunAgain(browser: *Browser) !void {
    try testing.expect(try truthy(browser,
        \\globalThis.connected = 0;
        \\customElements.define('x-after', class extends HTMLElement { connectedCallback() { connected++; } });
        \\document.body.appendChild(document.createElement('x-after'));
        \\connected === 1
    ));
    try expectStackEmpty(browser);
}

const setup =
    \\customElements.define('x-stops', class extends HTMLElement {
    \\  constructor() { super(); abortAgent(); for (;;) {} }
    \\});
    \\globalThis.template = document.createElement('template');
    \\template.innerHTML = '<x-stops></x-stops>';
    \\// What a template-stamping library does: import the content from a setter.
    \\globalThis.holder = { set content(fragment) { document.body.appendChild(document.importNode(fragment, true)); } };
    \\true
;

fn importNodeFromSetter() !void {
    var function: runtime.BuiltinFunction = undefined;
    const browser = try openBrowser("http://ce468-import.test/", &function);
    defer browser.deinit();
    try testing.expect(try truthy(browser, setup));
    // importNode's scope queues the clone's upgrade; its end runs it, and the
    // constructor is terminated.
    try runTerminated(browser, "holder.content = template.content; 'not reached'");
    try expectStackEmpty(browser);
    try expectReactionsRunAgain(browser);
}

test "importNode called from an accessor setter, its clone's upgrade terminated: the scope is popped once" {
    try onThread(importNodeFromSetter);
}

fn nestedInAnOuterReaction() !void {
    var function: runtime.BuiltinFunction = undefined;
    const browser = try openBrowser("http://ce468-nested.test/", &function);
    defer browser.deinit();
    try testing.expect(try truthy(browser, setup));
    // appendChild's scope (depth 1) runs x-outer's connectedCallback, whose
    // importNode (depth 2) is the scope the termination stops: its second
    // pop took appendChild's queue out from under its own end.
    try testing.expect(try truthy(browser,
        \\customElements.define('x-outer', class extends HTMLElement {
        \\  connectedCallback() { holder.content = template.content; }
        \\});
        \\true
    ));
    try runTerminated(browser, "document.body.appendChild(document.createElement('x-outer')); 'not reached'");
    try expectStackEmpty(browser);
    try expectReactionsRunAgain(browser);
}

test "a terminated scope inside an outer scope's reaction pops only itself" {
    try onThread(nestedInAnOuterReaction);
}

fn callbackReactionTerminated() !void {
    var function: runtime.BuiltinFunction = undefined;
    const browser = try openBrowser("http://ce468-callback.test/", &function);
    defer browser.deinit();
    // A callback reaction, not an upgrade: appendChild's scope runs it.
    try testing.expect(try truthy(browser,
        \\customElements.define('x-connect-stops', class extends HTMLElement {
        \\  connectedCallback() { abortAgent(); for (;;) {} }
        \\});
        \\true
    ));
    try runTerminated(browser, "document.body.appendChild(document.createElement('x-connect-stops')); 'not reached'");
    try expectStackEmpty(browser);
    try expectReactionsRunAgain(browser);
}

test "a connectedCallback terminated in appendChild's scope: the scope is popped once" {
    try onThread(callbackReactionTerminated);
}
