//! Implementation for HTMLMeterElement interface

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const HTMLMeterElement = interfaces.HTMLMeterElement;
const form_associated = @import("html").form_associated;

pub const State = HTMLMeterElement.State;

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

/// HTML 4.10.14, gauge derivation: parse the attribute before applying its
/// dependent default and bounds. Borrow only for this synchronous parse.
fn number(instance: *runtime.Instance, comptime name: []const u8) ?f64 {
    const dom = @import("dom");
    const data = dom.element_data.of(instance) orelse return null;
    const attribute = dom.element_data.getAttributeByNamespaceAndLocalName(data, null, name) orelse return null;
    return dom.reflection.parseFloatingPoint(attribute.value);
}

fn clamp(value: f64, minimum: f64, maximum: f64) f64 {
    if (value < minimum) return minimum;
    if (value > maximum) return maximum;
    return value;
}

/// Gauge derivation, third point: actual value, default zero, within bounds.
pub fn get_value(instance: *runtime.Instance) anyerror!f64 {
    return clamp(number(instance, "value") orelse 0, try get_min(instance), try get_max(instance));
}

/// Gauge derivation, first point: minimum, default zero.
pub fn get_min(instance: *runtime.Instance) anyerror!f64 {
    return number(instance, "min") orelse 0;
}

/// Gauge derivation, second point: maximum, default one, at least minimum.
pub fn get_max(instance: *runtime.Instance) anyerror!f64 {
    const minimum = try get_min(instance);
    const candidate = number(instance, "max") orelse 1;
    return if (candidate < minimum) minimum else candidate;
}

/// Gauge derivation, fourth point: low, default minimum, within bounds.
pub fn get_low(instance: *runtime.Instance) anyerror!f64 {
    const minimum = try get_min(instance);
    return clamp(number(instance, "low") orelse minimum, minimum, try get_max(instance));
}

/// Gauge derivation, fifth point: high, default maximum, between low and max.
pub fn get_high(instance: *runtime.Instance) anyerror!f64 {
    const maximum = try get_max(instance);
    return clamp(number(instance, "high") orelse maximum, try get_low(instance), maximum);
}

/// Gauge derivation, sixth point: optimum, default midpoint, within bounds.
pub fn get_optimum(instance: *runtime.Instance) anyerror!f64 {
    const minimum = try get_min(instance);
    const maximum = try get_max(instance);
    // WebKit HTMLMeterElement::optimum uses std::midpoint. Halving only
    // when the sum overflows keeps finite bounds finite without losing an
    // equal subnormal range to two underflows.
    const sum = minimum + maximum;
    const midpoint = if (std.math.isInf(sum)) minimum / 2 + maximum / 2 else sum / 2;
    return clamp(number(instance, "optimum") orelse midpoint, minimum, maximum);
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
