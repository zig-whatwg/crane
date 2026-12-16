//! The platform backend's C API, called from C (GitHub #519): the root of
//! the platform-c-abi suite, which build.zig compiles with
//! tests/c_abi/crane_platform.c - a C file built against
//! include/crane_platform.h beside include/crane.h - and links against
//! libcrane_platform's root, src/platform/exports.zig. Not a `_test.zig`
//! file: tests/c_abi is no directory suite, and this one needs the C file
//! linked beside it.

const std = @import("std");
/// libcrane_platform's root: its `export` declarations are the library's.
const exports = @import("crane_platform");

extern fn crane_c_abi_platform_check() callconv(.c) c_int;
extern const crane_c_abi_capabilities: [capability_names.len]u8;
extern const crane_c_abi_capability_count: usize;
extern const crane_c_abi_capability_total: usize;

/// The capabilities, in include/crane_platform_types.h's order.
const capability_names = [_][]const u8{
    "CLIPBOARD", "TIMER",        "NETWORK",   "STORAGE",     "LAYOUT",     "UI",
    "SCREEN",    "NOTIFICATION", "PUSH",      "SHARE",       "FILESYSTEM", "GEOLOCATION",
    "BLUETOOTH", "USB",          "SERIAL",    "HID",         "NFC",        "DEVICE_ORIENTATION",
    "VIBRATION", "BATTERY",      "WAKE_LOCK", "WEBRTC",      "MEDIA",      "AUDIO",
    "SPEECH",    "GAMEPAD",      "SENSOR",    "CREDENTIALS", "WEBAUTHN",   "PERMISSIONS",
    "PAYMENT",
};

test "the platform backend's C API, called from C through include/crane_platform.h beside include/crane.h, answers as its header says" {
    try std.testing.expectEqual(@as(c_int, 0), crane_c_abi_platform_check());
}

test "include/crane_platform_types.h's CRANE_CAP_* numbers are the library's exported CRANE_CAP_* constants" {
    try std.testing.expectEqual(capability_names.len, crane_c_abi_capability_count);
    try std.testing.expectEqual(capability_names.len, crane_c_abi_capability_total);
    inline for (capability_names, 0..) |name, i| {
        try std.testing.expectEqual(@field(exports, "CRANE_CAP_" ++ name), crane_c_abi_capabilities[i]);
    }
}
