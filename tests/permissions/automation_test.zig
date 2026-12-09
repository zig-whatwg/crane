//! Permissions B.1.1 "Set Permission" step 4: the names WebDriver's set
//! permission converts to a permission descriptor (GitHub #205). They are the
//! names permissions.query supports plus the clipboard permissions the
//! Browser's store holds a state for, which permissions.query keeps refusing.
const std = @import("std");
const permissions = @import("permissions");

const query_names = [_][]const u8{ "geolocation", "notifications", "push", "persistent-storage", "midi", "storage-access", "screen-wake-lock", "camera", "microphone" };

test "set permission accepts every name permissions.query supports" {
    for (query_names) |name| {
        const accepted = permissions.automation.setPermissionName(name) orelse return error.TestExpectedAcceptedName;
        try std.testing.expectEqualStrings(name, accepted.toString());
    }
}

test "set permission accepts clipboard-read and clipboard-write, which permissions.query refuses" {
    for ([_][]const u8{ "clipboard-read", "clipboard-write" }) |name| {
        const accepted = permissions.automation.setPermissionName(name) orelse return error.TestExpectedAcceptedName;
        try std.testing.expectEqualStrings(name, accepted.toString());
        try std.testing.expectEqual(null, permissions.query.supportedName(name));
    }
}

test "set permission refuses a name no permission of Crane's answers to" {
    for ([_][]const u8{ "", "not-a-permission", "Clipboard-read", "clipboard-read\x00", "clipboard", "device-info", "accelerometer", "idle-detection", "local-fonts", "window-management", "xr-spatial-tracking" }) |name| {
        try std.testing.expectEqual(null, permissions.automation.setPermissionName(name));
    }
}
