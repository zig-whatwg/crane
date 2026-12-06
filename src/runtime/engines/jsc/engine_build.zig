//! The BUILD SIDE of the JavaScriptCore adapter (docs/engine-protocol.md,
//! 7b): the interface src/runtime/engine_build_protocol.zig asks of every
//! listed adapter (src/runtime/engines/v8/engine_build.zig says what each
//! declaration is for).
//!
//! The adapter binds the protocol (protocol.zig) and links no engine yet, so
//! this file declares no option and answers `unavailable`: a build with
//! -Dengine=jsc - and a build for iOS, whose engine this is - configures,
//! and each step that needs the engine fails with the reason. When
//! JavaScriptCore is linked, its framework and its options are declared
//! here, and nothing in the root build.zig changes.
//!
//! Run by `zig build`'s configure step, not compiled into Crane.

const std = @import("std");
const engine_build = @import("../../engine_build_protocol.zig");

/// The adapter has no build option yet.
pub const Options = struct {};

pub fn declareOptions(b: *std.Build, target: std.Build.ResolvedTarget) Options {
    _ = b;
    _ = target;
    return .{};
}

/// Nothing to put in the adapter's own options module.
pub fn apply(options: Options, adapter_options: *std.Build.Step.Options) void {
    _ = options;
    _ = adapter_options;
}

/// iOS is JavaScriptCore's: the system's, linked dynamically (the user,
/// 2026-11-10, ruling R4).
pub fn isDefaultFor(target: std.Target) bool {
    return target.os.tag == .ios;
}

/// Nothing is linked yet.
pub const Resolved = struct {};

pub fn resolve(b: *std.Build, target: std.Build.ResolvedTarget, options: Options) engine_build.Resolution(Resolved) {
    _ = b;
    _ = target;
    _ = options;
    return .{ .unavailable = "the JavaScriptCore adapter (src/runtime/engines/jsc/) links no engine yet: nothing that runs script can be built with -Dengine=jsc, or for iOS, whose engine it is (the user, 2026-11-10: iOS builds wait for this adapter)" };
}

/// Nothing to link yet: the protocol links only an engine that can be built.
pub fn link(b: *std.Build, module: *std.Build.Module, resolved: *const Resolved, request: engine_build.LinkRequest) void {
    _ = b;
    _ = module;
    _ = resolved;
    _ = request;
}

/// The C++ standard library a product of this engine holds (the protocol's
/// `CxxLibrary`). TODO(JavaScriptCore adapter, when iOS builds resume): the
/// SDK's libc++ - JavaScriptCore is the system's and links the SDK's libc++
/// (libc++.tbd, system library "c++"), so other C++ in the product compiles
/// against the SDK's own headers (usr/include/c++/v1 under the sysroot) and
/// links `c++`. Never asked yet: the adapter resolves to unavailable, and the
/// protocol asks only an engine that can be built.
pub fn cxxLibrary(b: *std.Build, resolved: *const Resolved) ?engine_build.CxxLibrary {
    _ = b;
    _ = resolved;
    return null;
}

/// No startup data: a program that runs this engine reads nothing beside
/// itself (`facts.startup` is null, so the protocol never asks).
pub fn addStartupData(b: *std.Build, options: Options, request: engine_build.StartupRequest) ?*std.Build.Step {
    _ = b;
    _ = options;
    _ = request;
    return null;
}

/// What the neutral build asks about this adapter.
pub const facts: engine_build.Facts = .{
    .words = &.{ "jsc", "javascriptcore" },
    // The adapter's module is its protocol root: it binds the protocol and
    // calls the facade back, and has no option of its own to read yet.
    .module_root = "src/runtime/engines/jsc/protocol.zig",
    .module_name = "jsc",
    .imports = &.{ "engine", "adapter_options" },
    // No engine is linked: the engine protocol's tests are compiled against
    // this root in a compile of their own, which is what checks it against
    // the protocol while the adapter cannot be built.
    .engineless = true,
};
