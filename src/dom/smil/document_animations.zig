//! SVG animation elements in a document: where the timing model
//! (timed_element.zig, time_container.zig) meets the DOM.
//!
//! - An outermost svg element that is connected has a timeline (SVG
//!   Animations 2 4.1: "The outermost svg element of an SVG document
//!   fragment defines a timeline"); its document lists it. The timeline
//!   begins when the document's load event has fired, or at once for an svg
//!   element inserted into a document that has loaded (SVG Animations 2 4.1
//!   'timelinebegin' "loadend"; Blink SVGSVGElement::InsertedInto and
//!   Document::DispatchLoadAndPageshowEvents -> StartAnimations).
//!
//!   Whose timeline an animation element is on: its outermost svg
//!   element's, as SVG Animations 2 4.1 and 5.8 define it and Firefox does
//!   (SVGAnimationElement::GetTimeContainer -> the outer svg element).
//!   Chrome and Safari give every svg element a timeline of its own and an
//!   animation element its nearest svg ancestor's (Blink
//!   SVGSMILElement::InsertedInto, ownerSVGElement()). Golden rule 2: the
//!   spec changed (SVG 1.1 made each svg element a document fragment) and
//!   one browser ships the newer text, so Crane implements it.
//!
//! - A connected animation element is scheduled on that timeline, with its
//!   target element (SVG Animations 2 2.5: its href's element, else its
//!   parent) and its syncbase conditions connected to the timed elements
//!   their ids name.
//!
//! - HTML "update the rendering" step 11 moves every started timeline of the
//!   document to the document's animation time (Blink runs SMIL in the same
//!   frame step, PageAnimator::ServiceScriptedAnimations ->
//!   SVGDocumentExtensions::ServiceSmilOnAnimationFrame), queues the
//!   TimeEvents each element's change raised - a task per element on its
//!   realm's loop, the DOM manipulation task source, as Blink
//!   (EnqueueEvent) and Gecko (FireTimeEventAsync) dispatch them, after the
//!   sample - and asks for the next frame while a timeline has a time to
//!   come.
//!
//! - The animated values: each target attribute's sandwich of contributing
//!   <set>, <animate> and <animateTransform> elements, folded lowest
//!   priority first over the attribute's base value (SMIL Animation 3.5:
//!   later begin is higher, then later in tree order; "each additive
//!   animation adds its effect to the result of all sandwich layers
//!   below"), as the CSS property sandwich is (computedOverrideBlock). An
//!   <animate>'s value comes from its animation function
//!   (animation_function.zig) in the attribute's type (attribute_types.zig):
//!   a string, enumeration or boolean discretely here, every typed attribute
//!   through dom.svg_animation_values (lane svgtyped1, batch D). Read by the
//!   SVG DOM's animVal; computed again on read after any change
//!   (`values_dirty`); the DOM attribute itself never changes.
//!
//! Lifetimes. The per-element states are their impls' (SVGAnimationElement
//! owns an `AnimationState`, SVGSVGElement a `Timeline`), reached through
//! the hooks the impls install. Elements are held weakly - a document's
//! list of timelines, an animation's target - by same_object.Link: nothing
//! here keeps a node alive. A queued TimeEvent task holds its element
//! (node_holds.ElementTask) until it runs.
//!
//! lint-impls: hook for SVGAnimationElement, SVGSVGElement
const std = @import("std");
const invariant = @import("invariant");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const webidl = @import("webidl");
const dictionaries = @import("dictionaries");
const Hook = @import("process").hook.Hook;
const element_data = @import("../element_data.zig");
const element_references = @import("../element_references.zig");
const instance_bridge = @import("../instance_bridge.zig");
const NodeBase = @import("../node_base.zig").NodeBase;
const same_object = @import("../same_object.zig");
const node_holds = @import("../node_holds.zig");
const update_the_rendering = @import("../update_the_rendering.zig");
const animations_registry = @import("../animations/registry.zig");
const document_internals = @import("../document_internals.zig");
const document_lifecycle = @import("../document_lifecycle.zig");
const event_construction = @import("../event_construction.zig");
const fire_event = @import("../fire_event.zig");
const reflected_with_fallback = @import("../reflected_with_fallback.zig");
const event_handlers = @import("../event_handlers.zig");
const css = @import("css");
const infra = @import("infra");
const resource_loading = @import("../style/resource_loading.zig");
const style_hooks = @import("../style/hooks.zig");
const csp_violations = @import("../csp_violations.zig");
const time_mod = @import("time.zig");
const parse = @import("parse.zig");
const timed = @import("timed_element.zig");
const animation_function = @import("animation_function.zig");
const attribute_types = @import("attribute_types.zig");
const css_values = @import("css_values.zig");
const svg_animation_values = @import("../svg_animation_values.zig");
const svg_lengths = @import("../svg_lengths.zig");
const effect_stack = @import("../animations/effect_stack.zig");
const TimeContainer = @import("time_container.zig").TimeContainer;

const Time = time_mod.Time;
const TimedElement = timed.TimedElement;
const Link = same_object.Link;
const Allocator = std.mem.Allocator;
const log = std.log.scoped(.smil);

pub const svg_namespace = "http://www.w3.org/2000/svg";
const xlink_namespace = "http://www.w3.org/1999/xlink";

// ============================================================================
// The states the impls own
// ============================================================================

/// The animation elements (SVG Animations 2 2.1).
pub const Kind = enum(u2) { set, animate, animate_motion, animate_transform };

pub fn kindOf(local_name: []const u8) ?Kind {
    if (std.mem.eql(u8, local_name, "set")) return .set;
    if (std.mem.eql(u8, local_name, "animate")) return .animate;
    if (std.mem.eql(u8, local_name, "animateMotion")) return .animate_motion;
    if (std.mem.eql(u8, local_name, "animateTransform")) return .animate_transform;
    return null;
}

/// An animation element's state: its timed element, its target, and the
/// timeline it is on. OWNED by the SVGAnimationElement impl, a block of its
/// Browser's arena in a side table (dom.orphan_states.Swept): `detach` then
/// `deinit` in the element's own teardown, `deinit` alone in an orphan's
/// sweep. Never moved once made: the timed element is pointed at.
pub const AnimationState = struct {
    allocator: Allocator,
    timed: TimedElement,
    /// The animation element. Its own state: never a hold.
    element: *runtime.Instance,
    /// SVG Animations 2 2.5: the element this animation modifies, while it
    /// is connected. A weak link.
    target: ?Link = null,
    /// The outermost svg element whose timeline schedules `timed`.
    timeline_svg: ?Link = null,

    pub fn init(allocator: Allocator, element: *runtime.Instance) AnimationState {
        return .{ .allocator = allocator, .timed = TimedElement.init(allocator), .element = element };
    }

    /// Off the timeline and the syncbases (the element's own teardown).
    pub fn detach(self: *AnimationState) void {
        self.timed.detach();
    }

    /// What the state owns (dom.orphan_states: no instance is read).
    pub fn deinit(self: *AnimationState) void {
        self.timed.deinit();
    }

    fn fromTimed(timed_element: *TimedElement) *AnimationState {
        return @fieldParentPtr("timed", timed_element);
    }
};

/// An outermost svg element's timeline. OWNED by the SVGSVGElement impl,
/// made the first time an animation needs it, a block of its Browser's arena
/// in a side table (dom.orphan_states.Swept): `detach` then `deinit` in the
/// svg element's own teardown, `deinit` alone in an orphan's sweep.
pub const Timeline = struct {
    container: TimeContainer,

    pub fn init(allocator: Allocator) Timeline {
        return .{ .container = TimeContainer.init(allocator) };
    }

    /// Leave the animations on no timeline (the svg element's teardown).
    pub fn detach(self: *Timeline) void {
        self.container.detachAll();
    }

    /// What the timeline owns (dom.orphan_states: no instance is read).
    pub fn deinit(self: *Timeline) void {
        self.container.deinit();
    }
};

pub const AnimationElementSteps = struct {
    /// The state of `element`, an animation element; null for any other.
    state_of: *const fn (element: *runtime.Instance) ?*AnimationState,
};

pub const SvgElementSteps = struct {
    /// The timeline of `svg`, an svg element - made when `create` is set;
    /// null for any other element.
    timeline_of: *const fn (svg: *runtime.Instance, create: bool) ?*Timeline,
    /// Whether `element` is an svg element: its brand, no lookup.
    is_svg: *const fn (element: *runtime.Instance) bool,
};

/// Process-wide, written once at start-up (hook.zig).
var animation_steps: Hook(?AnimationElementSteps) = .init(null);
/// Process-wide, written once at start-up (hook.zig).
var svg_steps: Hook(?SvgElementSteps) = .init(null);

/// Called by SVGAnimationElement's installHooks, once, at process start.
pub fn installAnimationElement(steps: AnimationElementSteps) void {
    animation_steps.install(steps);
}

/// Called by SVGSVGElement's installHooks, once, at process start.
pub fn installSvgElement(steps: SvgElementSteps) void {
    svg_steps.install(steps);
}

pub fn stateOf(element: *runtime.Instance) ?*AnimationState {
    const steps = animation_steps.get() orelse return null;
    return steps.state_of(element);
}

fn timelineOf(svg: *runtime.Instance, create: bool) ?*Timeline {
    const steps = svg_steps.get() orelse return null;
    return steps.timeline_of(svg, create);
}

// ============================================================================
// A document's timelines and animated values
// ============================================================================

/// One target attribute's animated value.
pub const AnimatedValue = struct {
    target: Link,
    /// The attribute's namespace and local name, and its value. Owned.
    namespace: ?[]u8,
    local_name: []u8,
    value: []u8,

    fn deinit(self: *AnimatedValue, allocator: Allocator) void {
        if (self.namespace) |ns| allocator.free(ns);
        allocator.free(self.local_name);
        allocator.free(self.value);
    }
};

/// One target element's override style: the CSS properties animations set
/// on it (SVG Animations 2 2.6), as a declaration block. Owned.
pub const AnimatedStyle = struct {
    target: Link,
    block: css.declarations.DeclarationBlock,
};

/// When an outermost svg element's timeline began, for one that has no
/// timeline yet. The link tells a reused address from the element.
pub const LateBegin = struct {
    svg: Link,
    at: Time,
};

/// A document's SVG animation state, in its rare data: the outermost svg
/// elements with a timeline, and the animated values computed last.
pub const DocumentState = struct {
    timelines: std.ArrayListUnmanaged(Link) = .empty,
    values: std.ArrayListUnmanaged(AnimatedValue) = .empty,
    styles: std.ArrayListUnmanaged(AnimatedStyle) = .empty,
    /// The CSS property animations whose values must be COMPUTED on their
    /// target (css_values.zig): every layer of each (target, property) that
    /// has one, lowest priority first. The style engine folds them over the
    /// target's style without SMIL (computedOverrideBlock).
    computed: std.ArrayListUnmanaged(ComputedLayer) = .empty,
    /// A hash of what `styles` declared at the last computation: a change
    /// re-keys the document's cached styles.
    style_signature: u64 = 0,
    values_dirty: bool = false,
    /// The time the document's timelines began at its load: the begin of
    /// every outermost svg element connected then that has no timeline yet.
    loaded_at: ?Time = null,
    /// The outermost svg elements inserted after the load that have no
    /// timeline yet, with the time each was inserted - the time its
    /// timeline began (Blink SVGSVGElement::InsertedInto, Gecko
    /// SVGSVGElement::BindToTree, WebKit SVGSVGElement::insertedIntoAncestor
    /// start the time container then, animations or not). Only the time is
    /// kept until an animation or a timeline method needs the timeline;
    /// an entry goes with its element's removal.
    late_begins: std.AutoHashMapUnmanaged(*runtime.Instance, LateBegin) = .empty,
    /// An svg element moved in and out of a loaded document puts and
    /// removes its entry each time (infra.tombstones).
    late_begins_guard: infra.tombstones.TombstoneGuard = .{},

    pub fn deinit(self: *DocumentState, allocator: Allocator) void {
        self.late_begins.deinit(allocator);
        self.timelines.deinit(allocator);
        for (self.values.items) |*value| value.deinit(allocator);
        self.values.deinit(allocator);
        for (self.styles.items) |*style| style.block.deinit();
        self.styles.deinit(allocator);
        self.computed.deinit(allocator);
    }
};

/// One layer of a computed CSS property animation's sandwich (SMIL
/// Animation 3.5). Its strings are BORROWED from the animation element's
/// attributes: an attribute change sets `values_dirty`, and every reader
/// computes the layers again first.
pub const ComputedLayer = struct {
    target: Link,
    /// The <animate> or <set> element.
    animation: Link,
    property: []const u8,
    /// A <set>'s value; null for an <animate>, whose value attributes are
    /// read again when the style asks.
    fixed: ?[]const u8,
    /// The animation's simple-time fraction and iteration at the sample.
    fraction: f32,
    repeat: u32,
};

fn documentState(document: *runtime.Instance, create: bool) ?*DocumentState {
    const internal = document_internals.getInternal(document) orelse return null;
    if (!create) {
        const rare = internal.rareData() orelse return null;
        return &rare.smil;
    }
    const rare = internal.ensureRareData(document) catch return null;
    return &rare.smil;
}

fn documentOf(node: *runtime.Instance) ?*runtime.Instance {
    return interfaces.Node.get_ownerDocument(node) catch null;
}

/// The document timeline's time (Web Animations 4.3: the document's
/// animation time), or null while the document is not fully active.
fn documentNow(document: *runtime.Instance) ?Time {
    const ms = animations_registry.documentTime(document) orelse return null;
    return Time.fromMilliseconds(ms);
}

/// The document timeline's time for `node`'s document, or 0 when it has
/// none (a document that is not fully active: its timelines do not move).
fn nowOf(node: *runtime.Instance) Time {
    const document = documentOf(node) orelse return .zero;
    return documentNow(document) orelse .zero;
}

fn isConnected(node: *runtime.Instance) bool {
    return interfaces.Node.get_isConnected(node) catch false;
}

fn svgName(element: *runtime.Instance) ?[]const u8 {
    const view = element_data.of(element) orelse return null;
    if (view.name.namespace != .svg) return null;
    return view.name.local_name;
}

/// The outermost svg element of the SVG document fragment `element` is in
/// (SVG 2 5.1.1: an svg element "that is not a child of another SVG
/// element"): up through its SVG ancestors, the last svg element met.
pub fn outermostSvgElement(element: *runtime.Instance) ?*runtime.Instance {
    var outermost: ?*runtime.Instance = null;
    var current: ?*runtime.Instance = element;
    while (current) |node| {
        const name = svgName(node) orelse break;
        if (std.mem.eql(u8, name, "svg")) outermost = node;
        current = interfaces.Node.get_parentElement(node) catch null;
    }
    return outermost;
}

fn isOutermost(svg: *runtime.Instance) bool {
    const parent = (interfaces.Node.get_parentElement(svg) catch null) orelse return true;
    return svgName(parent) == null;
}

/// The timeline `svg` (an outermost svg element) defines, listed in its
/// document.
fn registeredTimeline(svg: *runtime.Instance) ?*Timeline {
    const timeline = ensureTimeline(svg) orelse return null;
    const document = documentOf(svg) orelse return timeline;
    const state = documentState(document, true) orelse return timeline;
    for (state.timelines.items) |link| {
        if (link.instance == svg and link.isLive()) return timeline;
    }
    state.timelines.append(document.ctx.allocator, Link.to(svg)) catch return timeline;
    return timeline;
}

/// `svg`'s timeline, made if it has none. A connected outermost svg
/// element's timeline began at the load or at its insertion after it, so
/// one made later starts at that time, not now: an animation added to it
/// is on the timeline the element has had since (Blink
/// SMILTimeContainer::Start from SVGSVGElement::InsertedInto, for every
/// outermost svg element).
fn ensureTimeline(svg: *runtime.Instance) ?*Timeline {
    if (timelineOf(svg, false)) |timeline| return timeline;
    const timeline = timelineOf(svg, true) orelse return null;
    if (!isConnected(svg) or !isOutermost(svg)) return timeline;
    const document = documentOf(svg) orelse return timeline;
    if (!canStart(document)) return timeline; // startAnimations starts it
    const state = documentState(document, false);
    const began = if (state) |s| takeBegin(s, svg) else null;
    timeline.container.start(began orelse documentNow(document).?);
    return timeline;
}

/// When `svg`'s timeline began, for an svg element with none yet: its
/// insertion after the load, else the load. Null when neither is known.
fn beganAt(state: *DocumentState, svg: *runtime.Instance) ?Time {
    if (state.late_begins.get(svg)) |late| {
        if (late.svg.instance == svg and late.svg.isLive()) return late.at;
    }
    return state.loaded_at;
}

/// `beganAt`, and the entry goes: the timeline holds the time from now on.
fn takeBegin(state: *DocumentState, svg: *runtime.Instance) ?Time {
    const began = beganAt(state, svg);
    forgetBegin(state, svg);
    return began;
}

fn forgetBegin(state: *DocumentState, svg: *runtime.Instance) void {
    if (state.late_begins.count() == 0) return;
    if (state.late_begins.remove(svg)) state.late_begins_guard.noteRemoval(&state.late_begins);
}

/// An outermost svg element with no timeline became connected: a loaded
/// document's keeps the time it began, for the timeline an animation or a
/// timeline method makes later; before the load, the document is told to
/// keep the load's time.
fn noteBegin(svg: *runtime.Instance, document: *runtime.Instance) void {
    // A document that is not fully active (DOMParser's, an inert one) has
    // no animation time, and its timelines do not begin.
    const now = documentNow(document) orelse return;
    const state = documentState(document, true) orelse return;
    if (!document_lifecycle.isCompletelyLoaded(document)) return;
    state.late_begins_guard.beforeInsert(&state.late_begins);
    state.late_begins.put(document.ctx.allocator, svg, .{ .svg = Link.to(svg), .at = now }) catch return;
}

fn unregisterTimeline(svg: *runtime.Instance, document: *runtime.Instance) void {
    const state = documentState(document, false) orelse return;
    forgetBegin(state, svg);
    var kept: usize = 0;
    for (state.timelines.items) |link| {
        if (!link.isLive() or link.instance == svg) continue;
        state.timelines.items[kept] = link;
        kept += 1;
    }
    state.timelines.shrinkRetainingCapacity(kept);
}

fn markValuesDirty(node: *runtime.Instance) void {
    const document = documentOf(node) orelse return;
    const state = documentState(document, false) orelse return;
    state.values_dirty = true;
}

/// Whether the document's timelines can start: its load event fired, and
/// it is fully active (the timeline runs on its animation time).
fn canStart(document: *runtime.Instance) bool {
    return document_lifecycle.isCompletelyLoaded(document) and documentNow(document) != null;
}

// ============================================================================
// Insertion, removal, attribute changes
// ============================================================================

/// DOM insertion steps, for every inserted node (dom.mutation).
pub fn insertionSteps(node: *NodeBase) void {
    if (node.node_type != 1 or !node.is_connected) return;
    const element = instanceOf(node) orelse return;
    // Two brand checks (one ancestry entry each) before any lookup: nearly
    // every inserted element is neither an svg nor an animation element.
    if (isSvgElement(element)) {
        if (isOutermost(element)) svgInserted(element);
        return;
    }
    const state = stateOf(element) orelse return;
    animationInserted(state);
}

/// DOM removing steps (dom.mutation): `node` left a connected tree.
pub fn removingSteps(node: *NodeBase, old_parent: ?*NodeBase) void {
    _ = old_parent;
    if (node.node_type != 1) return;
    const element = instanceOf(node) orelse return;
    if (isSvgElement(element)) {
        if (documentOf(element)) |document| unregisterTimeline(element, document);
        return;
    }
    const state = stateOf(element) orelse return;
    animationRemoved(state);
}

/// Whether `element` is an svg element (SVGSVGElement's brand).
fn isSvgElement(element: *runtime.Instance) bool {
    const steps = svg_steps.get() orelse return false;
    return steps.is_svg(element);
}

fn instanceOf(node: *NodeBase) ?*runtime.Instance {
    const ptr = instance_bridge.getInstance(node) orelse return null;
    return @ptrCast(@alignCast(ptr));
}

/// An outermost svg element became connected: its timeline is listed, and
/// begins at once in a document that has loaded.
fn svgInserted(svg: *runtime.Instance) void {
    const document = documentOf(svg) orelse return;
    // Only an svg element an animation or a timeline method gave a timeline
    // has one: most never do, and keep only the time theirs began.
    if (timelineOf(svg, false) == null) return noteBegin(svg, document);
    const timeline = registeredTimeline(svg) orelse return;
    if (!timeline.container.started and canStart(document)) {
        timeline.container.start(documentNow(document).?);
        dispatchQueued(&timeline.container);
        markValuesDirty(svg);
    }
    requestFrameIfNeeded(document);
}

fn animationInserted(state: *AnimationState) void {
    const element = state.element;
    // The timing attributes, as they are now (the parser set them before
    // the element was inserted; script may have set them while it was out).
    readTimingAttributes(state);
    const outermost = outermostSvgElement(element) orelse return;
    const timeline = registeredTimeline(outermost) orelse return;
    const document = documentOf(element) orelse return;
    resolveTarget(state);
    connectSyncBases(state);
    if (state.timed.container == null) {
        const now = documentNow(document) orelse Time.zero;
        timeline.container.schedule(&state.timed, now) catch return;
        state.timeline_svg = Link.to(outermost);
        if (state.timed.addedToTimeContainer()) queueEvents(element, .{ .begin = true }, 0);
        connectPendingSyncBases(&timeline.container);
    }
    markValuesDirty(element);
    requestFrameIfNeeded(document);
}

fn animationRemoved(state: *AnimationState) void {
    if (state.timed.container) |container| {
        // An active element raises its end as it leaves its timeline
        // (Blink SVGSMILElement::RemovedFromTimeContainer).
        if (state.timed.active_state == .active and container.started) queueEvents(state.element, .{ .end = true }, 0);
        container.unschedule(&state.timed);
    }
    state.timeline_svg = null;
    state.timed.disconnectSyncBases();
    state.target = null;
    markValuesDirty(state.element);
}

/// Read every timing attribute of `state`'s element into its timed element.
fn readTimingAttributes(state: *AnimationState) void {
    const view = element_data.of(state.element) orelse return;
    setBeginOrEnd(state, .begin, view.findValue(null, "begin"));
    setBeginOrEnd(state, .end, view.findValue(null, "end"));
    state.timed.setDur(view.findValue(null, "dur"));
    state.timed.setRepeatDur(view.findValue(null, "repeatDur"));
    state.timed.setRepeatCount(view.findValue(null, "repeatCount"));
    state.timed.setMin(view.findValue(null, "min"));
    state.timed.setMax(view.findValue(null, "max"));
    state.timed.setRestart(view.findValue(null, "restart"));
    state.timed.setFill(view.findValue(null, "fill"));
}

fn setBeginOrEnd(state: *AnimationState, which: parse.BeginOrEnd, text: ?[]const u8) void {
    var list = state.timed.setBeginOrEnd(which, text) catch return;
    list.deinit(state.allocator);
}

/// The attribute change steps of an animation element (installed for the
/// SVG animation elements' local names: dom.attribute_change_steps).
pub fn attributeChanged(element: *runtime.Instance, local_name: []const u8, old_value: ?[]const u8, value: ?[]const u8, namespace: ?[]const u8) void {
    _ = old_value;
    const state = stateOf(element) orelse return;
    if (namespace != null) {
        // xlink:href names the target as href does.
        if (std.mem.eql(u8, namespace.?, xlink_namespace) and std.mem.eql(u8, local_name, "href")) targetChanged(state);
        return;
    }
    if (std.mem.eql(u8, local_name, "begin") or std.mem.eql(u8, local_name, "end")) {
        setBeginOrEnd(state, if (local_name[0] == 'b') .begin else .end, value);
        if (state.timed.container != null) {
            connectSyncBases(state);
            state.timed.instanceListsChanged();
        }
    } else if (std.mem.eql(u8, local_name, "dur")) {
        state.timed.setDur(value);
    } else if (std.mem.eql(u8, local_name, "repeatDur")) {
        state.timed.setRepeatDur(value);
    } else if (std.mem.eql(u8, local_name, "repeatCount")) {
        state.timed.setRepeatCount(value);
    } else if (std.mem.eql(u8, local_name, "min")) {
        state.timed.setMin(value);
    } else if (std.mem.eql(u8, local_name, "max")) {
        state.timed.setMax(value);
    } else if (std.mem.eql(u8, local_name, "restart")) {
        state.timed.setRestart(value);
    } else if (std.mem.eql(u8, local_name, "fill")) {
        state.timed.setFill(value);
        markValuesDirty(element);
    } else if (std.mem.eql(u8, local_name, "href")) {
        targetChanged(state);
        return;
    } else if (isAnimationValueAttribute(local_name)) {
        markValuesDirty(element);
        return;
    } else if (handlerEventType(local_name)) |event_type| {
        handlerAttributeChanged(element, event_type, value);
        return;
    } else {
        return;
    }
    if (documentOf(element)) |document| requestFrameIfNeeded(document);
}

/// The attributes that decide an animation's values: its target attribute
/// (SVG Animations 2 2.6) and the animation value and addition attributes
/// (2.10, 2.11).
fn isAnimationValueAttribute(local_name: []const u8) bool {
    const names = [_][]const u8{ "attributeName", "attributeType", "to", "from", "by", "values", "calcMode", "keyTimes", "keySplines", "additive", "accumulate" };
    for (names) |name| {
        if (std.mem.eql(u8, local_name, name)) return true;
    }
    return false;
}

/// The animation event attributes (SVG 2 15.8: onbegin, onend, onrepeat)
/// and the events their handlers are for.
fn handlerEventType(local_name: []const u8) ?[]const u8 {
    if (std.mem.eql(u8, local_name, "onbegin")) return "beginEvent";
    if (std.mem.eql(u8, local_name, "onend")) return "endEvent";
    if (std.mem.eql(u8, local_name, "onrepeat")) return "repeatEvent";
    return null;
}

/// HTML 8.1.8.1's attribute change steps for an event handler content
/// attribute, for the animation event attributes: Element's own steps cover
/// the global event handlers, whose event type is the name less "on"; these
/// three name another (SVG 2 15.8; Blink SVGSMILElement::ParseAttribute).
fn handlerAttributeChanged(element: *runtime.Instance, event_type: []const u8, value: ?[]const u8) void {
    const body = value orelse {
        // The main world's handler (event_handlers.deactivateForContentAttribute).
        event_handlers.deactivateForContentAttribute(element, event_type);
        return;
    };
    // Step 5.1: a CSP-blocked replacement leaves the old handler value.
    if (csp_violations.shouldBlockInline(element, .script_attribute, body, .{})) return;
    const document = documentOf(element) orelse return;
    const url = interfaces.Document.get_URL(document) catch return;
    defer document.ctx.allocator.free(url);
    event_handlers.setRaw(element, event_type, .{ .body = body, .url = url }) catch {};
}

fn targetChanged(state: *AnimationState) void {
    if (state.timed.container == null) return;
    resolveTarget(state);
    markValuesDirty(state.element);
}

/// SVG Animations 2 2.5: the href's element (a same-document reference),
/// else the parent element; an SVG element that is connected, or none.
fn resolveTarget(state: *AnimationState) void {
    state.target = null;
    const element = state.element;
    const href = reflected_with_fallback.value(element, "href", xlink_namespace) catch null;
    const target: ?*runtime.Instance = if (href) |reference| blk: {
        const hash = std.mem.indexOfScalar(u8, reference, '#') orelse break :blk null;
        // Only a reference into this document names a target.
        if (std.mem.trim(u8, reference[0..hash], " \t\r\n").len != 0) break :blk null;
        break :blk element_references.byId(element, reference[hash + 1 ..]);
    } else interfaces.Node.get_parentElement(element) catch null;
    const resolved = target orelse return;
    if (svgName(resolved) == null or !isConnected(resolved)) return;
    state.target = Link.to(resolved);
}

/// Connect each syncbase condition to the animation element its id names
/// in the element's tree scope (Blink SVGSMILElement::Condition::
/// ConnectSyncBase).
fn connectSyncBases(state: *AnimationState) void {
    for (state.timed.sync_conditions.items, 0..) |condition, i| {
        const base_element = element_references.byId(state.element, condition.base_id);
        const base_state: ?*AnimationState = if (base_element) |b| stateOf(b) else null;
        state.timed.connectSyncBase(i, if (base_state) |b| &b.timed else null) catch continue;
    }
}

/// An animation element joined `container`: the syncbase conditions of its
/// other elements that named no element yet look again - the id may be the
/// new element's (Blink observes the ids, IdTargetObserver).
fn connectPendingSyncBases(container: *TimeContainer) void {
    for (container.elements.items) |timed_element| {
        for (timed_element.sync_conditions.items) |condition| {
            if (condition.base != null) continue;
            connectSyncBases(AnimationState.fromTimed(timed_element));
            break;
        }
    }
}

// ============================================================================
// The rendering step and the load
// ============================================================================

/// HTML "update the rendering" step 11, after Web Animations: every started
/// timeline of `document` moves to the document's animation time.
pub fn serviceAnimations(document: *runtime.Instance) void {
    const state = documentState(document, false) orelse return;
    const now = documentNow(document) orelse return;
    var any = false;
    var index: usize = 0;
    while (index < state.timelines.items.len) : (index += 1) {
        const link = state.timelines.items[index];
        if (!link.isLive()) continue;
        const timeline = timelineOf(link.instance, false) orelse continue;
        const container = &timeline.container;
        if (!container.started) continue;
        if (container.paused and !container.needs_update) continue;
        container.update(container.elapsed(now), .normal);
        dispatchQueued(container);
        any = true;
    }
    if (any) recomputeValues(document, state);
    requestFrameIfNeeded(document);
}

/// The document's load event has fired (HTML "the end" step 9 and the
/// completely-loaded time): its timelines begin (Blink
/// Document::DispatchLoadAndPageshowEvents -> SVGDocumentExtensions::
/// StartAnimations).
pub fn startAnimations(document: *runtime.Instance) void {
    const state = documentState(document, false) orelse return;
    const now = documentNow(document) orelse return;
    // Every outermost svg element connected now begins here, those with no
    // timeline yet too (svgInserted made the state for them).
    state.loaded_at = now;
    var index: usize = 0;
    while (index < state.timelines.items.len) : (index += 1) {
        const link = state.timelines.items[index];
        if (!link.isLive()) continue;
        const timeline = timelineOf(link.instance, false) orelse continue;
        if (timeline.container.started) continue;
        timeline.container.start(now);
        dispatchQueued(&timeline.container);
        state.values_dirty = true;
    }
    if (state.values_dirty) recomputeValues(document, state);
    requestFrameIfNeeded(document);
}

/// Ask for the next frame while any timeline of `document` has an update
/// pending or a time to come.
pub fn requestFrameIfNeeded(document: *runtime.Instance) void {
    const state = documentState(document, false) orelse return;
    for (state.timelines.items) |link| {
        if (!link.isLive()) continue;
        const timeline = timelineOf(link.instance, false) orelse continue;
        const container = &timeline.container;
        if (!container.started) continue;
        if (container.needs_update or (!container.paused and container.nextTime().isFinite())) {
            update_the_rendering.requestFrame(document);
            return;
        }
    }
}

// ============================================================================
// TimeEvents
// ============================================================================

fn dispatchQueued(container: *TimeContainer) void {
    const dispatches = container.takeDispatches() catch return;
    defer container.allocator.free(dispatches);
    for (dispatches) |dispatch| {
        const state = AnimationState.fromTimed(dispatch.element);
        queueEvents(state.element, dispatch.events, dispatch.repeat);
    }
}

const EventTaskPayload = struct {
    pub const held_count = 1;
    /// SVG Animations names no task source for its timing events; HTML 8.1.7.5: "pick one of the
    /// generic task sources that sounds most applicable".
    pub const task_source: @import("runtime").EventLoopTask.Source = .dom_manipulation;
    events: timed.Events,
    repeat: u32,

    pub fn steps(self: *EventTaskPayload, held: []const node_holds.TaskHold) void {
        const element = held[0].get() orelse return;
        // End, then begin (an element that restarts "will raise an end
        // event and another begin event"), then repeat.
        if (self.events.end) fireTimeEvent(element, "endEvent", 0);
        if (self.events.begin) fireTimeEvent(element, "beginEvent", 0);
        if (self.events.repeat) {
            fireTimeEvent(element, "repeatEvent", std.math.cast(i32, self.repeat) orelse std.math.maxInt(i32));
            // Chrome and Safari also fire an Event named "repeatn" after
            // each repeatEvent (Blink SVGSMILElement::DispatchEvents, WebKit
            // SVGSMILElement); Firefox does not. No specification names it;
            // golden rule 2's majority decides.
            fireRepeatN(element);
        }
    }
};

const EventTask = node_holds.ElementTask(EventTaskPayload);

fn queueEvents(element: *runtime.Instance, events: timed.Events, repeat: u32) void {
    if (events.isEmpty()) return;
    if (!EventTask.queue(.{element}, .{ .events = events, .repeat = repeat })) {
        log.debug("SMIL events not queued", .{});
    }
}

/// Fire a TimeEvent `event_type` at `element` (SVG Animations 2 5.1: it
/// neither bubbles nor can be canceled; its view is the element's Window).
fn fireTimeEvent(element: *runtime.Instance, event_type: []const u8, detail: i32) void {
    const realm = element.ctx;
    const document = documentOf(element);
    const view: ?*runtime.Instance = if (document) |d| (interfaces.Document.get_defaultView(d) catch null) else null;
    const event = interfaces.TimeEvent.initWith(realm.allocator, realm, .{ .time_view = view, .time_detail = detail }) catch return;
    const generation = runtime.SlabAllocator.generationOf(event);
    event_construction.innerEventCreationSteps(event, runtime.DOMString.initInterned(event_type), .{}) catch {
        event.releaseIfUnwrapped(generation);
        return;
    };
    _ = fire_event.dispatchTrusted(element, event) catch {};
    event.releaseIfUnwrapped(generation);
}

fn fireRepeatN(element: *runtime.Instance) void {
    const event = interfaces.Event.call_constructor(element.ctx, runtime.DOMString.initInterned("repeatn"), webidl.Opt(dictionaries.EventInit).passed(.{})) catch return;
    const generation = runtime.SlabAllocator.generationOf(event);
    _ = fire_event.dispatchTrusted(element, event) catch {};
    event.releaseIfUnwrapped(generation);
}

// ============================================================================
// The IDL members' steps (SVG Animations 2 5.2, 5.8)
// ============================================================================

/// The current time of `state`'s timeline, in seconds (0 off any).
pub fn currentTime(state: *AnimationState) f32 {
    const container = state.timed.container orelse return 0;
    const document = documentOf(state.element) orelse return 0;
    const now = documentNow(document) orelse return @floatCast(container.latest_update_time.seconds());
    return @floatCast(container.elapsed(now).seconds());
}

/// beginElementAt(offset) / endElementAt(offset): an instance time at the
/// current time plus `offset`.
pub fn addScriptInstanceTime(state: *AnimationState, which: parse.BeginOrEnd, offset: f32) void {
    const document = documentOf(state.element);
    const at = state.timed.elapsed(nowOf(state.element)).add(Time.fromSeconds(offset));
    state.timed.addInstanceTimeAndUpdate(which, at, .script) catch return;
    if (document) |d| {
        refreshValues(d);
        requestFrameIfNeeded(d);
    }
}

/// The target element, while it is still the one resolved and connected.
pub fn targetElement(state: *AnimationState) ?*runtime.Instance {
    const link = state.target orelse return null;
    if (!link.isLive() or !isConnected(link.instance)) return null;
    return link.instance;
}

/// The timeline an svg element's methods act on: its own, if it is an
/// outermost svg element (5.8 "If the current svg element is not the
/// outermost svg element, then return").
fn ownTimeline(svg: *runtime.Instance) ?*Timeline {
    if (!isOutermost(svg)) return null;
    if (isConnected(svg)) return registeredTimeline(svg);
    return ensureTimeline(svg);
}

pub fn pauseAnimations(svg: *runtime.Instance) void {
    const timeline = ownTimeline(svg) orelse return;
    timeline.container.pause(nowOf(svg));
}

pub fn unpauseAnimations(svg: *runtime.Instance) void {
    const timeline = ownTimeline(svg) orelse return;
    timeline.container.unpause(nowOf(svg));
    if (documentOf(svg)) |d| requestFrameIfNeeded(d);
}

/// animationsPaused(): whether the timeline of the fragment `svg` is in has
/// been paused.
pub fn animationsPaused(svg: *runtime.Instance) bool {
    const outermost = outermostSvgElement(svg) orelse svg;
    const timeline = timelineOf(outermost, false) orelse return false;
    return timeline.container.paused;
}

/// getCurrentTime(): 0 before the timeline began, else its time in seconds.
pub fn svgCurrentTime(svg: *runtime.Instance) f32 {
    const outermost = outermostSvgElement(svg) orelse svg;
    if (timelineOf(outermost, false)) |timeline| {
        return @floatCast(timeline.container.elapsed(nowOf(svg)).seconds());
    }
    // No timeline made yet: the time since the one it has began.
    if (!isConnected(outermost)) return 0;
    const document = documentOf(outermost) orelse return 0;
    if (!canStart(document)) return 0;
    const state = documentState(document, false) orelse return 0;
    const began = beganAt(state, outermost) orelse return 0;
    const now = documentNow(document).?;
    return @floatCast(Time.max(now.sub(began), .zero).seconds());
}

/// setCurrentTime(seconds): seek a timeline that began; record the time for
/// one that has not.
pub fn setCurrentTime(svg: *runtime.Instance, seconds: f32) void {
    const timeline = ownTimeline(svg) orelse return;
    const document = documentOf(svg);
    timeline.container.setElapsed(nowOf(svg), Time.fromSeconds(@max(seconds, 0)));
    dispatchQueued(&timeline.container);
    if (document) |d| {
        refreshValues(d);
        requestFrameIfNeeded(d);
    }
}

// ============================================================================
// Animated values (SMIL Animation 3.5, the animation sandwich)
// ============================================================================

/// The animated value of `target`'s attribute (`namespace`, `local_name`):
/// the highest-priority <set> or <animate> contributing to it, or null when no
/// animation does. BORROWED until the document's animations next change.
pub fn animatedAttributeValue(target: *runtime.Instance, namespace: ?[]const u8, local_name: []const u8) ?[]const u8 {
    const document = documentOf(target) orelse return null;
    const state = documentState(document, false) orelse return null;
    if (state.values_dirty) recomputeValues(document, state);
    for (state.values.items) |value| {
        if (value.target.instance != target or !value.target.isLive()) continue;
        if (!optionalEql(value.namespace, namespace) or !std.mem.eql(u8, value.local_name, local_name)) continue;
        return value.value;
    }
    return null;
}

fn optionalEql(a: ?[]const u8, b: ?[]const u8) bool {
    if (a == null or b == null) return a == null and b == null;
    return std.mem.eql(u8, a.?, b.?);
}

/// The attribute an animation element's attributeName names (SVG Animations
/// 2 2.6): a prefix resolves in the animation element's scope; a name that
/// is no QName, or whose prefix resolves to nothing, names none.
const AttributeName = struct { namespace: ?[]u8, local_name: []const u8 };

fn resolveAttributeName(allocator: Allocator, element: *runtime.Instance, attribute_name: []const u8) ?AttributeName {
    if (attribute_name.len == 0) return null;
    const colon = std.mem.indexOfScalar(u8, attribute_name, ':') orelse return .{ .namespace = null, .local_name = attribute_name };
    const prefix = attribute_name[0..colon];
    const local = attribute_name[colon + 1 ..];
    if (prefix.len == 0 or local.len == 0 or std.mem.indexOfScalar(u8, local, ':') != null) return null;
    var namespace = (interfaces.Node.call_lookupNamespaceURI(element, runtime.DOMString.initInterned(prefix)) catch return null) orelse return null;
    defer namespace.deinit(element.ctx.allocator);
    if (namespace.asSlice().len == 0) return null;
    const owned = allocator.dupe(u8, namespace.asSlice()) catch return null;
    return .{ .namespace = owned, .local_name = local };
}

/// One CSS property an animation sets, before the blocks are built:
/// borrowed from the animation element's attributes for the computation.
const CssCandidate = struct {
    target: *runtime.Instance,
    property: []const u8,
    /// The specified value; unused for a computed layer.
    value: []const u8,
    source: *TimedElement,
    time: Time,
    /// An <animate> whose value is computed on the target (css_values.zig).
    computed: bool = false,
};

fn recomputeValues(document: *runtime.Instance, state: *DocumentState) void {
    const allocator = document.ctx.allocator;
    for (state.values.items) |*value| value.deinit(allocator);
    state.values.clearRetainingCapacity();
    for (state.styles.items) |*style| style.block.deinit();
    state.styles.clearRetainingCapacity();
    state.computed.clearRetainingCapacity();
    state.values_dirty = false;
    var attribute_candidates: std.ArrayListUnmanaged(AttributeCandidate) = .empty;
    defer {
        for (attribute_candidates.items) |candidate| if (candidate.namespace) |ns| allocator.free(ns);
        attribute_candidates.deinit(allocator);
    }
    var css_candidates: std.ArrayListUnmanaged(CssCandidate) = .empty;
    defer css_candidates.deinit(allocator);
    for (state.timelines.items) |link| {
        if (!link.isLive()) continue;
        const timeline = timelineOf(link.instance, false) orelse continue;
        const container = &timeline.container;
        if (container.document_order_dirty) numberInTreeOrder(link.instance, container);
        const time = container.latest_update_time;
        for (container.elements.items) |timed_element| {
            if (!timed_element.isContributing(time)) continue;
            const animation = AnimationState.fromTimed(timed_element);
            const target = targetElement(animation) orelse continue;
            const view = element_data.of(animation.element) orelse continue;
            const kind = kindOf(view.name.local_name) orelse continue;
            // TODO(animateMotion): no value of its own here yet.
            if (kind == .animate_motion) continue;
            const attribute_name = view.findValue(null, "attributeName") orelse continue;
            // SVG Animations 2 2.6: "the implementation must first search
            // through the list of CSS properties for a matching property
            // name" - the properties an SVG element's presentation
            // attributes name (Blink SVGElement::CssPropertyIdForSVGAttributeName;
            // Gecko SMILCSSProperty::IsPropertyAnimatable). <animateTransform>
            // animates the transform list itself (2.16): its value is the
            // attribute's, read by animVal; the computed transform style it
            // gives in Chrome and Firefox (Safari reports none) is queue item
            // 155.
            const target_name = svgName(target) orelse continue;
            if (kind != .animate_transform and std.mem.indexOfScalar(u8, attribute_name, ':') == null and
                css.svg_presentation.lookup(svg_namespace, target_name, attribute_name) != null)
            {
                var candidate: CssCandidate = .{ .target = target, .property = attribute_name, .value = "", .source = timed_element, .time = time };
                switch (kind) {
                    // <set>: the value is its 'to' attribute (SVG Animations 2 2.14).
                    .set => candidate.value = view.findValue(null, "to") orelse continue,
                    .animate => switch (animateCssValue(allocator, view, timed_element, time, target, target_name, attribute_name)) {
                        .none => continue,
                        .value => |value| candidate.value = value,
                        .computed => candidate.computed = true,
                    },
                    else => invariant.fail(@src(), "only set and animate reach the CSS candidates"),
                }
                css_candidates.append(allocator, candidate) catch continue;
                // SVG 2's geometry properties are also SVG DOM lengths
                // (SVGRectElement.x, SVGCircleElement.r, ...): their animVal
                // is the animation's value in that type, units and all, as
                // Blink's is (an SVGAnimatedLength whose value the
                // presentation style maps: SVGAnimatedPropertyBase::
                // HasPresentationAttributeMapping), so they get an attribute
                // sandwich too, which only the SVG DOM reads.
                if (geometryLength(attribute_name)) {
                    attribute_candidates.append(allocator, .{
                        .target = target,
                        .target_name = target_name,
                        .namespace = null,
                        .local_name = attribute_name,
                        .animation = animation.element,
                        .kind = kind,
                        .source = timed_element,
                        .time = time,
                    }) catch {};
                }
                continue;
            }
            const name = resolveAttributeName(allocator, animation.element, attribute_name) orelse continue;
            attribute_candidates.append(allocator, .{
                .target = target,
                .target_name = target_name,
                .namespace = name.namespace,
                .local_name = name.local_name,
                .animation = animation.element,
                .kind = kind,
                .source = timed_element,
                .time = time,
            }) catch {
                if (name.namespace) |ns| allocator.free(ns);
                continue;
            };
        }
    }
    foldAttributes(allocator, state, attribute_candidates.items);
    const specified = splitComputed(allocator, state, css_candidates.items);
    buildStyles(document, state, specified);
}

/// SVG 2's geometry properties (geometry.html) that the SVG DOM reflects as
/// lengths: x, y, width, height (rect, svg, image, foreignObject, use), cx,
/// cy, r (circle, ellipse), rx, ry (rect, ellipse).
fn geometryLength(name: []const u8) bool {
    const names = [_][]const u8{ "x", "y", "width", "height", "cx", "cy", "r", "rx", "ry" };
    for (names) |n| if (std.mem.eql(u8, n, name)) return true;
    return false;
}

/// One SVG attribute an animation sets, before the sandwiches are folded:
/// its strings borrowed from the target's and the animation element's
/// attributes (no attribute changes during recomputeValues), `namespace`
/// OWNED.
const AttributeCandidate = struct {
    target: *runtime.Instance,
    target_name: []const u8,
    namespace: ?[]u8,
    local_name: []const u8,
    /// The <set>, <animate> or <animateTransform> element.
    animation: *runtime.Instance,
    kind: Kind,
    source: *TimedElement,
    time: Time,

    fn sameAttribute(a: AttributeCandidate, b: AttributeCandidate) bool {
        return a.target == b.target and optionalEql(a.namespace, b.namespace) and std.mem.eql(u8, a.local_name, b.local_name);
    }
};

/// Each (target, attribute)'s sandwich (SMIL Animation 3.5), folded into
/// `state.values`: grouped in place by a sort on target, attribute and then
/// priority, ascending - the order splitComputed gives the CSS property
/// layers.
fn foldAttributes(allocator: Allocator, state: *DocumentState, candidates: []AttributeCandidate) void {
    std.mem.sort(AttributeCandidate, candidates, {}, struct {
        fn lessThan(_: void, a: AttributeCandidate, b: AttributeCandidate) bool {
            if (a.target != b.target) return @intFromPtr(a.target) < @intFromPtr(b.target);
            const by_namespace = std.mem.order(u8, a.namespace orelse "", b.namespace orelse "");
            if (by_namespace != .eq) return by_namespace == .lt;
            const by_name = std.mem.order(u8, a.local_name, b.local_name);
            if (by_name != .eq) return by_name == .lt;
            return b.source.isHigherPriorityThan(a.source, a.time);
        }
    }.lessThan);
    var start: usize = 0;
    while (start < candidates.len) {
        var end = start + 1;
        while (end < candidates.len and candidates[end].sameAttribute(candidates[start])) end += 1;
        foldAttribute(allocator, state, candidates[start..end]) catch {};
        start = end;
    }
}

/// One attribute's sandwich, lowest priority first (SMIL Animation 3.5),
/// over the attribute's base value - its text, or none when it is absent
/// (Blink SVGAnimateElement::ResetAnimatedType reads the base value the
/// same way): a <set> replaces the layers below with its value; an
/// <animate> or <animateTransform> gives its value over them (to-, by- and
/// additive animation combine with the layer below, 3.2.2 and 3.3.6); a
/// layer with no effect leaves them. The top's value is the attribute's
/// animated value.
fn foldAttribute(allocator: Allocator, state: *DocumentState, layers: []const AttributeCandidate) Allocator.Error!void {
    const first = layers[0];
    const base: ?[]const u8 = blk: {
        const data = element_data.of(first.target) orelse break :blk null;
        const entry = element_data.getAttributeByNamespaceAndLocalName(data, first.namespace, first.local_name) orelse break :blk null;
        break :blk entry.value;
    };
    var current: ?[]u8 = null;
    defer if (current) |c| allocator.free(c);
    for (layers) |layer| {
        const below: ?[]const u8 = current orelse base;
        const next = (try layerValue(allocator, layer, below)) orelse continue;
        if (current) |c| allocator.free(c);
        current = next;
    }
    const value = current orelse return;
    const local_copy = try allocator.dupe(u8, first.local_name);
    errdefer allocator.free(local_copy);
    const namespace_copy: ?[]u8 = if (first.namespace) |ns| try allocator.dupe(u8, ns) else null;
    errdefer if (namespace_copy) |ns| allocator.free(ns);
    try state.values.append(allocator, .{ .target = Link.to(first.target), .namespace = namespace_copy, .local_name = local_copy, .value = value });
    current = null;
}

/// One layer's value over `below` (the layer below's value, or the base
/// value), OWNED; null when the layer has no effect.
fn layerValue(allocator: Allocator, layer: AttributeCandidate, below: ?[]const u8) Allocator.Error!?[]u8 {
    const view = element_data.of(layer.animation) orelse return null;
    switch (layer.kind) {
        // <set>: the value is its 'to' attribute (SVG Animations 2 2.14).
        .set => return try allocator.dupe(u8, view.findValue(null, "to") orelse return null),
        .animate => {
            const value_type = attribute_types.ofAttribute(layer.target_name, layer.namespace, layer.local_name) orelse
                (if (layer.namespace == null and geometryLength(layer.local_name)) attribute_types.Type.length else return null);
            switch (value_type) {
                .string, .enumeration, .boolean => {
                    const value = animateAttributeValue(allocator, view, layer.source, layer.time, layer.target_name, layer.namespace, layer.local_name) orelse return null;
                    return try allocator.dupe(u8, value);
                },
                else => {},
            }
            // A typed attribute (dom.svg_animation_values): its values
            // parsed, combined and written in its own type, lengths in the
            // target's context and the attribute's direction - Blink
            // SVGAnimateElement::CalculateAnimationValue through each SVG
            // property type's CalculateAnimatedValue (SVGLength::
            // CalculateAnimatedValue: the "from" length in the "to" one's
            // unit).
            var function = animationFunction(allocator, view, layer.source, value_type.supportsAddition()) orelse return null;
            defer function.deinit();
            const progress = layer.source.calculateProgress(layer.time);
            return svg_animation_values.animateValue(allocator, value_type, &function, progress.fraction, progress.repeat, below, .{
                .element = layer.target,
                .direction = svg_lengths.directionOf(layer.local_name),
            });
        },
        .animate_transform => {
            // <animateTransform> animates a transform list attribute only
            // (2.16): transform, gradientTransform, patternTransform.
            const value_type = attribute_types.ofAttribute(layer.target_name, layer.namespace, layer.local_name) orelse return null;
            if (value_type != .transform_list) return null;
            var function = animationFunction(allocator, view, layer.source, true) orelse return null;
            defer function.deinit();
            const progress = layer.source.calculateProgress(layer.time);
            return svg_animation_values.animateTransformValue(allocator, view.findValue(null, "type"), &function, progress.fraction, progress.repeat, below);
        },
        .animate_motion => return null,
    }
}

/// Every (target, property) with a computed layer moves its whole sandwich
/// to `state.computed`, lowest priority first (SMIL Animation 3.5: "Each
/// additive animation adds its effect to the result of all sandwich layers
/// below"); every other keeps its highest-priority specified value, as
/// before. Returns the specified candidates, kept in `candidates`' storage.
fn splitComputed(allocator: Allocator, state: *DocumentState, candidates: []CssCandidate) []CssCandidate {
    var specified: usize = 0;
    var start: usize = 0;
    // Group by (target, property) in place: a stable sort by target address,
    // property, then priority, ascending.
    std.mem.sort(CssCandidate, candidates, {}, struct {
        fn lessThan(_: void, a: CssCandidate, b: CssCandidate) bool {
            if (a.target != b.target) return @intFromPtr(a.target) < @intFromPtr(b.target);
            const order = std.mem.order(u8, a.property, b.property);
            if (order != .eq) return order == .lt;
            return b.source.isHigherPriorityThan(a.source, a.time);
        }
    }.lessThan);
    while (start < candidates.len) {
        var end = start + 1;
        while (end < candidates.len and candidates[end].target == candidates[start].target and std.mem.eql(u8, candidates[end].property, candidates[start].property)) end += 1;
        const group = candidates[start..end];
        const any_computed = for (group) |c| {
            if (c.computed) break true;
        } else false;
        if (any_computed) {
            for (group) |c| {
                const animation = AnimationState.fromTimed(c.source);
                const progress = c.source.calculateProgress(c.time);
                state.computed.append(allocator, .{
                    .target = Link.to(c.target),
                    .animation = Link.to(animation.element),
                    .property = c.property,
                    .fixed = if (c.computed) null else c.value,
                    .fraction = progress.fraction,
                    .repeat = progress.repeat,
                }) catch {};
            }
        } else {
            // The highest priority is the group's last.
            candidates[specified] = group[group.len - 1];
            specified += 1;
        }
        start = end;
    }
    return candidates[0..specified];
}

// ============================================================================
// <animate>'s value (SMIL Animation 3.2.2-3.2.3; animation_function.zig)
// ============================================================================

/// The animation function the animation value attributes of `view` (an
/// <animate> element) describe, for a target type with or without addition;
/// null when the animation has no effect (SMIL Animation 3.4).
fn animationFunction(allocator: Allocator, view: anytype, timed_element: *const TimedElement, supports_addition: bool) ?animation_function.Function {
    return animation_function.Function.init(allocator, .{
        .values = view.findValue(null, "values"),
        .from = view.findValue(null, "from"),
        .to = view.findValue(null, "to"),
        .by = view.findValue(null, "by"),
        .calc_mode = view.findValue(null, "calcMode"),
        .key_times = view.findValue(null, "keyTimes"),
        .key_splines = view.findValue(null, "keySplines"),
        .additive = view.findValue(null, "additive"),
        .accumulate = view.findValue(null, "accumulate"),
    }, .{
        .supports_addition = supports_addition,
        .simple_duration_indefinite = timed_element.simpleDuration().isIndefinite(),
    }) catch null;
}

/// The animation value and addition attributes (SVG Animations 2 2.10, 2.11).
const value_attribute_names = [_][]const u8{ "values", "from", "to", "by", "calcMode", "keyTimes", "keySplines", "additive", "accumulate" };

/// A value chosen, never computed: the strings are the animation element's.
const DiscreteOps = struct {
    pub fn interpolate(_: DiscreteOps, a: []const u8, b: []const u8, t: f64) ![]const u8 {
        return if (t < 1) a else b;
    }
    pub fn add(_: DiscreteOps, underlying: []const u8, value: []const u8) ![]const u8 {
        _ = underlying;
        return value;
    }
    pub fn accumulate(_: DiscreteOps, value: []const u8, last: []const u8, count: u32) ![]const u8 {
        _ = last;
        _ = count;
        return value;
    }
    pub fn zero(_: DiscreteOps, like: []const u8) ![]const u8 {
        return like;
    }
    pub fn retain(_: DiscreteOps, v: []const u8) []const u8 {
        return v;
    }
    pub fn release(_: DiscreteOps, v: []const u8) void {
        _ = v;
    }
};

/// The value of a discrete animation function at `time`: the value string
/// its sample falls on (borrowed from the animation element's attributes),
/// or null for a to-animation's first half, which is the underlying value
/// (SVG Animations 2 2.10) - no contribution, so the lower layers of the
/// sandwich show.
fn discreteValue(function: *const animation_function.Function, timed_element: *const TimedElement, time: Time) ?[]const u8 {
    // The fraction of the simple duration and the iteration, frozen at the
    // active end (SMIL Animation 3.3.5), f(0) for an indefinite simple
    // duration (3.2.2).
    const progress = timed_element.calculateProgress(time);
    const sample = function.sample(progress.fraction, null);
    return animation_function.effectValue([]const u8, DiscreteOps{}, function, function.values.items, sample, progress.repeat, null) catch null;
}

/// <animate> of SVG attribute (`namespace`, `local_name`) of a `target_name`
/// element: its value at `time`, or null when it contributes none. The
/// attribute's type (attribute_types) decides: a string, enumeration or
/// boolean has no addition and animates discretely (SMIL Animation 3.2.3).
fn animateAttributeValue(allocator: Allocator, view: anytype, timed_element: *const TimedElement, time: Time, target_name: []const u8, namespace: ?[]const u8, local_name: []const u8) ?[]const u8 {
    const value_type = attribute_types.ofAttribute(target_name, namespace, local_name) orelse return null;
    switch (value_type) {
        .string, .enumeration, .boolean => {},
        // Every typed attribute's value is dom.svg_animation_values'
        // (layerValue).
        else => return null,
    }
    var function = animationFunction(allocator, view, timed_element, false) orelse return null;
    defer function.deinit();
    // SMIL Animation 3.2.2: "If any values ... are not legal, the animation
    // will have no effect." A boolean is "true" or "false" (SVG 2
    // types.html, <boolean>).
    // An enumeration's are its keywords, matched literally (SVG 2 types.html
    // #InvalidValues; dom.svg_enumerations), as Blink's SVGEnumeration::
    // SetValueAsString and Gecko's SVGAnimatedEnumeration::SMILEnum::
    // ValueFromString refuse any other: no effect then. Golden rule 2's
    // majority (probes 2026-12-02, patternUnits="userSpaceOnUse" with
    // values="objectBoundingBox;bogus" at 1 s of 4: Chrome 157 and Firefox 1,
    // the base value; Safari 27.0 2, the first value applied; ruling
    // smil2-11). This differs from a CSS keyword property's illegal value
    // (animateCssValue, ruling smil2-6: Safari's behaviour, decided mechanism
    // by mechanism), because there the three probes split three ways and
    // here two browsers agree.
    if (value_type == .boolean) {
        for (function.values.items) |value| {
            if (!std.mem.eql(u8, value, "true") and !std.mem.eql(u8, value, "false")) return null;
        }
    }
    if (value_type == .enumeration and namespace == null) {
        if (attribute_types.enumerationOf(target_name, local_name)) |keywords| {
            for (function.values.items) |value| {
                const known = for (keywords.keywords) |keyword| {
                    if (std.mem.eql(u8, keyword.name, value)) break true;
                } else false;
                if (!known) return null;
            }
        }
    }
    return discreteValue(&function, timed_element, time);
}

/// <animate> of CSS property `property` (SVG Animations 2 2.6) on `target`:
/// its value at `time` for the override style, or null when it contributes
/// none. The property's type is Chrome's and Safari's (attribute_types.
/// ofCssProperty, ruling smil2-2): a keyword property animates discretely.
const CssContribution = union(enum) {
    none,
    /// A specified value for the override block.
    value: []const u8,
    /// Computed on the target by the style engine (computedOverrideBlock).
    computed,
};

fn animateCssValue(allocator: Allocator, view: anytype, timed_element: *const TimedElement, time: Time, target: *runtime.Instance, target_name: []const u8, property: []const u8) CssContribution {
    const value_type = attribute_types.ofCssProperty(property) orelse return .none;
    // <animateTransform> alone animates a transform (SVG Animations 2 2.16).
    if (value_type == .transform_list) return .none;
    const additive_type = value_type.supportsAddition();
    var function = animationFunction(allocator, view, timed_element, additive_type) orelse return .none;
    defer function.deinit();
    // A color, number, length, length list or path: its values are computed
    // on the target (css_values.zig), and an illegal one gives the whole
    // animation no effect (SMIL Animation 3.2.2), as in all three browsers
    // (svg/animations/svgcolor-animation-invalid-value-1.html passes in
    // Chrome, Firefox and Safari) - computedOverrideBlock checks them.
    if (additive_type) return .computed;
    // A keyword property: each value on its own. SMIL Animation 3.2.2 has one
    // illegal value make the whole animation have no effect; the browsers
    // split three ways (probes 2026-12-02, stroke-linecap="butt" with
    // values="round;nonsense" dur=4s, at 1 s / 3 s: Chrome 157 round/round,
    // Safari 27.0 round/butt, Firefox butt/butt). Golden rule 2's
    // no-majority case, mechanism by mechanism (ruling smil2-6): (a) the
    // legal values still apply - Chrome and Safari; (b) an illegal value's
    // own period contributes nothing, the underlying value showing - Safari
    // and Firefox. Together that is Safari's behaviour.
    const value = discreteValue(&function, timed_element, time) orelse return .none;
    if (!cssValueParses(allocator, target, target_name, property, value)) return .none;
    return .{ .value = value };
}

/// Whether `value` parses as the presentation attribute `property` of
/// `target` would (SVG 2 6.6: a property value, attribute syntax).
fn cssValueParses(allocator: Allocator, target: *runtime.Instance, target_name: []const u8, property: []const u8, value: []const u8) bool {
    var context = resource_loading.inlineParseContext(target, allocator, false, value) catch return false;
    defer context.deinit();
    var assignments: std.ArrayList(css.properties.Assignment) = .empty;
    defer {
        for (assignments.items) |a| a.value.release();
        assignments.deinit(allocator);
    }
    return css.svg_presentation.parse(context.options(), svg_namespace, target_name, property, value, &assignments) catch false;
}

/// Each target's override style block, from its winning candidates; a
/// changed set re-keys the document's cached styles.
fn buildStyles(document: *runtime.Instance, state: *DocumentState, candidates: []const CssCandidate) void {
    const allocator = document.ctx.allocator;
    var hasher = std.hash.Wyhash.init(0x534d_494c);
    var assignments: std.ArrayList(css.properties.Assignment) = .empty;
    defer assignments.deinit(allocator);
    var hashed = false;
    for (candidates) |candidate| {
        const target_name = svgName(candidate.target) orelse continue;
        const property = css.svg_presentation.lookup(svg_namespace, target_name, candidate.property) orelse continue;
        hashed = true;
        const address: usize = @intFromPtr(candidate.target);
        hasher.update(std.mem.asBytes(&address));
        hasher.update(candidate.property);
        hasher.update(&.{0});
        hasher.update(candidate.value);
        hasher.update(&.{0});
        var found: ?usize = null;
        for (state.styles.items, 0..) |style, i| {
            if (style.target.instance == candidate.target) {
                found = i;
                break;
            }
        }
        if (found == null) {
            state.styles.append(allocator, .{ .target = Link.to(candidate.target), .block = css.declarations.DeclarationBlock.init(allocator) }) catch continue;
            found = state.styles.items.len - 1;
        }
        const index = found.?;
        // The value parses as the presentation attribute's would (SVG 2
        // 6.6: a property value, attribute syntax).
        var context = resource_loading.inlineParseContext(candidate.target, allocator, false, candidate.value) catch continue;
        defer context.deinit();
        assignments.clearRetainingCapacity();
        const parsed = css.svg_presentation.parse(context.options(), svg_namespace, target_name, candidate.property, candidate.value, &assignments) catch continue;
        defer for (assignments.items) |a| a.value.release();
        if (!parsed) continue;
        _ = state.styles.items[index].block.setValidatedProperty(property, assignments.items) catch {};
    }
    // The computed layers' samples: each frame of an interpolation moves
    // its value, so it re-keys the cached styles too.
    for (state.computed.items) |layer| {
        hashed = true;
        const address: usize = @intFromPtr(layer.target.instance);
        const source: usize = @intFromPtr(layer.animation.instance);
        hasher.update(std.mem.asBytes(&address));
        hasher.update(std.mem.asBytes(&source));
        hasher.update(layer.property);
        hasher.update(&.{0});
        if (layer.fixed) |fixed| hasher.update(fixed) else if (element_data.of(layer.animation.instance)) |view| {
            // An <animate>'s value attributes: changing one while the sample
            // stands still changes the value.
            for (value_attribute_names) |name| {
                hasher.update(view.findValue(null, name) orelse "\x01");
                hasher.update(&.{0});
            }
        }
        hasher.update(&.{0});
        hasher.update(std.mem.asBytes(&layer.fraction));
        hasher.update(std.mem.asBytes(&layer.repeat));
    }
    // No override style is 0, the signature a document starts with: a
    // timeline that sets no CSS property never re-keys the cached styles.
    const signature: u64 = if (hashed) hasher.final() else 0;
    if (signature == state.style_signature) return;
    state.style_signature = signature;
    if (style_hooks.engineOf(document)) |engine| engine.animatedOverrideStyleChanged();
}

/// The override style of `element` (an SVG element of `document`) from
/// its SVG animations, or null. BORROWED until the animations next change.
pub fn animatedStyleBlock(document: *runtime.Instance, element: *runtime.Instance) ?*const css.declarations.DeclarationBlock {
    const state = documentState(document, false) orelse return null;
    if (state.values_dirty) recomputeValues(document, state);
    for (state.styles.items) |*style| {
        if (style.target.instance != element or !style.target.isLive()) continue;
        if (style.block.length() == 0) return null;
        return &style.block;
    }
    return null;
}

/// Whether `element` (an SVG element of `document`) has a CSS property
/// animation whose values are computed on it: the style engine then folds
/// computedOverrideBlock over its style without SMIL.
pub fn hasComputedEffects(document: *runtime.Instance, element: *runtime.Instance) bool {
    const state = documentState(document, false) orelse return false;
    if (state.values_dirty) recomputeValues(document, state);
    for (state.computed.items) |layer| {
        if (layer.target.instance == element and layer.target.isLive()) return true;
    }
    return false;
}

/// The computed values `element`'s CSS property animations give, as a
/// declaration block for the override style (SVG Animations 2 2.6), OWNED;
/// null when none applies. `underlying` is the element's style without SMIL
/// (the sandwich's bottom layer, SMIL Animation 3.5; Gecko
/// SMILCSSProperty::GetBaseValue); `cascader` computes a value as declared on
/// the element (Web Animations 1 5.3.2 "compute a property value", the
/// style engine's AboveCascade) - inherit, currentcolor and em mean what they
/// mean on the target (Gecko SMILCSSValueType::ValueFromString through the
/// element's style).
pub fn computedOverrideBlock(allocator: Allocator, document: *runtime.Instance, element: *runtime.Instance, underlying: *const css.computed_style.ComputedStyle, cascader: effect_stack.Cascader) Allocator.Error!?css.declarations.DeclarationBlock {
    const state = documentState(document, false) orelse return null;
    if (state.values_dirty) recomputeValues(document, state);
    const target_name = svgName(element) orelse return null;
    var block = css.declarations.DeclarationBlock.init(allocator);
    errdefer block.deinit();
    var any = false;
    const layers = state.computed.items;
    var i: usize = 0;
    while (i < layers.len) {
        // The layers of one property are adjacent, lowest priority first.
        if (layers[i].target.instance != element or !layers[i].target.isLive()) {
            i += 1;
            continue;
        }
        var end = i + 1;
        while (end < layers.len and layers[end].target.instance == element and std.mem.eql(u8, layers[end].property, layers[i].property)) end += 1;
        if (try foldProperty(allocator, element, target_name, layers[i..end], underlying, cascader, &block)) any = true;
        i = end;
    }
    if (!any) {
        block.deinit();
        return null;
    }
    return block;
}

/// One property's sandwich over `underlying`, its result set in `block`.
/// Whether it set one.
fn foldProperty(allocator: Allocator, element: *runtime.Instance, target_name: []const u8, layers: []const ComputedLayer, underlying: *const css.computed_style.ComputedStyle, cascader: effect_stack.Cascader, block: *css.declarations.DeclarationBlock) Allocator.Error!bool {
    const property_name = layers[0].property;
    const property = css.svg_presentation.lookup(svg_namespace, target_name, property_name) orelse return false;
    if (property != .longhand) return false;
    const longhand = property.longhand;
    const value_type = attribute_types.ofCssProperty(property_name) orelse return false;
    const computer: ValueComputer = .{ .allocator = allocator, .element = element, .target_name = target_name, .property_name = property_name, .longhand = longhand, .is_color = value_type == .color, .cascader = cascader };
    const ops: css_values.Ops = .{ .allocator = allocator, .longhand = longhand };
    // The bottom of the sandwich: the underlying value.
    var current: ?css_values.Value = computer.fromStyle(underlying);
    defer if (current) |v| ops.release(v);
    var applied = false;
    for (layers) |layer| {
        if (!layer.animation.isLive()) continue;
        const next: ?css_values.Value = if (layer.fixed) |text|
            // A <set>: its value replaces the layers below.
            try computer.compute(text)
        else
            try animateLayer(allocator, layer, computer, ops, current);
        const value = next orelse continue;
        if (current) |v| ops.release(v);
        current = value;
        applied = true;
    }
    if (!applied) return false;
    const final = css_values.finish(longhand, ops.retain(current.?));
    defer final.release();
    const assignment: css.properties.Assignment = .{ .longhand = longhand, .value = .{ .value = final } };
    _ = block.setValidatedProperty(property, &.{assignment}) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        error.Invalid => return false,
    };
    return true;
}

/// An <animate> layer's value over `below` (OWNED), or null when it has no
/// effect: an illegal value (SMIL Animation 3.2.2), or a value that needs an
/// underlying value there is none of.
fn animateLayer(allocator: Allocator, layer: ComputedLayer, computer: ValueComputer, ops: css_values.Ops, below: ?css_values.Value) Allocator.Error!?css_values.Value {
    const view = element_data.of(layer.animation.instance) orelse return null;
    const state = stateOf(layer.animation.instance) orelse return null;
    var function = animationFunction(allocator, view, &state.timed, true) orelse return null;
    defer function.deinit();
    var parsed: std.ArrayListUnmanaged(css_values.Value) = .empty;
    defer {
        for (parsed.items) |v| ops.release(v);
        parsed.deinit(allocator);
    }
    for (function.values.items) |text| {
        const value = (try computer.compute(text)) orelse return null;
        parsed.append(allocator, value) catch |err| {
            ops.release(value);
            return err;
        };
    }
    // calcMode paced (SVG Animations 2 2.8): key times from the distances.
    var paced_buffer: [64]f64 = undefined;
    var distances: [63]f64 = undefined;
    var paced: ?[]const f64 = null;
    if (function.calc_mode == .paced and function.mode == .values and parsed.items.len > 1 and parsed.items.len <= paced_buffer.len) {
        const n = parsed.items.len;
        const all = for (0..n - 1) |k| {
            distances[k] = css_values.distance(parsed.items[k], parsed.items[k + 1]) orelse break false;
        } else true;
        if (all) paced = animation_function.pacedKeyTimes(distances[0 .. n - 1], &paced_buffer);
    }
    const sample = function.sample(layer.fraction, paced);
    return animation_function.effectValue(css_values.Value, ops, &function, parsed.items, sample, layer.repeat, below) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        // Values that do not combine: the layer has no effect.
        error.NotCombinable => return null,
    };
}

/// Computes value strings of one property on one element.
const ValueComputer = struct {
    allocator: Allocator,
    element: *runtime.Instance,
    target_name: []const u8,
    property_name: []const u8,
    longhand: css.properties.Longhand,
    is_color: bool,
    cascader: effect_stack.Cascader,

    /// The property's value in `style` as SMIL combines it, OWNED; null for
    /// a color property whose value is no color.
    fn fromStyle(self: ValueComputer, style: *const css.computed_style.ComputedStyle) ?css_values.Value {
        const value = style.get(self.longhand);
        if (self.is_color) return css_values.colorOf(value, style.get(.color));
        value.retain();
        return .{ .css = value };
    }

    /// `text` parsed as the presentation attribute (SVG Animations 2 2.10:
    /// "parsed using the rules for parsing the attribute") and computed on
    /// the element, OWNED; null when it does not parse.
    fn compute(self: ValueComputer, text: []const u8) Allocator.Error!?css_values.Value {
        var context = resource_loading.inlineParseContext(self.element, self.allocator, false, text) catch return null;
        defer context.deinit();
        var assignments: std.ArrayList(css.properties.Assignment) = .empty;
        defer {
            for (assignments.items) |a| a.value.release();
            assignments.deinit(self.allocator);
        }
        const parsed = css.svg_presentation.parse(context.options(), svg_namespace, self.target_name, self.property_name, text, &assignments) catch return null;
        if (!parsed) return null;
        const property = css.svg_presentation.lookup(svg_namespace, self.target_name, self.property_name) orelse return null;
        var block = css.declarations.DeclarationBlock.init(self.allocator);
        defer block.deinit();
        _ = block.setValidatedProperty(property, assignments.items) catch |err| switch (err) {
            error.OutOfMemory => return error.OutOfMemory,
            error.Invalid => return null,
        };
        // SMIL values take the document's tree scope (0) for tree-scoped
        // names (a <dashed-function>'s, GH #609). A SMIL animation inside a
        // shadow tree is the open question, should CSS Mixins or SVG ever
        // say its values resolve in the shadow tree.
        const style = try self.cascader.cascadeAbove(self.cascader.context, null, &block, 0);
        defer style.destroy();
        return self.fromStyle(style);
    }
};

/// Compute the animated values now, after a change that moved no tree
/// version (a timeline's update, a seek, a script instance time): a changed
/// override style must re-key the cached styles before the next read.
fn refreshValues(document: *runtime.Instance) void {
    const state = documentState(document, false) orelse return;
    recomputeValues(document, state);
}

/// Number `container`'s elements in tree order (the sandwich's tie-break).
fn numberInTreeOrder(svg: *runtime.Instance, container: *TimeContainer) void {
    container.document_order_dirty = false;
    const root = instance_bridge.getNodeBase(svg) orelse return;
    var index: u32 = 0;
    var at: ?*NodeBase = root.firstChild();
    while (at) |node| : (at = nextInTree(node, root)) {
        if (node.node_type != 1) continue;
        const element = instanceOf(node) orelse continue;
        const state = stateOf(element) orelse continue;
        state.timed.document_order_index = index;
        index += 1;
    }
}

fn nextInTree(node: *NodeBase, boundary: *NodeBase) ?*NodeBase {
    if (node.firstChild()) |child| return child;
    var current = node;
    while (current != boundary) {
        if (current.next_sibling) |sibling| return sibling;
        current = current.parent_node orelse return null;
    }
    return null;
}
