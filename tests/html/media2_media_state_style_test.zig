//! HTML 4.16.3's media pseudo-classes (:playing, :paused, :seeking,
//! :buffering, :stalled, :muted, :volume-locked) read the media element's
//! state "without events", so every change of what they read invalidates
//! style - as Blink's HTMLMediaElement setters call PseudoStateChanged (lane
//! media2).
//!
//! Each check compares what getComputedStyle reports for every pseudo-class
//! (one property each, plus a sibling combinator) with element.matches(),
//! which reads the state directly. It then makes a DOM change and reads the
//! style again, so the next check starts from a fresh cache: a mismatch means
//! the state changed between two checks with no invalidation. Checks run
//! after each script step and in every media event, the first task after
//! most state changes.
//!
//! Pages come from a loopback HTTP server (module1_http_server.zig): a short
//! WAV, a body no decoder takes, and held routes that answer only when the
//! test releases them (a fetch still waiting on its first byte).
const std = @import("std");
const testing = std.testing;
const Browser = @import("browser").Browser;
const http = @import("module1_http_server.zig");

/// 50 ms of 8 kHz mono 8-bit PCM: 44-byte RIFF/WAVE header + 400 silent
/// samples (as tests/html/media/crane_red1_media_loop_test.zig).
const wav_50ms: []const u8 =
    "RIFF\xb4\x01\x00\x00WAVEfmt \x10\x00\x00\x00\x01\x00\x01\x00\x40\x1f\x00\x00\x40\x1f\x00\x00\x01\x00\x08\x00data\x90\x01\x00\x00" ++
    &@as([400]u8, @splat(0x80));

const routes = [_]http.Route{
    .{ .path = "/sound.wav", .content_type = "audio/wav", .body = wav_50ms },
    .{ .path = "/bad.wav", .content_type = "audio/wav", .body = "this is not a RIFF file" },
    .{ .path = "/held.wav", .content_type = "audio/wav", .body = wav_50ms, .held = true },
};

const page_url = "http://media2.test/page.html";

/// The checker every case shares (see the file comment).
const prelude =
    \\globalThis.failures = [];
    \\globalThis.done = false;
    \\globalThis.stage = '';
    \\const props = { playing: 'color', paused: 'background-color', seeking: 'border-top-color',
    \\  buffering: 'border-right-color', stalled: 'border-bottom-color', muted: 'border-left-color',
    \\  'volume-locked': 'outline-color' };
    \\const style = document.createElement('style');
    \\style.textContent = 'audio, #after { color: rgb(0, 0, 0); background-color: rgb(0, 0, 0); border-color: rgb(0, 0, 0); outline-color: rgb(0, 0, 0); }\n' +
    \\  Object.entries(props).map(([name, prop]) => `audio:${name} { ${prop}: rgb(0, 0, 1); }`).join('\n') +
    \\  '\naudio:buffering ~ #after { color: rgb(0, 0, 1); }';
    \\document.head.append(style);
    \\let refreshes = 0;
    \\const describe = media => `paused ${media.paused}, seeking ${media.seeking}, networkState ${media.networkState}, readyState ${media.readyState}`;
    \\globalThis.check = (media, label) => {
    \\  const computed = getComputedStyle(media);
    \\  for (const [name, prop] of Object.entries(props)) {
    \\    const want = media.matches(':' + name);
    \\    const got = computed.getPropertyValue(prop) === 'rgb(0, 0, 1)';
    \\    if (want !== got) failures.push(`${label}: :${name} computed ${got}, matches() ${want} (${describe(media)})`);
    \\  }
    \\  const after = media.nextElementSibling;
    \\  if (after && after.id === 'after') {
    \\    const want = after.matches('audio:buffering ~ #after');
    \\    const got = getComputedStyle(after).color === 'rgb(0, 0, 1)';
    \\    if (want !== got) failures.push(`${label}: :buffering ~ #after computed ${got}, matches() ${want} (${describe(media)})`);
    \\  }
    \\  // A fresh cache for the next interval.
    \\  media.setAttribute('data-refresh', String(++refreshes));
    \\  getComputedStyle(media).color;
    \\  if (after) getComputedStyle(after).color;
    \\};
    \\const mediaEvents = ['loadstart', 'progress', 'suspend', 'abort', 'error', 'emptied', 'stalled',
    \\  'loadedmetadata', 'loadeddata', 'canplay', 'canplaythrough', 'playing', 'waiting', 'seeking',
    \\  'seeked', 'ended', 'durationchange', 'timeupdate', 'play', 'pause', 'ratechange', 'volumechange'];
    \\globalThis.watch = (media, label) => {
    \\  for (const type of mediaEvents) media.addEventListener(type, () => check(media, `${label} ${type}`));
    \\};
    \\globalThis.newAudio = label => {
    \\  const audio = document.createElement('audio');
    \\  const after = document.createElement('span');
    \\  after.id = 'after';
    \\  document.body.append(audio, after);
    \\  watch(audio, label);
    \\  check(audio, `${label} inserted`);
    \\  return audio;
    \\};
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

    fn run(self: Run, script: []const u8) !void {
        const page = self.browser.current_context orelse return error.NoPage;
        page.runScript(script) catch |err| {
            std.debug.print("script failed: {s}\n", .{script});
            return err;
        };
    }

    /// The completion of `source`, OWNED by std.testing.allocator.
    fn evaluate(self: Run, source: []const u8) ![]u8 {
        const page = self.browser.current_context orelse return error.NoPage;
        return page.evaluateScriptToString(source, testing.allocator);
    }

    fn isTrue(self: Run, source: []const u8) !bool {
        const value = try self.evaluate(source);
        defer testing.allocator.free(value);
        return std.mem.eql(u8, value, "true");
    }

    /// Turn the event loop until `condition` (a script expression) is
    /// true: the condition the test asserts, never a wall-time wait
    /// (tests/AGENTS.md). The bound is a net for a page that never gets
    /// there.
    fn runUntil(self: Run, condition: []const u8) !void {
        var turns: usize = 0;
        while (!try self.isTrue(condition)) : (turns += 1) {
            if (turns == 1200) {
                std.debug.print("media2: never reached `{s}`\n", .{condition});
                return error.TestUnexpectedResult;
            }
            _ = try self.browser.runEventLoopBlocking(100);
        }
    }

    fn expectNoFailures(self: Run) !void {
        const failures = try self.evaluate("failures.join('\\n')");
        defer testing.allocator.free(failures);
        if (failures.len != 0) {
            std.debug.print("media2 stale media pseudo-classes:\n{s}\n", .{failures});
            return error.TestUnexpectedResult;
        }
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

/// Resource selection's synchronous section sets networkState to
/// NETWORK_LOADING (4.8.11.5 step 12) in a task after src was set: while
/// playing with HAVE_NOTHING the element starts to match :buffering then,
/// with no event of its own before loadstart. The clip then plays to its end
/// (readyState changes, the end's pause).
fn selectionLoading() !void {
    const run = try Run.open();
    defer run.close();
    try run.run(
        \\const audio = newAudio('A');
        \\audio.addEventListener('ended', () => { done = true; });
        \\audio.addEventListener('error', () => { failures.push(`A error ${audio.error && audio.error.code}`); done = true; });
        \\audio.src = '/sound.wav';
        \\audio.play().catch(() => {});
        \\check(audio, 'A after play()');
    );
    try run.runUntil("done");
    try run.expectNoFailures();
}

test "media2: resource selection's NETWORK_LOADING restyles :buffering before loadstart" {
    try onFreshThread(selectionLoading);
}

/// A fetched <source> fails with no later source that could be a candidate:
/// the algorithm waits (children step 18) with NETWORK_NO_SOURCE, set as the
/// failure is processed, before the source's error event runs - :buffering
/// stops matching.
fn sourceFailureWaits() !void {
    const run = try Run.open();
    defer run.close();
    try run.run(
        \\const audio = newAudio('B');
        \\const source = document.createElement('source');
        \\source.src = '/bad.wav';
        \\source.type = 'audio/wav';
        \\source.addEventListener('error', () => {
        \\  check(audio, 'B source error');
        \\  if (audio.networkState !== audio.NETWORK_NO_SOURCE) failures.push(`B networkState ${audio.networkState} at the source's error`);
        \\  done = true;
        \\});
        \\audio.append(source);
        \\audio.play().catch(() => {});
        \\check(audio, 'B after play()');
    );
    try run.runUntil("done");
    try run.expectNoFailures();
}

test "media2: a failed source's wait for another (NETWORK_NO_SOURCE) restyles :buffering" {
    try onFreshThread(sourceFailureWaits);
}

/// Aborting the document while the resource is fetched runs the user-aborted
/// media fetching steps (4.8.11.5, "the fetching process is aborted"):
/// networkState NETWORK_EMPTY with HAVE_NOTHING (step 5), and abort then
/// emptied. :buffering stops matching.
fn documentAbort() !void {
    const run = try Run.open();
    defer run.close();
    try run.run(
        \\const audio = newAudio('C');
        \\audio.addEventListener('emptied', () => { done = true; });
        \\audio.addEventListener('loadstart', () => { stage = 'fetching'; });
        \\audio.src = '/held.wav';
        \\audio.play().catch(() => {});
        \\check(audio, 'C after play()');
    );
    try run.runUntil("stage === 'fetching'");
    // The request is at the server, its answer held: the fetch is ongoing.
    var turns: usize = 0;
    while (run.server.count("/held.wav") == 0) : (turns += 1) {
        if (turns == 1200) return error.TestUnexpectedResult;
        _ = try run.browser.runEventLoopBlocking(10);
    }
    try run.run(
        \\check(audio, 'C fetching');
        \\window.stop();
        \\check(audio, 'C after window.stop()');
    );
    try run.runUntil("done");
    try run.expectNoFailures();
    try run.run(
        \\if (audio.networkState !== audio.NETWORK_EMPTY) failures.push(`C networkState ${audio.networkState} after the abort`);
    );
    try run.expectNoFailures();
}

test "media2: a document abort's NETWORK_EMPTY restyles :buffering" {
    try onFreshThread(documentAbort);
}

/// No byte for the stall timeout (about three seconds, 4.8.11.5) while
/// buffering: "is currently stalled" turns true in the stalled task, and
/// :stalled matches; the first bytes' progress task turns it false again.
fn stallAndResume() !void {
    const run = try Run.open();
    defer run.close();
    try run.run(
        \\const audio = newAudio('D');
        \\audio.addEventListener('stalled', () => {
        \\  if (!audio.matches(':stalled')) failures.push(`D :stalled does not match at stalled (${describe(audio)})`);
        \\  stage = 'stalled';
        \\});
        \\audio.addEventListener('ended', () => { done = true; });
        \\audio.addEventListener('error', () => { failures.push(`D error ${audio.error && audio.error.code}`); done = true; });
        \\audio.src = '/held.wav';
        \\audio.play().catch(() => {});
        \\check(audio, 'D after play()');
    );
    try run.runUntil("stage === 'stalled'");
    try run.expectNoFailures();
    run.server.release("/held.wav");
    try run.runUntil("done");
    try run.expectNoFailures();
}

test "media2: is currently stalled restyles :stalled both ways" {
    try onFreshThread(stallAndResume);
}

/// Random operations on media elements, with a check after each and in every
/// event: whatever path changes a state the pseudo-classes read, the
/// computed style follows it (lesson architecture-a-cached-flag-is-a-
/// shortcut-only-once-every-writer-keeps-it-exact: prove it against the
/// definition on random mutations).
fn randomOperations(seed: u32) !void {
    const run = try Run.open();
    defer run.close();
    var script_buf: [4096]u8 = undefined;
    const script = try std.fmt.bufPrint(&script_buf,
        \\let seed = {d};
        \\const random = n => {{ seed = (Math.imul(seed, 1103515245) + 12345) >>> 0; return (seed >>> 8) % n; }};
        \\const elements = [newAudio('R0'), newAudio('R1')];
        \\const pause = () => new Promise(resolve => setTimeout(resolve, random(3) * 20));
        \\const ops = [
        \\  a => {{ a.play().catch(() => {{}}); }},
        \\  a => a.pause(),
        \\  a => {{ a.src = '/sound.wav'; }},
        \\  a => {{ a.src = '/bad.wav'; }},
        \\  a => {{ a.removeAttribute('src'); a.load(); }},
        \\  a => a.load(),
        \\  a => {{ a.currentTime = random(5) / 100; }},
        \\  a => {{ a.muted = !a.muted; }},
        \\  a => {{ a.defaultMuted = !a.defaultMuted; }},
        \\  a => {{ const s = document.createElement('source'); s.src = random(2) ? '/sound.wav' : '/bad.wav'; s.type = 'audio/wav'; a.append(s); }},
        \\  a => {{ for (const s of a.querySelectorAll('source')) s.remove(); }},
        \\  a => {{ const after = a.nextElementSibling; a.remove(); after.remove(); document.body.append(a, after); }},
        \\  a => {{ a.loop = !a.loop; }},
        \\];
        \\(async () => {{
        \\  for (let step = 0; step < 60; step++) {{
        \\    const index = random(elements.length);
        \\    const op = random(ops.length);
        \\    const a = elements[index];
        \\    ops[op](a);
        \\    for (const e of elements) check(e, `seed {d} step ${{step}} op ${{op}} on R${{index}}`);
        \\    await pause();
        \\    for (const e of elements) check(e, `seed {d} step ${{step}} after a pause`);
        \\  }}
        \\  for (const e of elements) {{ e.pause(); e.removeAttribute('src'); for (const s of e.querySelectorAll('source')) s.remove(); e.load(); }}
        \\  done = true;
        \\}})();
    , .{ seed, seed, seed });
    try run.run(script);
    try run.runUntil("done");
    try run.expectNoFailures();
}

fn randomOperations1() !void {
    try randomOperations(1);
}
fn randomOperations2() !void {
    try randomOperations(20261128);
}
fn randomOperations3() !void {
    try randomOperations(424242);
}

test "media2: random media operations never leave a media pseudo-class stale (seed 1)" {
    try onFreshThread(randomOperations1);
}
test "media2: random media operations never leave a media pseudo-class stale (seed 20261128)" {
    try onFreshThread(randomOperations2);
}
test "media2: random media operations never leave a media pseudo-class stale (seed 424242)" {
    try onFreshThread(randomOperations3);
}
