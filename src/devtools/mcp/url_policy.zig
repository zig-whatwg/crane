//! chrome-devtools-mcp v1.13.0's --blockedUrlPattern / --allowedUrlPattern
//! (lane mcp4 F2, [ruling mcp4-20]). RED stub: TODO lane mcp4 F2.

const std = @import("std");
const Allocator = std.mem.Allocator;

/// validateUrlPatterns' reason for `raw`, or null when it is accepted.
pub fn invalidReason(arena: Allocator, raw: []const u8) Allocator.Error!?[]const u8 {
    _ = arena;
    _ = raw;
    return null;
}

pub const Policy = struct {
    pub fn init(allocator: Allocator, blocked: ?[]const []const u8, allowed: ?[]const []const u8) Allocator.Error!Policy {
        _ = allocator;
        _ = blocked;
        _ = allowed;
        return .{};
    }
    pub fn deinit(self: *Policy) void {
        _ = self;
    }
    pub fn ruleParams(self: *const Policy, arena: Allocator) Allocator.Error!?[]const u8 {
        _ = self;
        _ = arena;
        return null;
    }
    pub fn isUrlAllowed(self: *const Policy, arena: Allocator, url: []const u8) Allocator.Error!bool {
        _ = self;
        _ = arena;
        _ = url;
        return true;
    }
};

pub fn redactUrlForLogging(arena: Allocator, url: []const u8) Allocator.Error![]const u8 {
    _ = arena;
    return url;
}
