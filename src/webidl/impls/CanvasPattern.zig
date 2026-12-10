//! Implementation for CanvasPattern interface
//!
//! HTML 4.12.5.1.10: an opaque pattern object - its repetition behavior and
//! origin-clean mark, given by createPattern() as a construction argument,
//! and its transformation matrix. "Modifying the image used when creating
//! a CanvasPattern object after calling the createPattern() method must not
//! affect the pattern(s) rendered": the pattern would hold a copy of the
//! image's pixels for its renderer; Crane 0.1 has none (GitHub #221's
//! ruling), so it holds none.

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const webidl = @import("webidl");
const dom = @import("dom");
const CanvasPattern = interfaces.CanvasPattern;

pub const State = CanvasPattern.State;

pub const ImplError = error{
    NotImplemented,
};

/// createPattern()'s facts (steps 6-7): the repetition behavior, and
/// whether the image was not origin-clean.
pub const construction_args = .{ "repetition", "not_origin_clean" };

pub const InternalState = struct {
    allocator: std.mem.Allocator,
    repetition: dom.canvas_2d.Repetition,
    /// "Mark pattern as not origin-clean" (createPattern step 7).
    not_origin_clean: bool,
    /// "Initially, a pattern's transformation matrix must be the identity
    /// matrix."
    transform: dom.canvas_path.Transform = .identity,
};

/// CanvasPattern's own construction steps: `args.repetition` and
/// `args.not_origin_clean` are taken.
pub fn initOwn(instance: *runtime.Instance, allocator: std.mem.Allocator, comptime StateType: type, args: anytype) !void {
    _ = StateType;
    if (comptime !@hasField(@TypeOf(args), "repetition")) return;
    const internal = try allocator.create(InternalState);
    internal.* = .{
        .allocator = allocator,
        .repetition = args.repetition,
        .not_origin_clean = if (comptime @hasField(@TypeOf(args), "not_origin_clean")) args.not_origin_clean else false,
    };
    instance.getState(State).own._internal = internal;
}

pub fn deinitOwn(instance: *runtime.Instance) void {
    const state = instance.stateAs(State) orelse return;
    const internal = state.own._internal orelse return;
    state.own._internal = null;
    internal.allocator.destroy(internal);
}

fn getInternal(instance: *runtime.Instance) ?*InternalState {
    const state = instance.stateAs(State) orelse return null;
    return state.own._internal;
}

/// The hooks this type owns: whether a pattern is not origin-clean, which
/// the fillStyle and strokeStyle setters read (dom.image_sources).
pub fn installHooks() void {
    dom.image_sources.installCanvasPattern(notOriginClean);
}

fn notOriginClean(instance: *runtime.Instance) ?bool {
    const internal = getInternal(instance) orelse return null;
    return internal.not_origin_clean;
}

/// Operation: setTransform(transform).
pub fn call_setTransform(instance: *runtime.Instance, transform: webidl.Opt(dictionaries.DOMMatrix2DInit)) anyerror!void {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    const given: dictionaries.DOMMatrix2DInit = if (transform.wasPassed()) transform.getValue() else .{};
    // 1. Let matrix be the result of creating a DOMMatrix from the 2D
    //    dictionary transform (validate and fixup (2D): a TypeError for a
    //    member and its alias that differ).
    const matrix = try dom.canvas_path.fromMatrix2DInit(given);
    // 2. If one or more of matrix's m11, m12, m21, m22, m41, or m42 element
    //    are infinite or NaN, then return.
    if (!matrix.isFiniteMatrix()) return;
    // 3. Reset the pattern's transformation matrix to matrix.
    internal.transform = matrix;
}
