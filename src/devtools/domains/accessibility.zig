//! The Accessibility domain (lane a11y1; design tmp/plans/a11y1-design.md):
//! the accessibility tree of a frame's document as Chrome 157 answers it -
//! Blink's InspectorAccessibilityAgent
//! (third_party/blink/renderer/modules/accessibility/
//! inspector_accessibility_agent.cc) and its node builder
//! (inspector_type_builder_helper.cc), Chromium tag 157.0.8103.78, BSD-3:
//! reproduced, each function citing the one it follows.
//!
//! The tree is dom.accessibility_tree's, built for the command and dropped
//! with the command's arena; nothing here holds a node. An AX node with a DOM
//! node has that node's backendNodeId as its id (Blink's AXID is the
//! DOMNodeId); one with none has a generated negative id (ax_ids.zig).
//!
//! getFullAXTree, getPartialAXTree and queryAXTree need no enable (Blink
//! attaches its cache for them); getRootAXNode, getChildAXNodes and
//! getAXNodeAndAncestors answer "Accessibility has not been enabled."
//! without it.
//!
//! The events (batch 3; InspectorAccessibilityAgent AXEventFired,
//! AXObjectModified, ScheduleAXChangeNotification, AXReadyCallback,
//! ProcessPendingDirtyNodes): an enabled agent hears the DOM's probes
//! (dom_events.zig, behind the probes' one gate). A change arms a 260 ms
//! one-shot (kVisualUpdateCheckInterval); when it fires, at most once per
//! 250 ms (kNodeSyncThrottlePeriod), the nodes the client was sent by
//! getRootAXNode, getChildAXNodes and getAXNodeAndAncestors (Blink's
//! nodes_requested_) are built again, and those that changed go out in
//! Accessibility.nodesUpdated - Crane keeps no AX objects to mark dirty, so
//! a requested node's last-sent serialization stands for Blink's dirty mark.
//! The tab's document's load sends Accessibility.loadComplete with its root,
//! which becomes the one requested node. Only ids and bytes are kept.

const std = @import("std");
const Allocator = std.mem.Allocator;
const runtime = @import("runtime");
const dom = @import("dom");
const html = @import("html");
const interfaces = @import("interfaces");
const PageSession = @import("../page_session.zig").PageSession;
const protocol = @import("../protocol/root.zig");
const Reply = @import("../dispatch.zig").Reply;
const frames = @import("../frames.zig");
const NodeIds = @import("../node_ids.zig").NodeIds;
const AxIds = @import("../ax_ids.zig").AxIds;
const dom_domain = @import("dom.zig");
const dom_events = @import("../dom_events.zig");
const TombstoneGuard = @import("infra").tombstones.TombstoneGuard;
const BrowserSide = @import("../browser_side.zig").BrowserSide;

const A = protocol.Accessibility;
const log = std.log.scoped(.devtools);
const ax = dom.accessibility_tree;
const Tree = ax.Tree;
const Index = ax.Index;

/// Per session (Blink: one agent per session).
pub const State = struct {
    enabled: bool = false,
    /// The AX node ids the client was sent (Blink nodes_requested_), each
    /// with its frame and the serialization it was last sent as (OWNED by
    /// the session's allocator): what nodesUpdated reports on. Ids and
    /// bytes only, never nodes.
    requested: std.AutoHashMapUnmanaged(i64, Sent) = .empty,
    /// Its entries come and go for the session's life (a node detached is
    /// dropped, a node sent is added).
    requested_guard: TombstoneGuard = .{},
    /// The armed check (Blink's DocumentTimer) and its ticket, OWNED by the
    /// timer while armed; 0 when none.
    timer: runtime.TimerId = 0,
    ticket: ?*Ticket = null,
    /// When nodesUpdated last went (last_sync_times_), monotonic ns.
    last_sync_ns: ?i64 = null,
};

/// A requested node: its frame (a navigable id) and its last-sent JSON.
pub const Sent = struct { navigable: u64, json: []u8 };

/// What a check's timer carries: which Browser's which session.
const Ticket = struct { allocator: Allocator, side: *BrowserSide, session: *PageSession };

pub fn sessionEnded(session: *PageSession) void {
    const s = &session.states.Accessibility;
    if (s.enabled) if (session.side) |side| dom_events.unregisterAccessibility(side, session);
    disarm(session);
    forgetRequested(session);
    s.requested.deinit(session.allocator);
    session.states.Accessibility = .{};
}

/// InspectorAccessibilityAgent::enable (EnableAndReset: the agent joins the
/// cache, which hears the document's changes).
pub fn enable(session: *PageSession, params: A.enable.Params) !A.enable.Result {
    _ = params;
    const s = &session.states.Accessibility;
    if (s.enabled) return .{};
    if (session.side) |side| try dom_events.registerAccessibility(side, session);
    s.enabled = true;
    return .{};
}

/// InspectorAccessibilityAgent::disable: stops hearing the document and
/// forgets what was requested.
pub fn disable(session: *PageSession, params: A.disable.Params) !A.disable.Result {
    _ = params;
    const s = &session.states.Accessibility;
    if (!s.enabled) return .{};
    if (session.side) |side| dom_events.unregisterAccessibility(side, session);
    s.enabled = false;
    disarm(session);
    forgetRequested(session);
    s.last_sync_ns = null;
    return .{};
}

fn forgetRequested(session: *PageSession) void {
    const s = &session.states.Accessibility;
    var it = s.requested.valueIterator();
    while (it.next()) |sent| session.allocator.free(sent.json);
    s.requested.clearRetainingCapacity();
    s.requested_guard.reset();
}

// ============================================================================
// The commands
// ============================================================================

/// InspectorAccessibilityAgent::getFullAXTree: the frame's tree, root first,
/// to `depth` (WalkAXNodesToDepth).
pub fn getFullAXTree(session: *PageSession, params: A.getFullAXTree.Params) !A.getFullAXTree.Result {
    const bc = frames.frameNamed(session, params.frameId) orelse return session.failWithCode(.invalid_params, "Frame with the given frameId is not found.");
    const document = frames.documentOf(bc) orelse return session.failWithCode(.internal_error, "Internal error");
    var s = try Serializer.init(session, document);
    defer s.deinit();
    var nodes: std.ArrayListUnmanaged(A.AXNode) = .empty;
    try s.walkToDepth(&nodes, params.depth orelse -1);
    return .{ .nodes = nodes.items };
}

/// InspectorAccessibilityAgent::getRootAXNode.
pub fn getRootAXNode(session: *PageSession, params: A.getRootAXNode.Params) !A.getRootAXNode.Result {
    const bc = frames.frameNamed(session, params.frameId) orelse return session.failWithCode(.invalid_params, "Frame with the given frameId is not found.");
    if (!session.states.Accessibility.enabled) return session.fail("Accessibility has not been enabled.");
    const document = frames.documentOf(bc) orelse return session.failWithCode(.internal_error, "Internal error");
    var s = try Serializer.init(session, document);
    defer s.deinit();
    const root = try s.build(s.tree.root(), false);
    try s.request(root);
    return .{ .node = root };
}

/// InspectorAccessibilityAgent::getAXNodeAndAncestors: the node's object
/// and each included ancestor, up to the root.
pub fn getAXNodeAndAncestors(session: *PageSession, params: A.getAXNodeAndAncestors.Params) !A.getAXNodeAndAncestors.Result {
    if (!session.states.Accessibility.enabled) return session.fail("Accessibility has not been enabled.");
    const node = try dom_domain.nodeNamed(session, params.nodeId, params.backendNodeId, params.objectId);
    const document = documentOf(node) orelse return session.fail("Frame is detached.");
    var s = try Serializer.init(session, document);
    defer s.deinit();
    var nodes: std.ArrayListUnmanaged(A.AXNode) = .empty;
    var at = s.tree.indexOf(node) orelse {
        try nodes.append(s.arena, try s.noAXNode(node));
        return .{ .nodes = nodes.items };
    };
    while (true) {
        const built = try s.build(at, false);
        try s.request(built);
        try nodes.append(s.arena, built);
        at = s.tree.node(at).parent orelse break;
    }
    return .{ .nodes = nodes.items };
}

/// InspectorAccessibilityAgent::getChildAXNodes: the children of the
/// object named `id` (AddChildren, following ignored ones).
pub fn getChildAXNodes(session: *PageSession, params: A.getChildAXNodes.Params) !A.getChildAXNodes.Result {
    if (!session.states.Accessibility.enabled) return session.fail("Accessibility has not been enabled.");
    const bc = frames.frameNamed(session, params.frameId) orelse return session.failWithCode(.invalid_params, "Frame with the given frameId is not found.");
    const document = frames.documentOf(bc) orelse return session.failWithCode(.internal_error, "Internal error");
    var s = try Serializer.init(session, document);
    defer s.deinit();
    // StringToIntLoose: a non-number is 0, which names no object.
    const id = std.fmt.parseInt(i64, params.id, 10) catch 0;
    const index = (try s.indexOfId(id)) orelse return session.failWithCode(.invalid_params, "Invalid ID");
    var nodes: std.ArrayListUnmanaged(A.AXNode) = .empty;
    try s.addChildren(index, &nodes);
    for (nodes.items) |n| try s.request(n);
    return .{ .nodes = nodes.items };
}

/// InspectorAccessibilityAgent::getPartialAXTree: the node's object (or a
/// stand-in when it has none), its children, and its ancestors.
pub fn getPartialAXTree(session: *PageSession, params: A.getPartialAXTree.Params) !A.getPartialAXTree.Result {
    const node = try dom_domain.nodeNamed(session, params.nodeId, params.backendNodeId, params.objectId);
    const document = documentOf(node) orelse return session.fail("Frame is detached.");
    var s = try Serializer.init(session, document);
    defer s.deinit();
    var nodes: std.ArrayListUnmanaged(A.AXNode) = .empty;
    const inspected = s.tree.indexOf(node);
    if (inspected) |index| {
        try nodes.append(s.arena, try s.build(index, false));
    } else {
        try nodes.append(s.arena, try s.noAXNode(node));
    }
    if (!(params.fetchRelatives orelse true)) return .{ .nodes = nodes.items };
    if (inspected) |index| if (!s.tree.node(index).ignored) try s.addChildren(index, &nodes);
    // The first ancestor in the tree: the object's parent, or for a node
    // with none, the nearest flat-tree ancestor that has one (a shadow
    // root's host).
    const parent: ?Index = if (inspected) |index| s.tree.node(index).parent else blk: {
        var at = flatParent(node);
        while (at) |p| : (at = flatParent(p)) if (s.tree.indexOf(p)) |found| break :blk found;
        break :blk null;
    };
    const first = parent orelse return .{ .nodes = nodes.items };
    // AddAncestors: an ignored (or missing) inspected node is missing from
    // its parent's childIds, so it is put first there.
    var first_node = try s.build(first, false);
    const ignored = if (inspected) |index| s.tree.node(index).ignored else true;
    if (ignored) {
        const own: []const u8 = if (inspected) |index| try s.idString(index) else "0";
        var child_ids: std.ArrayListUnmanaged([]const u8) = .empty;
        try child_ids.append(s.arena, own);
        if (first_node.childIds) |existing| try child_ids.appendSlice(s.arena, existing);
        first_node.childIds = child_ids.items;
    }
    try nodes.append(s.arena, first_node);
    var at = s.tree.node(first).parent;
    while (at) |ancestor| : (at = s.tree.node(ancestor).parent) try nodes.append(s.arena, try s.build(ancestor, false));
    return .{ .nodes = nodes.items };
}

/// InspectorAccessibilityAgent::queryAXTree (CompleteQuery): every object
/// in the tree under the node's (a shadow root: its host's), pre-order,
/// whose name and role match - ignored ones too, their name and role sent.
pub fn queryAXTree(session: *PageSession, params: A.queryAXTree.Params) !A.queryAXTree.Result {
    var node = try dom_domain.nodeNamed(session, params.nodeId, params.backendNodeId, params.objectId);
    if (node.implements(interfaces.ShadowRoot.State)) {
        node = (interfaces.ShadowRoot.get_host(node) catch null) orelse return session.failWithCode(.invalid_params, "Root DOM node could not be found");
    }
    const document = documentOf(node) orelse return session.failWithCode(.invalid_params, "Root DOM node could not be found");
    var s = try Serializer.init(session, document);
    defer s.deinit();
    var nodes: std.ArrayListUnmanaged(A.AXNode) = .empty;
    const start = s.tree.indexOf(node) orelse return .{ .nodes = nodes.items };
    var stack: std.ArrayListUnmanaged(Index) = .empty;
    try stack.append(s.arena, start);
    while (stack.pop()) |index| {
        const object = s.tree.node(index);
        // Not in the tree: neither it nor (it has none) its children.
        if (!object.included) continue;
        // Inline text boxes are never answered (Chrome 157: a query by a
        // text's name finds the StaticText, not its boxes).
        if (object.role == .InlineTextBox) continue;
        var i = object.children.items.len;
        while (i > 0) {
            i -= 1;
            try stack.append(s.arena, object.children.items[i]);
        }
        if (params.accessibleName) |wanted| {
            const name = try ax.nameOf(s.tree, index);
            if (!std.mem.eql(u8, wanted, name)) continue;
        }
        if (params.role) |wanted| {
            // AXObject::RoleName of the serialized role (an ignored object's
            // own role: AXNodeData's role is its real one).
            if (!std.mem.eql(u8, wanted, object.role.cdpName().name)) continue;
        }
        try nodes.append(s.arena, try s.build(index, true));
    }
    return .{ .nodes = nodes.items };
}

/// The AXNode as nodesUpdated compares it: its JSON, OWNED by `allocator`.
fn serialized(allocator: Allocator, node: A.AXNode) Allocator.Error![]u8 {
    return std.json.Stringify.valueAlloc(allocator, node, .{ .emit_null_optional_fields = false }) catch return error.OutOfMemory;
}

/// The node's document, when it has a browsing context.
fn documentOf(node: *runtime.Instance) ?*runtime.Instance {
    if (node.implements(interfaces.Document.State)) return node;
    return interfaces.Node.get_ownerDocument(node) catch null;
}

/// The flat-tree parent, a shadow root's host for a shadow root.
fn flatParent(node: *runtime.Instance) ?*runtime.Instance {
    if (node.implements(interfaces.ShadowRoot.State)) return interfaces.ShadowRoot.get_host(node) catch null;
    return dom.accessibility.parent(node);
}

// ============================================================================
// The events
// ============================================================================

/// kVisualUpdateCheckInterval: a change's check, after the throttle period.
const check_ms: u64 = 260;
/// kNodeSyncThrottlePeriod.
const throttle_ns: i64 = 250 * std.time.ns_per_ms;

// The DOM's probes (dom_events.zig, for each enabled agent). Each is a
// change of the document the agent's requested nodes may show: Blink marks
// the objects it touches dirty and schedules the check
// (AXObjectCacheImpl -> AXEventFired / AXObjectModified ->
// ScheduleAXChangeNotification). Crane schedules the check and compares at
// it.

pub fn didInsertDOMNode(session: *PageSession, node: *runtime.Instance) void {
    _ = node;
    changed(session);
}

pub fn willRemoveDOMNode(session: *PageSession, node: *runtime.Instance) void {
    _ = node;
    changed(session);
}

pub fn didModifyDOMAttr(session: *PageSession, element: *runtime.Instance, name: dom.inspector_probes.AttributeName, value: ?[]const u8) void {
    _ = element;
    _ = name;
    _ = value;
    changed(session);
}

pub fn characterDataModified(session: *PageSession, node: *runtime.Instance) void {
    _ = node;
    changed(session);
}

pub fn didInvalidateStyleAttr(session: *PageSession, element: *runtime.Instance) void {
    _ = element;
    changed(session);
}

pub fn didPushShadowRoot(session: *PageSession, host: *runtime.Instance, root: *runtime.Instance) void {
    _ = host;
    _ = root;
    changed(session);
}

pub fn topLayerElementsChanged(session: *PageSession, document: *runtime.Instance) void {
    _ = document;
    changed(session);
}

pub fn slotAssignmentChanged(session: *PageSession, slot: *runtime.Instance) void {
    _ = slot;
    changed(session);
}

/// The focused area changed (HandleFocusedUIElementChanged: the old and new
/// focused objects' focus events).
pub fn focusedAreaChanged(session: *PageSession, document: *runtime.Instance) void {
    _ = document;
    changed(session);
}

/// A control's value changed (HandleValueChanged).
pub fn controlValueChanged(session: *PageSession, element: *runtime.Instance) void {
    _ = element;
    changed(session);
}

/// ScheduleAXChangeNotification: arm the one-shot unless it is armed; with
/// nothing requested there is nothing to report (MarkAXObjectDirty marks
/// only requested objects).
fn changed(session: *PageSession) void {
    const s = &session.states.Accessibility;
    if (!s.enabled or s.timer != 0 or s.requested.count() == 0) return;
    arm(session, check_ms);
}

fn arm(session: *PageSession, ms: u64) void {
    const s = &session.states.Accessibility;
    const side = session.side orelse return;
    const browser = side.browser orelse return;
    const loop = browser.event_loop orelse return;
    const timers = loop.timerInterface() orelse return;
    const ticket = side.allocator.create(Ticket) catch return;
    ticket.* = .{ .allocator = side.allocator, .side = side, .session = session };
    const id = timers.setTimeoutOwned(ms, check, ticket, dropTicket);
    if (id == 0) {
        side.allocator.destroy(ticket);
        return;
    }
    s.timer = id;
    s.ticket = ticket;
}

/// Cancel the armed check. The Browser's thread is the timer's: a check
/// cannot be running while this runs.
fn disarm(session: *PageSession) void {
    const s = &session.states.Accessibility;
    if (s.timer == 0) return;
    const ticket = s.ticket;
    const cancelled = blk: {
        const side = session.side orelse break :blk false;
        const browser = side.browser orelse break :blk false;
        const loop = browser.event_loop orelse break :blk false;
        const timers = loop.timerInterface() orelse break :blk false;
        break :blk timers.clearTimeout(s.timer);
    };
    if (cancelled) if (ticket) |t| t.allocator.destroy(t);
    s.timer = 0;
    s.ticket = null;
}

fn dropTicket(data: ?*anyopaque) void {
    const ticket: *Ticket = @ptrCast(@alignCast(data orelse return));
    ticket.allocator.destroy(ticket);
}

/// The check (ScheduleAXUpdateIfNeeded -> AXReadyCallback ->
/// ProcessPendingDirtyNodes): within the throttle period of the last sync it
/// waits out the rest; else the changed requested nodes go out.
fn check(data: ?*anyopaque) void {
    const ticket: *Ticket = @ptrCast(@alignCast(data orelse return));
    const side = ticket.side;
    const session = ticket.session;
    ticket.allocator.destroy(ticket);
    // The session is the agent's only while it is still registered.
    const registered = for (side.ax_agents.sessions.items) |agent| {
        if (agent == session) break true;
    } else false;
    if (!registered) return;
    const s = &session.states.Accessibility;
    s.timer = 0;
    s.ticket = null;
    const now = monotonicNs();
    if (s.last_sync_ns) |last| if (now - last < throttle_ns) {
        const wait_ns = throttle_ns - (now - last);
        arm(session, @intCast(@divFloor(wait_ns + std.time.ns_per_ms - 1, std.time.ns_per_ms)));
        return;
    };
    s.last_sync_ns = now;
    sendUpdates(session) catch |err| log.warn("Accessibility.nodesUpdated: {s}", .{@errorName(err)});
}

/// nodesUpdated, one per frame: each requested node built again, those
/// whose serialization changed; a node no longer in its tree is dropped
/// (IsDetached).
fn sendUpdates(session: *PageSession) !void {
    const s = &session.states.Accessibility;
    var arena_state = std.heap.ArenaAllocator.init(session.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    // The frames the requested nodes are in.
    var navigables: std.ArrayListUnmanaged(u64) = .empty;
    var values = s.requested.valueIterator();
    while (values.next()) |sent| {
        if (std.mem.indexOfScalar(u64, navigables.items, sent.navigable) == null) try navigables.append(arena, sent.navigable);
    }
    for (navigables.items) |navigable_id| {
        var gone: std.ArrayListUnmanaged(i64) = .empty;
        var nodes: std.ArrayListUnmanaged(A.AXNode) = .empty;
        const document = if (frames.navigable(session, navigable_id)) |bc| frames.documentOf(bc) else null;
        var serializer: ?Serializer = if (document) |d| try Serializer.initIn(session, arena, d) else null;
        errdefer if (serializer) |*x| x.deinit();
        var it = s.requested.iterator();
        while (it.next()) |entry| {
            if (entry.value_ptr.navigable != navigable_id) continue;
            const ser = if (serializer) |*x| x else {
                try gone.append(arena, entry.key_ptr.*);
                continue;
            };
            // Detached: no longer in its tree. An object only kept for
            // lookup (display:none, Chrome 157 removes its AXObject) is gone
            // too (the trace's events page, its hide step).
            const index = (try ser.indexOfId(entry.key_ptr.*)) orelse {
                try gone.append(arena, entry.key_ptr.*);
                continue;
            };
            if (!ser.tree.node(index).included) {
                try gone.append(arena, entry.key_ptr.*);
                continue;
            }
            const node = try ser.build(index, false);
            const json = try serialized(session.allocator, node);
            if (std.mem.eql(u8, json, entry.value_ptr.json)) {
                session.allocator.free(json);
                continue;
            }
            session.allocator.free(entry.value_ptr.json);
            entry.value_ptr.json = json;
            try nodes.append(arena, node);
        }
        // The tree's reader of style closes before the event goes out.
        if (serializer) |*x| x.deinit();
        serializer = null;
        for (gone.items) |id| if (s.requested.fetchRemove(id)) |removed| {
            s.requested_guard.noteRemoval(&s.requested);
            session.allocator.free(removed.value.json);
        };
        if (nodes.items.len > 0) session.emit(A.nodesUpdated, .{ .nodes = nodes.items });
    }
}

/// The tab's document's load (AXEventFired kLoadComplete, then
/// AXReadyCallback): loadComplete with its root, which is then the one
/// requested node (dirty_nodes_ and nodes_requested_ start again).
pub fn onNavigation(session: *PageSession, milestone: *const frames.Milestone) void {
    const s = &session.states.Accessibility;
    if (!s.enabled or milestone.navigable_id != session.tab) return;
    switch (milestone.event) {
        .load => |loaded| {
            const document: *runtime.Instance = @ptrCast(@alignCast(loaded.document.document));
            if (runtime.SlabAllocator.generationOf(document) != loaded.document.generation) return;
            sendLoadComplete(session, document) catch |err| log.warn("Accessibility.loadComplete: {s}", .{@errorName(err)});
        },
        else => {},
    }
}

fn sendLoadComplete(session: *PageSession, document: *runtime.Instance) !void {
    disarm(session);
    forgetRequested(session);
    var arena_state = std.heap.ArenaAllocator.init(session.allocator);
    defer arena_state.deinit();
    const root = root: {
        // The tree's reader of style closes before the event goes out.
        var ser = try Serializer.initIn(session, arena_state.allocator(), document);
        defer ser.deinit();
        const built = try ser.build(ser.tree.root(), false);
        try ser.request(built);
        break :root built;
    };
    session.emit(A.loadComplete, .{ .root = root });
}

fn monotonicNs() i64 {
    return @intCast(@import("platform").monotonicNow().ns);
}

// ============================================================================
// The host's answers (dom.accessibility_tree.Options)
// ============================================================================

/// HTML's (html.accessibility_host): the same answers WebDriver's computed
/// role and label read.
const options: ax.Options = html.accessibility_host.options;

// ============================================================================
// Building AXNodes (inspector_type_builder_helper.cc)
// ============================================================================

const Serializer = struct {
    session: *PageSession,
    arena: Allocator,
    tree: *Tree,
    ids: *NodeIds,
    ax_ids: *AxIds,
    document: *runtime.Instance,

    fn init(session: *PageSession, document: *runtime.Instance) !Serializer {
        return initIn(session, session.arena.?, document);
    }

    /// A serializer whose tree and nodes live in `arena` (an event's, out
    /// of any command).
    fn initIn(session: *PageSession, arena: Allocator, document: *runtime.Instance) !Serializer {
        const browser = session.browser orelse return error.NoBrowser;
        const tree = try arena.create(Tree);
        tree.* = try Tree.build(arena, document, options);
        errdefer tree.deinit();
        return .{
            .session = session,
            .arena = arena,
            .tree = tree,
            .ids = try browser.scope.of(NodeIds),
            .ax_ids = try browser.scope.of(AxIds),
            .document = document,
        };
    }

    /// Close the tree's reader of style (Tree.deinit): `defer s.deinit()`
    /// where the serializer is made.
    fn deinit(self: *Serializer) void {
        self.tree.deinit();
    }

    /// nodes_requested_.insert: the client has `node` now, as sent.
    fn request(self: *Serializer, node: A.AXNode) !void {
        const id = std.fmt.parseInt(i64, node.nodeId, 10) catch return;
        if (id == 0) return;
        const top = frames.navigable(self.session, self.session.tab) orelse return;
        const bc = findByDocument(top, self.document) orelse return;
        const allocator = self.session.allocator;
        const json = try serialized(allocator, node);
        const state = &self.session.states.Accessibility;
        state.requested_guard.beforeInsert(&state.requested);
        const entry = state.requested.getOrPut(allocator, id) catch |err| {
            allocator.free(json);
            return err;
        };
        if (entry.found_existing) allocator.free(entry.value_ptr.json);
        entry.value_ptr.* = .{ .navigable = bc.id, .json = json };
    }

    /// The object's AXID: its node's backendNodeId, or a generated one.
    fn axId(self: *Serializer, index: Index) Allocator.Error!i64 {
        const object = self.tree.node(index);
        return switch (object.source) {
            .node => |n| self.ids.idOf(n),
            .pseudo => |p| self.ids.idOfPseudo(p.element, @backingInt(p.kind)),
            .nodeless => |ordinal| self.ax_ids.idOf(.{ .parent = try self.axId(object.parent.?), .ordinal = ordinal }),
        };
    }

    fn idString(self: *Serializer, index: Index) Allocator.Error![]const u8 {
        return std.fmt.allocPrint(self.arena, "{d}", .{try self.axId(index)});
    }

    /// The object an AXID names in this tree, if any.
    fn indexOfId(self: *Serializer, id: i64) !?Index {
        if (id == 0) return null;
        if (id > 0) {
            if (self.ids.nodeOf(id)) |n| return self.tree.indexOf(n);
        }
        // A pseudo-element's or a generated id: search the tree.
        for (0..self.tree.nodes.items.len) |i| {
            const index: Index = @intCast(i);
            if (try self.axId(index) == id) return index;
        }
        return null;
    }

    /// WalkAXNodesToDepth: the root, then breadth first over unignored
    /// objects, each adding its children (AddChildren, following ignored and
    /// nodeless ones).
    fn walkToDepth(self: *Serializer, out: *std.ArrayListUnmanaged(A.AXNode), max_depth: i64) !void {
        const root = self.tree.root();
        try out.append(self.arena, try self.build(root, false));
        const Item = struct { index: Index, depth: i64 };
        var queue: std.ArrayListUnmanaged(Item) = .empty;
        try queue.append(self.arena, .{ .index = root, .depth = 1 });
        var head: usize = 0;
        while (head < queue.items.len) : (head += 1) {
            const item = queue.items[head];
            try self.addChildren(item.index, out);
            var unignored: std.ArrayListUnmanaged(Index) = .empty;
            try self.unignoredChildren(item.index, &unignored);
            for (unignored.items) |child| {
                if (max_depth == -1 or item.depth < max_depth) try queue.append(self.arena, .{ .index = child, .depth = item.depth + 1 });
            }
        }
    }

    /// AddChildren(follow_ignored = true).
    fn addChildren(self: *Serializer, index: Index, out: *std.ArrayListUnmanaged(A.AXNode)) !void {
        var stack: std.ArrayListUnmanaged(Index) = .empty;
        try pushReversed(self.arena, &stack, self.tree.node(index).children.items);
        while (stack.pop()) |child| {
            const object = self.tree.node(child);
            // Blink follows ignored objects and those with no DOM node. A
            // select's pop-up has one in Chrome (a user-agent shadow
            // element) and none in Crane: it is followed as Chrome does.
            const nodeless = object.source == .nodeless and object.role != .MenuListPopup;
            if (object.ignored or nodeless) try pushReversed(self.arena, &stack, object.children.items);
            try out.append(self.arena, try self.build(child, false));
        }
    }

    fn pushReversed(arena: Allocator, stack: *std.ArrayListUnmanaged(Index), items: []const Index) !void {
        var i = items.len;
        while (i > 0) {
            i -= 1;
            try stack.append(arena, items[i]);
        }
    }

    /// UnignoredChildrenSlow: an ignored child's unignored descendants take
    /// its place.
    fn unignoredChildren(self: *Serializer, index: Index, out: *std.ArrayListUnmanaged(Index)) !void {
        for (self.tree.node(index).children.items) |child| {
            if (self.tree.node(child).ignored) {
                try self.unignoredChildren(child, out);
            } else {
                try out.append(self.arena, child);
            }
        }
    }

    /// BuildProtocolAXNodeForAXObject.
    fn build(self: *Serializer, index: Index, force_name_and_role: bool) !A.AXNode {
        const object = self.tree.node(index);
        var node: A.AXNode = .{ .nodeId = try self.idString(index), .ignored = object.ignored };
        const described = try ax.describe(self.tree, index, force_name_and_role);
        if (object.ignored) {
            const role: ax.Role = if (force_name_and_role) object.role else .None;
            node.role = roleValue(role);
            node.chromeRole = chromeRole(role);
            if (force_name_and_role) node.name = .{ .type = .computedString, .value = .{ .string = described.name orelse "" } };
            var reasons: std.ArrayListUnmanaged(A.AXProperty) = .empty;
            for (object.reasons) |reason| try reasons.append(self.arena, try self.reasonProperty(reason));
            node.ignoredReasons = reasons.items;
        } else {
            node.role = roleValue(object.role);
            node.chromeRole = chromeRole(object.role);
            var properties: std.ArrayListUnmanaged(A.AXProperty) = .empty;
            for (described.properties) |p| try properties.append(self.arena, try self.property(p));
            node.properties = properties.items;
            var name: A.AXValue = .{ .type = .computedString, .value = .{ .string = described.name orelse "" } };
            if (described.name_sources) |sources| if (sources.len > 0) {
                name.sources = try self.valueSources(sources);
            };
            node.name = name;
            if (described.description.len > 0) node.description = .{ .type = .computedString, .value = .{ .string = described.description } };
            if (described.value) |v| node.value = try self.value(v);
        }
        var child_ids: std.ArrayListUnmanaged([]const u8) = .empty;
        for (object.children.items) |child| try child_ids.append(self.arena, try self.idString(child));
        node.childIds = child_ids.items;
        switch (object.source) {
            .node => |n| node.backendDOMNodeId = try self.ids.idOf(n),
            .pseudo => |p| node.backendDOMNodeId = try self.ids.idOfPseudo(p.element, @backingInt(p.kind)),
            .nodeless => {},
        }
        if (object.parent) |parent| {
            node.parentId = try self.idString(parent);
        } else {
            node.frameId = try self.frameIdOf(self.document);
        }
        return node;
    }

    /// BuildProtocolAXNodeForDOMNodeWithNoAXNode.
    fn noAXNode(self: *Serializer, node: *runtime.Instance) !A.AXNode {
        var reasons: std.ArrayListUnmanaged(A.AXProperty) = .empty;
        try reasons.append(self.arena, .{ .name = .notRendered, .value = .{ .type = .boolean, .value = .{ .bool = true } } });
        return .{
            .nodeId = "0",
            .ignored = true,
            .role = roleValue(.None),
            .chromeRole = chromeRole(.None),
            .ignoredReasons = reasons.items,
            .backendDOMNodeId = try self.ids.idOf(node),
        };
    }

    fn frameIdOf(self: *Serializer, document: *runtime.Instance) ![]const u8 {
        const top = frames.navigable(self.session, self.session.tab) orelse return "";
        const bc = findByDocument(top, document) orelse return "";
        return self.arena.dupe(u8, self.session.frameId(bc.id).slice());
    }

    /// CreateProperty(IgnoredReason).
    fn reasonProperty(self: *Serializer, reason: ax.IgnoredReason) !A.AXProperty {
        const name = std.meta.stringToEnum(A.AXPropertyName, @tagName(reason.reason)) orelse .notRendered;
        if (reason.related) |related| {
            return .{ .name = name, .value = .{ .type = .idref, .relatedNodes = try self.relatedNodes(&.{.{ .node = related }}) } };
        }
        return .{ .name = name, .value = .{ .type = .boolean, .value = .{ .bool = true } } };
    }

    fn property(self: *Serializer, p: ax.Property) !A.AXProperty {
        const name = std.meta.stringToEnum(A.AXPropertyName, p.name) orelse return error.UnknownProperty;
        return .{ .name = name, .value = try self.value(p.value) };
    }

    fn value(self: *Serializer, v: ax.Value) !A.AXValue {
        return switch (v) {
            .boolean => |b| .{ .type = .boolean, .value = .{ .bool = b } },
            .boolean_or_undefined => |b| .{ .type = .booleanOrUndefined, .value = .{ .bool = b } },
            .tristate => |t| .{ .type = .tristate, .value = .{ .string = t } },
            .token => |t| .{ .type = .token, .value = .{ .string = t } },
            .token_list => |t| .{ .type = .tokenList, .value = .{ .string = t } },
            .string => |t| .{ .type = .string, .value = .{ .string = t } },
            .integer => |n| .{ .type = .integer, .value = .{ .integer = n } },
            .number => |n| .{ .type = .number, .value = numberJson(n) },
            .boolean_one => .{ .type = .boolean, .value = .{ .integer = 1 } },
            .idref => |r| .{ .type = .idref, .relatedNodes = try self.relatedNodes(&.{r}) },
            .idref_list => |l| .{
                .type = .idrefList,
                .value = if (l.attribute_value) |text| .{ .string = text } else null,
                .relatedNodes = try self.relatedNodes(l.related),
            },
            .node_list => |l| .{ .type = .nodeList, .relatedNodes = try self.relatedNodes(l) },
        };
    }

    /// CreateValueSource for each name source: related elements of
    /// aria-labelledby as its attributeValue (an idrefList carrying the
    /// attribute's text), of a native source as its nativeSourceValue (a
    /// nodeList); otherwise the attribute's value as a string.
    fn valueSources(self: *Serializer, sources: []const ax.NameSource) ![]const A.AXValueSource {
        var out: std.ArrayListUnmanaged(A.AXValueSource) = .empty;
        for (sources) |source| {
            var v: A.AXValueSource = .{ .type = switch (source.type) {
                .attribute => .attribute,
                .implicit => .implicit,
                .contents => .contents,
                .placeholder => .placeholder,
                .relatedElement => .relatedElement,
            } };
            const labelledby = if (source.attribute) |a| std.mem.eql(u8, a, "aria-labelledby") or std.mem.eql(u8, a, "aria-labeledby") else false;
            if (source.related.len > 0) {
                if (labelledby) {
                    v.attributeValue = .{
                        .type = .idrefList,
                        .value = if (source.attribute_value) |text| .{ .string = text } else null,
                        .relatedNodes = try self.relatedNodes(source.related),
                    };
                } else if (source.attribute == null) {
                    v.nativeSourceValue = .{ .type = .nodeList, .relatedNodes = try self.relatedNodes(source.related) };
                }
            } else if (source.attribute_value) |text| {
                v.attributeValue = .{ .type = .string, .value = .{ .string = text } };
            }
            if (source.text) |text| v.value = .{ .type = .computedString, .value = .{ .string = text } };
            v.attribute = source.attribute;
            if (source.superseded) v.superseded = true;
            if (source.invalid) v.invalid = true;
            if (source.native_source) |native| v.nativeSource = switch (native) {
                .label => .label,
                .labelfor => .labelfor,
                .labelwrapped => .labelwrapped,
                .legend => .legend,
                .tablecaption => .tablecaption,
                .title => .title,
            };
            try out.append(self.arena, v);
        }
        return out.items;
    }

    /// RelatedNodeForAXObject: the backendDOMNodeId, the element's id as
    /// `idref`, and the text when given.
    fn relatedNodes(self: *Serializer, related: []const ax.Related) ![]const A.AXRelatedNode {
        var out: std.ArrayListUnmanaged(A.AXRelatedNode) = .empty;
        for (related) |r| {
            var node: A.AXRelatedNode = .{ .backendDOMNodeId = try self.ids.idOf(r.node) };
            if (dom.accessibility.attribute(r.node, "id")) |id| if (id.len > 0) {
                node.idref = id;
            };
            if (r.text) |text| node.text = text;
            try out.append(self.arena, node);
        }
        return out.items;
    }
};

/// CreateRoleNameValue: an ARIA role ("role") or an internal one
/// ("internalRole").
fn roleValue(role: ax.Role) A.AXValue {
    const name = role.cdpName();
    return .{ .type = if (name.internal) .internalRole else .role, .value = .{ .string = name.name } };
}

/// CreateInternalRoleValue: the role's ax_enums.mojom integer.
fn chromeRole(role: ax.Role) A.AXValue {
    return .{ .type = .internalRole, .value = .{ .integer = @backingInt(role) } };
}

/// A CDP number: an integer when the value is one (Chrome's JSON writer
/// prints 40, not 40.0).
fn numberJson(n: f64) std.json.Value {
    if (@floor(n) == n and @abs(n) < 1e15) return .{ .integer = @intFromFloat(n) };
    return .{ .float = n };
}

fn findByDocument(bc: *frames.BrowsingContext, document: *runtime.Instance) ?*frames.BrowsingContext {
    if (bc.getActiveDocument()) |active| if (active == @as(*anyopaque, @ptrCast(document))) return bc;
    for (bc.children.items) |child| {
        if (child.is_closed) continue;
        if (findByDocument(child, document)) |found| return found;
    }
    return null;
}

test "roles serialize as Chrome's: ARIA names as role, internal ones as internalRole" {
    const button = roleValue(.ToggleButton);
    try std.testing.expectEqual(A.AXValueType.role, button.type);
    try std.testing.expectEqualStrings("button", button.value.?.string);
    const root = roleValue(.RootWebArea);
    try std.testing.expectEqual(A.AXValueType.internalRole, root.type);
    try std.testing.expectEqualStrings("RootWebArea", root.value.?.string);
    try std.testing.expectEqual(@as(i64, 144), chromeRole(.RootWebArea).value.?.integer);
}

test "numbers serialize as integers when they are whole" {
    try std.testing.expectEqual(@as(i64, 40), numberJson(40).integer);
    try std.testing.expectEqual(@as(f64, 0.5), numberJson(0.5).float);
}

// ============================================================================
// Across a renderer's crash (GH #420; page_domains.Carried)
// ============================================================================

/// InspectorAccessibilityAgent's state: enabled.
pub const Carry = struct { enabled: bool = false };

pub fn carryOut(session: *PageSession, carry: *Carry) void {
    carry.enabled = session.states.Accessibility.enabled;
}

pub fn carryIn(session: *PageSession, carry: *Carry) void {
    if (carry.enabled) _ = enable(session, .{}) catch {};
}
