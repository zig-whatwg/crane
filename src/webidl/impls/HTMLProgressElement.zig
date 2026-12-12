//! Implementation for HTMLProgressElement interface

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const HTMLProgressElement = interfaces.HTMLProgressElement;
const form_associated = @import("html").form_associated;

pub const State = HTMLProgressElement.State;

pub const ImplError = error{
    NotImplemented,
};

/// Set only when labels is read. Kept by value in this interface's own
/// State (runtime.OwnState): the State block takes it back whichever exit
/// the element leaves by, and the element's Browser's final sweep - an
/// orphan no deinit reached - releases the labels list a native read made
/// (`deinit`, which needs no element), which once stayed with a block of the
/// arena (GH #411).
pub const InternalState = struct {
    labels: form_associated.LabelsCache = .{},

    pub const embedded_in_state = true;

    /// What the state owns, with no element, realm or engine call: the
    /// final sweep's (`sweepRemaining`).
    pub fn deinit(self: *InternalState) void {
        self.labels.orphaned();
    }
};

const Own = runtime.OwnState(State, InternalState);

/// The hooks this type owns, installed once, at process start, through the
/// generated interface: the final sweep of the states no deinit reached.
pub fn installHooks() void {
    @import("dom").teardown_sweeps.install(.element_types, &sweepRemaining);
}

/// `dom.teardown_sweeps`: the labels of every element of `scope` no deinit
/// reached.
fn sweepRemaining(scope: *runtime.BrowserScope) void {
    Own.deinitAllAndClear(scope);
}

pub fn deinitOwn(instance: *runtime.Instance) void {
    if (Own.get(instance)) |internal| internal.labels.deinit(instance);
    Own.remove(instance);
}

/// Constructor implementation
/// This is called when the interface is constructed from JavaScript
pub fn call_constructor(instance: *runtime.Instance) !void {
    _ = instance;
    // TODO: Implement constructor logic with parameters
}

/// HTML 4.10.13: parse value, default to zero, then clamp to [0, max].
pub fn get_value(instance: *runtime.Instance) anyerror!f64 {
    const dom = @import("dom");
    const data = dom.element_data.of(instance) orelse return 0;
    const attribute = dom.element_data.getAttributeByNamespaceAndLocalName(data, null, "value") orelse return 0;
    const value = dom.reflection.parseFloatingPoint(attribute.value) orelse return 0;
    return @min(@max(value, 0), try HTMLProgressElement.get_max(instance));
}

/// Getter for position
pub fn get_position(instance: *runtime.Instance) anyerror!f64 {
    // HTML 4.10.13: only an absent value makes progress indeterminate.
    if (!form_associated.hasAttribute(instance, "value")) return -1;
    return try get_value(instance) / try HTMLProgressElement.get_max(instance);
}

/// Getter for labels
pub fn get_labels(instance: *runtime.Instance) anyerror!*runtime.Instance {
    const internal = Own.get(instance) orelse blk: {
        const made = try Own.create(instance);
        made.* = .{};
        break :blk made;
    };
    return internal.labels.get(instance);
}
