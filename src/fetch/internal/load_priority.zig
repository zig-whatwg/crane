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
        if (!self.adjustable) return self;
        var updated = self;
        updated.urgency = adjust(self.base, self.stylesheet, hint, self.render_blocking).urgency();
        return updated;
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
    /// The browser's own icon fetch (Chrome's favicon loader; HTML's icon
    /// fetch marks its request `is_favicon`).
    icon: bool = false,
};

/// The internal priority for `inputs`.
pub fn compute(inputs: Inputs) InternalPriority {
    // The browser process's own requests: no fetchpriority, no render-
    // blocking adjustment (they are not Blink's ResourceFetcher's).
    if (inputs.icon) return browserSide(.high);
    switch (inputs.destination) {
        // NavigationURLLoader: HIGHEST, for a top-level navigation and a
        // subframe's alike (Chrome 157: "u=0, i" for both).
        .document, .frame, .iframe, .object, .embed => return browserSide(.very_high),
        // worker_script_fetcher.cc and the service worker's script loaders
        // set no priority: network::ResourceRequest's net::IDLE.
        .worker, .sharedworker, .serviceworker => return browserSide(.very_low),
        // Reports (CSP violations and the Reporting API): Blink's
        // CSP_REPORT request context, VeryLow; the network service sends
        // Reporting API uploads at net::IDLE too.
        .report => return browserSide(.very_low),
        else => {},
    }
    const kind = resourceKind(inputs);
    const base: Level = level: {
        // ComputeLoadPriority: a link-preloaded font is High - "A preloaded
        // font should not take precedence over critical CSS or
        // parser-blocking scripts".
        if (kind == .font and inputs.initiator_type == .link) break :level .high;
        // A classic script that is not parser-inserted, or async, or defer:
        // kLazyLoad, Low.
        if (kind == .script and inputs.lazy_script) break :level .low;
        // BEACON and PING request contexts: VeryLow.
        if (inputs.initiator_type) |t| if (t == .beacon or t == .ping) break :level .very_low;
        break :level typeToPriority(kind);
    };
    const stylesheet = kind == .stylesheet;
    return .{
        .urgency = adjust(base, stylesheet, inputs.priority, inputs.render_blocking).urgency(),
        .incremental = loadsIncrementally(kind),
        .base = base,
        .adjustable = true,
        .stylesheet = stylesheet,
        .render_blocking = inputs.render_blocking,
    };
}

/// A request Chrome makes outside Blink's ResourceFetcher: incremental (net's
/// kDefaultPriorityIncremental), its level fixed.
fn browserSide(level: Level) InternalPriority {
    return .{ .urgency = level.urgency(), .incremental = true, .base = level, .adjustable = false, .stylesheet = false, .render_blocking = false };
}

/// Blink's ResourceType, as far as the priority model tells them apart.
const Kind = enum { stylesheet, xsl, font, script, raw, manifest, image, media, track, link_prefetch };

/// The resource type of a request Blink's ResourceFetcher would make: by its
/// destination, and by its initiator where the destination is empty.
fn resourceKind(inputs: Inputs) Kind {
    if (inputs.initiator == .prefetch) return .link_prefetch;
    return switch (inputs.destination) {
        .style => .stylesheet,
        .xslt => .xsl,
        .font => .font,
        // Module scripts of every type (JSON, text) and worklets' modules
        // are ScriptResources (ModuleScriptFetcher).
        .script, .audioworklet, .paintworklet, .json, .text => .script,
        .manifest => .manifest,
        .image => .image,
        .audio, .video => .media,
        .track => .track,
        else => .raw,
    };
}

/// TypeToPriority (resource_fetcher.cc).
fn typeToPriority(kind: Kind) Level {
    return switch (kind) {
        .stylesheet, .font => .very_high,
        .xsl, .raw, .script => .high,
        .manifest => .medium,
        .image, .media, .track => .low,
        .link_prefetch => .very_low,
    };
}

/// ShouldLoadIncremental (resource_request_utils.cc): what must be whole
/// before it is used is not incremental.
fn loadsIncrementally(kind: Kind) bool {
    return switch (kind) {
        .stylesheet, .script, .font, .xsl, .manifest => false,
        .image, .raw, .link_prefetch, .track, .media => true,
    };
}

/// AdjustPriorityWithPriorityHintAndRenderBlocking (resource_request_utils.cc).
fn adjust(level: Level, stylesheet: bool, hint: Priority, render_blocking: bool) Level {
    var adjusted = level;
    switch (hint) {
        .auto => {},
        // "Boost priority of any request type that supports priority hints."
        .high => if (@backingInt(adjusted) < @backingInt(Level.high)) {
            adjusted = .high;
        },
        // "Most content types go to kLow. The one exception is early
        // render-blocking CSS which defaults to the highest priority but can
        // be lowered to match the "high" priority of everything else."
        .low => if (stylesheet and adjusted == .very_high) {
            adjusted = .high;
        } else if (@backingInt(adjusted) > @backingInt(Level.low)) {
            adjusted = .low;
        },
    }
    // "Render-blocking is a signal that the resource is important, so we
    // bump it to at least kHigh."
    if (render_blocking and @backingInt(adjusted) < @backingInt(Level.high)) adjusted = .high;
    return adjusted;
}

/// Fetch "fetch" step 15's internal priority for `request`.
pub fn forRequest(request: anytype) InternalPriority {
    return compute(.{
        .destination = request.destination,
        .initiator = request.initiator,
        .initiator_type = request.initiator_type,
        .priority = request.priority,
        .render_blocking = request.render_blocking,
        .icon = request.is_favicon,
    });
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
