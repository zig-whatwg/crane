//! Implementation for CrossOriginStorageManager interface

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const interfaces = @import("interfaces");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const mixins = @import("mixins");
const CrossOriginStorageManager = interfaces.CrossOriginStorageManager;

pub const State = CrossOriginStorageManager.State;

pub const ImplError = error{
    NotImplemented,
};

/// Internal state for implementation-specific data
/// Implementations can replace this with a real struct containing:
/// - Private data not exposed via WebIDL attributes
/// - Cached computations, buffers, etc.
pub const InternalState = struct {};

// Construction and destruction: the generated interface's chain runs the
// parent interface's steps. For state of this interface's own, define
//
//   pub fn initOwn(instance: *runtime.Instance, allocator: std.mem.Allocator, comptime StateType: type, args: anytype) !void
//   pub fn deinitOwn(instance: *runtime.Instance) void
//
// (run after and before the parent's), and list what it is given at
// construction in `pub const construction_args = .{"name"};`.

/// Operation: getFileHandle (requestFileHandle until @webref/idl@3.86.0).
/// TODO(Cross-Origin Storage): https://wicg.github.io/cross-origin-storage/
/// section 3 "The CrossOriginStorageManager interface" - Crane keeps no
/// cross-origin store of file handles, so this reports error.NotImplemented.
pub fn call_getFileHandle(instance: *runtime.Instance, hash: dictionaries.CrossOriginStorageGetFileHandleHash, options: webidl.Opt(dictionaries.CrossOriginStorageGetFileHandleOptions)) anyerror!runtime.JSValue {
    _ = instance;
    _ = hash;
    _ = options;
    return error.NotImplemented;
}
