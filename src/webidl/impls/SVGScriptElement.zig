//! SVGScriptElement: the script element in the SVG namespace.
//!
//! Spec: https://svgwg.org/svg2-draft/interact.html#ScriptElement
//! "A script element is equivalent to the script element in HTML and thus is
//! the place for scripts". Its processing model is HTML's "prepare the script
//! element", with SVG's differences - its URL is `href` (or the deprecated
//! `xlink:href`), never `src`, and it has no async or defer - which html's
//! script_execution runs for it (as Blink runs its SVGScriptElement through
//! the same ScriptLoader as HTMLScriptElement).
//!
//! This impl keeps the element's script element state (parser-inserted,
//! already started), reached through the dom.script_elements hook, and runs
//! HTML's triggers for preparing it: becoming connected, its children
//! changing while connected, and its URL attribute being set where it had
//! none.

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const SVGScriptElement = interfaces.SVGScriptElement;

const dom_module = @import("dom");
const instance_bridge = dom_module.instance_bridge;
const NodeBase = dom_module.NodeBase;
const ScriptFlags = dom_module.script_elements.ScriptFlags;

pub const State = SVGScriptElement.State;

pub const ImplError = error{
    NotImplemented,
};

/// The element's script element state (HTML § 4.12.1.1): parser-inserted and
/// already started.
///
/// A block of the Browser's runtime arena, kept in the element's own State
/// (runtime.OwnState): an SVG script removed from its tree while script
/// held no wrapper of it - innerHTML = '' over one, a sanitizer's removal -
/// is an orphan nothing deinits (dom.teardown_sweeps), and its state's one
/// exit is then the sweep at its Browser's end. A block of its own
/// (`allocator.create`) had none, and leaked per orphaned script.
pub const InternalState = struct {
    /// Kept by value in this interface's own State (runtime.OwnState, the
    /// State's `_embedded`; lane perf2 batch 5, Z7): a node is one block.
    pub const embedded_in_state = true;

    flags: ScriptFlags = .{},

    /// What the state owns: its script text (Trusted Types 4.1.2.1).
    pub fn deinit(self: *InternalState) void {
        self.flags.script_text.deinit();
    }
};

const Registry = runtime.OwnState(State, InternalState);

/// The hooks this type owns (src/dom), installed once, at process start,
/// by crane.Process through the generated interface (docs/instances.md).
pub fn installHooks() void {
    dom_module.mutation.registerInsertionStepsCallback(&insertionSteps) catch {};
    dom_module.mutation.registerChildrenChangedCallback(&childrenChangedSteps) catch {};
    // The parsers and html's script processing reach its state through
    // dom.script_elements, and a connected one prepares on insertion and on
    // children changing: installed before any SVG script exists.
    dom_module.script_elements.installSvg(.{ .flags = &flagsOf });
    dom_module.cloning_steps.install(&cloningSteps);
    // HTML's third trigger, for its URL attribute: href or xlink:href.
    dom_module.attribute_change_steps.installForAttribute(svg_namespace, "href", .{ .change = &hrefChangeSteps });
    // Its states no exit reached - orphaned scripts' - at its Browser's end.
    dom_module.teardown_sweeps.install(.script_elements, &sweepRemaining);
}

/// `dom.teardown_sweeps`: free what the state of every SVG script no deinit
/// reached still owns - its script text - at its Browser's end; the arena
/// takes the blocks.
fn sweepRemaining(scope: *runtime.BrowserScope) void {
    Registry.deinitAllAndClear(scope);
}

/// DOM clone-a-node step 3. SVG does not specify this extension, but all
/// three engines copy already-started and WPT requires it for inert imports:
/// WebKit SVGScriptElement::cloneElementWithoutAttributesAndChildren,
/// Blink SVGScriptElement::CloneWithoutAttributesAndChildren, and
/// Gecko SVGScriptElement::Clone. Their copies are not parser-inserted.
/// https://github.com/WebKit/WebKit/blob/main/Source/WebCore/svg/SVGScriptElement.cpp
/// https://github.com/chromium/chromium/blob/main/third_party/blink/renderer/core/svg/svg_script_element.cc
/// https://github.com/mozilla-firefox/firefox/blob/main/dom/svg/SVGScriptElement.cpp
fn cloningSteps(node: *runtime.Instance, copy: *runtime.Instance, _: bool) anyerror!void {
    const source = flagsOf(node) orelse return;
    const target = flagsOf(copy) orelse return;
    target.already_started = source.already_started;
}

/// SVGScriptElement's own construction steps: the generated chain runs SVGElement's first.
pub fn initOwn(instance: *runtime.Instance, allocator: std.mem.Allocator, comptime StateType: type, args: anytype) !void {
    _ = StateType;
    _ = args;
    // The node's name, which the DOM's insertion and children-changed steps
    // dispatch on.
    try dom_module.node_creation.setNodeLocalName(instance, runtime.DOMString.initInterned("script"));

    _ = allocator;
    const internal = try Registry.create(instance);
    internal.* = .{};
}

/// SVGScriptElement's own teardown: the generated chain runs SVGElement's after it.
pub fn deinitOwn(instance: *runtime.Instance) void {
    const internal = Registry.get(instance) orelse return;
    internal.deinit();
    Registry.remove(instance);
}

/// dom.script_elements: `element`'s script element state, if it is an SVG
/// script element.
fn flagsOf(element: *runtime.Instance) ?*ScriptFlags {
    const internal = Registry.get(element) orelse return null;
    return &internal.flags;
}

/// Getter for type: reflects the `type` content attribute.
pub fn get_type(instance: *runtime.Instance) anyerror!runtime.DOMString {
    // DOM "get an attribute value" given the element and "type".
    const data = dom_module.element_data.of(instance) orelse return runtime.DOMString.initEmpty();
    return runtime.DOMString.initInterned(dom_module.element_data.getAttributeValue(data, "type", null));
}

/// Setter for type: DOM "set an attribute value" for `type`.
pub fn set_type(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
    try dom_module.element_attributes.set(instance, "type", value.asSlice(), .{});
}

/// Getter for crossOrigin: SVG 2 15.10.1 "Interface SVGScriptElement", "The
/// crossOrigin IDL attribute reflects the 'crossorigin' content attribute,
/// limited to only known values" - HTML 2.6.1's enumerated reflection of a
/// CORS settings attribute (HTML 2.5.4): "anonymous" and "use-credentials";
/// the empty string and an invalid value are the Anonymous state, a missing
/// one is null - as HTMLScriptElement's (GH #216: the attribute was a
/// placeholder; Chrome, Firefox and Safari all ship it).
pub fn get_crossOrigin(instance: *runtime.Instance) anyerror!?runtime.DOMString {
    return dom_module.reflection.getEnumerated(?runtime.DOMString, instance, .{
        .name = "crossorigin",
        .keywords = &.{ "anonymous", "use-credentials" },
        .missing = null,
        .invalid = "anonymous",
    });
}

/// Setter for crossOrigin: HTML 2.6.1, a nullable DOMString reflection -
/// null removes the content attribute, any other value sets it.
pub fn set_crossOrigin(instance: *runtime.Instance, value: ?runtime.DOMString) anyerror!void {
    if (value) |v| {
        try dom_module.element_attributes.set(instance, "crossorigin", v.asSlice(), .{});
    } else {
        dom_module.element_attributes.remove(instance, null, "crossorigin");
    }
}

/// Getter for referrerPolicy: SVG 2 15.10.1 "Interface SVGScriptElement", "The referrerPolicy IDL
/// attribute reflects the 'referrerpolicy' content attribute, limited to
/// only known values" - HTML 2.6.1's enumerated reflection over the
/// referrer policies (Referrer Policy 3), the empty string for a missing or
/// invalid value, as HTMLImageElement's and HTMLScriptElement's.
pub fn get_referrerPolicy(instance: *runtime.Instance) anyerror!runtime.DOMString {
    return dom_module.reflection.getEnumerated(runtime.DOMString, instance, .{
        .name = "referrerpolicy",
        .keywords = dom_module.reflection.referrer_policy_keywords,
    });
}

/// Setter for referrerPolicy: sets the content attribute to the value as
/// given (HTML 2.6.1, the DOMString setter steps).
pub fn set_referrerPolicy(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
    try dom_module.reflection.set(runtime.DOMString, instance, .{ .name = "referrerpolicy" }, value);
}

// =============================================================================
// Insertion and children-changed steps
// =============================================================================

/// The SVG script element `node` stands for, if it is one.
fn svgScriptOf(node: *NodeBase) ?*runtime.Instance {
    if (node.node_type != 1) return null;
    if (!std.ascii.eqlIgnoreCase(node.nodeName(), "script")) return null;
    const instance: *runtime.Instance = @ptrCast(@alignCast(instance_bridge.getInstance(node) orelse return null));
    if (instance.stateAs(State) == null) return null;
    return instance;
}

/// HTML: "When a script element el that is not parser-inserted experiences
/// one of the events listed in the following list, the user agent must
/// immediately prepare the script element: The script element becomes
/// connected."
fn insertionSteps(node: *NodeBase) void {
    const instance = svgScriptOf(node) orelse return;
    @import("html").script_execution.svgScriptInsertionOrChildrenChanged(instance.ctx.allocator, instance);
}

const svg_namespace = "http://www.w3.org/2000/svg";
const xlink_namespace = "http://www.w3.org/1999/xlink";

/// HTML 4.12.1.1: "When a script element el that is not parser-inserted
/// experiences one of the events listed in the following list, the user
/// agent must immediately prepare the script element: ... el has a src
/// attribute set where previously the element had no src attribute" - for an
/// SVG script, its URL attribute: an href, or the deprecated xlink:href, set
/// where it had neither (SVG 2 §15.2). An empty parsed SVG script is not
/// parser-inserted after its end tag (prepare step 6 returns before step 14
/// restores the flag), so setting its href runs it
/// (execution-timing/146-href.html: Chrome 157, Firefox 160, Safari 27.2).
fn hrefChangeSteps(element: *runtime.Instance, local_name: []const u8, old_value: ?[]const u8, value: ?[]const u8, namespace: ?[]const u8) void {
    _ = local_name;
    if (Registry.get(element) == null) return;
    if (old_value != null or value == null) return;
    // The URL attribute is href in no namespace or in the XLink namespace.
    if (namespace) |ns| if (!std.mem.eql(u8, ns, xlink_namespace)) return;
    // "where previously the element had no" URL attribute: the other one
    // must be absent too.
    const data = dom_module.element_data.of(element) orelse return;
    const other_namespace: ?[]const u8 = if (namespace == null) xlink_namespace else null;
    if (data.findAttribute(other_namespace, "href") != null) return;
    @import("html").script_execution.svgScriptInsertionOrChildrenChanged(element.ctx.allocator, element);
}

/// HTML's script children changed steps: "1. If the script element is not
/// connected, then return. 2. Run the script HTML element post-connection
/// steps" - which prepare a script that is not parser-inserted.
fn childrenChangedSteps(node: *NodeBase, change: dom_module.mutation.ChildrenChange) void {
    // As for HTML scripts (DOM 808/1261, HTML 10188/4354), skip removal.
    // WebKit SVGScriptElement::childrenChanged delegates to ScriptElement,
    // whose childrenChanged requires childChange.isInsertion(). And a move,
    // as HTMLScriptElement's: Blink SVGScriptElement::ChildrenChanged skips
    // the loader during an atomic move, Gecko ScriptElement::ContentInserted
    // returns for one.
    if (change == .removed or change == .moved) return;
    if (!node.is_connected) return;
    const instance = svgScriptOf(node) orelse return;
    @import("html").script_execution.svgScriptInsertionOrChildrenChanged(instance.ctx.allocator, instance);
}
