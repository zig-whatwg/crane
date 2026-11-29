//! Long Animation Frames §3.2.2 "Long Script Monitoring" from a real page
//! (lane loaf1): each script entry point - a timer handler, an event
//! listener, a WebIDL promise's resolution, a script block, a user callback -
//! is a script timing info of its frame, listed when it ran over 5 ms, with
//! the attribution its steps set; it ends at the microtask checkpoint, so a
//! microtask the script queued counts toward it. §3.2.3: a computed style
//! read from a pending script is that script's forced style duration.
//!
//! The completed frames are read from dom.frame_timing; the timeline's
//! PerformanceLongAnimationFrameTiming and PerformanceScriptTiming entries
//! are read from script.
//!
//! tests/html is one executable: the engine may already be started.

const std = @import("std");
const testing = std.testing;
const runtime = @import("runtime");
const engine = @import("engine");
const dom = @import("dom");
const browser_mod = @import("browser");
const loop_settle = @import("loop_settle.zig");

const page_url = "http://loaf1-scripts.test/page.html";

const busy_script =
    \\<script>globalThis.done = false; globalThis.busy = (ms) => { const t = performance.now(); while (performance.now() - t < ms) {} };</script>
;

fn truthy(browser: *browser_mod.Browser, source: []const u8) !bool {
    const held = try browser.evaluateScript(source);
    defer held.release();
    const realm = browser.getRealm() orelse return error.NoRealm;
    return engine.toBoolean(realm, held.borrow());
}

/// Fails showing what `source` evaluated to when it is not `expected`.
fn expectString(browser: *browser_mod.Browser, source: []const u8, expected: []const u8) !void {
    const context = browser.current_context orelse return error.NoPage;
    const got = try context.evaluateScriptToString(source, testing.allocator);
    defer testing.allocator.free(got);
    try testing.expectEqualStrings(expected, got);
}

fn platformObject(browser: *browser_mod.Browser, source: []const u8) !*runtime.Instance {
    const held = try browser.evaluateScript(source);
    defer held.release();
    const realm = browser.getRealm() orelse return error.NoRealm;
    return engine.convertToPlatformObject(realm, held.borrow()) orelse error.NotAPlatformObject;
}

fn loadPage(browser: *browser_mod.Browser, body: []const u8) !void {
    try browser.navigateWithOptions(page_url, .window, .{ .skip_load = true });
    const context = browser.current_context orelse return error.NoPage;
    const html = try std.mem.concat(testing.allocator, u8, &.{ "<!doctype html>", busy_script, body });
    defer testing.allocator.free(html);
    try context.loadHTML(html, .{ .base_url = page_url });
    try loop_settle.settle(browser);
}

fn run(browser: *browser_mod.Browser, source: []const u8) !void {
    _ = try browser.evaluateScript(source);
    while (!try truthy(browser, "done")) try loop_settle.settle(browser);
}

/// The frames completed since `before`, newest last.
fn framesSince(document: *runtime.Instance, before: usize) []const dom.frame_timing.CompletedFrame {
    const frames = dom.frame_timing.completedFrames(document);
    return frames[@min(before, frames.len)..];
}

/// The one listed script of type `invoker_type` in the frames since
/// `before`; fails when there is none, or more than one.
fn onlyScript(document: *runtime.Instance, before: usize, invoker_type: dom.frame_timing.InvokerType) !dom.frame_timing.ScriptTimingInfo {
    var found: ?dom.frame_timing.ScriptTimingInfo = null;
    for (framesSince(document, before)) |frame| {
        for (frame.scripts) |script| {
            if (script.invoker_type != invoker_type) continue;
            if (found != null) return error.MoreThanOneScript;
            found = script;
        }
    }
    return found orelse error.NoScript;
}

fn spanMs(script: dom.frame_timing.ScriptTimingInfo) f64 {
    return @as(f64, @floatFromInt(script.end_ns - script.start_ns)) / std.time.ns_per_ms;
}

test "a long timer handler is a user-callback script, TimerHandler:setTimeout, located where its function was defined" {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try loadPage(browser, "<script>function named_timer() { busy(60); done = true; }</script>");
    const document = try platformObject(browser, "document");
    const window = try platformObject(browser, "window");
    const before = dom.frame_timing.completedFrames(document).len;

    try run(browser, "setTimeout(named_timer, 0);");
    const script = try onlyScript(document, before, .user_callback);
    try testing.expectEqualStrings("TimerHandler:setTimeout", script.attribution.invoker_name);
    try testing.expectEqualStrings("named_timer", script.attribution.source_function_name);
    // An inline script's functions are located in their document.
    try testing.expectEqualStrings(page_url, script.attribution.source_url);
    try testing.expect(script.attribution.source_char_position > 0);
    try testing.expectEqual(@as(i64, 1), script.attribution.source_line);
    try testing.expect(script.attribution.source_column > 1);
    try testing.expect(spanMs(script) >= 59);
    try testing.expect(script.execution_start_ns == script.start_ns);
    // "Set scriptTimingInfo's window to settings": the page's Window.
    const link = script.window orelse return error.NoWindow;
    try testing.expect(link.isLive() and link.instance == window);
}

test "setInterval's handler is TimerHandler:setInterval, and a string handler has no source location" {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try loadPage(browser, "");
    const document = try platformObject(browser, "document");
    var before = dom.frame_timing.completedFrames(document).len;

    try run(browser, "const id = setInterval(function interval_handler() { clearInterval(id); busy(60); done = true; }, 0);");
    const interval = try onlyScript(document, before, .user_callback);
    try testing.expectEqualStrings("TimerHandler:setInterval", interval.attribution.invoker_name);
    try testing.expectEqualStrings("interval_handler", interval.attribution.source_function_name);

    // A string handler: the timer step's "If handler is a Function" fails,
    // and the classic script it runs is nested in the timer's entry point.
    _ = try browser.evaluateScript("done = false;");
    before = dom.frame_timing.completedFrames(document).len;
    try run(browser, "setTimeout('busy(60); done = true;', 0);");
    const string = try onlyScript(document, before, .user_callback);
    try testing.expectEqualStrings("TimerHandler:setTimeout", string.attribution.invoker_name);
    try testing.expectEqualStrings("", string.attribution.source_url);
    try testing.expectEqual(@as(i64, -1), string.attribution.source_char_position);
}

test "each listener of a message event is an entry point of its own: two long listeners are two scripts of one frame" {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try loadPage(browser, "");
    const document = try platformObject(browser, "document");
    const before = dom.frame_timing.completedFrames(document).len;

    // Both listeners run long, so each is listed whatever the host's load
    // (a short one can pass 5 ms of wall time on a starved host): two
    // entry points, each ended by the checkpoint after its own callback.
    try run(browser,
        \\const channel = new MessageChannel();
        \\channel.port2.addEventListener("message", function first_listener() { busy(30); });
        \\channel.port2.addEventListener("message", function second_listener() { busy(30); done = true; });
        \\channel.port2.start();
        \\channel.port1.postMessage("go");
    );
    var found: usize = 0;
    for (framesSince(document, before)) |frame| {
        var in_frame: usize = 0;
        for (frame.scripts) |script| {
            if (script.invoker_type != .event_listener) continue;
            in_frame += 1;
            try testing.expectEqualStrings("message", script.attribution.event_type);
            // Not a Node: the invoker name is the target's interface's
            // identifier.
            try testing.expectEqualStrings("MessagePort", script.attribution.invoker_name);
            try testing.expect(spanMs(script) >= 29);
        }
        if (in_frame > 0) {
            try testing.expectEqual(@as(usize, 2), in_frame);
            try testing.expectEqualStrings("first_listener", frame.scripts[0].attribution.source_function_name);
            try testing.expectEqualStrings("second_listener", frame.scripts[1].attribution.source_function_name);
        }
        found += in_frame;
    }
    try testing.expectEqual(@as(usize, 2), found);
}

test "a microtask the timer handler queued runs inside its script: the entry ends at the checkpoint" {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try loadPage(browser, "");
    const document = try platformObject(browser, "document");
    const before = dom.frame_timing.completedFrames(document).len;

    // The handler itself is quick; its microtask is long. The script timing
    // info spans both (record timing info for microtask checkpoint).
    try run(browser, "setTimeout(function quick() { queueMicrotask(() => { busy(60); done = true; }); }, 0);");
    const script = try onlyScript(document, before, .user_callback);
    try testing.expectEqualStrings("TimerHandler:setTimeout", script.attribution.invoker_name);
    try testing.expectEqualStrings("quick", script.attribution.source_function_name);
    try testing.expect(spanMs(script) >= 59);
}

test "Blob.text()'s promise, resolved when all its bytes are read (FileAPI), opens a resolve-promise script" {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try loadPage(browser, "");
    const document = try platformObject(browser, "document");
    const before = dom.frame_timing.completedFrames(document).len;

    // FileAPI text(): read all bytes, whose success steps resolve a new
    // promise (WebIDL "resolve a promise") - in a task after the reads, as
    // Blink's ScriptPromiseResolver resolves it ("Blob.text.then").
    try run(browser, "new Blob(['abc']).text().then(() => { busy(60); done = true; });");
    const script = try onlyScript(document, before, .resolve_promise);
    try testing.expectEqualStrings("Promise", script.attribution.invoker_name);
    try testing.expect(spanMs(script) >= 59);
}

test "a WebIDL promise resolved from a task opens a resolve-promise script, named Promise by default" {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try loadPage(browser, "");
    const document = try platformObject(browser, "document");
    const before = dom.frame_timing.completedFrames(document).len;

    // Permissions.query's promise is resolved by a task its steps queue
    // (WebIDL "resolve a promise"; Blob.text() resolves at once, with "a
    // promise resolved with", which opens none).
    try run(browser, "navigator.permissions.query({ name: 'geolocation' }).then(() => { busy(60); done = true; });");
    const script = try onlyScript(document, before, .resolve_promise);
    // The integrator's ruling R1: no creation-time attribution, so the
    // promise's "invoker name when created" is its initial "Promise" and
    // its positions -1.
    try testing.expectEqualStrings("Promise", script.attribution.invoker_name);
    try testing.expectEqualStrings("", script.attribution.source_url);
    try testing.expectEqual(@as(i64, -1), script.attribution.source_line);
    try testing.expect(spanMs(script) >= 59);
}

test "an inline classic script block is a classic-script script at character 0, line 1, column 1 of its document" {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try browser.navigateWithOptions(page_url, .window, .{ .skip_load = true });
    const context = browser.current_context orelse return error.NoPage;
    try context.loadHTML("<!doctype html>" ++ busy_script ++ "<script>busy(60); done = true;</script>", .{ .base_url = page_url });
    while (!try truthy(browser, "done")) try loop_settle.settle(browser);
    try loop_settle.settle(browser);
    const document = try platformObject(browser, "document");

    const script = try onlyScript(document, 0, .classic_script);
    // "Set source url for script block" with the script's exposed source
    // URL: an inline script's base URL, the document's.
    try testing.expectEqualStrings(page_url, script.attribution.source_url);
    try testing.expectEqual(@as(i64, 0), script.attribution.source_char_position);
    try testing.expectEqual(@as(i64, 1), script.attribution.source_line);
    try testing.expectEqual(@as(i64, 1), script.attribution.source_column);
    // "Record classic script execution start time" between its creation and
    // its evaluation: never before the start.
    try testing.expect(script.execution_start_ns >= script.start_ns);
    try testing.expect(spanMs(script) >= 59);
}

test "computed style reads a timer handler forces are its forced style duration" {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try loadPage(browser, "<div id=box><span>a</span><span>b</span></div>");
    const document = try platformObject(browser, "document");
    const before = dom.frame_timing.completedFrames(document).len;

    try run(browser,
        \\setTimeout(function restyle() {
        \\  const box = document.getElementById("box");
        \\  const start = performance.now();
        \\  let i = 0;
        \\  while (performance.now() - start < 30) {
        \\    box.style.color = (i++ % 2) ? "red" : "blue";
        \\    void getComputedStyle(box).color;
        \\  }
        \\  busy(40);
        \\  done = true;
        \\}, 0);
    );
    const script = try onlyScript(document, before, .user_callback);
    try testing.expectEqualStrings("restyle", script.attribution.source_function_name);
    try testing.expect(script.forced_style_duration_ms > 0);
    try testing.expect(script.forced_style_duration_ms <= spanMs(script));
    try testing.expectEqual(@as(f64, 0), script.forced_layout_duration_ms);
}

test "a script nested in a long script is not an entry point of its own" {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try loadPage(browser, "");
    const document = try platformObject(browser, "document");
    const before = dom.frame_timing.completedFrames(document).len;

    // loaf-script-nested-callback.html: a WebIDL callback the handler calls
    // (URLSearchParams.forEach) runs inside the handler's script.
    try run(browser, "setTimeout(function outer() { new URLSearchParams('a=1').forEach(function inner() { busy(60); }); done = true; }, 0);");
    const script = try onlyScript(document, before, .user_callback);
    try testing.expectEqualStrings("outer", script.attribution.source_function_name);
    try testing.expect(spanMs(script) >= 59);
}

test "a long frame is a long-animation-frame entry on the timeline, its scripts PerformanceScriptTiming entries" {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try loadPage(browser, "<script>function entry_timer() { busy(60); done = true; }</script>");

    try testing.expect(try truthy(browser, "PerformanceObserver.supportedEntryTypes.includes('long-animation-frame')"));
    try run(browser, "setTimeout(entry_timer, 0);");
    // The entry, its timing and its script, as script reads them.
    try testing.expect(try truthy(browser,
        \\(() => {
        \\  const entries = performance.getEntriesByType("long-animation-frame");
        \\  if (entries.length < 1) return false;
        \\  const entry = entries[entries.length - 1];
        \\  if (entry.name !== "long-animation-frame" || entry.entryType !== "long-animation-frame") return false;
        \\  if (!(entry.duration >= 59) || entry.renderStart !== 0 || entry.blockingDuration < 9) return false;
        \\  if (entry.scripts !== entry.scripts || !Object.isFrozen(entry.scripts)) return false;
        \\  const script = entry.scripts.find(s => s.sourceFunctionName === "entry_timer");
        \\  if (!script) return false;
        \\  return script.name === "script" && script.entryType === "script" &&
        \\    script.invokerType === "user-callback" && script.invoker === "TimerHandler:setTimeout" &&
        \\    script.sourceURL === location.href && script.sourceCharPosition > 0 &&
        \\    script.window === window && script.windowAttribution === "self" &&
        \\    script.startTime >= entry.startTime && script.duration >= 59 &&
        \\    typeof JSON.stringify(entry) === "string";
        \\})()
    ));
}

test "a pending animation's ready promise, resolved in the rendering update, opens no entry point there; the frame keeps its rAF callback" {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try loadPage(browser, "<div id=box></div>");
    const document = try platformObject(browser, "document");
    const before = dom.frame_timing.completedFrames(document).len;

    // The animation frame callback makes a pending animation; the same
    // rendering update commits it (HTML update the rendering step 16 -
    // dom.update_the_rendering styleAndLayout - after the recalculation's
    // begin and end style) and resolves its ready promise with no microtask
    // checkpoint before step 20's "record rendering time", whose step 4
    // asserts the style and layout stack is empty. Chrome opens no promise
    // resolver entry point in the rendering phase (WillHandlePromise).
    try run(browser,
        \\requestAnimationFrame(function raf_animate() {
        \\  const animation = document.getElementById("box").animate([{ opacity: 0 }, { opacity: 1 }], 1000);
        \\  animation.ready.then(() => { globalThis.readyRan = true; done = true; });
        \\  busy(60);
        \\});
    );
    try testing.expect(try truthy(browser, "readyRan === true"));
    const script = try onlyScript(document, before, .user_callback);
    try testing.expectEqualStrings("FrameRequestCallback", script.attribution.invoker_name);
    try testing.expectEqualStrings("raf_animate", script.attribution.source_function_name);
    try testing.expectError(error.NoScript, onlyScript(document, before, .resolve_promise));
}

test "a nested entry point keeps the pseudo-task's script initiated: the pseudo-task ends with its outermost script" {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try loadPage(browser, "<div id=target></div>");
    const document = try platformObject(browser, "document");
    const before = dom.frame_timing.completedFrames(document).len;

    // A mutation observer's callback runs at the microtask checkpoint after
    // this host script, outside any task: its entry point starts the
    // pseudo-task (script initiated). The listener its click() runs is a
    // nested entry point: create script entry point step 6 leaves the flag
    // set (index.bs b3beb0e056), so finishing the outer script records the
    // pseudo-task's end, and the frame completes.
    _ = try browser.evaluateScript(
        \\new MutationObserver(function observed() {
        \\  const target = document.getElementById("target");
        \\  target.addEventListener("click", function nested_listener() {});
        \\  target.click();
        \\  busy(60);
        \\  done = true;
        \\}).observe(document.body, { childList: true });
        \\document.body.append(document.createElement("p"));
    );
    while (!try truthy(browser, "done")) try loop_settle.settle(browser);
    const script = try onlyScript(document, before, .user_callback);
    try testing.expectEqualStrings("MutationCallback", script.attribution.invoker_name);
    try testing.expectEqualStrings("observed", script.attribution.source_function_name);
    try testing.expect(!dom.frame_timing.hasActiveFrameTimingInfo(document));
}

test "record task end time resets script initiated (step 7)" {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try loadPage(browser, "");
    const document = try platformObject(browser, "document");

    const start_ns: i64 = 2_000_000_000_000;
    dom.frame_timing.recordTaskStartTime(document, start_ns);
    dom.frame_timing.setScriptInitiatedForTest(document, true);
    try testing.expectEqual(@as(?bool, true), dom.frame_timing.scriptInitiated(document));
    // A rendering update is coming: the frame goes on past the task, and
    // the task's end has reset the flag.
    dom.frame_timing.recordTaskEndTime(document, start_ns + std.time.ns_per_ms, true);
    try testing.expectEqual(@as(?bool, false), dom.frame_timing.scriptInitiated(document));
    dom.frame_timing.clearCurrentFrameTimingInfo(document);
}

test "a script's window attribution is taken when its entry is queued: a frame removed before scripts is read keeps descendant" {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try loadPage(browser, "<iframe srcdoc='<p>child</p>'></iframe>");
    try testing.expect(try truthy(browser, "frames.length === 1 && frames[0].document.readyState === 'complete'"));

    // The animation frame callback is the frame's: made by the frame's own
    // eval, its relevant realm - the entry point's settings, and the
    // script's window - is the frame's Window (a function made by the page
    // would be the page's, whichever Window's requestAnimationFrame took
    // it). The frame shares the page's origin and agent, so the page is its
    // nearest same-origin root, and the rendering update reports the long
    // frame to the page ("mark paint timing" given the top-level document;
    // a frame that ends with a task is that task's document's instead,
    // record task end time step 8.4).
    try run(browser,
        \\frames[0].eval("requestAnimationFrame(function child_timer() { parent.busy(60); parent.done = true; })");
    );
    try expectString(browser,
        \\(() => {
        \\  const entry = performance.getEntriesByType("long-animation-frame").at(-1);
        \\  document.querySelector("iframe").remove();
        \\  if (!entry) return "no entry";
        \\  // Read after the frame is gone: its attribution was taken at queue
        \\  // time, and its window - not fully active now - reads null.
        \\  return entry.scripts.map(s => s.sourceFunctionName + ":" + s.windowAttribution + ":" + (s.window === null ? "null" : typeof s.window)).join(",");
        \\})()
    , "child_timer:descendant:null");
}

test "toJSON(): a long-animation-frame entry's and its script's keys are their JSON-typed attributes, each its getter's value - window is not one" {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try loadPage(browser, "");

    // WebIDL's default toJSON steps (3.7.7.1.1): every exposed regular
    // attribute of a JSON type, the PerformanceEntry part's first - the six
    // the Editor's Draft added (styleDuration, layoutDuration, sourceLine,
    // sourceColumn, forcedStyleDuration, forcedLayoutDuration) among them -
    // and not PerformanceScriptTiming's `Window? window` (WPT
    // long-animation-frame/loaf-toJSON.html reads the same keys). The
    // entry's scripts is its [SameObject] array; JSON.stringify serializes
    // each script by its own toJSON.
    try run(browser, "setTimeout(function long_timer() { busy(60); done = true; }, 0);");
    try expectString(browser,
        \\(() => {
        \\  const entry = performance.getEntriesByType("long-animation-frame").find(e => e.scripts.some(s => s.sourceFunctionName === "long_timer"));
        \\  if (!entry) return "no entry";
        \\  const index = entry.scripts.findIndex(s => s.sourceFunctionName === "long_timer");
        \\  const script = entry.scripts[index];
        \\  const entryJSON = entry.toJSON(), scriptJSON = script.toJSON();
        \\  const differing = (json, object) => Object.keys(json).filter(k => json[k] !== object[k]).join("+") || "equal";
        \\  const serialized = JSON.parse(JSON.stringify(entry)).scripts[index];
        \\  return [
        \\    Object.keys(entryJSON).sort().join(","), differing(entryJSON, entry),
        \\    Object.keys(scriptJSON).sort().join(","), differing(scriptJSON, script),
        \\    "window" in serialized, serialized.sourceFunctionName,
        \\  ].join(" | ");
        \\})()
    , "blockingDuration,duration,entryType,firstUIEventTimestamp,id,layoutDuration,name,navigationId,paintTime,presentationTime,renderStart,scripts,startTime,styleAndLayoutStart,styleDuration | equal" ++
        " | duration,entryType,executionStart,forcedLayoutDuration,forcedStyleAndLayoutDuration,forcedStyleDuration,id,invoker,invokerType,name,navigationId,pauseDuration,sourceCharPosition,sourceColumn,sourceFunctionName,sourceLine,sourceURL,startTime,windowAttribution | equal" ++
        " | false | long_timer");
}

test "toJSON(): performance.toJSON() leaves out eventCounts and onresourcetimingbufferfull, which are no JSON types" {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try loadPage(browser, "");

    // EventCounts declares no toJSON and EventHandler is a callback type, so
    // the default toJSON steps (3.7.7.1.1 "collect attribute values" step
    // 1.3) leave both out; Blink's Performance::BuildJSONValue has neither
    // (performance.cc at Chromium 0fcbac3e6eb0).
    try expectString(browser,
        \\Object.keys(performance.toJSON()).filter(k => k === "eventCounts" || k === "onresourcetimingbufferfull").join(",") || "neither"
    , "neither");
}

test "a dynamically imported module that runs long is a module-script entry, its source URL the module's, \"data:\" for a data: URL (Chrome's model)" {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try loadPage(browser, "");
    const document = try platformObject(browser, "document");
    const before = dom.frame_timing.completedFrames(document).len;

    // import() runs the loaded module as a module script, as Blink does
    // (DynamicImportTreeClient::NotifyModuleTreeLoadFinished step 9,
    // ModuleScript's probe::EvaluateScriptBlock): "record module script
    // execution start time" given it, its source URL the module's base URL
    // - a data: URL exposed as "data:" ("set source url for script block").
    try run(browser, "import('data:text/javascript,busy(60);done=true;');");
    const script = try onlyScript(document, before, .module_script);
    try testing.expectEqualStrings("data:", script.attribution.source_url);
    try testing.expect(spanMs(script) >= 59);
}

test "a dynamically imported module that throws is still an entry, and its frame ends with nothing on the style and layout stack" {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try loadPage(browser, "");
    const document = try platformObject(browser, "document");
    const before = dom.frame_timing.completedFrames(document).len;

    // The evaluation throws, so import() rejects; the entry it opened ends
    // all the same (queue a long animation frame entry asserts the stack
    // is empty).
    try run(browser,
        \\window.caught = false;
        \\import('data:text/javascript,busy(60);throw new Error("module threw");').catch(() => { caught = true; done = true; });
    );
    try testing.expect(try truthy(browser, "caught"));
    const script = try onlyScript(document, before, .module_script);
    try testing.expect(spanMs(script) >= 59);
    var turns: usize = 0;
    while (dom.frame_timing.hasActiveFrameTimingInfo(document) and turns < 50) : (turns += 1) try loop_settle.settle(browser);
    try testing.expect(!dom.frame_timing.hasActiveFrameTimingInfo(document));
}

test "a script of exactly 5 ms is listed (finish the pending script step 9: equal or greater than)" {
    try testing.expect(!dom.script_timing.isListedScript(5 * std.time.ns_per_ms - 1));
    try testing.expect(dom.script_timing.isListedScript(5 * std.time.ns_per_ms));
}
