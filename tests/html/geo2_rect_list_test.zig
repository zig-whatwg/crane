//! A DOMRectList's rects, natively (CSSOM View 6's getClientRects steps
//! 2-3; GitHub #309's "traced entries", #511).
//!
//! - A DOMRectList is filled only through its hook (dom.rect_lists), by the
//!   member that makes it: Element.getClientRects with a renderer.
//! - It never frees a DOMRect: its rects are its wrapper's edges' to keep,
//!   and their own wrappers' to free - FileList's lifetime, as Blink's
//!   DOMRectList traces its `HeapVector<Member<DOMRect>>`.
//!
//! RED before #511 (main c850e01ad): there is no dom.rect_lists, and the
//! DOMRectList kept bare pointers no edge held.
const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const dom = @import("dom");
const testing = std.testing;

const World = struct {
    ctx_data: runtime.ContextData,

    fn ctx(self: *World) runtime.Context {
        return &self.ctx_data;
    }
};

fn openWorld() !*World {
    // The hooks this test's objects reach (no Browser here: crane.Process is not started).
    interfaces.process_hooks.startHooksForTest();
    runtime.initializeRuntime(testing.allocator);
    const world = try testing.allocator.create(World);
    world.* = .{ .ctx_data = try runtime.ContextData.init(testing.allocator, .{}) };
    return world;
}

fn closeWorld(world: *World) void {
    world.ctx_data.deinit();
    testing.allocator.destroy(world);
    runtime.deinitializeRuntime();
}

fn isLive(instance: *runtime.Instance, generation: u64) bool {
    return runtime.SlabAllocator.generationOf(instance) == generation and !runtime.instance_lifecycle.isCleanedUp(instance);
}

/// DOMRect's constructor's optional double (webidl.Opt(f64)), named through
/// the constructor's own signature: tests/html imports no webidl module.
const OptF64 = @typeInfo(@TypeOf(interfaces.DOMRect.call_constructor)).@"fn".param_types[1].?;

fn rect(ctx: runtime.Context, x: f64, y: f64, w: f64, h: f64) !*runtime.Instance {
    return interfaces.DOMRect.call_constructor(ctx, OptF64.passed(x), OptF64.passed(y), OptF64.passed(w), OptF64.passed(h));
}

test "a DOMRectList holds the rects appended in order, item() answering null past its end" {
    const world = try openWorld();
    defer closeWorld(world);
    const ctx = world.ctx();
    const a = try rect(ctx, 1, 2, 3, 4);
    defer runtime.Instance.deinit(a);
    const b = try rect(ctx, 5, 6, 0, 0);
    defer runtime.Instance.deinit(b);
    const a_generation = runtime.SlabAllocator.generationOf(a);
    const b_generation = runtime.SlabAllocator.generationOf(b);

    const list = try interfaces.DOMRectList.init(testing.allocator, ctx);
    // An element with no box: the empty list.
    try testing.expectEqual(@as(u32, 0), try interfaces.DOMRectList.get_length(list));
    try testing.expect((try interfaces.DOMRectList.call_item(list, 0)) == null);

    try dom.rect_lists.append(list, a);
    try dom.rect_lists.append(list, b);
    try testing.expectEqual(@as(u32, 2), try interfaces.DOMRectList.get_length(list));
    try testing.expectEqual(a, (try interfaces.DOMRectList.call_item(list, 0)).?);
    try testing.expectEqual(b, (try interfaces.DOMRectList.call_item(list, 1)).?);
    try testing.expect((try interfaces.DOMRectList.call_item(list, 2)) == null);

    // The list's end frees no rect: each is its own wrapper's.
    runtime.Instance.deinit(list);
    try testing.expect(isLive(a, a_generation));
    try testing.expect(isLive(b, b_generation));
}
