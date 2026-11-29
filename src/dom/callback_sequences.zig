//! A callback's sequence arguments: the platform objects a host hands to a
//! callback through its generated invoker, and the realm of the one sequence
//! a host still makes itself.
//!
//! WebIDL "invoke a callback function" step 5 takes F's associated realm,
//! step 8 prepares to run script there, and step 10 converts the IDL
//! arguments to JavaScript values - so a sequence<T> argument becomes "a new
//! Array object created as if by the expression []" (3.2.27) in F's realm,
//! not in the realm of the object that invokes it, and each platform object
//! in it is its wrapper as seen from there. Blink does the same: a generated
//! callback function's Invoke binds `script_state` to
//! CallbackRelevantScriptState() and converts each argument with
//! make_blink_to_v8_value in it (third_party/blink/renderer/bindings/scripts/
//! bind_gen/callback_function.py; BSD-3 - read, not copied), so in an
//! isolated world the Array and each element are the world's. An Array made
//! in the observer's realm and handed to a callback of an isolated world
//! crossed the world boundary as any ordinary object does
//! (protocol_worlds.acrossWorlds: a structured clone), and an Array of
//! platform objects cannot be cloned: the callback was handed null (lane fw2,
//! from Puppeteer's ElementHandle.isIntersectingViewport in Vue's e2e suite:
//! tests/html/fw2_world_callback_sequences_test.zig).
//!
//! The observers (ResizeObserver, IntersectionObserver, MutationObserver)
//! hand their entries and records to their generated invokers
//! (callbacks.call.<Type>.invoke), which do steps 5 and 10 themselves (lane
//! bindfix2). `HandedObjects` is what the host owes those objects around
//! the call. ReportingObserver's reports are the one sequence a host still
//! makes ([ruling bindfix2-2]: each Report body converts with its own
//! dictionary), in the realm `argumentRealm` names.
//!
//! A shared helper, so not in src/webidl/impls/ (AGENTS.md, "The impls
//! boundary", rule 3).

const std = @import("std");
const engine = @import("engine");
const runtime = @import("runtime");

/// F's associated realm for `callback` (ECMAScript GetFunctionRealm), where
/// a sequence or dictionary argument a host makes itself is made: `realm`,
/// the invoking object's, when the engine cannot name a function's realm
/// exactly or the function's realm is not one it hosts.
pub fn argumentRealm(realm: runtime.Context, callback: *const engine.CallbackFunction) runtime.Context {
    if (comptime engine.capabilities.exact_function_realm == .unsupported) return realm;
    return engine.functionRealm(callback.function.value) orelse realm;
}

/// Platform objects made for a callback and handed to it as a sequence
/// argument through its generated invoker, which wraps each one (step 10):
/// from its wrap on, an object is its wrapper cache's. An object still
/// unwrapped when the call ends - the call failed before converting it (a
/// wrap that failed part-way: the invoker fails the call there, lane
/// bindfix2) or never ran (F's realm is a Window's whose Document is not
/// fully active) - is still the host's, and nothing else will ever free it.
///
/// So the host reads each object's generation before the call and, after
/// it, on every path, frees exactly the objects nothing wrapped
/// (`runtime.Instance.releaseIfUnwrapped`). The generation is what makes
/// that safe: an object a wrapper owned and the collector freed during the
/// call has a slot that moved on, and is never read. Freeing every object
/// after a failure freed the wrapped ones a second time (lane leaks6 for
/// MutationObserver; lane bindfix2 for ResizeObserver and
/// IntersectionObserver, tests/html/bindfix2_observer_delivery_oom_test.zig).
pub const HandedObjects = struct {
    const inline_cap = 16;

    objects: []const *runtime.Instance,
    inline_generations: [inline_cap]u64 = undefined,
    heap_generations: ?[]u64 = null,
    allocator: std.mem.Allocator,

    /// Read `objects`' generations (the host's until the call; none wrapped
    /// yet). Out of memory leaves every object the caller's, unwrapped.
    pub fn init(self: *HandedObjects, allocator: std.mem.Allocator, objects: []const *runtime.Instance) error{OutOfMemory}!void {
        self.* = .{ .objects = objects, .allocator = allocator };
        const generations = if (objects.len <= inline_cap) self.inline_generations[0..objects.len] else blk: {
            @branchHint(.cold);
            const made = try allocator.alloc(u64, objects.len);
            self.heap_generations = made;
            break :blk made;
        };
        for (objects, generations) |object, *generation| generation.* = runtime.SlabAllocator.generationOf(object);
    }

    /// After the call, whatever its outcome: free each object nothing
    /// wrapped. Every one wrapped is its wrapper's.
    pub fn end(self: *HandedObjects) void {
        const generations = self.heap_generations orelse self.inline_generations[0..self.objects.len];
        for (self.objects, generations) |object, generation| runtime.Instance.releaseIfUnwrapped(object, generation);
        if (self.heap_generations) |made| self.allocator.free(made);
        self.heap_generations = null;
    }

    /// Free every object before the call: none was handed over, and none is
    /// wrapped (`init` failed, or the host gave up before invoking).
    pub fn freeAllUnhanded(objects: []const *runtime.Instance) void {
        for (objects) |object| runtime.Instance.deinit(object);
    }
};
