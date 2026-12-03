//! HTML "hyperlink auditing" (4.6.7): following a hyperlink that an `a` or
//! `area` element with a `ping` attribute creates sends a POST to each URL
//! the attribute lists, independent of the navigation it accompanies.
//!
//! Called by HTMLAnchorElement and HTMLAreaElement: their activation
//! behaviour calls `audit` as it follows the hyperlink, before the
//! navigation starts, as Blink does (HTMLAnchorElement::NavigateToHyperlink
//! sends the pings, then navigates). The pings are fire-and-forget fetches
//! (dom.keepalive_fetch) and their responses ignored: "User agents must
//! ignore any entity bodies returned in the responses."
//!
//! A ping outlives its document. Golden rule 2, the integrator's ruling
//! flakes8-1: HTML gives the ping's request no keepalive flag, and "abort a
//! document" cancels "any instances of the fetch algorithm in the context of
//! document" - the ping's client is that document's settings object - but
//! all three browsers keep a ping out of its document's cancellation, as the
//! section's own "independent of the result of that fetch" reads:
//! - Blink: PingLoader::SendLinkAuditPing sets `request.SetKeepalive(true)`
//!   (third_party/blink/renderer/core/loader/ping_loader.cc, chromium
//!   461c62b66d), and ResourceFetcher::StopFetching stops every loader but
//!   the keepalive ones (StopFetchingInternal(kExcludingKeepaliveLoaders),
//!   third_party/blink/renderer/platform/loader/fetch/resource_fetcher.cc);
//! - WebKit: PingLoader::startPingLoad sets `options.keepAlive = true`
//!   (Source/WebCore/loader/PingLoader.cpp, main, 2026-12-03);
//! - Gecko: SendPing gives the ping's channel a load group of its own
//!   (`do_CreateInstance(NS_LOADGROUP_CONTRACTID)`), never the document's,
//!   so the docshell's Stop() does not reach it; its own 10 s PING_TIMEOUT
//!   ends it (docshell/base/nsPingListener.cpp, main, 2026-12-03).
//! wpt.fyi stable at 8becd6459e (2026-12-02): Chrome 158 and Safari 27.2 pass
//! html/semantics/links/hyperlink-auditing/headers.optional.html, Firefox 161
//! fails it (pings are off by default there).
//! So a ping's request is keepalive, as in Blink and WebKit: a navigation's
//! "abort a document" leaves it (document_fetches has no owner for pings),
//! and a destroyed document's realm leaves it to its agent, which keeps a
//! keepalive fetch whose client is gone (fetch.algorithms.AsyncFetch.keep).
//! Cancelling it with its document was a race once requests left on the
//! Browser's network thread: the page-started navigation aborts the
//! document inside the click that audits it, and the server saw the ping
//! only when that thread had sent it first (lane flakes8, GitHub #103:
//! headers.optional.html failed 8 of 100 runs under load, 0 of 100 without
//! the cancel; tests/html/flakes8_ping_outlives_navigation_test.zig).
//!
//! Step 2, "Optionally, return", is not taken: every ping is sent.
//!
//! Spec: https://html.spec.whatwg.org/multipage/links.html#hyperlink-auditing

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const webidl = @import("webidl");
const fetch = @import("fetch");
const dom = @import("dom");
const global_settings = dom.global_settings;

const log = std.log.scoped(.hyperlink_auditing);

/// Audit the following of the hyperlink `subject` (an `a` or `area`
/// element) creates: "If a hyperlink created by an a or area element has a
/// ping attribute, and the user follows the hyperlink, and the value of the
/// element's href attribute can be parsed, relative to the element's node
/// document, without failure, then the user agent must take the ping
/// attribute's value, split that string on ASCII whitespace, parse each
/// resulting token, relative to the element's node document, and then run
/// these steps for each resulting URL ping URL, ignoring when parsing
/// returns failure."
///
/// The caller follows the hyperlink; a subject that cannot navigate (its
/// node document has no Window, or it is a disconnected `area`) follows
/// nothing, and is not audited either.
pub fn audit(subject: *runtime.Instance) void {
    const ping_attr = (interfaces.Element.call_getAttribute(subject, runtime.DOMString.initInterned("ping")) catch null) orelse return;
    const href = (interfaces.Element.call_getAttribute(subject, runtime.DOMString.initInterned("href")) catch null) orelse return;
    const document = (interfaces.Node.get_ownerDocument(subject) catch null) orelse return;
    // "Cannot navigate": the node document is not fully active, or the
    // subject is not an a element and is not connected.
    const window = (interfaces.Document.get_defaultView(document) catch null) orelse return;
    const is_anchor = subject.stateAs(interfaces.HTMLAnchorElement.State) != null;
    if (!is_anchor and !(interfaces.Node.get_isConnected(subject) catch false)) return;

    // What parseRelative and the document's URL getter return is the
    // document's context's.
    const allocator = document.ctx.allocator;
    // Step 5's target URL: the href, encoding-parsed and serialized. If it
    // does not parse, the hyperlink is not audited at all.
    const target_url = parseRelative(document, href.asSlice()) orelse return;
    defer allocator.free(target_url);
    const document_url = interfaces.Document.get_URL(document) catch return;
    defer allocator.free(document_url);
    // The attribute's value is the element's; copy it before anything runs.
    const ping = allocator.dupe(u8, ping_attr.asSlice()) catch return;
    defer allocator.free(ping);

    var tokens = std.mem.tokenizeAny(u8, ping, " \t\n\x0C\r");
    while (tokens.next()) |token| {
        const ping_url = parseRelative(document, token) orelse continue;
        defer allocator.free(ping_url);
        sendPing(window, document_url, ping_url, target_url) catch |err| {
            log.warn("ping to {s} not sent: {}", .{ ping_url, err });
        };
    }
}

/// Steps 1-6 for one ping URL.
fn sendPing(window: *runtime.Instance, document_url: []const u8, ping_url: []const u8, target_url: []const u8) !void {
    // 1. "If ping URL's scheme is not an HTTP(S) scheme, then return."
    const scheme_end = std.mem.indexOfScalar(u8, ping_url, ':') orelse return;
    if (!fetch.algorithms.isHttpScheme(ping_url[0..scheme_end])) return;

    const allocator = window.ctx.allocator;
    // 3. "Let settingsObject be the element's node document's relevant
    //    settings object" - its Window's.
    // 4. "Let request be a new request whose URL is ping URL, method is
    //    `POST`, header list is « (`Content-Type`, `text/ping`) », body is
    //    `PING`, client is settingsObject, destination is the empty string,
    //    credentials mode is "include", referrer is "no-referrer", and whose
    //    use-URL-credentials flag is set, and whose initiator type is "ping"."
    const request = try fetch.internal.InternalRequest.init(allocator, ping_url);
    var owned = true;
    defer if (owned) request.deinit();
    try request.setMethod("POST");
    try request.header_list.set("Content-Type", "text/ping");
    // A literal: it outlives the fetch.
    request.body = .{ .bytes = "PING" };
    request.destination = .empty;
    request.credentials_mode = .include;
    request.setReferrer(.no_referrer);
    request.use_url_credentials = true;
    request.initiator_type = .ping;
    // Not the spec's: keepalive, as Blink and WebKit send a ping, so that it
    // outlives its document (ruling flakes8-1; see the module comment).
    request.keepalive = true;
    var client = try global_settings.requestClient(window);
    defer client.deinit();
    try fetch.internal.populateRequestFromClient(request, client.request);

    // 5. "If the URL of the Document object containing the hyperlink being
    //    audited and ping URL have the same origin", or "if the origins are
    //    different, but the scheme of the URL of the Document containing the
    //    hyperlink being audited is not "https"": `Ping-From` with the
    //    document's URL and `Ping-To` with target URL. "Otherwise": `Ping-To`
    //    only.
    const same_origin = try fetch.internal.origins.sameOrigin(allocator, document_url, ping_url);
    if (same_origin or !std.mem.startsWith(u8, document_url, "https:")) {
        try request.header_list.set("Ping-From", document_url);
    }
    try request.header_list.set("Ping-To", target_url);

    // 6. "Fetch request." Its response is ignored, and nothing of its
    //    document cancels it. A ping load, as in WebKit and Gecko: it holds
    //    none of the fetch group's keepalive budget (dom.keepalive_fetch.Load).
    owned = false;
    // The dispatch takes the request on every path.
    _ = try dom.keepalive_fetch.send(window, request, .{ .load = .ping });
}

/// `url` parsed relative to `document`'s base URL and serialized, owned by
/// the document's context allocator; null when it does not parse.
fn parseRelative(document: *runtime.Instance, url: []const u8) ?[]const u8 {
    const base = interfaces.Node.get_baseURI(document) catch return null;
    defer document.ctx.allocator.free(base);
    const base_arg = if (base.len > 0)
        webidl.Opt(runtime.USVString).passed(base)
    else
        webidl.Opt(runtime.USVString).notPassed();
    const parsed = (interfaces.URL.call_static_parse(document, url, base_arg) catch null) orelse return null;
    defer runtime.Instance.deinit(parsed);
    return interfaces.URL.get_href(parsed) catch null;
}
