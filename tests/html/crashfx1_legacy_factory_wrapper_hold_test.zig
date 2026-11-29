//! A [LegacyFactoryFunction] - Image(), Audio(), Option() - holds the wrapper it makes until script has it
//! (lane crashfx1).
//!
//! crane/fx1-responsive-create-amplified-cost.html (20,000 `new Image()` in one loop) crashed the PRODUCTION
//! WPT runner in 2 of 3 runs on chat2 (lane gatefix1's repeat=3 scan, main c8d12f5e8, 2026-11-29): SIGTRAP,
//! brk #0x5516 - the C sanitizer's type-mismatch trap (a null reference) - in v8_Object_GetPrototypeV2, called
//! from legacy_factory_functions.zig's Callback -> applyNewTargetPrototype. Both macOS crash reports have
//! the same stack.
//!
//! The factory wraps its new element (conv.instanceToV8) and works on the handle it answers: the node's
//! wrapper slot, BORROWED, which is a DROPPABLE TracedReference (v8_NodeWrapper_Attach). Nothing else holds
//! the new wrapper - it is young, unmodified and reached by nothing - so a young-generation collection that
//! starts before the factory reads the handle again reclaims it, and NodeWrapperRootsHandler::ResetRoot
//! empties the very slot the factory then reads. NewTarget's steps allocate on the V8 heap in between (the
//! "prototype" key's string, the Get): when that allocation starts a scavenge, GetPrototypeV2 reads an empty
//! handle (docs/lessons/architecture-a-weakly-held-wrapper-dies-at-the-next-allocation.md, the same window
//! for a wrapper cache entry).
//!
//! Here NewTarget is a Proxy whose "prototype" read fills the young generation many times over, so every
//! construction has scavenges inside that window, and the prototype it answers is a fresh object, so the
//! factory's SetPrototype runs too. A canary checks that young-generation collections ran. The Browser is
//! made with std.testing.allocator.

const std = @import("std");
const testing = std.testing;
const engine = @import("engine");
const h = @import("tl1_pending_timer_helpers.zig");

/// Young-generation collections of the page's agent so far (the adapter's `minor_gc_count`, read with the
/// realm current).
fn minorCollections(page: h.Page) !i64 {
    const Probe = struct {
        value: ?i64 = null,

        fn read(data: ?*anyopaque) void {
            const probe: *@This() = @ptrCast(@alignCast(data.?));
            const counters = engine.diagnosticCounters(testing.allocator) catch return;
            defer testing.allocator.free(counters);
            for (counters) |counter| {
                if (std.mem.eql(u8, counter.name, "minor_gc_count")) probe.value = counter.value;
            }
        }
    };
    var probe: Probe = .{};
    try engine.runInRealm(try page.realm(), Probe.read, &probe);
    return probe.value orelse error.NoCounter;
}

/// `Reflect.construct(factory, [], P)` - `factory` and `iface` set on the global first - with P a Proxy whose
/// "prototype" read collects: what script then sees of the result.
const construct_through_collecting_new_target =
    \\(() => {
    \\  const ring = [];
    \\  let reads = 0;
    \\  const proto = Object.create(iface.prototype);
    \\  const P = new Proxy(function () {}, {
    \\    get(target, key, receiver) {
    \\      if (key === 'prototype') {
    \\        reads++;
    \\        // Far more than the young generation holds: scavenges run inside this read.
    \\        for (let i = 0; i < 60000; i++) ring[i & 63] = new Array(128);
    \\        return proto;
    \\      }
    \\      return Reflect.get(target, key, receiver);
    \\    },
    \\  });
    \\  const made = Reflect.construct(factory, [], P);
    \\  made.crashfx1 = 'kept';
    \\  return [reads > 0, made instanceof iface, Object.getPrototypeOf(made) === proto, made.localName, made.crashfx1].join();
    \\})()
;

fn expectConstructionSurvives(comptime factory: []const u8, comptime interface: []const u8, comptime local_name: []const u8) !void {
    const page = try h.Page.open("<!doctype html><body>", "http://127.0.0.1:65533/start");
    defer page.close();
    const context = page.browser.current_context orelse return error.NoPage;

    try page.run("globalThis.factory = " ++ factory ++ "; globalThis.iface = " ++ interface ++ ";");
    const before = try minorCollections(page);
    const seen = try context.evaluateScriptToString(construct_through_collecting_new_target, testing.allocator);
    defer testing.allocator.free(seen);
    const after = try minorCollections(page);

    // The canary: the NewTarget's reads did collect the young generation.
    if (after <= before) {
        std.debug.print("no young-generation collection ran ({d} before, {d} after): the test proves nothing\n", .{ before, after });
        return error.NoScavengeRan;
    }
    try testing.expectEqualStrings("true,true,true," ++ local_name ++ ",kept", seen);
}

test "new Image() with a NewTarget whose prototype read collects: the factory's element keeps its wrapper and takes NewTarget's prototype" {
    try expectConstructionSurvives("Image", "HTMLImageElement", "img");
}

test "new Audio() with a NewTarget whose prototype read collects: the factory's element keeps its wrapper and takes NewTarget's prototype" {
    try expectConstructionSurvives("Audio", "HTMLAudioElement", "audio");
}

test "new Option() with a NewTarget whose prototype read collects: the factory's element keeps its wrapper and takes NewTarget's prototype" {
    try expectConstructionSurvives("Option", "HTMLOptionElement", "option");
}
