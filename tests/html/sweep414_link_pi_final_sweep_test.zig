//! GH #414: a stylesheet link's and an xml-stylesheet processing
//! instruction's sheet at their Browser's final sweep.
//!
//! A link's or a PI's sheet comes from a fetch, which only a node of a
//! document with a browsing context makes (HTML 4.2.4 and the stylesheet
//! link type's "appropriate times to fetch"; CSSOM 6.3.4 for a PI), so its
//! document is a window's. A link, a PI and their document held past every
//! realm's end - here by counted holds of the test's own; in a page, by
//! whatever keeps a node past its realm (refcount_teardown.agentEnded counts
//! them) - reach the Browser's final sweep with the sheets their fetches
//! gave them. The link's sweep exit returned its state block and left its
//! sheet record (a 384 B general block and its strings, alive at the
//! Browser's end) and its entry in the document's style engine's owner list;
//! the PI's released both, but through `removeSheet`, whose `removeOwner`
//! and CSSOM owner edge read the realm the Browser's end has freed. Both now
//! take the style element's exit (style_block.releaseSweptSheet): the
//! document's owner list is empty when every element type's sweep has run,
//! and nothing of the sheets is alive at the Browser's end (the test's
//! std.testing.allocator and the heap's leak report).

const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const dom = @import("dom");
const helpers = @import("edges_node_holders_helpers.zig");
const loop_settle = @import("loop_settle.zig");

/// The final sweep's probes (`teardown_sweeps.withSweepForTest`): `swept`,
/// at the end of `.element_types` - after every element type's sweep exit,
/// before the Document sweep that ends the engine - reads which held nodes
/// the final sweep met and what the document's owner list still holds;
/// `release`, at the end of `.documents`, lets the test's holds go inside
/// the Browser, whose slab their stamps are in
/// (tests/html/nodeholds_teardown_test.zig).
const Probe = struct {
    const document_index = 0;
    var held: [3]dom.node_holds.CountedRef = .{ .{}, .{}, .{} };
    var nodes: [3]?*runtime.Instance = .{ null, null, null };
    var generations: [3]u64 = .{ 0, 0, 0 };
    var swept_ran: bool = false;
    var reached: usize = 0;
    var owners: ?usize = null;

    fn reset() void {
        held = .{ .{}, .{}, .{} };
        nodes = .{ null, null, null };
        generations = .{ 0, 0, 0 };
        swept_ran = false;
        reached = 0;
        owners = null;
    }

    fn hold(index: usize, node: *runtime.Instance) void {
        nodes[index] = node;
        generations[index] = runtime.SlabAllocator.generationOf(node);
        held[index].take(node, dom.instance_bridge.getNodeBase(node));
    }

    fn swept(_: *runtime.BrowserScope) void {
        swept_ran = true;
        for (nodes, generations) |node, generation| if (node) |n| {
            if (runtime.SlabAllocator.generationOf(n) == generation) reached += 1;
        };
        const document = nodes[document_index] orelse return;
        if (runtime.SlabAllocator.generationOf(document) != generations[document_index]) return;
        const engine = dom.style.engine.engineOf(document) orelse return;
        owners = engine.owners.items.len;
    }

    fn release(_: *runtime.BrowserScope) void {
        for (&held, nodes) |*ref, node| if (node) |n| ref.release(n);
    }
};

fn openXhtml(browser: *browser_mod.Browser, source: []const u8) !void {
    const encoder = std.base64.standard.Encoder;
    const data = try testing.allocator.alloc(u8, encoder.calcSize(source.len));
    defer testing.allocator.free(data);
    _ = encoder.encode(data, source);
    const url = try std.fmt.allocPrint(testing.allocator, "data:application/xhtml+xml;base64,{s}", .{data});
    defer testing.allocator.free(url);
    try browser.navigate(url, .window);
}

fn loadedSheetsHeldToTheFinalSweep() !void {
    Probe.reset();
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    var browser_alive = true;
    defer if (browser_alive) browser.deinit();
    // The holds keep the nodes past every realm's end on purpose: what the
    // final sweep does with their sheets is what this tests.
    dom.refcount_teardown.allowLiveNodesAtAgentEnd(&browser.agent_host.deferred_teardown, "a link, a PI and their document held past every realm's end, to meet the final sweep");
    try openXhtml(browser,
        \\<?xml version="1.0"?>
        \\<?xml-stylesheet href="data:text/css,%3Aroot%7Bz-index%3A3%7D" type="text/css"?>
        \\<html xmlns="http://www.w3.org/1999/xhtml"><head><link id="l" rel="stylesheet" href="data:text/css,p%7Bcolor%3Agreen%7D"/></head><body/></html>
    );
    try loop_settle.settle(browser);
    const page = browser.current_context orelse return error.NoPage;
    const document = page.document_instance orelse return error.NoDocument;
    const pi = (try interfaces.Node.get_firstChild(document)) orelse return error.NoProcessingInstruction;
    const link = (try interfaces.Document.call_getElementById(document, runtime.DOMString.initInterned("l"))) orelse return error.NoLink;

    // Both fetches finished: each node has its sheet, registered with the
    // document's style engine.
    try testing.expect(dom.style.hooks.sheetOf(pi) != null);
    try testing.expect(dom.style.hooks.sheetOf(link) != null);
    const engine = dom.style.engine.engineOf(document) orelse return error.NoStyleEngine;
    try testing.expectEqual(@as(usize, 2), engine.owners.items.len);

    Probe.hold(Probe.document_index, document);
    Probe.hold(1, pi);
    Probe.hold(2, link);
    const swept_probe = dom.teardown_sweeps.withSweepForTest(.element_types, &Probe.swept);
    defer swept_probe.restore();
    const release_probe = dom.teardown_sweeps.withSweepForTest(.documents, &Probe.release);
    defer release_probe.restore();
    browser_alive = false;
    browser.deinit();

    try testing.expect(Probe.swept_ran);
    // The final sweep met all three: the case is reachable.
    try testing.expectEqual(@as(usize, 3), Probe.reached);
    // Every element type's exit ran, and no owner entry is left.
    try testing.expectEqual(@as(?usize, 0), Probe.owners);
}

test "a link's and an xml-stylesheet PI's loaded sheets held to the final sweep leave no owner entry and nothing alive" {
    try helpers.onFreshThread(loadedSheetsHeldToTheFinalSweep);
}
