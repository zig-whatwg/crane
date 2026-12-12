//! GH #411: an element's own state, at its Browser's end, when no deinit
//! reached it.
//!
//! A node held past every realm's end - in an engine-less page, every node
//! a test made and never released - is freed by its Browser's final sweep
//! (dom.teardown_sweeps, then BrowserScope.releaseSweptNodes), which returns
//! its State block and slot and runs each type's sweep, never its deinit.
//! Each element type below kept a state of its own outside the State block,
//! taken from runtime.arenaOf(instance) with no sweep: the final sweep left
//! it, and the heap's leak report counted it at the scope's end (the arena
//! once freed it wholesale; since the per-block heap it is a block alive).
//! The state is now kept by value in the State (runtime.OwnState), and a
//! sweep runs what it owns - a cached child a native read made, a style
//! sheet, an embedded content record - with no instance, document or realm.
//!
//! Each test leaves an orphan (and, where it has one, the child a native read
//! made) to the final sweep; the scope's end must hold nothing - the Crane
//! test runner fails a test that leaves a block or a slot in a scope that is
//! no Browser's (runtime.BrowserScope.standalone_end_leak_line, GH #317).

const std = @import("std");
const testing = std.testing;
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const real_nodes = @import("real_nodes.zig");

const Instance = runtime.Instance;

/// A page with one document, `body` run on an orphan `local_name` element
/// of it, and the page's end - the Browser's final sweep - after.
fn orphan(comptime local_name: []const u8, comptime body: ?fn (*real_nodes.Nodes, *Instance, *Instance) anyerror!void) !void {
    var nodes: real_nodes.Nodes = undefined;
    try nodes.open(testing.allocator);
    defer nodes.close();
    const document = try nodes.document();
    const element = try nodes.element(document, local_name);
    if (body) |run| try run(&nodes, document, element);
}

test "an orphan details element leaves nothing at its Browser's end" {
    try orphan("details", null);
}

test "an orphan selectedcontent element leaves nothing at its Browser's end" {
    try orphan("selectedcontent", null);
}

test "an orphan meter element, its labels read, leaves nothing at its Browser's end" {
    try orphan("meter", null);
    try orphan("meter", struct {
        fn run(_: *real_nodes.Nodes, _: *Instance, element: *Instance) !void {
            _ = try interfaces.HTMLMeterElement.get_labels(element);
        }
    }.run);
}

test "an orphan progress element, its labels read, leaves nothing at its Browser's end" {
    try orphan("progress", null);
    try orphan("progress", struct {
        fn run(_: *real_nodes.Nodes, _: *Instance, element: *Instance) !void {
            _ = try interfaces.HTMLProgressElement.get_labels(element);
        }
    }.run);
}

test "an orphan table, its rows and tBodies read, leaves nothing at its Browser's end" {
    try orphan("table", null);
    try orphan("table", struct {
        fn run(_: *real_nodes.Nodes, _: *Instance, element: *Instance) !void {
            _ = try interfaces.HTMLTableElement.get_rows(element);
            _ = try interfaces.HTMLTableElement.get_tBodies(element);
        }
    }.run);
}

test "an orphan tr, its cells read, leaves nothing at its Browser's end" {
    try orphan("tr", null);
    try orphan("tr", struct {
        fn run(_: *real_nodes.Nodes, _: *Instance, element: *Instance) !void {
            _ = try interfaces.HTMLTableRowElement.get_cells(element);
        }
    }.run);
}

test "an orphan tbody, its rows read, leaves nothing at its Browser's end" {
    try orphan("tbody", null);
    try orphan("tbody", struct {
        fn run(_: *real_nodes.Nodes, _: *Instance, element: *Instance) !void {
            _ = try interfaces.HTMLTableSectionElement.get_rows(element);
        }
    }.run);
}

test "an orphan canvas, its 2D context made, leaves nothing at its Browser's end" {
    try orphan("canvas", null);
    try orphan("canvas", struct {
        fn run(_: *real_nodes.Nodes, _: *Instance, element: *Instance) !void {
            _ = try interfaces.HTMLCanvasElement.call_getContext(element, real_nodes.str("2d"), .notPassed());
        }
    }.run);
}

test "an orphan style element, and one removed from its document, leave nothing at their Browser's end" {
    try orphan("style", null);
    try orphan("style", struct {
        fn run(nodes: *real_nodes.Nodes, document: *Instance, element: *Instance) !void {
            const root = try nodes.element(document, "html");
            try nodes.append(document, root);
            try interfaces.Node.set_textContent(element, real_nodes.str("p { color: green }"));
            try nodes.append(root, element);
            _ = try interfaces.Node.call_removeChild(root, element);
        }
    }.run);
}

test "an orphan SVG style element leaves nothing at its Browser's end" {
    var nodes: real_nodes.Nodes = undefined;
    try nodes.open(testing.allocator);
    defer nodes.close();
    const document = try nodes.document();
    _ = try interfaces.Document.call_createElementNS(document, real_nodes.str("http://www.w3.org/2000/svg"), real_nodes.str("style"), .notPassed());
}

test "an orphan frame element leaves nothing at its Browser's end" {
    try orphan("frame", null);
}

test "an orphan embed element leaves nothing at its Browser's end" {
    try orphan("embed", null);
}

test "an orphan object element leaves nothing at its Browser's end" {
    try orphan("object", null);
}

// The node types whose arena state already had a sweep that returns it: held
// to the same zero, so the rule above (and tools/lint_refcount's) stays true
// for them.

test "an orphan link element leaves nothing at its Browser's end" {
    try orphan("link", null);
}

test "orphan audio, video and track elements leave nothing at their Browser's end" {
    try orphan("audio", null);
    try orphan("video", null);
    try orphan("track", null);
}

test "an orphan processing instruction leaves nothing at its Browser's end" {
    var nodes: real_nodes.Nodes = undefined;
    try nodes.open(testing.allocator);
    defer nodes.close();
    const document = try nodes.document();
    _ = try interfaces.Document.call_createProcessingInstruction(document, real_nodes.str("xml-stylesheet"), real_nodes.str("href=\"a.css\""));
}
