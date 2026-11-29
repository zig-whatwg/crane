//! A <track>'s text track list of cues when its src changes (lane media2;
//! lane media2's probe, tmp/probes/media2-track/RESULT.md: Chrome 157,
//! Firefox 161, Safari 27.0):
//!
//! - to a new URL (IDL or setAttribute) or removed: emptied immediately, as
//!   HTML 4.8.11.11.3 says and Firefox does - a scoped exception to golden
//!   rule 2, user ruling 2026-11-28 [ruling media2-1]: Chrome and Safari keep
//!   the old cues until a task (Blink HTMLTrackElement::LoadTimerFired, WebKit
//!   LoadableTextTrack::scheduleLoad); whatwg/html#2916 is open since 2017.
//!   The new load then starts in the processing model's task (LOADING), and a
//!   removed src fails there (ERROR, error event: Chrome, Safari and the
//!   spec);
//! - to the same URL, in either spelling: the cues stay and nothing loads
//!   (Chrome, Firefox and Safari).
//!
//! These pin the ruling; the behaviour predates lane media2 (lane media1).
//! The pages come from a loopback HTTP server (module1_http_server.zig);
//! /held.vtt answers only when the test releases it, so a load that started
//! can be seen in progress.
const std = @import("std");
const testing = std.testing;
const Browser = @import("browser").Browser;
const http = @import("module1_http_server.zig");

const two_cues = "WEBVTT\n\n00:00:00.000 --> 00:00:01.000\nfirst a\n\n00:00:01.000 --> 00:00:02.000\nsecond a\n";
const three_cues = "WEBVTT\n\n00:00:00.000 --> 00:00:01.000\nfirst b\n\n00:00:01.000 --> 00:00:02.000\nsecond b\n\n00:00:02.000 --> 00:00:03.000\nthird b\n";

const routes = [_]http.Route{
    .{ .path = "/a.vtt", .content_type = "text/vtt", .body = two_cues },
    .{ .path = "/b.vtt", .content_type = "text/vtt", .body = three_cues },
    .{ .path = "/held.vtt", .content_type = "text/vtt", .body = three_cues, .held = true },
};

const page_url = "http://media2track.test/page.html";

/// Each case: a loaded track (a.vtt, 2 cues, mode showing), one change, and
/// a record of cues.length and readyState at once, after a microtask, and
/// when the processing model has started its new load (readyState LOADING)
/// or failed it (error).
const prelude =
    \\globalThis.log = [];
    \\globalThis.done = false;
    \\globalThis.loadedTrack = async () => {
    \\  const video = document.createElement('video');
    \\  const t = document.createElement('track');
    \\  t.kind = 'subtitles';
    \\  t.src = 'a.vtt';
    \\  video.append(t);
    \\  document.body.append(video);
    \\  t.track.mode = 'showing';
    \\  await new Promise((resolve, reject) => {
    \\    t.addEventListener('load', resolve, { once: true });
    \\    t.addEventListener('error', () => reject(new Error('the first load failed')), { once: true });
    \\  });
    \\  t.events = [];
    \\  t.addEventListener('load', () => t.events.push('load'));
    \\  t.addEventListener('error', () => t.events.push('error'));
    \\  return t;
    \\};
    \\globalThis.record = (t, phase) => log.push(`${phase}: cues ${t.track.cues.length}, readyState ${t.readyState}, events ${t.events.join('+') || 'none'}`);
    \\globalThis.until = async predicate => { for (let i = 0; i < 2000 && !predicate(); i++) await new Promise(r => setTimeout(r, 0)); };
    \\
;

const Run = struct {
    server: *http.Server,
    browser: *Browser,

    fn open() !Run {
        const server = try http.Server.start(testing.allocator, &routes);
        errdefer server.stop();
        var proxy_buf: [64]u8 = undefined;
        const proxy = try server.proxyUrl(&proxy_buf);
        const browser = try Browser.init(testing.allocator, .{
            .snapshot_path = "",
            .proxy = .{ .manual = .{ .http = proxy, .no_proxy = "" } },
        });
        errdefer browser.deinit();
        try browser.navigateWithOptions(page_url, .window, .{ .skip_load = true });
        const page = browser.current_context orelse return error.NoPage;
        try page.loadHTML("<!doctype html><body></body>", .{ .base_url = page_url });
        try page.runScript(prelude);
        return .{ .server = server, .browser = browser };
    }

    fn close(self: Run) void {
        self.browser.deinit();
        self.server.stop();
    }

    fn evaluate(self: Run, source: []const u8) ![]u8 {
        const page = self.browser.current_context orelse return error.NoPage;
        return page.evaluateScriptToString(source, testing.allocator);
    }

    /// Run `script`, turn the event loop until it sets `done` (the bound is
    /// a net, never a wait), and compare the log with `expected`.
    fn expectLog(self: Run, script: []const u8, expected: []const u8) !void {
        const page = self.browser.current_context orelse return error.NoPage;
        try page.runScript(script);
        var turns: usize = 0;
        while (true) : (turns += 1) {
            const done = try self.evaluate("String(done)");
            defer testing.allocator.free(done);
            if (std.mem.eql(u8, done, "true")) break;
            if (turns == 1200) {
                std.debug.print("media2 track: never done\n", .{});
                return error.TestUnexpectedResult;
            }
            _ = try self.browser.runEventLoopBlocking(100);
        }
        const got = try self.evaluate("log.join('\\n')");
        defer testing.allocator.free(got);
        testing.expectEqualStrings(expected, got) catch |err| {
            std.debug.print("media2 track log:\n{s}\n", .{got});
            return err;
        };
    }
};

fn onFreshThread(comptime body: fn () anyerror!void) !void {
    const Thread = struct {
        failure: ?anyerror = null,
        fn main(self: *@This()) void {
            body() catch |err| {
                self.failure = err;
            };
        }
    };
    var thread_state: Thread = .{};
    const thread = try std.Thread.spawn(.{}, Thread.main, .{&thread_state});
    thread.join();
    if (thread_state.failure) |err| return err;
}

/// A new URL: cues emptied at once; the readiness stays until the processing
/// model's task starts the new load (LOADING); then the new resource's.
fn newUrl() !void {
    const run = try Run.open();
    defer run.close();
    try run.expectLog(
        \\(async () => {
        \\  const t = await loadedTrack();
        \\  t.src = 'held.vtt';
        \\  record(t, 'sync');
        \\  await Promise.resolve();
        \\  record(t, 'microtask');
        \\  await until(() => t.readyState === HTMLTrackElement.LOADING);
        \\  record(t, 'loading');
        \\  done = true;
        \\})().catch(e => { log.push(String(e)); done = true; });
    ,
        \\sync: cues 0, readyState 2, events none
        \\microtask: cues 0, readyState 2, events none
        \\loading: cues 0, readyState 1, events none
    );
    run.server.release("/held.vtt");
    try run.expectLog(
        \\done = false; log = [];
        \\(async () => {
        \\  const t = document.querySelector('track');
        \\  await until(() => t.readyState === HTMLTrackElement.LOADED);
        \\  record(t, 'loaded');
        \\  done = true;
        \\})();
    ,
        \\loaded: cues 3, readyState 2, events load
    );
}

test "media2: a track's src set to a new URL empties its cues at once (ruling media2-1), then loads the new ones" {
    try onFreshThread(newUrl);
}

/// setAttribute with a new URL reloads too (Chrome, Safari and the spec;
/// Firefox empties the cues and never reloads).
fn setAttributeNewUrl() !void {
    const run = try Run.open();
    defer run.close();
    try run.expectLog(
        \\(async () => {
        \\  const t = await loadedTrack();
        \\  t.setAttribute('src', 'b.vtt');
        \\  record(t, 'sync');
        \\  await Promise.resolve();
        \\  record(t, 'microtask');
        \\  await until(() => t.events.length > 0);
        \\  record(t, 'after');
        \\  done = true;
        \\})().catch(e => { log.push(String(e)); done = true; });
    ,
        \\sync: cues 0, readyState 2, events none
        \\microtask: cues 0, readyState 2, events none
        \\after: cues 3, readyState 2, events load
    );
}

test "media2: setAttribute to a new URL empties the cues at once, then loads the new ones" {
    try onFreshThread(setAttributeNewUrl);
}

/// The same URL - the same value through the IDL setter or setAttribute, or
/// the same URL in its absolute spelling: the cues stay, the track stays
/// loaded, and nothing loads or fails.
fn sameUrl() !void {
    const run = try Run.open();
    defer run.close();
    try run.expectLog(
        \\(async () => {
        \\  for (const [name, change] of [
        \\    ['same value', t => { t.src = 'a.vtt'; }],
        \\    ['setAttribute same value', t => { t.setAttribute('src', 'a.vtt'); }],
        \\    ['absolute spelling', t => { t.src = t.src; }],
        \\  ]) {
        \\    const t = await loadedTrack();
        \\    change(t);
        \\    record(t, `${name} sync`);
        \\    await Promise.resolve();
        \\    // A load that started would be LOADING by now.
        \\    for (let i = 0; i < 20; i++) await new Promise(r => setTimeout(r, 0));
        \\    record(t, `${name} later`);
        \\  }
        \\  done = true;
        \\})().catch(e => { log.push(String(e)); done = true; });
    ,
        \\same value sync: cues 2, readyState 2, events none
        \\same value later: cues 2, readyState 2, events none
        \\setAttribute same value sync: cues 2, readyState 2, events none
        \\setAttribute same value later: cues 2, readyState 2, events none
        \\absolute spelling sync: cues 2, readyState 2, events none
        \\absolute spelling later: cues 2, readyState 2, events none
    );
}

test "media2: a track's src set to the same URL keeps its cues and loads nothing" {
    try onFreshThread(sameUrl);
}

/// removeAttribute: the cues go at once (ruling media2-1), and the processing
/// model's task fails the empty URL (ERROR, error event: Chrome, Safari and
/// the spec; Firefox fires none).
fn removeSrc() !void {
    const run = try Run.open();
    defer run.close();
    try run.expectLog(
        \\(async () => {
        \\  const t = await loadedTrack();
        \\  t.removeAttribute('src');
        \\  record(t, 'sync');
        \\  await Promise.resolve();
        \\  record(t, 'microtask');
        \\  await until(() => t.events.length > 0);
        \\  record(t, 'after');
        \\  done = true;
        \\})().catch(e => { log.push(String(e)); done = true; });
    ,
        \\sync: cues 0, readyState 2, events none
        \\microtask: cues 0, readyState 2, events none
        \\after: cues 0, readyState 3, events error
    );
}

test "media2: removing a track's src empties its cues at once and fails the empty URL in the processing model's task" {
    try onFreshThread(removeSrc);
}

/// A -> B -> A in one task: B emptied the cues at once, and the processing
/// model's task loads A again (Firefox; ruling media2-1).
fn backToSameUrl() !void {
    const run = try Run.open();
    defer run.close();
    try run.expectLog(
        \\(async () => {
        \\  const t = await loadedTrack();
        \\  t.src = 'b.vtt';
        \\  t.src = 'a.vtt';
        \\  record(t, 'sync');
        \\  await until(() => t.events.length > 0);
        \\  record(t, 'later');
        \\  done = true;
        \\})().catch(e => { log.push(String(e)); done = true; });
    ,
        \\sync: cues 0, readyState 2, events none
        \\later: cues 2, readyState 2, events load
    );
}

test "media2: a track's src changed away and back in one task empties its cues and loads the URL again" {
    try onFreshThread(backToSameUrl);
}
