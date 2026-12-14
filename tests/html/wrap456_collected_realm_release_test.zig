//! GH #456 (lane wrap456, [ruling wrap456-1]): an owner's release in a realm the collector took ends
//! nothing and reports nothing - the keep it ends went with the realm's wrappers.
//!
//! A frame's realm is detached when the frame navigates away, and a wrapper its owners keep is kept from
//! then on by an edge from the realm's retained store, which the realm's global object holds
//! (WrapperCache.detach): no root. When nothing reaches the realm, one full collection takes the global,
//! the store and every kept wrapper together - each record leaves its cache's map with its keep count
//! (WrapperCache.died) - and protocol_realms.realmCollected queues the realm's end. That end frees the
//! realm's trees, and their teardown ends keeps: a node's deinit tells the IntersectionObservers that
//! observed it (dom.intersection_targets), and the one whose last target it was released the keep it took
//! in observe() - a keep the collection had already ended. The wrapper cache found no record and nothing
//! waiting, and logged "releasePlatformObject on IntersectionObserver ... with no keepPlatformObjectAlive
//! left to end": 51 of 51 such dumps on Linux and 134 of 134 on macOS in the lane's traced four-Browser
//! real-site mix (main 194026e91), each a keep_entry from observe(), a died_kept in a full collection's
//! weak processing, and the release from Node.deinit.
//!
//! The rule the browsers have: nothing of a context that is gone is kept for its pending activity -
//! Blink's ActiveScriptWrappableManager (platform/bindings/active_script_wrappable_manager.cc,
//! ScriptWrappableIsActive: `if (asw.IsContextDestroyed()) return false;`), WebKit's generated
//! isReachableFromOpaqueRoots (`!wrapped.isContextStopped() && wrapped.hasPendingActivity()`). Crane
//! counts its keeps on the wrapper's record, so a collected realm's keeps are gone with its records: a keep
//! or release there is a no-op, as in a realm whose cache is being torn down.
//!
//! Each test runs on a thread of its own: it starts a Browser, and tests/html is one process.

const std = @import("std");
const testing = std.testing;
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const engine = @import("engine");
const h = @import("tl1_pending_timer_helpers.zig");

fn pageHtml(comptime frame_script: []const u8) []const u8 {
    return "<!doctype html><body>" ++
        "<iframe id=frame srcdoc=\"<!doctype html><body><div id=target>target</div>" ++ frame_script ++
        "</body>\"></iframe></body>";
}

/// Two full collections in the page's realm, its agent's: the detached frame realm nothing reaches is taken.
fn collect(page: h.Page) !void {
    const Collect = struct {
        fn steps(data: ?*anyopaque) void {
            engine.requestGarbageCollection(@ptrCast(@alignCast(data.?)));
        }
    };
    const realm = page.browser.getRealm() orelse return error.NoRealm;
    const agent = page.browser.getAgent() orelse return error.NoAgent;
    try engine.runInRealm(realm, Collect.steps, agent);
    try engine.runInRealm(realm, Collect.steps, agent);
}

/// The page's frame loads its first document - whose script runs `frame_script` - then navigates away; the
/// collector takes that document's realm, and its end is still queued. Returns the realm, a valid record
/// until its agent ends.
fn collectedFrameRealm(page: h.Page) !runtime.Context {
    try page.run(
        \\globalThis.state = 'pending';
        \\globalThis.poll = setInterval(() => {
        \\  const inner = document.getElementById('frame').contentDocument;
        \\  if (inner && inner.getElementById('target') && inner.defaultView.ready) { state = 'loaded'; clearInterval(poll); }
        \\}, 5);
    );
    try page.waitForState("loaded");
    const context = page.browser.current_context orelse return error.NoPage;
    const document = context.document_instance orelse return error.NoDocument;
    const frame = (try interfaces.Document.call_getElementById(document, runtime.DOMString.initInterned("frame"))) orelse return error.NoFrame;
    const frame_document = (try interfaces.HTMLIFrameElement.get_contentDocument(frame)) orelse return error.NoFrameDocument;
    const realm = frame_document.ctx;
    try page.run(
        \\state = 'pending';
        \\{
        \\  const frame = document.getElementById('frame');
        \\  frame.onload = () => { state = 'navigated'; };
        \\  frame.removeAttribute('srcdoc');
        \\  frame.src = 'about:blank';
        \\}
    );
    try page.waitForState("navigated");
    try testing.expect(realm.hasEngine());
    try collect(page);
    // The collector took it; its end has not run (the event loop has not turned).
    try testing.expect(!realm.hasEngine());
    try testing.expect(realm.getV8WrapperCacheStorage() != null);
    return realm;
}

/// Turn the page's event loop until `realm`'s end has run: its wrapper cache is gone.
fn endOf(page: h.Page, realm: runtime.Context) !void {
    for (0..100) |_| {
        if (realm.getV8WrapperCacheStorage() == null) return;
        try page.turn(10);
    }
    return error.RealmNeverEnded;
}

fn observerOfCollectedRealm() !void {
    const page = try h.Page.open(comptime pageHtml(
        "<script>globalThis.io = new IntersectionObserver(() => {}); io.observe(document.getElementById('target')); globalThis.ready = true;</script>",
    ), "http://127.0.0.1:65533/start");
    defer page.close();
    const realm = try collectedFrameRealm(page);
    // The realm's end frees its tree: the target's teardown tells the observer, whose last target it was,
    // and the observer ends the keep observe() took. On main that keep had gone with the observer's
    // record in the collection, and the release logged an unmatched release (an error: this test failed).
    try endOf(page, realm);
}

fn twoObserversOfCollectedRealm() !void {
    // Two owners' keeps in the same collected realm, each ended by its end: neither reports anything, and
    // neither release is taken for the other's (each is a no-op there). On main both logged an unmatched
    // release. (A ResizeObserver never reaches this state: it ends its keeps at its document's unloading
    // cleanup, ResizeObserver.endObservationsIn, while the realm still counts them.)
    const page = try h.Page.open(comptime pageHtml(
        "<div id=other>other</div><script>const target = document.getElementById('target'); globalThis.a = new IntersectionObserver(() => {}); a.observe(target); globalThis.b = new IntersectionObserver(() => {}); b.observe(target); b.observe(document.getElementById('other')); globalThis.ready = true;</script>",
    ), "http://127.0.0.1:65533/start");
    defer page.close();
    const realm = try collectedFrameRealm(page);
    try endOf(page, realm);
}

test "wrap456 RED: an IntersectionObserver whose realm the collector took ends its keep at the realm's end without an unmatched release" {
    try h.onFreshThread(observerOfCollectedRealm);
}

test "wrap456 RED: two IntersectionObservers of one collected realm both end their keeps at its end, reporting nothing" {
    try h.onFreshThread(twoObserversOfCollectedRealm);
}
