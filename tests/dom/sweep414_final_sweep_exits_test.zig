//! GH #414: the two final-sweep exits GH #411 left open.
//!
//! A node held past every realm's end - in an engine-less page, every node a
//! test made and never released - is reached by its Browser's final sweep
//! (dom.teardown_sweeps, then BrowserScope.releaseSweptNodes), which runs
//! each type's sweep exit, never its deinit (tests/dom/
//! drain1_orphan_element_state_test.zig, GH #411).
//!
//! 1. An object element's ValidityState - the [SameObject] child its
//!    `validity` getter makes - was handed back only by the element's own
//!    deinit (forms.Validation.deinit): its sweep exit freed the custom
//!    validity message and its embedded-content record, not the child. A
//!    child a native read made, which no wrapper owns, outlived the scope.
//!    So did a button's, a select's, an output's and a fieldset's; an
//!    input's and a textarea's exit already ran Validation.deinit.
//! 2. A style element's sweep exit releases its sheet record, but its entry
//!    in its document's style engine's owner list is removed only by
//!    `removeSheet`, which needs the element and its document. A style
//!    element with a sheet is connected, so its document's teardown reaches
//!    it first - unless that document is itself held past every realm's end
//!    and reached only by the final sweep, whose Document sweep runs after
//!    every element type's.

const std = @import("std");
const testing = std.testing;
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const dom = @import("dom");
const real_nodes = @import("real_nodes.zig");

const Instance = runtime.Instance;

/// A page with an orphan `local_name` control (`Control`, its generated
/// interface) whose ValidityState a native read made and whose custom
/// validity message is set, and the page's end - the Browser's final sweep.
fn orphanWithValidity(comptime local_name: []const u8, comptime Control: type) !void {
    var nodes: real_nodes.Nodes = undefined;
    try nodes.open(testing.allocator);
    defer nodes.close();
    const document = try nodes.document();
    const element = try nodes.element(document, local_name);
    // HTML 4.10.21.3: the same live ValidityState on every access, made by
    // the first read - here a native one, so no wrapper owns it.
    const validity = try Control.get_validity(element);
    try testing.expectEqual(validity, try Control.get_validity(element));
    try testing.expect(try interfaces.ValidityState.get_valid(validity));
    try Control.call_setCustomValidity(element, real_nodes.str("held"));
    try testing.expect(try interfaces.ValidityState.get_customError(validity));
}

test "an orphan object element, its validity read, leaves nothing at its Browser's end" {
    try orphanWithValidity("object", interfaces.HTMLObjectElement);
}

// The form controls whose state is a registry's block (dom.orphan_states
// .Swept) had the same exit: the custom validity message, not the child.
// input and textarea already ran forms.Validation.deinit there; held to the
// same zero below.

test "an orphan button element, its validity read, leaves nothing at its Browser's end" {
    try orphanWithValidity("button", interfaces.HTMLButtonElement);
}

test "an orphan select element, its validity read, leaves nothing at its Browser's end" {
    try orphanWithValidity("select", interfaces.HTMLSelectElement);
}

test "an orphan output element, its validity read, leaves nothing at its Browser's end" {
    try orphanWithValidity("output", interfaces.HTMLOutputElement);
}

test "an orphan fieldset element, its validity read, leaves nothing at its Browser's end" {
    try orphanWithValidity("fieldset", interfaces.HTMLFieldSetElement);
}

test "orphan input and textarea elements, their validity read, leave nothing at their Browser's end" {
    try orphanWithValidity("input", interfaces.HTMLInputElement);
    try orphanWithValidity("textarea", interfaces.HTMLTextAreaElement);
}

// The form controls' other cached children - the [SameObject] collections
// their getters make (`labels`, `options`, `selectedOptions`, `elements`) -
// had the validity child's gap: the element's own deinit handed back one a
// native read made, and the final sweep's exit did not.

/// A page with an orphan `local_name` control whose `read` made a cached
/// child natively - twice, the same object - and the page's end.
fn orphanWithChild(comptime local_name: []const u8, comptime read: fn (*Instance) anyerror!?*Instance) !void {
    var nodes: real_nodes.Nodes = undefined;
    try nodes.open(testing.allocator);
    defer nodes.close();
    const document = try nodes.document();
    const element = try nodes.element(document, local_name);
    const child = (try read(element)) orelse return error.NoChild;
    try testing.expectEqual(child, (try read(element)).?);
}

fn Labels(comptime Control: type) type {
    return struct {
        fn read(element: *Instance) anyerror!?*Instance {
            return try Control.get_labels(element);
        }
    };
}

test "orphan button, output, select, input and textarea elements, their labels read, leave nothing at their Browser's end" {
    try orphanWithChild("button", Labels(interfaces.HTMLButtonElement).read);
    try orphanWithChild("output", Labels(interfaces.HTMLOutputElement).read);
    try orphanWithChild("select", Labels(interfaces.HTMLSelectElement).read);
    try orphanWithChild("input", Labels(interfaces.HTMLInputElement).read);
    try orphanWithChild("textarea", Labels(interfaces.HTMLTextAreaElement).read);
}

test "an orphan select element, its options and selectedOptions read, leaves nothing at its Browser's end" {
    try orphanWithChild("select", struct {
        fn read(element: *Instance) anyerror!?*Instance {
            return try interfaces.HTMLSelectElement.get_options(element);
        }
    }.read);
    try orphanWithChild("select", struct {
        fn read(element: *Instance) anyerror!?*Instance {
            return try interfaces.HTMLSelectElement.get_selectedOptions(element);
        }
    }.read);
}

test "an orphan fieldset element, its elements read, leaves nothing at its Browser's end" {
    try orphanWithChild("fieldset", struct {
        fn read(element: *Instance) anyerror!?*Instance {
            return try interfaces.HTMLFieldSetElement.get_elements(element);
        }
    }.read);
}

/// The final sweep's probe: a sweep the test adds at the end of
/// `.element_types` (`teardown_sweeps.withSweepForTest`), after every style
/// element's sweep exit and before the Document sweep, which ends the
/// documents' style engines and their owner lists.
const OwnerListProbe = struct {
    var document: ?*Instance = null;
    var ran: bool = false;
    var owners: usize = 0;

    fn sweep(_: *runtime.BrowserScope) void {
        ran = true;
        const held = document orelse return;
        const engine = dom.style.engine.engineOf(held) orelse return;
        owners = engine.owners.items.len;
    }
};

test "a style element the final sweep reaches leaves no entry in its document's style engine's owner list" {
    OwnerListProbe.document = null;
    OwnerListProbe.ran = false;
    OwnerListProbe.owners = 0;

    var nodes: real_nodes.Nodes = undefined;
    try nodes.open(testing.allocator);
    var closed = false;
    defer if (!closed) nodes.close();

    // A document no teardown reaches before the final sweep: made by its
    // interface's construction chain, never one of the page's documents
    // (real_nodes `close` tears those down first), so only its Browser's
    // final sweep ends it - its Document sweep, the last phase.
    const document = try nodes.bareInstance(.document);
    try dom.document_internals.setContentType(document, "text/html");
    try dom.document_internals.setDocumentType(document, .html);
    const root = try nodes.element(document, "html");
    try nodes.append(document, root);
    const style = try nodes.element(document, "style");
    try interfaces.Node.set_textContent(style, real_nodes.str("p { color: green }"));
    // Connected: "update a style block" creates its sheet (step 6), and the
    // style engine registers it as a sheet owner.
    try nodes.append(root, style);
    const engine = dom.style.engine.engineOf(document) orelse return error.NoStyleEngine;
    try testing.expectEqual(@as(usize, 1), engine.owners.items.len);

    OwnerListProbe.document = document;
    const probe = dom.teardown_sweeps.withSweepForTest(.element_types, &OwnerListProbe.sweep);
    defer probe.restore();
    closed = true;
    nodes.close();

    try testing.expect(OwnerListProbe.ran);
    try testing.expectEqual(@as(usize, 0), OwnerListProbe.owners);
}
