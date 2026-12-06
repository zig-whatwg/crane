//! A Browser's image decodes [ruling imgdecode1-1]: where an image's pixels
//! are decoded, and on which thread.
//!
//! A BrowserScope supplement (docs/instances.md rule 2), made on first use
//! and ended with the scope. Its probe counts, in test builds only, every
//! pixel decode of an image resource the Browser makes, by the thread that
//! ran it: what tests/html/imgdecode1_agent_decode_test.zig reads.

const std = @import("std");
const builtin = @import("builtin");
const runtime = @import("runtime");

/// The pixel decodes a test build counts, by thread. Nothing outside one.
pub const Probe = if (builtin.is_test) struct {
    /// Decodes run on an agent's thread - the thread that runs script.
    agent: std.atomic.Value(u32) = .init(0),
    /// Decodes run on the Browser's image decode thread.
    thread: std.atomic.Value(u32) = .init(0),
} else struct {};

comptime {
    // No byte of a probe outside a test build.
    if (!builtin.is_test) std.debug.assert(@sizeOf(Probe) == 0);
}

pub const ImageDecodes = struct {
    probe: Probe = .{},

    /// A BrowserScope supplement's init.
    pub fn init(allocator: std.mem.Allocator) ImageDecodes {
        _ = allocator;
        return .{};
    }

    pub fn deinit(self: *ImageDecodes) void {
        _ = self;
    }
};

/// The image decodes of `scope`'s Browser, made on first use; null when no
/// memory is left to make them.
pub fn of(scope: *runtime.BrowserScope) ?*ImageDecodes {
    return scope.of(ImageDecodes) catch null;
}

/// Count a pixel decode run on an agent's thread (test builds only).
pub fn noteAgentDecode(scope: *runtime.BrowserScope) void {
    if (comptime !builtin.is_test) return;
    const decodes = of(scope) orelse return;
    _ = decodes.probe.agent.fetchAdd(1, .monotonic);
}
