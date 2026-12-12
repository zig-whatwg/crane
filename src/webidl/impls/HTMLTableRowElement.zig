//! Implementation for HTMLTableRowElement interface

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const webidl = @import("webidl");
const HTMLTableRowElement = interfaces.HTMLTableRowElement;
const tables = @import("html").tables;
const dom = @import("dom");

pub const State = HTMLTableRowElement.State;

pub const ImplError = error{
    NotImplemented,
};

/// The element's collections, made when script first asks for one. Kept by
/// value in this interface's own State (runtime.OwnState): the State block
/// takes it back whichever exit the element leaves by, and the element's
/// Browser's final sweep - an element removed from its tree while nothing
/// wrapped it, an orphan nothing deinits - releases a collection a native
/// read made (`deinit`, which needs no element). It once stayed, with a
/// block of the arena, past the arena's per-block heap (GH #411).
pub const InternalState = struct {
    cells: tables.Collection = .{},

    pub const embedded_in_state = true;

    /// What the state owns, with no element, realm or engine call: the
    /// final sweep's (`sweepRemaining`).
    pub fn deinit(self: *InternalState) void {
        self.cells.orphaned();
    }
};

const Own = runtime.OwnState(State, InternalState);

/// The hooks this type owns, installed once, at process start, through the
/// generated interface: the final sweep of the states no deinit reached.
pub fn installHooks() void {
    dom.teardown_sweeps.install(.element_types, &sweepRemaining);
}

/// `dom.teardown_sweeps`: the collections of every element of `scope` no
/// deinit reached.
fn sweepRemaining(scope: *runtime.BrowserScope) void {
    Own.deinitAllAndClear(scope);
}

fn internalState(instance: *runtime.Instance) !*InternalState {
    if (Own.get(instance)) |internal| return internal;
    const internal = try Own.create(instance);
    internal.* = .{};
    return internal;
}

/// Initialize instance (creates the instance)
/// Chains to parent class: HTMLElement -> Element -> Node -> EventTarget
pub fn init(
    allocator: std.mem.Allocator,
    comptime StateType: type,
    vtable: *const runtime.VTable,
    ctx: runtime.Context,
) !*runtime.Instance {
    // Chain to parent class (HTMLElement)
    const instance = try interfaces.HTMLElement.initWithState(allocator, StateType, vtable, ctx);
    // HTMLTableRowElement has no additional initialization
    return instance;
}

/// Deinitialize instance
pub fn deinit(instance: *runtime.Instance) void {
    if (Own.get(instance)) |internal| {
        internal.cells.deinit(instance, "cells");
    }
    Own.remove(instance);
    interfaces.HTMLElement.deinit(instance);
}

/// Constructor implementation
/// This is called when the interface is constructed from JavaScript
pub fn call_constructor(instance: *runtime.Instance) !void {
    _ = instance;
    // TODO: Implement constructor logic with parameters
}

/// Getter for rowIndex
pub fn get_rowIndex(instance: *runtime.Instance) anyerror!i32 {
    // HTML 4.9.8: only a table child or a row of a table's direct section.
    var parent = (try interfaces.Node.get_parentNode(instance)) orelse return -1;
    if (parent.stateAs(interfaces.HTMLTableSectionElement.State) != null) {
        parent = (try interfaces.Node.get_parentNode(parent)) orelse return -1;
    }
    if (parent.stateAs(interfaces.HTMLTableElement.State) == null) return -1;
    return tables.indexOf(parent, .table_rows, instance);
}

/// Getter for sectionRowIndex
pub fn get_sectionRowIndex(instance: *runtime.Instance) anyerror!i32 {
    // A direct table child is indexed in table.rows, not just its direct rows.
    const parent = (try interfaces.Node.get_parentNode(instance)) orelse return -1;
    if (parent.stateAs(interfaces.HTMLTableElement.State) != null) return tables.indexOf(parent, .table_rows, instance);
    if (parent.stateAs(interfaces.HTMLTableSectionElement.State) != null) return tables.indexOf(parent, .section_rows, instance);
    return -1;
}

/// Getter for cells
pub fn get_cells(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return (try internalState(instance)).cells.get(instance, .row_cells, "cells");
}

/// Operation: insertCell
pub fn call_insertCell(instance: *runtime.Instance, index: webidl.Opt(i32)) anyerror!*runtime.Instance {
    return tables.insertChild(instance, .row_cells, "td", if (index.wasPassed()) index.value else -1);
}

/// Operation: deleteCell
pub fn call_deleteCell(instance: *runtime.Instance, index: i32) anyerror!void {
    try tables.deleteChild(instance, .row_cells, index);
}
