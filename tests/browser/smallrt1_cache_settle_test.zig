//! When a Cache API promise settles (lane smallrt1, queue 41): Service
//! Workers 5.4/5.5 run each member's work in parallel and settle its promise
//! from a task queued on the DOM manipulation task source, and Chrome 157,
//! Firefox 161 and Safari 27 all settle every Cache and CacheStorage member
//! in a later task (the three-browser probe, tests/wpt/crane/
//! smallrt1-cache-settles-in-a-task.https.html) - Blink resolves from its
//! mojo reply (third_party/blink/renderer/modules/cache_storage/cache.cc
//! Cache::MatchImpl), WebKit from queueTaskKeepingObjectAlive(...,
//! TaskSource::DOMManipulation, ...) (Source/WebCore/Modules/cache/
//! DOMCache.cpp). A Browser with no profile directory settled every one in
//! the call.
//!
//! Three early answers the browsers split on - matchAll(), keys() and
//! delete() of a non-GET Request; match() and CacheStorage's match() of
//! one; addAll([]) - are held where Crane had them, in the call, PENDING
//! USER RULING smallrt1-2 (src/service_worker/cache/api.zig
//! `early_answers`); the last test here pins them until the ruling.
//!
//! "in-call": a reaction registered on the returned promise runs before a
//! microtask queued after it; "same-task": settled within the calling task's
//! microtask checkpoint; "task": settled in a later task.
const std = @import("std");
const testing = std.testing;
const Browser = @import("browser").Browser;

const page_url = "https://example.test/";

fn openPage() !*Browser {
    const browser = try Browser.init(testing.allocator, .{ .snapshot_path = "" });
    errdefer browser.deinit();
    const ctx = browser.current_context orelse return error.NoContext;
    try ctx.loadHTML("<!DOCTYPE html><title>caches</title>", .{ .base_url = page_url });
    return browser;
}

fn evaluate(browser: *Browser, source: []const u8) ![]u8 {
    const ctx = browser.current_context orelse return error.NoContext;
    return ctx.evaluateScriptToString(source, testing.allocator);
}

/// How the promise `make()` returns settles (the module comment), as the
/// probe page measures it.
const probe =
    \\async function settles(make) {
    \\  const order = [];
    \\  const p = make();
    \\  let settled = false;
    \\  p.then(() => { settled = true; order.push('p'); }, () => { settled = true; order.push('p'); });
    \\  queueMicrotask(() => order.push('m'));
    \\  let chain = Promise.resolve();
    \\  for (let i = 0; i < 200; i++) chain = chain.then(() => {});
    \\  await chain;
    \\  const kind = order[0] === 'p' ? 'in-call' : settled ? 'same-task' : 'task';
    \\  await p.catch(() => {});
    \\  return kind;
    \\}
;

fn expectInPage(browser: *Browser, comptime body: []const u8, want: []const u8) !void {
    const launch = probe ++ "globalThis.answer = 'pending'; (async () => {" ++ body ++ "})().then(r => { answer = String(r); }, e => { answer = 'threw:' + e; }); 'ok'";
    testing.allocator.free(try evaluate(browser, launch));
    for (0..2000) |_| {
        const answer = try evaluate(browser, "globalThis.answer");
        defer testing.allocator.free(answer);
        if (!std.mem.eql(u8, answer, "pending")) return testing.expectEqualStrings(want, answer);
        _ = try browser.runEventLoopBlocking(10);
    }
    return error.TimedOut;
}

fn onThread(comptime case: fn () anyerror!void) !void {
    const Run = struct {
        failure: ?anyerror = null,
        fn thread(self: *@This()) void {
            case() catch |err| {
                self.failure = err;
            };
        }
    };
    var run: Run = .{};
    const thread = try std.Thread.spawn(.{}, Run.thread, .{&run});
    thread.join();
    if (run.failure) |err| return err;
}

fn cacheStorageSettlesInATask() !void {
    const browser = try openPage();
    defer browser.deinit();
    try expectInPage(browser,
        \\const out = [];
        \\out.push('open:' + await settles(() => caches.open('a')));
        \\out.push('open again:' + await settles(() => caches.open('a')));
        \\out.push('has:' + await settles(() => caches.has('a')));
        \\out.push('keys:' + await settles(() => caches.keys()));
        \\await (await caches.open('a')).put('/r', new Response('r'));
        \\out.push('match:' + await settles(() => caches.match('/r')));
        \\out.push('match miss:' + await settles(() => caches.match('/zz')));
        \\out.push('match cacheName:' + await settles(() => caches.match('/r', { cacheName: 'a' })));
        \\out.push('match no such cacheName:' + await settles(() => caches.match('/r', { cacheName: 'nope' })));
        \\out.push('delete:' + await settles(() => caches.delete('a')));
        \\return out.join(',');
    , "open:task,open again:task,has:task,keys:task,match:task,match miss:task,match cacheName:task," ++
        "match no such cacheName:task,delete:task");
}

test "with no profile directory, every CacheStorage member settles in a later task" {
    try onThread(cacheStorageSettlesInATask);
}

fn cacheSettlesInATask() !void {
    const browser = try openPage();
    defer browser.deinit();
    try expectInPage(browser,
        \\const cache = await caches.open('c');
        \\const out = [];
        \\out.push('put:' + await settles(() => cache.put('/r', new Response('r'))));
        \\out.push('put null body:' + await settles(() => cache.put('/n', new Response(null))));
        \\out.push('match:' + await settles(() => cache.match('/r')));
        \\out.push('match miss:' + await settles(() => cache.match('/zz')));
        \\out.push('matchAll:' + await settles(() => cache.matchAll()));
        \\out.push('keys:' + await settles(() => cache.keys()));
        \\out.push('delete miss:' + await settles(() => cache.delete('/zz')));
        \\out.push('delete:' + await settles(() => cache.delete('/n')));
        \\return out.join(',');
    , "put:task,put null body:task,match:task,match miss:task,matchAll:task,keys:task,delete miss:task,delete:task");
}

test "with no profile directory, every Cache member settles in a later task" {
    try onThread(cacheSettlesInATask);
}

fn earlyAnswersHeld() !void {
    const browser = try openPage();
    defer browser.deinit();
    try expectInPage(browser,
        \\const cache = await caches.open('e');
        \\await cache.put('/r', new Response('r'));
        \\const post = () => new Request('/r', { method: 'POST' });
        \\const out = [];
        \\out.push('matchAll POST:' + await settles(() => cache.matchAll(post())));
        \\out.push('keys POST:' + await settles(() => cache.keys(post())));
        \\out.push('delete POST:' + await settles(() => cache.delete(post())));
        \\out.push('match POST:' + await settles(() => cache.match(post())));
        \\out.push('caches.match POST:' + await settles(() => caches.match(post())));
        \\out.push('caches.match POST cacheName:' + await settles(() => caches.match(post(), { cacheName: 'e' })));
        \\out.push('addAll empty:' + await settles(() => cache.addAll([])));
        \\return out.join(',');
    , "matchAll POST:in-call,keys POST:in-call,delete POST:in-call,match POST:in-call,caches.match POST:in-call," ++
        "caches.match POST cacheName:in-call,addAll empty:in-call");
}

// PENDING USER RULING smallrt1-2: the browsers split on each of these
// (lane smallrt1's probe, 2026-11-30): Chrome and Safari settle the first
// three in the call, Firefox in a task; Chrome the next three in the call,
// Firefox and Safari in a task; Chrome and Firefox addAll([]) in the call,
// Safari in a task. Held where Crane had them until the user rules; a ruling
// flips api.zig `early_answers` and its rows here.
test "the early answers the browsers split on settle where Crane had them, in the call, pending the user's ruling" {
    try onThread(earlyAnswersHeld);
}

fn valuesAndOrderKept() !void {
    const browser = try openPage();
    defer browser.deinit();
    // What each member answers is what it answered in the call; calls made
    // without awaiting still see each other's work in the order called, and
    // settle in that order.
    try expectInPage(browser,
        \\const order = [];
        \\const opened = caches.open('o').then(c => { order.push('open'); return c; });
        \\const has = caches.has('o').then(v => { order.push('has'); return v; });
        \\const deleted = caches.delete('o').then(v => { order.push('delete'); return v; });
        \\const hasAfter = caches.has('o').then(v => { order.push('has after'); return v; });
        \\const r = await Promise.all([opened, has, deleted, hasAfter]);
        \\const cache = await caches.open('v');
        \\await cache.put('/a', new Response('A'));
        \\const text = await (await cache.match('/a')).text();
        \\const all = (await cache.matchAll()).length;
        \\const keys = (await cache.keys()).map(k => new URL(k.url).pathname).join(' ');
        \\return [order.join(' '), typeof r[0], r[1], r[2], r[3], text, all, keys, await cache.delete('/a'), await cache.delete('/a')].join(',');
    , "open has delete has after,object,true,true,false,A,1,/a,true,false");
}

test "a Cache API promise settled from its task answers what the call found, in the order called" {
    try onThread(valuesAndOrderKept);
}
