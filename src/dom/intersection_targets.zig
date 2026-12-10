//! A node going away, told to the observers that observe it: intersection
//! observers and resize observers. What an observer observes is its own
//! interface's state, and a node's end is Node's to know: so each observer
//! interface installs its step here and Node calls them as a node is torn
//! down, and an observer whose last target went stops holding itself alive
//! (its pending activity: "an IntersectionObserver will remain alive until
//! ... the observer is not observing any targets"; Resize Observer 3.5, "a
//! ResizeObserver will remain alive until ... the observer is not observing
//! any targets"). WebKit does the same from Element::~Element():
//! disconnectFromIntersectionObservers() and disconnectFromResizeObservers(),
//! which reach IntersectionObserver::targetDestroyed and
//! ResizeObserver::targetDestroyed (Source/WebCore/page/ResizeObserver.cpp).
//!
//! One slot, a registration list: IntersectionObserver and ResizeObserver
//! each install once at process start (lane leak1, GitHub #174, [ruling
//! leak1-2]: the resize observers' step joined the list rather than adding
//! a slot of its own).
//!
//! Spec: https://w3c.github.io/IntersectionObserver/#lifetime
//! Spec: https://drafts.csswg.org/resize-observer-1/#lifetime
//!
//! lint-impls: hook for IntersectionObserver, ResizeObserver
const hook = @import("hook.zig");

const runtime = @import("runtime");

pub const Implementation = struct {
    target_destroyed: *const fn (node: *runtime.Instance) void,
};

/// The observer interfaces' steps: IntersectionObserver's and
/// ResizeObserver's.
const max_implementations = 2;

var implementation: hook.Hook(hook.List(Implementation, max_implementations)) = .init(.empty);

/// Called by an observer interface's installHooks, once, at process start
/// (process_start.zig). Idempotent: the same step installs once.
pub fn install(impl: Implementation) void {
    const list = implementation.installing();
    if (list.contains(impl)) return;
    list.append(impl);
}

/// `node` is being torn down. Nothing happens before any observer exists.
pub fn targetDestroyed(node: *runtime.Instance) void {
    for (implementation.read().slice()) |impl| impl.target_destroyed(node);
}
