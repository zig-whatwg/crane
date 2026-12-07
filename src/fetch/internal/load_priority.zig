//! A request's internal priority: Fetch's implementation-defined object
//! (queue 248-H2, [ruling net2-13]).
//!
//! Fetch "fetch" step 15: "If request's internal priority is null, then use
//! request's priority, initiator, destination, and render-blocking in an
//! implementation-defined manner to set request's internal priority to an
//! implementation-defined object." Crane's object is Chrome 157's: the
//! request's urgency (RFC 9218: 0 most urgent, 7 least) and whether its
//! response is useful as it arrives (incremental). The network sends both
//! on HTTP/2 - the `priority` field and the HEADERS frame's weight and
//! dependency (kit/curl options.zig) - and nothing on HTTP/1.1, as Chrome
//! does.
//!
//! The model is Blink's, reproduced (BSD; algorithm only, never the code):
//! - ResourceFetcher's TypeToPriority (resource type -> load priority) and
//!   ComputeLoadPriority: a link-preloaded font is High, a classic script
//!   that is not parser-inserted, or is async or defer, is Low (kLazyLoad:
//!   script_loader.cc ScriptLoader::PrepareScript, "!parser_inserted_ ||
//!   async || defer"), a beacon or ping VeryLow
//!   (third_party/blink/renderer/platform/loader/fetch/resource_fetcher.cc);
//! - AdjustPriorityWithPriorityHintAndRenderBlocking: fetchpriority high
//!   raises to at least High, low lowers to at most Low (a VeryHigh
//!   stylesheet only to High), render-blocking raises to at least High;
//!   ShouldLoadIncremental: stylesheets, scripts, fonts, XSL and manifests
//!   are not incremental, everything else is (resource_request_utils.cc);
//! - Blink's load priority to net's request priority: VeryHigh HIGHEST, High
//!   MEDIUM, Medium LOW, Low LOWEST, VeryLow IDLE, which is urgency 0 to 4
//!   (net/spdy/spdy_http_utils.cc ConvertRequestPriorityToQuicPriority).
//! Requests the browser process makes itself: a navigation and a subframe's
//! HIGHEST (NavigationURLLoader), a worker's script net's default, IDLE and
//! incremental (worker_script_fetcher.cc sets none; network::ResourceRequest
//! defaults to net::IDLE and net::kDefaultPriorityIncremental, true), the
//! favicon MEDIUM and incremental. Chrome 157's wire, measured for each
//! kind (wpt-results/lanes/net2/probes/fingerprint-248, h2prio.py), agrees.
//!
//! Not here (queue 290): Blink's document-position rules - the first five
//! in-document images that are not small Medium, scripts and stylesheets
//! the preload scanner finds after the first image Medium - and its
//! re-prioritization (PRIORITY frames when the parser reaches a preload, a
//! visible image's boost, which needs layout).

const std = @import("std");
const request_mod = @import("request.zig");
const Destination = request_mod.Destination;
const Initiator = request_mod.Initiator;
const InitiatorType = request_mod.InitiatorType;
const Priority = request_mod.Priority;

/// Blink's ResourceLoadPriority, least to most urgent.
pub const Level = enum(u3) {
    very_low,
    low,
    medium,
    high,
    very_high,

    /// RFC 9218 urgency: net's priority HIGHEST..IDLE as 0..4.
    pub fn urgency(self: Level) u3 {
        return 4 - @backingInt(self);
    }
};

/// Crane's internal priority object.
pub const InternalPriority = struct {
    /// RFC 9218 urgency, 0 (most urgent) to 7; 3 is the protocol's default.
    urgency: u3,
    /// RFC 9218 incremental: the response is useful as it arrives.
    incremental: bool,
    /// What a later fetchpriority hint starts from (Request constructor step
    /// 27.1): the level before the hint and render-blocking adjusted it,
    /// whether a hint applies at all (not to the browser's own requests),
    /// whether it is Blink's stylesheet exception, and the render-blocking.
    base: Level,
    adjustable: bool,
    stylesheet: bool,
    render_blocking: bool,

    /// Request constructor step 27.1: "If request's internal priority is not
    /// null, then update request's internal priority in an
    /// implementation-defined manner" - the hint `hint` in place of the one
    /// it was made with.
    pub fn withHint(self: InternalPriority, hint: Priority) InternalPriority {
        _ = hint;
        return self;
    }
};

/// What step 15 reads, and what HTML adds where Blink reads more.
pub const Inputs = struct {
    destination: Destination = .empty,
    initiator: Initiator = .empty,
    /// The request's initiator type: "beacon" and "ping" are Blink's BEACON
    /// and PING request contexts, "link" with a font destination a
    /// link-preloaded font.
    initiator_type: ?InitiatorType = null,
    priority: Priority = .auto,
    render_blocking: bool = false,
    /// HTML: a classic script that is not parser-inserted, or has an async
    /// or defer attribute (Blink's kLazyLoad).
    lazy_script: bool = false,
    /// HTML: the browser's own icon fetch (Chrome's favicon loader).
    icon: bool = false,
};

/// The internal priority for `inputs`.
pub fn compute(inputs: Inputs) InternalPriority {
    _ = inputs;
    return .{ .urgency = 3, .incremental = false, .base = .low, .adjustable = false, .stylesheet = false, .render_blocking = false };
}

// ---------------------------------------------------------------------------
// Tests: each kind against Chrome 157's wire (h2prio.py's capture: urgency
// from the `priority` field and the HEADERS weight, incremental from ", i").

fn expectPriority(urgency: u3, incremental: bool, got: InternalPriority) !void {
    try std.testing.expectEqual(urgency, got.urgency);
    try std.testing.expectEqual(incremental, got.incremental);
}

test "navigations and subframes: HIGHEST, incremental (u=0, i)" {
    try expectPriority(0, true, compute(.{ .destination = .document }));
    try expectPriority(0, true, compute(.{ .destination = .iframe }));
    try expectPriority(0, true, compute(.{ .destination = .frame }));
    // The browser's own requests take no hint.
    try expectPriority(0, true, compute(.{ .destination = .iframe, .priority = .low }));
}

test "a stylesheet is HIGHEST and whole (u=0); fetchpriority=low lowers it only to MEDIUM" {
    try expectPriority(0, false, compute(.{ .destination = .style, .initiator_type = .link }));
    try expectPriority(1, false, compute(.{ .destination = .style, .initiator_type = .link, .priority = .low }));
}

test "a font: HIGHEST from CSS, MEDIUM when a link preloads it (u=1)" {
    try expectPriority(0, false, compute(.{ .destination = .font, .initiator_type = .css }));
    try expectPriority(1, false, compute(.{ .destination = .font, .initiator_type = .link }));
}

test "a script is MEDIUM (u=1); a lazy one LOWEST (no field), unless render-blocking or fetchpriority=high" {
    try expectPriority(1, false, compute(.{ .destination = .script, .initiator_type = .script }));
    try expectPriority(3, false, compute(.{ .destination = .script, .initiator_type = .script, .lazy_script = true }));
    try expectPriority(1, false, compute(.{ .destination = .script, .initiator_type = .script, .lazy_script = true, .render_blocking = true }));
    try expectPriority(1, false, compute(.{ .destination = .script, .initiator_type = .script, .lazy_script = true, .priority = .high }));
    try expectPriority(3, false, compute(.{ .destination = .script, .initiator_type = .script, .priority = .low }));
}

test "fetch() and XMLHttpRequest: MEDIUM, incremental (u=1, i); fetchpriority=low LOWEST (i)" {
    try expectPriority(1, true, compute(.{ .initiator_type = .fetch }));
    try expectPriority(1, true, compute(.{ .initiator_type = .xmlhttprequest }));
    try expectPriority(3, true, compute(.{ .initiator_type = .fetch, .priority = .low }));
    try expectPriority(1, true, compute(.{ .initiator_type = .fetch, .priority = .high }));
}

test "an image is LOWEST and incremental (i); fetchpriority=high MEDIUM (u=1, i)" {
    try expectPriority(3, true, compute(.{ .destination = .image, .initiator_type = .img }));
    try expectPriority(1, true, compute(.{ .destination = .image, .initiator_type = .img, .priority = .high }));
    try expectPriority(3, true, compute(.{ .destination = .image, .initiator = .imageset }));
}

test "media and text tracks are LOWEST and incremental" {
    try expectPriority(3, true, compute(.{ .destination = .audio }));
    try expectPriority(3, true, compute(.{ .destination = .video }));
    try expectPriority(3, true, compute(.{ .destination = .track }));
}

test "a manifest is LOW and whole (u=2)" {
    try expectPriority(2, false, compute(.{ .destination = .manifest, .initiator = .manifest }));
}

test "a worker's script, a beacon, a ping, a report and a prefetch are IDLE (u=4, i)" {
    try expectPriority(4, true, compute(.{ .destination = .worker }));
    try expectPriority(4, true, compute(.{ .destination = .sharedworker }));
    try expectPriority(4, true, compute(.{ .destination = .serviceworker }));
    try expectPriority(4, true, compute(.{ .initiator_type = .beacon }));
    try expectPriority(4, true, compute(.{ .initiator_type = .ping }));
    try expectPriority(4, true, compute(.{ .destination = .report }));
    try expectPriority(4, true, compute(.{ .initiator = .prefetch }));
}

test "the favicon is MEDIUM and incremental (u=1, i)" {
    try expectPriority(1, true, compute(.{ .destination = .image, .icon = true }));
}

test "a later hint re-adjusts from the level before the first one (Request constructor step 27.1)" {
    const made = compute(.{ .initiator_type = .fetch, .priority = .high });
    try expectPriority(3, true, made.withHint(.low));
    try expectPriority(1, true, made.withHint(.auto));
    const navigation = compute(.{ .destination = .document });
    try expectPriority(0, true, navigation.withHint(.low));
}
