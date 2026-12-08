//! A Profile: the web state every tab of a browser context shares, apart
//! from any one Browser (lane conc1 B1b, GH #208; tmp/plans/conc1-design.md
//! 4.2) - Chrome's BrowserContext beside its renderer processes. TODO(conc1
//! B1b): not yet; a Browser ignores it.

const std = @import("std");

pub const Profile = struct {
    allocator: std.mem.Allocator,
    refs: std.atomic.Value(u32) = .init(1),

    pub const Options = struct {};

    /// A Profile held by its maker (`release`).
    pub fn create(allocator: std.mem.Allocator, options: Options) !*Profile {
        _ = options;
        const self = try allocator.create(Profile);
        self.* = .{ .allocator = allocator };
        return self;
    }

    pub fn retain(self: *Profile) void {
        _ = self.refs.fetchAdd(1, .monotonic);
    }

    pub fn release(self: *Profile) void {
        if (self.refs.fetchSub(1, .acq_rel) != 1) return;
        self.allocator.destroy(self);
    }
};
