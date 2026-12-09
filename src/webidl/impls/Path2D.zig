//! Implementation for Path2D interface
//!
//! HTML 4.12.5.1.7: a path object - built by the CanvasPath members it
//! includes (implemented once, in the mixin's impl, which reaches this
//! object's path through dom.image_sources) and read by CanvasDrawPath's
//! Path2D overloads - with its constructor and addPath(). The path model
//! and its steps are dom.canvas_path's.

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const webidl = @import("webidl");
const dom = @import("dom");
const Path2D = interfaces.Path2D;
const canvas_path = dom.canvas_path;

pub const State = Path2D.State;

pub const ImplError = error{
    NotImplemented,
};

/// A Path2D's path: "a list of zero or more subpaths", OWNED.
pub const InternalState = canvas_path.Owned;

/// Path2D's own construction steps: an empty path - "When an object
/// implementing the CanvasPath interface is created, its path must be
/// initialized to zero subpaths."
pub fn initOwn(instance: *runtime.Instance, allocator: std.mem.Allocator, comptime StateType: type, args: anytype) !void {
    _ = StateType;
    _ = args;
    const internal = try allocator.create(InternalState);
    internal.* = .{ .allocator = allocator };
    instance.getState(State).own._internal = internal;
}

pub fn deinitOwn(instance: *runtime.Instance) void {
    const state = instance.stateAs(State) orelse return;
    const internal = state.own._internal orelse return;
    state.own._internal = null;
    internal.deinit();
    internal.allocator.destroy(internal);
}

fn getInternal(instance: *runtime.Instance) ?*InternalState {
    const state = instance.stateAs(State) orelse return null;
    return state.own._internal;
}

/// The hooks this type owns: its path, which the CanvasPath and
/// CanvasDrawPath mixins reach (dom.image_sources).
pub fn installHooks() void {
    dom.image_sources.installPath2D(getInternal);
}

/// Constructor: Path2D(path) - `instance` is step 1's output, a new Path2D
/// with no subpaths (the generated constructor made it).
pub fn call_constructor(instance: *runtime.Instance, path: webidl.Opt(typedefs.Path2DOrDOMString)) !void {
    const output = getInternal(instance) orelse return error.InvalidStateError;
    // 2. If path is not given, then return output.
    if (!path.wasPassed()) return;
    switch (path.getValue()) {
        // 3. If path is a Path2D object, then add all subpaths of path to
        //    output and return output. (In other words, it returns a copy of
        //    the argument.)
        .path2d => |source| {
            const given = getInternal(source) orelse return error.InvalidStateError;
            try output.path.appendTransformed(output.allocator, given.path.commands.items, .identity);
        },
        // 4-8. The SVG path data, interpreted (dom.canvas_path).
        .domstring => |data| try canvas_path.buildFromPathData(output.allocator, &output.path, data.asSlice()),
    }
}

/// Operation: addPath(path, transform), "when invoked on a Path2D object a".
pub fn call_addPath(instance: *runtime.Instance, path: *runtime.Instance, transform: webidl.Opt(dictionaries.DOMMatrix2DInit)) anyerror!void {
    const a = getInternal(instance) orelse return error.InvalidStateError;
    const source = getInternal(path) orelse return error.InvalidStateError;
    // 1. If the Path2D object path has no subpaths, then return.
    if (!source.path.hasSubpaths()) return;
    // 2. Let matrix be the result of creating a DOMMatrix from the 2D
    //    dictionary transform.
    const given: dictionaries.DOMMatrix2DInit = if (transform.wasPassed()) transform.getValue() else .{};
    const matrix = try canvas_path.fromMatrix2DInit(given);
    // 3. If one or more of matrix's m11, m12, m21, m22, m41, or m42 element
    //    are infinite or NaN, then return.
    if (!matrix.isFiniteMatrix()) return;
    // 4. Create a copy of all the subpaths in path. Let c be this copy.
    // 5. Transform all the coordinates and lines in c by the transform
    //    matrix matrix.
    // 7. Add all the subpaths in c to a. (When path is a itself, the copy is
    //    of its subpaths before any is added.)
    const count = source.path.commands.items.len;
    try a.path.commands.ensureUnusedCapacity(a.allocator, count + 1);
    const start = a.path.commands.items.len;
    try a.path.appendTransformed(a.allocator, source.path.commands.items[0..count], matrix);
    // 6. Let (x, y) be the last point in the last subpath of c.
    const last = canvas_path.lastPointIn(a.path.commands.items[start..]).?;
    // 8. Create a new subpath in a with (x, y) as the only point in the
    //    subpath.
    try a.path.moveTo(a.allocator, last);
}
