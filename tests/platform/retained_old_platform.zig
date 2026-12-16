//! TRANSITIONAL: the old platform code step 0 keeps, compiled so it cannot rot
//! before the recipes step that replaces it retires it (decision 15 as the
//! user changed it, 2026-10-09; docs/platform-protocol-recipes.md, each step's
//! "Retires"). Nothing else compiles these files any more: src/platform/root.zig
//! is no module's root since `platform` became the protocol's facade, and the
//! backends below are listed only by it. Each Retires step deletes
//! its lines here along with its files; when the last goes, so does this file.
//!
//! Its own executable, not part of tests/platform's directory executable, and
//! not named *_test.zig for that reason: the facade re-exports some of the same
//! files (timer_backend.zig, clipboard_backend.zig, ...), and one file cannot belong
//! to two modules in one compile
//! (docs/lessons/architecture-a-module-bound-twice-cannot-share-a-compile.md).
//!
//! Not covered: layout_backend.zig (retired by step 12). It imports `runtime`
//! and `impls`, and every module graph that has those also has the facade, so
//! it cannot compile beside the old root.

const std = @import("std");
const old = @import("platform_legacy");

test "the old platform root and the code only it lists still compile" {
    std.testing.refAllDecls(old);
    // Step 13. (The network, timer, file system, UI, clipboard, notification
    // and push VTable adapters went with step 15's VTables, GitHub #519.)
    std.testing.refAllDecls(old.notification_backend);
    std.testing.refAllDecls(old.push_backend);
}
