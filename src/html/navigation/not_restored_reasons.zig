//! HTML "not restored reasons" (7.2.8): why a document was not served from
//! the back/forward cache, as a tree that mirrors its frames.
//!
//! A Document's "bfcache blocking details" collect the reasons "make document
//! unsalvageable" records (src/dom/bfcache.zig). When a top-level
//! traversable's document is unloaded, "build not restored reasons for a
//! top-level traversable and its descendants" copies them, frame by frame,
//! into this tree, kept with the active session history entry's document
//! state; the document a later traversal makes for that entry reports it
//! through PerformanceNavigationTiming.notRestoredReasons.
//!
//! Spec: https://html.spec.whatwg.org/multipage/nav-history-apis.html#nrr-struct
//! Spec: https://html.spec.whatwg.org/multipage/browsing-the-web.html#make-document-unsalvageable

const std = @import("std");
const Allocator = std.mem.Allocator;

/// A not restored reason: the spec's list, and the user-agent specific
/// blocking reasons Crane reports. The strings are the spec's - and
/// Chrome's, the shipping implementation: its Intent to Ship (blink-dev,
/// "Back/forward cache NotRestoredReasons API", 2024) aligned Chromium's
/// web-exposed strings with these, lowercase "websocket" included, and
/// WPT's performance-timeline/not-restored-reasons and
/// websockets/back-forward-cache-* expect them.
pub const Reason = enum {
    // The spec's reasons.
    fetch,
    navigation_failure,
    parser_aborted,
    websocket,
    lock,
    masked,
    // User-agent specific blocking reasons.
    broadcastchannel_message,
    navigating,
    outstanding_network_request,
    rtc,
    sharedworker,
    unload_listener,
    webtransport,
    /// Chrome's "weblocks-contention" (back_forward_cache_can_store_document_
    /// result.cc, kWebLocksContention): a cached page's worker held a lock
    /// another environment contended for, and the page was evicted
    /// (web_locks registry, `contend`). HTML's list names no reason for it.
    weblocks_contention,
    // A kept page's service worker client could not stay (GitHub #596, lane
    // nrr2, [ruling nrr2-1]): reasons of HTML's list of user-agent specific
    // blocking reasons (specs/whatwg/html.md, "nrr-details-reason"), as
    // Chrome reports them (back_forward_cache_can_store_document_result.cc
    // NotRestoredReasonToReportString, chromium fe50016aaf48, with
    // BackForwardCacheUpdateNotRestoredReasonsName stable; Chrome 159
    // measured: wpt-results/lanes/nrr2/measurements). The registry decides
    // them at the step that causes them (service_worker registry
    // CachedEviction; a client postMessage: realm.zig `deliver`).
    //
    // HTML's fifth, "serviceworker-added" (the client "started to be
    // controlled ... while the page was in back/forward cache"), is not
    // here: nothing in Crane makes a kept client controlled but claim(),
    // which says "serviceworker-claimed" as Chrome's does. Chrome's own
    // kEnteredBackForwardCacheBeforeServiceWorkerHostAdded is a race of its
    // process model - a navigation's client committed to a frame already in
    // the cache (RenderFrameHostImpl::AddServiceWorkerClient) - and a kept
    // page in Crane commits no navigation, and adoptEnvironment sets no
    // controller. A reason with no producer is not listed.
    /// "serviceworker-claimed": Clients' claim() reached the kept client.
    serviceworker_claimed,
    /// "serviceworker-postmessage": its service worker posted the kept
    /// client a message (Client.postMessage).
    serviceworker_postmessage,
    /// "serviceworker-version-activated": a newer version replaced the kept
    /// client's active service worker.
    serviceworker_version_activated,
    /// "serviceworker-unregistered": the kept client's active service
    /// worker's registration was unregistered, and cleared.
    serviceworker_unregistered,
    // Why a top-level document could never be kept (lane bfh1, GitHub #534;
    // [ruling bfh1-11]): reasons of HTML's own list of user-agent specific
    // blocking reasons (specs/whatwg/html.md, "nrr-details-reason"), as
    // Chrome reports them (content/browser/back_forward_cache/
    // back_forward_cache_can_store_document_result.cc, NotRestoredReason-
    // ToReportString, at 2a51551387: kRelatedActiveContentsExist,
    // kHTTPMethodNotGET, kSchemeNotHTTPOrHTTPS). A traversal that skipped
    // the cache for one of them said nothing before.
    /// "The browsing context group of this Document had more than one
    /// top-level browsing context": an opener, or another top-level page
    /// in its group, could reach it.
    non_trivial_browsing_context_group,
    /// "The Document was created from an HTTP request whose method was not
    /// `GET`."
    request_method_not_get,
    /// "The Document was created from a response whose URL's scheme was not
    /// an HTTP(S) scheme."
    response_scheme_not_http_or_https,

    /// The reason's string: "navigation-failure" for .navigation_failure.
    pub fn name(self: Reason) []const u8 {
        return switch (self) {
            .fetch => "fetch",
            .navigation_failure => "navigation-failure",
            .parser_aborted => "parser-aborted",
            .websocket => "websocket",
            .lock => "lock",
            .masked => "masked",
            .broadcastchannel_message => "broadcastchannel-message",
            .navigating => "navigating",
            .outstanding_network_request => "outstanding-network-request",
            .rtc => "rtc",
            .sharedworker => "sharedworker",
            .unload_listener => "unload-listener",
            .webtransport => "webtransport",
            .weblocks_contention => "weblocks-contention",
            .serviceworker_claimed => "serviceworker-claimed",
            .serviceworker_postmessage => "serviceworker-postmessage",
            .serviceworker_version_activated => "serviceworker-version-activated",
            .serviceworker_unregistered => "serviceworker-unregistered",
            .non_trivial_browsing_context_group => "non-trivial-browsing-context-group",
            .request_method_not_get => "request-method-not-get",
            .response_scheme_not_http_or_https => "response-scheme-not-http-or-https",
        };
    }
};

/// A Document's "bfcache blocking details": a set of not restored reason
/// details - each one a reason - kept in the order they were first
/// recorded.
pub const BlockingDetails = struct {
    reasons: std.EnumSet(Reason) = .empty,
    /// The order of first recording ("append to a set").
    order: [std.meta.fieldNames(Reason).len]Reason = undefined,
    /// A byte: every Document holds this struct inline (document_state), and
    /// a usize here grew it by 8 bytes once the reasons outnumbered 16
    /// (tests/dom/nav2b7_document_state_size_test.zig pins the size).
    len: u8 = 0,

    /// "Append details to document's bfcache blocking details": a reason
    /// already in the set is not appended again.
    pub fn append(self: *BlockingDetails, reason: Reason) void {
        if (self.reasons.contains(reason)) return;
        self.reasons.insert(reason);
        self.order[self.len] = reason;
        self.len += 1;
    }

    pub fn items(self: *const BlockingDetails) []const Reason {
        return self.order[0..self.len];
    }
};

/// HTML's "not restored reasons" struct. Every slice is OWNED by the
/// allocator `deinit` is given.
pub const NotRestoredReasons = struct {
    /// The container iframe's src attribute, encoded-parsed-and-serialized
    /// (or its value as is, if that fails); null for a non-iframe container.
    src: ?[]const u8 = null,
    /// The container iframe's id attribute ("" when it has none); null for a
    /// non-iframe container.
    id: ?[]const u8 = null,
    /// The container iframe's name attribute ("" when it has none); null for
    /// a non-iframe container.
    name: ?[]const u8 = null,
    /// The document's URL, serialized; null for a cross-origin descendant.
    url: ?[]const u8 = null,
    /// A clone of the document's bfcache blocking details; null for a
    /// cross-origin descendant.
    reasons: ?[]const Reason = null,
    /// One per document-tree child navigable, in their order; null for a
    /// cross-origin descendant.
    children: ?[]NotRestoredReasons = null,

    pub fn deinit(self: *NotRestoredReasons, allocator: Allocator) void {
        inline for (.{ "src", "id", "name", "url" }) |field| {
            if (@field(self, field)) |value| allocator.free(value);
        }
        if (self.reasons) |reasons| allocator.free(reasons);
        if (self.children) |children| {
            for (children) |*child| child.deinit(allocator);
            allocator.free(children);
        }
        self.* = .{};
    }

    /// A deep copy, OWNED by `allocator`.
    pub fn clone(self: *const NotRestoredReasons, allocator: Allocator) Allocator.Error!NotRestoredReasons {
        var copy: NotRestoredReasons = .{};
        errdefer copy.deinit(allocator);
        inline for (.{ "src", "id", "name", "url" }) |field| {
            if (@field(self, field)) |value| @field(copy, field) = try allocator.dupe(u8, value);
        }
        if (self.reasons) |reasons| copy.reasons = try allocator.dupe(Reason, reasons);
        if (self.children) |children| {
            const made = try allocator.alloc(NotRestoredReasons, children.len);
            for (made) |*child| child.* = .{};
            copy.children = made;
            for (children, made) |*from, *to| to.* = try from.clone(allocator);
        }
        return copy;
    }

    /// Whether this document's own reasons are not empty (the "masked" test
    /// of "build not restored reasons for a top-level traversable" step 5.2).
    pub fn hasReasons(self: *const NotRestoredReasons) bool {
        const reasons = self.reasons orelse return false;
        return reasons.len > 0;
    }

    /// The node at `index` in a preorder walk of the tree - the root is 0,
    /// then each child with its own descendants, in order: a document's node
    /// as dom.bfcache.Builder numbers it (`Builder.nodeOf`). A masked node
    /// counts, its hidden descendants do not (they are not in the tree).
    /// Null past the last node.
    pub fn nodeAt(self: *NotRestoredReasons, index: u32) ?*NotRestoredReasons {
        var remaining = index;
        return self.walkTo(&remaining);
    }

    fn walkTo(self: *NotRestoredReasons, remaining: *u32) ?*NotRestoredReasons {
        if (remaining.* == 0) return self;
        remaining.* -= 1;
        const children = self.children orelse return null;
        for (children) |*child| {
            if (child.walkTo(remaining)) |found| return found;
        }
        return null;
    }

    /// `reason` added to this node's reasons, unless it is there already
    /// (its reasons are a clone of a document's bfcache blocking details, a
    /// set: "append to a set"). A node with none (null) gets a list of one.
    pub fn appendReason(self: *NotRestoredReasons, allocator: Allocator, reason: Reason) Allocator.Error!void {
        const reasons = self.reasons orelse &.{};
        if (std.mem.indexOfScalar(Reason, reasons, reason) != null) return;
        const grown = try allocator.alloc(Reason, reasons.len + 1);
        @memcpy(grown[0..reasons.len], reasons);
        grown[reasons.len] = reason;
        if (self.reasons) |old| allocator.free(old);
        self.reasons = grown;
    }

    /// A kept document of this tree's page was evicted from the back/forward
    /// cache for `reason` (GitHub #592; HTML "destroy a document and its
    /// descendants" step 1 - see JointHistory.addNotRestoredReason): the
    /// reason goes on the node of the document it concerns, `node` (its
    /// `nodeAt` index), as Chrome reports an eviction on the frame it
    /// evicted (NotRestoredReasonBuilder::PopulateReasons with its
    /// EvictionInfo); when that document's node is not exposed - `node` is
    /// null: the document is cross-origin to the page's, or inside a
    /// cross-origin frame - the root says "masked" instead, as "build not
    /// restored reasons for a top-level traversable" steps 5-6 mask a
    /// cross-origin descendant's reasons (Chrome's
    /// HasUnexposedCrossOriginBlockingIframe): a page never learns what a
    /// cross-origin frame did while it was cached.
    pub fn recordEviction(self: *NotRestoredReasons, allocator: Allocator, node: ?u32, reason: Reason) Allocator.Error!void {
        if (node) |index| if (self.nodeAt(index)) |target| if (target.reasons != null) {
            return target.appendReason(allocator, reason);
        };
        return self.appendReason(allocator, .masked);
    }

    /// "Build not restored reasons for a top-level traversable" steps
    /// 5.3-5.5 for a cross-origin descendant: its URL, reasons and children
    /// are not exposed (src, id and name, its container's, stay).
    pub fn mask(self: *NotRestoredReasons, allocator: Allocator) void {
        if (self.url) |url| allocator.free(url);
        self.url = null;
        if (self.reasons) |reasons| allocator.free(reasons);
        self.reasons = null;
        if (self.children) |children| {
            for (children) |*child| child.deinit(allocator);
            allocator.free(children);
        }
        self.children = null;
    }
};

const testing = std.testing;

test "every reason's string is the spec's" {
    try testing.expectEqualStrings("navigation-failure", Reason.navigation_failure.name());
    try testing.expectEqualStrings("parser-aborted", Reason.parser_aborted.name());
    try testing.expectEqualStrings("websocket", Reason.websocket.name());
    try testing.expectEqualStrings("unload-listener", Reason.unload_listener.name());
    try testing.expectEqualStrings("broadcastchannel-message", Reason.broadcastchannel_message.name());
    try testing.expectEqualStrings("serviceworker-claimed", Reason.serviceworker_claimed.name());
    try testing.expectEqualStrings("serviceworker-postmessage", Reason.serviceworker_postmessage.name());
    try testing.expectEqualStrings("serviceworker-version-activated", Reason.serviceworker_version_activated.name());
    try testing.expectEqualStrings("serviceworker-unregistered", Reason.serviceworker_unregistered.name());
}

test "a clone owns its copy, and masking drops a descendant's URL, reasons and children" {
    const allocator = testing.allocator;
    var leaf: NotRestoredReasons = .{ .url = try allocator.dupe(u8, "http://b.test/"), .reasons = try allocator.dupe(Reason, &.{.lock}) };
    var children = try allocator.alloc(NotRestoredReasons, 1);
    children[0] = leaf;
    leaf = .{};
    var root: NotRestoredReasons = .{
        .url = try allocator.dupe(u8, "http://a.test/"),
        .reasons = try allocator.dupe(Reason, &.{}),
        .children = children,
    };
    defer root.deinit(allocator);
    var copy = try root.clone(allocator);
    defer copy.deinit(allocator);
    try testing.expectEqualStrings("http://b.test/", copy.children.?[0].url.?);
    try testing.expect(copy.children.?[0].hasReasons());
    try testing.expect(!copy.hasReasons());
    copy.children.?[0].mask(allocator);
    try testing.expect(copy.children.?[0].url == null);
    try testing.expect(copy.children.?[0].reasons == null);
    // The original is untouched.
    try testing.expectEqualStrings("http://b.test/", root.children.?[0].url.?);
}

test "nodeAt numbers the nodes in preorder, a masked node counting and its hidden descendants not" {
    const allocator = testing.allocator;
    // root(0) -> [same(1) -> [grandchild(2)], masked(3), last(4)]
    const grandchildren = try allocator.alloc(NotRestoredReasons, 1);
    grandchildren[0] = .{ .reasons = try allocator.dupe(Reason, &.{}) };
    const children = try allocator.alloc(NotRestoredReasons, 3);
    children[0] = .{ .url = try allocator.dupe(u8, "http://a.test/same"), .reasons = try allocator.dupe(Reason, &.{}), .children = grandchildren };
    children[1] = .{ .name = try allocator.dupe(u8, "other") };
    children[2] = .{ .url = try allocator.dupe(u8, "http://a.test/last"), .reasons = try allocator.dupe(Reason, &.{}), .children = try allocator.alloc(NotRestoredReasons, 0) };
    var root: NotRestoredReasons = .{ .url = try allocator.dupe(u8, "http://a.test/"), .reasons = try allocator.dupe(Reason, &.{}), .children = children };
    defer root.deinit(allocator);
    try testing.expectEqual(&root, root.nodeAt(0).?);
    try testing.expectEqual(&root.children.?[0], root.nodeAt(1).?);
    try testing.expectEqual(&root.children.?[0].children.?[0], root.nodeAt(2).?);
    try testing.expectEqual(&root.children.?[1], root.nodeAt(3).?);
    try testing.expectEqual(&root.children.?[2], root.nodeAt(4).?);
    try testing.expect(root.nodeAt(5) == null);
}

test "an eviction's reason goes on its document's node, or masked on the root for a hidden one, each once" {
    const allocator = testing.allocator;
    const children = try allocator.alloc(NotRestoredReasons, 2);
    children[0] = .{ .url = try allocator.dupe(u8, "http://a.test/same"), .reasons = try allocator.dupe(Reason, &.{}), .children = try allocator.alloc(NotRestoredReasons, 0) };
    // A masked (cross-origin) frame: no reasons to add to.
    children[1] = .{ .name = try allocator.dupe(u8, "other") };
    var root: NotRestoredReasons = .{ .url = try allocator.dupe(u8, "http://a.test/"), .reasons = try allocator.dupe(Reason, &.{}), .children = children };
    defer root.deinit(allocator);

    try root.recordEviction(allocator, 1, .broadcastchannel_message);
    try testing.expectEqualSlices(Reason, &.{.broadcastchannel_message}, root.children.?[0].reasons.?);
    try testing.expectEqual(@as(usize, 0), root.reasons.?.len);
    // A hidden document (null), a masked node, or a node past the end: the
    // root says masked - once.
    try root.recordEviction(allocator, null, .broadcastchannel_message);
    try root.recordEviction(allocator, 2, .weblocks_contention);
    try root.recordEviction(allocator, 9, .lock);
    try testing.expectEqualSlices(Reason, &.{.masked}, root.reasons.?);
    try testing.expect(root.children.?[1].reasons == null);
    // The page's own document.
    try root.recordEviction(allocator, 0, .weblocks_contention);
    try testing.expectEqualSlices(Reason, &.{ .masked, .weblocks_contention }, root.reasons.?);
}

test "a clone that runs out of memory frees what it made" {
    const allocator = testing.allocator;
    var root: NotRestoredReasons = .{ .url = try allocator.dupe(u8, "http://a.test/"), .reasons = try allocator.dupe(Reason, &.{ .fetch, .masked }) };
    defer root.deinit(allocator);
    var index: usize = 0;
    while (index < 3) : (index += 1) {
        var failing = testing.FailingAllocator.init(allocator, .{ .fail_index = index });
        if (root.clone(failing.allocator())) |made| {
            var copy = made;
            copy.deinit(failing.allocator());
        } else |err| try testing.expectEqual(error.OutOfMemory, err);
    }
}
