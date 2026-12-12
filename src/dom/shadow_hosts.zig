//! A shadow root's host is gone: the hook its host's teardown reaches.
//!
//! An element keeps its shadow root alive for as long as the element's
//! wrapper lives, and the shadow root keeps its host the same way: an edge
//! each way between their wrappers (engine.traceChild, drawn in
//! Element.attachShadow; Element.zig's `shadow_root_kept`). Script that holds
//! either keeps both, and the collector takes the pair once it holds neither.
//!
//! A host can still be freed while its shadow root lives on: its tree's
//! teardown frees it when a detached ancestor is collected (a node does not
//! keep its tree's root alive), and its realm's end frees it. The host's
//! teardown (Element.deinit) then tells the shadow root, through this hook,
//! and the shadow root forgets its host rather than keep a pointer to freed
//! memory. The shadow root itself stays a working DocumentFragment, freed
//! with its subtree when its own wrapper is collected.
//!
//! Stated deviation, for those cases only: the spec's host always exists - a
//! shadow root's host is its host for its whole life. Such a shadow root
//! answers InvalidStateError for `host`.
//!
//! The ShadowRoot impl installs the implementation in its installHooks, which runs
//! before any element can have a shadow root.
//!
//! lint-impls: hook for ShadowRoot, Element, Document
const process_start = @import("process_start.zig");
const Hook = @import("hook.zig").Hook;
const instance_bridge = @import("instance_bridge.zig");
const refcount = @import("refcount.zig");
const inspector_probes = @import("inspector_probes.zig");

const runtime = @import("runtime");

/// What the ShadowRoot impl supplies.
pub const Implementation = struct {
    host_destroyed: ?*const fn (shadow: *runtime.Instance) void = null,
    root_for_host: ?*const fn (host: *runtime.Instance) ?*runtime.Instance = null,
    scope_serial: ?*const fn (shadow: *runtime.Instance) u64 = null,
    next_scope_serial: ?*const fn (document: *runtime.Instance) u64 = null,
    style_sheets: ?*const fn (shadow: *runtime.Instance) anyerror!*runtime.Instance = null,
    custom_element_registry: ?*const fn (shadow: *runtime.Instance) anyerror!?*runtime.Instance = null,
    has_internal: ?*const fn (shadow: *runtime.Instance) bool = null,
};

/// Process-wide, written once at start-up (process_start.zig).
var implementation: Hook(?Implementation) = .init(null);

/// Called by ShadowRoot's installHooks, once, at process start (process_start.zig).
pub fn install(impl: Implementation) void {
    var combined = implementation.installing().* orelse Implementation{};
    if (impl.host_destroyed) |step| combined.host_destroyed = step;
    if (impl.root_for_host) |step| combined.root_for_host = step;
    if (impl.scope_serial) |step| combined.scope_serial = step;
    if (impl.next_scope_serial) |step| combined.next_scope_serial = step;
    if (impl.style_sheets) |step| combined.style_sheets = step;
    if (impl.custom_element_registry) |step| combined.custom_element_registry = step;
    if (impl.has_internal) |step| combined.has_internal = step;
    implementation.install(combined);
}

/// `shadow`'s host is being torn down: `shadow` forgets it, and goes with it
/// when nothing holds its tree. Nothing to do when no shadow root was ever
/// made.
pub fn hostDestroyed(shadow: *runtime.Instance) void {
    // Held (a wrapper, a holder: refcount.hostTornDown), a detached root of
    // its document from here on - its holds leave the dying host's chain and
    // count in its document. Unheld, it goes with its host, now: WebKit's
    // Element::~Element drops the host's reference to it (Element.cpp,
    // Element::removeShadowRoot).
    const goes_with_host = if (instance_bridge.getNodeBase(shadow)) |root| refcount.hostTornDown(root) else false;
    if (implementation.get()) |impl| if (impl.host_destroyed) |step| step(shadow);
    // Through its own type's teardown and its storage at once, as the counts'
    // queue frees a garbage root (runtime.gc.onObjectFreed: ShadowRoot's
    // chain, whose Node part frees its subtree) - never through the node
    // type's dispatch, which tears a shadow root down as a plain
    // DocumentFragment.
    if (goes_with_host) runtime.gc.onObjectFreed(shadow);
}

/// `shadow` was just attached to `host` (DOM "attach a shadow root", the
/// step every shadow root - scripted or declarative - attaches through): its
/// holds count in the host's chain from here on (the host-including chain of
/// docs/refcount-design.md 1.4), and it is connected exactly when its
/// host is - "connected" is "its shadow-including root is a document".
///
/// The flag on the new root is the one fact the insert, remove and move
/// steps' copy of it lacked: everything inserted into a connected shadow
/// root, and every shadow tree of a host inserted into a document or
/// removed from one, already took its host's (setConnectedRecursive). So
/// `is_connected` is exact for every node, and those steps read it instead
/// of walking to the root at each insert, as Blink and WebKit read their
/// isConnected flag (Node::kIsConnectedFlag, which ShadowRoot::InsertedInto
/// sets from the host; WebKit's IsConnected node flag) - lane crash1 batch 3.
pub fn attached(host: *runtime.Instance, shadow: *runtime.Instance) void {
    const root = instance_bridge.getNodeBase(shadow) orelse return;
    const host_base = instance_bridge.getNodeBase(host) orelse return;
    refcount.hostAttached(root, host_base);
    root.is_connected = host_base.is_connected;
    // CDP's DOM agents (dom.inspector_probes; one load while none is
    // enabled): Blink's probe::DidPushShadowRoot, once the root is the
    // host's (Element::AttachShadowRootInternal, after InsertedInto).
    if (inspector_probes.active()) inspector_probes.didPushShadowRoot(host, shadow);
}

/// An element's shadow root, including a closed root. The IDL shadowRoot
/// getter intentionally hides closed roots; internal tree algorithms do not.
pub fn rootForHost(host: *runtime.Instance) ?*runtime.Instance {
    const impl = implementation.get() orelse return null;
    const step = impl.root_for_host orelse return null;
    return step(host);
}

const test_vtable_methods: u8 = 0;
const test_vtable: runtime.VTable = .{ .name = "ShadowRoot", .deinit = null, .methods_ptr = &test_vtable_methods };

test "hostDestroyed without an installed implementation does nothing" {
    const override = implementation.overrideForTest(null);
    defer override.restore();
    // A slab's instance, as every Instance is (its Browser is read from its
    // address); never a node, so no NodeBase.
    var scope = runtime.BrowserScope.init(@import("std").testing.allocator);
    defer scope.deinit();
    const shadow = try scope.slab.alloc(&test_vtable);
    defer scope.slab.free(shadow);
    hostDestroyed(shadow);
}

test "hostDestroyed forwards to the installed implementation" {
    const std = @import("std");
    const override = implementation.overrideForTest(implementation.get());
    defer override.restore();

    const Fake = struct {
        var seen: ?*runtime.Instance = null;
        fn hostDestroyed(shadow: *runtime.Instance) void {
            seen = shadow;
        }
    };
    install(.{ .host_destroyed = &Fake.hostDestroyed });
    var scope = runtime.BrowserScope.init(std.testing.allocator);
    defer scope.deinit();
    const shadow = try scope.slab.alloc(&test_vtable);
    defer scope.slab.free(shadow);
    hostDestroyed(shadow);
    try std.testing.expectEqual(@as(?*runtime.Instance, shadow), Fake.seen);
}

/// CSS Scoping's tree identity, installed by ShadowRoot. Documents use zero.
pub fn scopeSerial(root: *runtime.Instance) u64 {
    const impl = implementation.get() orelse return 0;
    const step = impl.scope_serial orelse return 0;
    return step(root);
}

/// Allocate a nonzero serial from this document, without retaining a node.
pub fn nextScopeSerial(document: *runtime.Instance) u64 {
    const impl = implementation.get() orelse return 0;
    const step = impl.next_scope_serial orelse return 0;
    return step(document);
}

/// DocumentOrShadowRoot.styleSheets on a ShadowRoot.
pub fn styleSheetsOf(shadow: *runtime.Instance) anyerror!*runtime.Instance {
    const impl = implementation.get() orelse return error.InvalidStateError;
    const step = impl.style_sheets orelse return error.InvalidStateError;
    return step(shadow);
}

/// DocumentOrShadowRoot.customElementRegistry on a ShadowRoot.
pub fn customElementRegistryOf(shadow: *runtime.Instance) anyerror!?*runtime.Instance {
    const impl = implementation.get() orelse return error.InvalidStateError;
    const step = impl.custom_element_registry orelse return error.InvalidStateError;
    return step(shadow);
}

/// Whether `shadow` has initialized ShadowRoot internal state.
pub fn hasInternal(shadow: *runtime.Instance) bool {
    const impl = implementation.get() orelse return false;
    const step = impl.has_internal orelse return false;
    return step(shadow);
}
